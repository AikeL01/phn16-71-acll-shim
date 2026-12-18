#include <stdint.h>
#include <stddef.h>

#define EFIAPI __attribute__((ms_abi))
#define EFI_SUCCESS 0ULL
#define EFI_ERROR_BIT (1ULL << 63)
#define EFI_ERROR(s) (((uint64_t)(s) & EFI_ERROR_BIT) != 0)
#define EFI_FILE_MODE_READ   0x0000000000000001ULL
#define EFI_FILE_MODE_WRITE  0x0000000000000002ULL
#define EFI_FILE_MODE_CREATE 0x8000000000000000ULL
#define EfiLoaderData 2
#define EfiResetCold  0
#define EfiResetWarm  1

#define ACLL_MIN_SAFE_VAL 30
#define ACLL_MAX_SAFE_VAL 250
#define ACLL_STOCK_VAL    170

typedef uint8_t  UINT8;
typedef uint16_t UINT16;
typedef uint32_t UINT32;
typedef uint64_t UINT64;
typedef uint64_t UINTN;
typedef uint16_t CHAR16;
typedef void*    EFI_HANDLE;
typedef uint64_t EFI_STATUS;

typedef struct {
    UINT32 Data1;
    UINT16 Data2;
    UINT16 Data3;
    UINT8  Data4[8];
} EFI_GUID;

typedef struct {
    UINT64 Signature;
    UINT32 Revision;
    UINT32 HeaderSize;
    UINT32 CRC32;
    UINT32 Reserved;
} EFI_TABLE_HEADER;

typedef struct {
    UINT8 Type;
    UINT8 SubType;
    UINT8 Length[2];
} EFI_DEVICE_PATH_PROTOCOL;

typedef struct _EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL {
    void *Reset;
    EFI_STATUS (EFIAPI *OutputString)(struct _EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *This, CHAR16 *String);
} EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL;

typedef struct {
    EFI_TABLE_HEADER Hdr;
    void *GetTime, *SetTime, *GetWakeupTime, *SetWakeupTime;
    void *SetVirtualAddressMap, *ConvertPointer;
    EFI_STATUS (EFIAPI *GetVariable)(CHAR16 *VariableName, EFI_GUID *VendorGuid, UINT32 *Attributes, UINTN *DataSize, void *Data);
    void *GetNextVariableName;
    EFI_STATUS (EFIAPI *SetVariable)(CHAR16 *VariableName, EFI_GUID *VendorGuid, UINT32 Attributes, UINTN DataSize, void *Data);
    void *GetNextHighMonotonicCount;
    void (EFIAPI *ResetSystem)(UINT32 ResetType, EFI_STATUS ResetStatus, UINTN DataSize, void *ResetData);
} EFI_RUNTIME_SERVICES;

typedef struct {
    EFI_TABLE_HEADER Hdr;
    void *RaiseTPL, *RestoreTPL;
    void *AllocatePages, *FreePages, *GetMemoryMap;
    EFI_STATUS (EFIAPI *AllocatePool)(UINT32 PoolType, UINTN Size, void **Buffer);
    EFI_STATUS (EFIAPI *FreePool)(void *Buffer);
    void *CreateEvent, *SetTimer, *WaitForEvent, *SignalEvent, *CloseEvent, *CheckEvent;
    void *InstallProtocolInterface, *ReinstallProtocolInterface, *UninstallProtocolInterface;
    EFI_STATUS (EFIAPI *HandleProtocol)(EFI_HANDLE Handle, EFI_GUID *Protocol, void **Interface);
    void *Reserved, *RegisterProtocolNotify, *LocateHandle, *LocateDevicePath, *InstallConfigurationTable;
    EFI_STATUS (EFIAPI *LoadImage)(UINT8 BootPolicy, EFI_HANDLE ParentImageHandle, EFI_DEVICE_PATH_PROTOCOL *DevicePath, void *SourceBuffer, UINTN SourceSize, EFI_HANDLE *ImageHandle);
    EFI_STATUS (EFIAPI *StartImage)(EFI_HANDLE ImageHandle, UINTN *ExitDataSize, CHAR16 **ExitData);
    void *Exit, *UnloadImage, *ExitBootServices, *GetNextMonotonicCount;
    EFI_STATUS (EFIAPI *Stall)(UINTN Microseconds);
} EFI_BOOT_SERVICES;

