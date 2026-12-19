#define _GNU_SOURCE
#include <cpuid.h>
#include <errno.h>
#include <immintrin.h>
#include <limits.h>
#include <pthread.h>
#include <sched.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

static volatile int g_measuring = 0;
static volatile int g_stop = 0;
static volatile sig_atomic_t g_sig = 0;
static int g_has_avx2_fma = 0;

typedef struct {
    int cpu;
    int ready;
    int aff_err;
    uint64_t units;
    uint64_t errors;
} worker_arg_t;

static int parse_u64_strict(const char *s, uint64_t *out) {
    if (!s || *s == '\0' || *s == '-' || *s == '+') return 0;
    errno = 0;
    char *end = NULL;
    unsigned long long v = strtoull(s, &end, 10);
    if (errno != 0 || end == s || *end != '\0') return 0;
    *out = (uint64_t)v;
    return 1;
}

static int parse_cpu_id(const char *s, int *out) {
    if (!s || *s == '\0' || *s == '-' || *s == '+') return 0;
    errno = 0;
    char *end = NULL;
    long v = strtol(s, &end, 10);
    if (errno != 0 || end == s || *end != '\0' || v < 0 || v >= CPU_SETSIZE) return 0;
    *out = (int)v;
    return 1;
}

static void on_signal(int sig) {
    (void)sig;
    g_sig = 1;
    __atomic_store_n(&g_stop, 1, __ATOMIC_RELEASE);
}

static uint64_t now_ns(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC_RAW, &ts);
    return (uint64_t)ts.tv_sec * 1000000000ULL + (uint64_t)ts.tv_nsec;
}

static void sleep_ms_interruptible(uint64_t ms) {
    uint64_t end = now_ns() + ms * 1000000ULL;
    while (!g_sig) {
        uint64_t cur = now_ns();
        if (cur >= end) break;
        uint64_t rem_us = (end - cur) / 1000ULL;
        if (rem_us > 50000ULL) rem_us = 50000ULL;
        usleep((useconds_t)rem_us);
    }
}

static int detect_avx2_fma(void) {
#if defined(__x86_64__) || defined(_M_X64)
    unsigned int eax = 0, ebx = 0, ecx = 0, edx = 0;
    if (!__get_cpuid(1, &eax, &ebx, &ecx, &edx)) return 0;
    /* FMA (bit 12), OSXSAVE (bit 27), AVX (bit 28) */
    if ((ecx & ((1U << 12) | (1U << 27) | (1U << 28))) != ((1U << 12) | (1U << 27) | (1U << 28)))
        return 0;
    uint32_t xcr0_lo = 0, xcr0_hi = 0;
    __asm__ volatile ("xgetbv" : "=a"(xcr0_lo), "=d"(xcr0_hi) : "c"(0));
    if ((xcr0_lo & 0x6U) != 0x6U) return 0;
    if (!__get_cpuid_count(7, 0, &eax, &ebx, &ecx, &edx)) return 0;
    return (ebx & (1U << 5)) != 0; /* AVX2 */
#else
    return 0;
#endif
}

