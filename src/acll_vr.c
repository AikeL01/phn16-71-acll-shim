#define _POSIX_C_SOURCE 200809L
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define MSR_PATH      "/dev/cpu/0/msr"
#define LOCK_PATH     "/run/acll-msr.lock"
#define MSR_VR_MBOX   0x607
#define MSR_VR_DATA   0x608
#define MBOX_BUSY_BIT 0x80000000U

static void msleep(long ms) {
    struct timespec ts = { .tv_sec = ms / 1000, .tv_nsec = (ms % 1000) * 1000000L };
    nanosleep(&ts, NULL);
}

static int rdmsr64(int fd, uint32_t reg, uint64_t *val) {
    return pread(fd, val, sizeof(*val), (off_t)reg) == (ssize_t)sizeof(*val) ? 0 : -1;
}

static int wrmsr64(int fd, uint32_t reg, uint64_t val) {
    return pwrite(fd, &val, sizeof(val), (off_t)reg) == (ssize_t)sizeof(val) ? 0 : -1;
}

static int vr_mbox(int fd, uint8_t cmd, uint8_t p1, uint16_t p2, uint32_t *out) {
    uint64_t v = 0;
    for (int i = 0; i < 50; i++) {
        if (rdmsr64(fd, MSR_VR_MBOX, &v) < 0) return -1;
        if (!(v & MBOX_BUSY_BIT)) break;
        if (i == 49) { errno = ETIMEDOUT; return -1; }
        msleep(1);
    }

    if (wrmsr64(fd, MSR_VR_DATA, 0) < 0) return -1;
    uint64_t req = (uint64_t)MBOX_BUSY_BIT |
                   ((uint64_t)(p2 & 0x1FFFU) << 16) |
                   ((uint64_t)p1 << 8) |
                   (uint64_t)cmd;
    if (wrmsr64(fd, MSR_VR_MBOX, req) < 0) return -1;

    for (int i = 0; i < 100; i++) {
        if (rdmsr64(fd, MSR_VR_MBOX, &v) < 0) return -1;
        uint32_t st = (uint32_t)(v & 0xFFFFFFFFU);
        if (!(st & MBOX_BUSY_BIT)) {
            if (st != 0) {
                fprintf(stderr, "acll-vr: mailbox error 0x%x\n", st);
                errno = EIO;
                return -2;
            }
            if (rdmsr64(fd, MSR_VR_DATA, &v) < 0) return -1;
            *out = (uint32_t)(v & 0xFFFFFFFFU);
            return 0;
        }
        msleep(1);
    }

    errno = ETIMEDOUT;
    return -1;
}

int main(void) {
    int lfd = open(LOCK_PATH, O_CREAT | O_RDWR, 0600);
    if (lfd >= 0) {
        struct flock fl = { .l_type = F_WRLCK, .l_whence = SEEK_SET };
        while (fcntl(lfd, F_SETLKW, &fl) < 0 && errno == EINTR) {}
    }

    int fd = open(MSR_PATH, O_RDWR);
    if (fd < 0) {
        fprintf(stderr, "acll-vr: %s: %s\n", MSR_PATH, strerror(errno));
        if (lfd >= 0) close(lfd);
        return 1;
    }

    uint32_t dom = 0, raw = 0;
    int rc = vr_mbox(fd, 0x18, 0, 0, &dom);
    if (rc == 0) {
        uint16_t ia = (uint16_t)((dom >> 8) & 0xFU);
        rc = vr_mbox(fd, 0x18, 1, ia, &raw);
    }

    if (rc == -1) {
        fprintf(stderr, "acll-vr: MSR 0x607 failed: %s\n", strerror(errno));
    }

    close(fd);
    if (lfd >= 0) close(lfd);
    if (rc != 0) return 1;

    double ac_mohm = (double)(raw & 0xFFFFU) * 1000.0 / 1048576.0;
    double dc_mohm = (double)((raw >> 16) & 0xFFFFU) * 1000.0 / 1048576.0;
    int ac_int = (int)(ac_mohm * 100.0 + 0.5);
    int dc_int = (int)(dc_mohm * 100.0 + 0.5);

    printf("ac=%d dc=%d ac_mohm=%.3f dc_mohm=%.3f\n", ac_int, dc_int, ac_mohm, dc_mohm);
    return 0;
}