typedef struct {
    EFI_TABLE_HEADER Hdr;
    CHAR16 *FirmwareVendor;
    UINT32 FirmwareRevision;
    EFI_HANDLE ConsoleInHandle;
    void *ConIn;
    EFI_HANDLE ConsoleOutHandle;
    EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *ConOut;
    EFI_HANDLE StandardErrorHandle;
    EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *StdErr;
    EFI_RUNTIME_SERVICES *RuntimeServices;
    EFI_BOOT_SERVICES *BootServices;
} EFI_SYSTEM_TABLE;

typedef struct {
    UINT32 Revision;
    EFI_HANDLE ParentHandle;
    EFI_SYSTEM_TABLE *SystemTable;
    EFI_HANDLE DeviceHandle;
    EFI_DEVICE_PATH_PROTOCOL *FilePath;
    void *Reserved;
} EFI_LOADED_IMAGE_PROTOCOL;

typedef struct _EFI_FILE_PROTOCOL {
    UINT64 Revision;
    EFI_STATUS (EFIAPI *Open)(struct _EFI_FILE_PROTOCOL *This, struct _EFI_FILE_PROTOCOL **NewHandle, CHAR16 *FileName, UINT64 OpenMode, UINT64 Attributes);
    EFI_STATUS (EFIAPI *Close)(struct _EFI_FILE_PROTOCOL *This);
    EFI_STATUS (EFIAPI *Delete)(struct _EFI_FILE_PROTOCOL *This);
    EFI_STATUS (EFIAPI *Read)(struct _EFI_FILE_PROTOCOL *This, UINTN *BufferSize, void *Buffer);
    EFI_STATUS (EFIAPI *Write)(struct _EFI_FILE_PROTOCOL *This, UINTN *BufferSize, void *Buffer);
    void *GetPosition;
    void *SetPosition;
    void *GetInfo;
    void *SetInfo;
    EFI_STATUS (EFIAPI *Flush)(struct _EFI_FILE_PROTOCOL *This);
} EFI_FILE_PROTOCOL;

typedef struct _EFI_SIMPLE_FILE_SYSTEM_PROTOCOL {
    UINT64 Revision;
    EFI_STATUS (EFIAPI *OpenVolume)(struct _EFI_SIMPLE_FILE_SYSTEM_PROTOCOL *This, EFI_FILE_PROTOCOL **Root);
} EFI_SIMPLE_FILE_SYSTEM_PROTOCOL;

void *memset(void *dst, int c, size_t n) {
    UINT8 *p = (UINT8 *)dst;
    while (n--) *p++ = (UINT8)c;
    return dst;
}

void *memcpy(void *dst, const void *src, size_t n) {
    UINT8 *d = (UINT8 *)dst;
    const UINT8 *s = (const UINT8 *)src;
    while (n--) *d++ = *s++;
    return dst;
}