#if defined(__x86_64__) || defined(_M_X64)
__attribute__((target("avx2,fma")))
static uint64_t work_unit_avx2(void) {
    /* Dual identical independent FMA+ALU chains to detect single-core computational errors */
    __m256d a0 = _mm256_set_pd(1.0001, 1.0002, 1.0003, 1.0004);
    __m256d a1 = _mm256_set_pd(1.0005, 1.0006, 1.0007, 1.0008);
    __m256d a2 = _mm256_set_pd(1.0009, 1.0010, 1.0011, 1.0012);
    __m256d a3 = _mm256_set_pd(1.0013, 1.0014, 1.0015, 1.0016);

    __m256d b0 = a0, b1 = a1, b2 = a2, b3 = a3;
    __asm__ volatile ("" : "+x"(b0), "+x"(b1), "+x"(b2), "+x"(b3));

    const __m256d mul = _mm256_set1_pd(0.9999999403953552);
    const __m256d add = _mm256_set_pd(0.0000001, 0.0000002, 0.0000003, 0.0000004);

    for (int i = 0; i < 256; i++) {
        a0 = _mm256_fmadd_pd(a0, mul, add);
        a1 = _mm256_fmadd_pd(a1, mul, add);
        a2 = _mm256_fmadd_pd(a2, mul, add);
        a3 = _mm256_fmadd_pd(a3, mul, add);

        b0 = _mm256_fmadd_pd(b0, mul, add);
        b1 = _mm256_fmadd_pd(b1, mul, add);
        b2 = _mm256_fmadd_pd(b2, mul, add);
        b3 = _mm256_fmadd_pd(b3, mul, add);
    }

    __m256d xor0 = _mm256_xor_pd(a0, b0);
    __m256d xor1 = _mm256_xor_pd(a1, b1);
    __m256d xor2 = _mm256_xor_pd(a2, b2);
    __m256d xor3 = _mm256_xor_pd(a3, b3);
    __m256d comb = _mm256_or_pd(_mm256_or_pd(xor0, xor1), _mm256_or_pd(xor2, xor3));

    uint64_t lanes[4];
    _mm256_storeu_si256((__m256i *)lanes, _mm256_castpd_si256(comb));
    return (lanes[0] | lanes[1] | lanes[2] | lanes[3]) != 0ULL ? 1ULL : 0ULL;
}
#endif

static uint64_t work_unit_scalar(void) {
    uint64_t a0 = 0x243F6A8885A308D3ULL, a1 = 0x13198A2E03707344ULL;
    uint64_t b0 = a0, b1 = a1;
    __asm__ volatile ("" : "+r"(b0), "+r"(b1));
    for (int i = 0; i < 512; i++) {
        a0 = a0 * 6364136223846793005ULL + 1442695040888963407ULL;
        a1 ^= (a0 << 13) | (a0 >> 51);
        b0 = b0 * 6364136223846793005ULL + 1442695040888963407ULL;
        b1 ^= (b0 << 13) | (b0 >> 51);
    }
    return ((a0 ^ b0) | (a1 ^ b1)) != 0ULL ? 1ULL : 0ULL;
}

static void *worker_fn(void *arg) {
    worker_arg_t *w = (worker_arg_t *)arg;
    cpu_set_t set;
    CPU_ZERO(&set);
    CPU_SET(w->cpu, &set);
    int aff_rc = pthread_setaffinity_np(pthread_self(), sizeof(set), &set);
    if (aff_rc != 0) {
        w->aff_err = aff_rc;
        __atomic_store_n(&w->ready, 1, __ATOMIC_RELEASE);
        return NULL;
    }

    __atomic_store_n(&w->ready, 1, __ATOMIC_RELEASE);

    int measured = 0;
    uint64_t units = 0;
    uint64_t errors = 0;

    while (!__atomic_load_n(&g_stop, __ATOMIC_ACQUIRE)) {
        if (!measured && __atomic_load_n(&g_measuring, __ATOMIC_ACQUIRE)) {
            units = 0;
            errors = 0;
            measured = 1;
        }
#if defined(__x86_64__) || defined(_M_X64)
        if (g_has_avx2_fma) {
            errors += work_unit_avx2();
        } else {
            errors += work_unit_scalar();
        }
#else
        errors += work_unit_scalar();
#endif
        units++;
    }

    w->units = measured ? units : 0;
    w->errors = measured ? errors : 0;
    return NULL;
}

int main(int argc, char **argv) {
    if (argc != 4) {
        fprintf(stderr, "Usage: %s <warmup_ms> <measure_ms> <cpu_csv>\n", argv[0]);
        return 1;
    }

    uint64_t warmup_ms = 0;
    uint64_t measure_ms = 0;
    if (!parse_u64_strict(argv[1], &warmup_ms) || !parse_u64_strict(argv[2], &measure_ms)) {
        fprintf(stderr, "Invalid duration arguments (expected non-negative integers in ms)\n");
        return 1;
    }

    int cpus[256];
    int n_cpus = 0;
    char *copy = strdup(argv[3]);
    if (!copy) return 1;
    for (char *tok = strtok(copy, ","); tok; tok = strtok(NULL, ",")) {
        if (n_cpus >= 256) {
            fprintf(stderr, "Too many CPUs (max 256)\n");
            free(copy);
            return 1;
        }
        int cpu_id = 0;
        if (!parse_cpu_id(tok, &cpu_id)) {
            fprintf(stderr, "Invalid CPU id '%s' (expected 0..%d)\n", tok, CPU_SETSIZE - 1);
            free(copy);
            return 1;
        }
        int dup = 0;
        for (int j = 0; j < n_cpus; j++) {
            if (cpus[j] == cpu_id) {
                dup = 1;
                break;
            }
        }
        if (dup) {
            fprintf(stderr, "Duplicate CPU id %d\n", cpu_id);
            free(copy);
            return 1;
        }
        cpus[n_cpus++] = cpu_id;
    }
    free(copy);
    if (n_cpus <= 0) {
        fprintf(stderr, "No valid CPU ids provided\n");
        return 1;
    }

    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = on_signal;
    sigaction(SIGTERM, &sa, NULL);
    sigaction(SIGINT, &sa, NULL);

    g_has_avx2_fma = detect_avx2_fma();

    pthread_t *threads = calloc((size_t)n_cpus, sizeof(pthread_t));
    worker_arg_t *args = calloc((size_t)n_cpus, sizeof(worker_arg_t));
    if (!threads || !args) {
        free(threads);
        free(args);
        return 1;
    }

    for (int i = 0; i < n_cpus; i++) {
        args[i].cpu = cpus[i];
        if (pthread_create(&threads[i], NULL, worker_fn, &args[i]) != 0) {
            __atomic_store_n(&g_stop, 1, __ATOMIC_RELEASE);
            for (int j = 0; j < i; j++) pthread_join(threads[j], NULL);
            free(threads);
            free(args);
            return 1;
        }
    }

    int aff_failed = 0;
    for (int i = 0; i < n_cpus; i++) {
        while (!__atomic_load_n(&args[i].ready, __ATOMIC_ACQUIRE) && !g_sig) {
            usleep(1000);
        }
        if (args[i].aff_err != 0) {
            fprintf(stderr, "Failed to pin worker to CPU %d: %s\n", args[i].cpu, strerror(args[i].aff_err));
            aff_failed = 1;
        }
    }

    if (aff_failed || g_sig) {
        __atomic_store_n(&g_stop, 1, __ATOMIC_RELEASE);
        for (int i = 0; i < n_cpus; i++) pthread_join(threads[i], NULL);
        free(threads);
        free(args);
        return aff_failed ? 1 : 130;
    }

    if (warmup_ms > 0) sleep_ms_interruptible(warmup_ms);

    if (g_sig) {
        __atomic_store_n(&g_stop, 1, __ATOMIC_RELEASE);
        for (int i = 0; i < n_cpus; i++) pthread_join(threads[i], NULL);
        free(threads);
        free(args);
        return 130;
    }

    uint64_t t0 = now_ns();
    __atomic_store_n(&g_measuring, 1, __ATOMIC_RELEASE);
    printf("READY %s\n", g_has_avx2_fma ? "avx2-fma" : "scalar");
    fflush(stdout);

    if (measure_ms > 0) sleep_ms_interruptible(measure_ms);

    __atomic_store_n(&g_stop, 1, __ATOMIC_RELEASE);
    uint64_t t1 = now_ns();

    uint64_t total_units = 0;
    uint64_t total_errors = 0;
    for (int i = 0; i < n_cpus; i++) {
        pthread_join(threads[i], NULL);
        total_units += args[i].units;
        total_errors += args[i].errors;
    }

    free(threads);
    free(args);

    if (g_sig) {
        return 130;
    }

    uint64_t elapsed_us = (t1 > t0) ? ((t1 - t0) / 1000ULL) : 1ULL;
    printf("DONE %llu %llu %llu\n",
           (unsigned long long)total_units,
           (unsigned long long)total_errors,
           (unsigned long long)elapsed_us);
    fflush(stdout);
    return total_errors > 0 ? 2 : 0;
}