static int hex_val(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

static int parse_uint_checked(const char *s, UINT64 *out) {
    UINT64 v = 0;
    while (*s == ' ' || *s == '\t') s++;
    if (s[0] == '0' && (s[1] == 'x' || s[1] == 'X')) {
        s += 2;
        if (hex_val(*s) < 0) return 0;
        while (*s) {
            int d = hex_val(*s++);
            if (d < 0) break;
            if (v > ((~0ULL) >> 4)) return 0;
            v = (v << 4) | (UINT64)d;
        }
    } else {
        if (*s < '0' || *s > '9') return 0;
        while (*s >= '0' && *s <= '9') {
            UINT64 d = (UINT64)(*s++ - '0');
            if (v > (((~0ULL) - d) / 10)) return 0;
            v = v * 10 + d;
        }
    }
    *out = v;
    return 1;
}

static int format_u64_dec(UINT64 v, char *buf, int cap) {
    char tmp[24];
    int n = 0;
    if (cap <= 1) return 0;
    if (v == 0) {
        buf[0] = '0';
        buf[1] = '\0';
        return 1;
    }
    while (v > 0 && n < 24) {
        tmp[n++] = (char)('0' + (v % 10));
        v /= 10;
    }
    if (n >= cap) return 0;
    for (int i = 0; i < n; i++) buf[i] = tmp[n - 1 - i];
    buf[n] = '\0';
    return n;
}

static int starts_with(const char *s, const char *p) {
    while (*p) if (*s++ != *p++) return 0;
    return 1;
}

static int str_ieq(const char *a, const char *b) {
    while (*a && *b) {
        char ca = (*a >= 'A' && *a <= 'Z') ? (char)(*a + 32) : *a;
        char cb = (*b >= 'A' && *b <= 'Z') ? (char)(*b + 32) : *b;
        if (ca != cb) return 0;
        a++; b++;
    }
    return *a == *b;
}

static int wstr_ieq(const CHAR16 *a, const CHAR16 *b) {
    while (*a && *b) {
        CHAR16 ca = (*a >= 'A' && *a <= 'Z') ? (CHAR16)(*a + 32) : *a;
        CHAR16 cb = (*b >= 'A' && *b <= 'Z') ? (CHAR16)(*b + 32) : *b;
        if (ca != cb) return 0;
        a++; b++;
    }
    return *a == *b;
}

static int parse_guid(const char *s, EFI_GUID *g) {
    UINT8 b[16];
    int bi = 0;
    for (int i = 0; s[i] && bi < 16; ) {
        if (s[i] == '-') { i++; continue; }
        int hi = hex_val(s[i]), lo = hex_val(s[i + 1]);
        if (hi < 0 || lo < 0) return 0;
        b[bi++] = (UINT8)((hi << 4) | lo);
        i += 2;
    }
    if (bi != 16) return 0;
    g->Data1 = ((UINT32)b[0] << 24) | ((UINT32)b[1] << 16) | ((UINT32)b[2] << 8) | b[3];
    g->Data2 = ((UINT16)b[4] << 8) | b[5];
    g->Data3 = ((UINT16)b[6] << 8) | b[7];
    for (int i = 0; i < 8; i++) g->Data4[i] = b[8 + i];
    return 1;
}

static void copy_norm_path(const char *src, CHAR16 *dst, UINTN max_chars) {
    UINTN di = 0;
    if (src[0] && src[0] != '\\' && src[0] != '/' && di + 1 < max_chars) dst[di++] = L'\\';
    for (UINTN si = 0; src[si] && di + 1 < max_chars; si++) {
        char c = src[si];
        dst[di++] = (c == '/') ? L'\\' : (CHAR16)(UINT8)c;
    }
    dst[di] = 0;
}

static void print_hex64(EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *con, UINT64 v) {
    CHAR16 out[19];
    out[0] = L'0'; out[1] = L'x';
    for (int i = 0; i < 16; i++) {
        UINT8 nib = (UINT8)((v >> ((15 - i) * 4)) & 0xF);
        out[2 + i] = (nib < 10) ? (CHAR16)(L'0' + nib) : (CHAR16)(L'A' + nib - 10);
    }
    out[18] = 0;
    con->OutputString(con, out);
}

static void print_dec64(EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *con, UINT64 v) {
    char buf[24];
    CHAR16 wbuf[24];
    int n = format_u64_dec(v, buf, sizeof(buf));
    for (int i = 0; i < n; i++) wbuf[i] = (CHAR16)(UINT8)buf[i];
    wbuf[n] = 0;
    con->OutputString(con, wbuf);
}

static int file_exists(EFI_FILE_PROTOCOL *root, const CHAR16 *path) {
    EFI_FILE_PROTOCOL *f = NULL;
    if (EFI_ERROR(root->Open(root, &f, (CHAR16 *)path, EFI_FILE_MODE_READ, 0)) || !f) return 0;
    f->Close(f);
    return 1;
}

static int delete_file(EFI_FILE_PROTOCOL *root, const CHAR16 *path) {
    EFI_FILE_PROTOCOL *f = NULL;
    if (EFI_ERROR(root->Open(root, &f, (CHAR16 *)path, EFI_FILE_MODE_READ | EFI_FILE_MODE_WRITE, 0)) || !f) {
        return 0;
    }
    EFI_STATUS st = f->Delete(f);
    return st == EFI_SUCCESS;
}

static int read_u16_file(EFI_FILE_PROTOCOL *root, const CHAR16 *path, UINT16 *out) {
    EFI_FILE_PROTOCOL *f = NULL;
    if (EFI_ERROR(root->Open(root, &f, (CHAR16 *)path, EFI_FILE_MODE_READ, 0)) || !f) return 0;
    char buf[32];
    UINTN rsize = sizeof(buf) - 1;
    EFI_STATUS st = f->Read(f, &rsize, buf);
    f->Close(f);
    if (EFI_ERROR(st) || rsize == 0) return 0;
    buf[rsize] = '\0';
    UINT64 v = 0;
    if (!parse_uint_checked(buf, &v) || v > 0xFFFF) return 0;
    *out = (UINT16)v;
    return 1;
}

static int write_u16_file(EFI_FILE_PROTOCOL *root, const CHAR16 *path, UINT16 val) {
    delete_file(root, path);
    EFI_FILE_PROTOCOL *f = NULL;
    EFI_STATUS st = root->Open(
        root, &f, (CHAR16 *)path,
        EFI_FILE_MODE_READ | EFI_FILE_MODE_WRITE | EFI_FILE_MODE_CREATE, 0
    );
    if (EFI_ERROR(st) || !f) return 0;
    char buf[16];
    int len = format_u64_dec((UINT64)val, buf, sizeof(buf));
    if (len <= 0) {
        f->Close(f);
        return 0;
    }
    UINTN wsz = (UINTN)len;
    st = f->Write(f, &wsz, buf);
    if (!EFI_ERROR(st)) f->Flush(f);
    f->Close(f);
    return !EFI_ERROR(st) && wsz == (UINTN)len;
}

static UINT16 sanitize_fallback(UINT16 fb, UINT8 allow_unsafe) {
    if (allow_unsafe) return fb;
    if (fb < ACLL_MIN_SAFE_VAL || fb > ACLL_MAX_SAFE_VAL) return ACLL_STOCK_VAL;
    return fb;
}

static int apply_nvram_value(
    EFI_RUNTIME_SERVICES *RT,
    EFI_BOOT_SERVICES *BS,
    EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *con,
    CHAR16 *var_name,
    EFI_GUID *var_guid,
    UINTN offset,
    UINTN size,
    UINT16 val
) {
    int nvram_ok = 0;
    UINT32 attrs = 0;
    UINTN data_size = 0;
    RT->GetVariable(var_name, var_guid, &attrs, &data_size, NULL);
    if (data_size > 0 && offset <= data_size && size <= data_size - offset) {
        UINT8 *data = NULL;
        if (!EFI_ERROR(BS->AllocatePool(EfiLoaderData, data_size, (void **)&data)) && data) {
            if (!EFI_ERROR(RT->GetVariable(var_name, var_guid, &attrs, &data_size, data))) {
                int changed = 0;
                if (size == 1) {
                    UINT8 t = (UINT8)(val & 0xFF);
                    if (data[offset] != t) { data[offset] = t; changed = 1; }
                } else {
                    UINT16 cur = (UINT16)data[offset] | ((UINT16)data[offset + 1] << 8);
                    if (cur != val) {
                        data[offset]     = (UINT8)(val & 0xFF);
                        data[offset + 1] = (UINT8)((val >> 8) & 0xFF);
                        changed = 1;
                    }
                }
                if (changed) {
                    EFI_STATUS var_st = RT->SetVariable(var_name, var_guid, attrs, data_size, data);
                    nvram_ok = !EFI_ERROR(var_st);
                    if (!nvram_ok) {
                        con->OutputString(con, L"acll_shim: SetVariable failed status=");
                        print_hex64(con, var_st);
                        con->OutputString(con, L"\r\n");
                        BS->Stall(2000000);
                    }
                } else {
                    nvram_ok = 1;
                }
            }
            BS->FreePool(data);
        }
    }
    return nvram_ok;
}

static EFI_DEVICE_PATH_PROTOCOL *build_file_dp(
    EFI_BOOT_SERVICES *BS,
    EFI_HANDLE device,
    const CHAR16 *path16
) {
    EFI_GUID dp_guid = {0x09576e91, 0x6d3f, 0x11d2, {0x8e, 0x39, 0x00, 0xa0, 0xc9, 0x69, 0x72, 0x3b}};
    EFI_DEVICE_PATH_PROTOCOL *base = NULL;
    BS->HandleProtocol(device, &dp_guid, (void **)&base);

    UINTN base_len = 0;
    if (base) {
        EFI_DEVICE_PATH_PROTOCOL *cur = base;
        while (!(cur->Type == 0x7F && cur->SubType == 0xFF)) {
            UINT16 nlen = (UINT16)cur->Length[0] | ((UINT16)cur->Length[1] << 8);
            if (nlen < 4) break;
            base_len += nlen;
            cur = (EFI_DEVICE_PATH_PROTOCOL *)((UINT8 *)cur + nlen);
        }
    }

    UINTN chars = 0;
    while (path16[chars]) chars++;
    UINTN path_bytes = (chars + 1) * sizeof(CHAR16);
    UINTN node_len = 4 + path_bytes;
    UINTN total = base_len + node_len + 4;

    UINT8 *buf = NULL;
    if (EFI_ERROR(BS->AllocatePool(EfiLoaderData, total, (void **)&buf)) || !buf) return NULL;
    if (base_len) memcpy(buf, base, base_len);

    EFI_DEVICE_PATH_PROTOCOL *fp = (EFI_DEVICE_PATH_PROTOCOL *)(buf + base_len);
    fp->Type = 0x04;
    fp->SubType = 0x04;
    fp->Length[0] = (UINT8)(node_len & 0xFF);
    fp->Length[1] = (UINT8)((node_len >> 8) & 0xFF);
    memcpy(buf + base_len + 4, path16, path_bytes);

    EFI_DEVICE_PATH_PROTOCOL *end = (EFI_DEVICE_PATH_PROTOCOL *)(buf + base_len + node_len);
    end->Type = 0x7F;
    end->SubType = 0xFF;
    end->Length[0] = 4;
    end->Length[1] = 0;
    return (EFI_DEVICE_PATH_PROTOCOL *)buf;
}

static EFI_STATUS try_chainload(
    EFI_BOOT_SERVICES *BS,
    EFI_HANDLE ImageHandle,
    EFI_HANDLE DeviceHandle,
    const CHAR16 *path16
) {
    if (!path16[0]) return EFI_ERROR_BIT | 2;
    EFI_DEVICE_PATH_PROTOCOL *dp = build_file_dp(BS, DeviceHandle, path16);
    if (!dp) return EFI_ERROR_BIT | 2;
    EFI_HANDLE next = NULL;
    EFI_STATUS st = BS->LoadImage(0, ImageHandle, dp, NULL, 0, &next);
    BS->FreePool(dp);
    if (EFI_ERROR(st) || !next) return st ? st : (EFI_ERROR_BIT | 3);
    return BS->StartImage(next, NULL, NULL);
}

EFI_STATUS EFIAPI efi_main(EFI_HANDLE ImageHandle, EFI_SYSTEM_TABLE *SystemTable) {
    EFI_BOOT_SERVICES *BS = SystemTable->BootServices;
    EFI_RUNTIME_SERVICES *RT = SystemTable->RuntimeServices;
    EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *con = SystemTable->ConOut;

    EFI_GUID loaded_img_guid = {0x5B1B31A1, 0x9562, 0x11d2, {0x8E, 0x3F, 0x00, 0xA0, 0xC9, 0x69, 0x72, 0x3B}};
    EFI_GUID fs_guid         = {0x964e5b22, 0x6459, 0x11d2, {0x8e, 0x39, 0x00, 0xa0, 0xc9, 0x69, 0x72, 0x3b}};

    EFI_LOADED_IMAGE_PROTOCOL *loaded = NULL;
    if (EFI_ERROR(BS->HandleProtocol(ImageHandle, &loaded_img_guid, (void **)&loaded)) || !loaded) {
        return EFI_ERROR_BIT | 1;
    }

    UINT8 enabled = 0, allow_unsafe = 0;
    UINT8 rearm_mode = 1; // 0=off, 1=cold, 2=warm
    UINTN offset = 0, size = 2;
    UINT16 value = ACLL_STOCK_VAL;
    CHAR16 var_name[64] = L"CpuSetup";
    EFI_GUID var_guid = {0xB08F97FF, 0xE6E8, 0x4193, {0xA9, 0x97, 0x5E, 0x9E, 0x9B, 0x0A, 0xDB, 0x32}};
    CHAR16 chainload[128] = L"";

    EFI_SIMPLE_FILE_SYSTEM_PROTOCOL *fs = NULL;
    EFI_FILE_PROTOCOL *root = NULL;
    if (!EFI_ERROR(BS->HandleProtocol(loaded->DeviceHandle, &fs_guid, (void **)&fs)) && fs) {
        if (!EFI_ERROR(fs->OpenVolume(fs, &root)) && root) {
            EFI_FILE_PROTOCOL *cfg = NULL;
            if (!EFI_ERROR(root->Open(root, &cfg, L"\\EFI\\acll\\acll.conf", EFI_FILE_MODE_READ, 0)) && cfg) {
                char buf[2048];
                UINTN rsize = sizeof(buf) - 1;
                if (!EFI_ERROR(cfg->Read(cfg, &rsize, buf))) {
                    if (rsize == sizeof(buf) - 1) {
                        con->OutputString(con, L"acll_shim: warning: acll.conf truncated\r\n");
                    }
                    buf[rsize] = '\0';
                    char *p = buf;
                    while (*p) {
                        char *line = p;
                        while (*p && *p != '\n' && *p != '\r') p++;
                        if (*p) *p++ = '\0';
                        while (*p == '\n' || *p == '\r') p++;
                        if (line[0] == '#' || line[0] == '\0') continue;

                        UINT64 tmp_u64 = 0;
                        if (starts_with(line, "enabled=")) {
                            if (parse_uint_checked(line + 8, &tmp_u64)) enabled = (UINT8)(tmp_u64 != 0);
                        } else if (starts_with(line, "allow_unsafe=")) {
                            if (parse_uint_checked(line + 13, &tmp_u64)) allow_unsafe = (UINT8)(tmp_u64 != 0);
                        } else if (starts_with(line, "offset=")) {
                            if (parse_uint_checked(line + 7, &tmp_u64)) offset = (UINTN)tmp_u64;
                        } else if (starts_with(line, "size=")) {
                            if (parse_uint_checked(line + 5, &tmp_u64)) size = (UINTN)tmp_u64;
                        } else if (starts_with(line, "value=")) {
                            if (parse_uint_checked(line + 6, &tmp_u64) && tmp_u64 <= 0xFFFF) value = (UINT16)tmp_u64;
                        } else if (starts_with(line, "guid=")) {
                            EFI_GUID tmp_guid;
                            if (parse_guid(line + 5, &tmp_guid)) var_guid = tmp_guid;
                        } else if (starts_with(line, "rearm_mode=")) {
                            const char *m = line + 11;
                            if (str_ieq(m, "off") || str_ieq(m, "0")) rearm_mode = 0;
                            else if (str_ieq(m, "warm")) rearm_mode = 2;
                            else rearm_mode = 1;
                        } else if (starts_with(line, "var=")) {
                            const char *s = line + 4;
                            UINTN i = 0;
                            while (s[i] && i < 63) { var_name[i] = (CHAR16)(UINT8)s[i]; i++; }
                            var_name[i] = 0;
                        } else if (starts_with(line, "chainload=")) {
                            copy_norm_path(line + 10, chainload, 128);
                        }
                    }
                }
                cfg->Close(cfg);
            }
        }
    }

    int safe_offset = (offset > 0x10) || allow_unsafe;
    int safe_value  = (value >= ACLL_MIN_SAFE_VAL && value <= ACLL_MAX_SAFE_VAL) || allow_unsafe;
    int do_reset = 0;
    int nvram_ok = 0;

    if (enabled && safe_offset && (size == 1 || size == 2)) {
        if (root) {
            int has_rearm = file_exists(root, L"\\EFI\\acll\\.rearm");

            if (has_rearm) {
                if (safe_value) {
                    nvram_ok = apply_nvram_value(RT, BS, con, var_name, &var_guid, offset, size, value);
                } else {
                    con->OutputString(con, L"acll_shim: unsafe value blocked\r\n");
                    BS->Stall(2000000);
                }
                if (nvram_ok) {
                    if (delete_file(root, L"\\EFI\\acll\\.rearm") && rearm_mode != 0) {
                        do_reset = 1;
                    }
                }
            } else {
                UINT16 fb_val = ACLL_STOCK_VAL;

                if (read_u16_file(root, L"\\EFI\\acll\\.trial_active", &fb_val)) {
                    // Previous trial boot did not confirm cleanly — revert to fallback
                    fb_val = sanitize_fallback(fb_val, allow_unsafe);
                    int del_ok = delete_file(root, L"\\EFI\\acll\\.trial_active");
                    int mk_ok  = write_u16_file(root, L"\\EFI\\acll\\.trial_failed", fb_val);
                    nvram_ok   = apply_nvram_value(RT, BS, con, var_name, &var_guid, offset, size, fb_val);
                    con->OutputString(con, L"acll_shim: unconfirmed trial boot; reverting ACLL to ");
                    print_dec64(con, fb_val);
                    con->OutputString(con, L"\r\n");
                    BS->Stall(2000000);
                    if (del_ok && mk_ok && nvram_ok && rearm_mode != 0) {
                        do_reset = 1;
                    }
                } else if (read_u16_file(root, L"\\EFI\\acll\\.trial_failed", &fb_val)) {
                    // Sticky safe fallback until OS clears .trial_failed
                    fb_val = sanitize_fallback(fb_val, allow_unsafe);
                    apply_nvram_value(RT, BS, con, var_name, &var_guid, offset, size, fb_val);
                } else if (read_u16_file(root, L"\\EFI\\acll\\.trial_arm", &fb_val)) {
                    // Arm active trial guard for this OS boot
                    fb_val = sanitize_fallback(fb_val, allow_unsafe);
                    if (safe_value) {
                        if (delete_file(root, L"\\EFI\\acll\\.trial_arm")) {
                            write_u16_file(root, L"\\EFI\\acll\\.trial_active", fb_val);
                        }
                        apply_nvram_value(RT, BS, con, var_name, &var_guid, offset, size, value);
                    }
                } else if (safe_value) {
                    apply_nvram_value(RT, BS, con, var_name, &var_guid, offset, size, value);
                } else {
                    con->OutputString(con, L"acll_shim: unsafe value blocked\r\n");
                    BS->Stall(2000000);
                }
            }
        } else if (safe_value) {
            apply_nvram_value(RT, BS, con, var_name, &var_guid, offset, size, value);
        }
    } else if (enabled && !safe_value) {
        con->OutputString(con, L"acll_shim: value out of safe bounds (30..250)\r\n");
        BS->Stall(2000000);
    }

    if (root) {
        root->Close(root);
    }

    if (do_reset) {
        BS->Stall(100000);
        RT->ResetSystem((rearm_mode == 2) ? EfiResetWarm : EfiResetCold, EFI_SUCCESS, 0, NULL);
    }

    EFI_STATUS st = EFI_ERROR_BIT | 2;
    if (chainload[0]) {
        st = try_chainload(BS, ImageHandle, loaded->DeviceHandle, chainload);
        if (!EFI_ERROR(st)) return st;
    }

    static const CHAR16 *const fallbacks[] = {
        L"\\EFI\\limine\\limine_x64.efi",
        L"\\EFI\\systemd\\systemd-bootx64.efi",
        L"\\EFI\\Microsoft\\Boot\\bootmgfw.efi",
        L"\\EFI\\refind\\refind_x64.efi",
        L"\\EFI\\GRUB\\grubx64.efi",
        L"\\EFI\\cachyos\\grubx64.efi",
        L"\\EFI\\arch\\grubx64.efi",
        L"\\EFI\\ubuntu\\shimx64.efi",
        L"\\EFI\\fedora\\shimx64.efi",
        NULL
    };

    for (UINTN i = 0; fallbacks[i]; i++) {
        if (chainload[0] && wstr_ieq(chainload, fallbacks[i])) continue;
        st = try_chainload(BS, ImageHandle, loaded->DeviceHandle, fallbacks[i]);
        if (!EFI_ERROR(st)) return st;
    }

    con->OutputString(con, L"acll_shim: failed to chainload ");
    con->OutputString(con, chainload[0] ? chainload : L"(none)");
    con->OutputString(con, L" status=");
    print_hex64(con, st);
    con->OutputString(con, L"\r\n");
    BS->Stall(3000000);
    return st;
}
