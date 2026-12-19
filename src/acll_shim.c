#include <stddef.h>
#include <stdint.h>

#define EFIAPI __attribute__((ms_abi))
#define EFI_SUCCESS 0ULL
#define EFI_ERROR_BIT (1ULL << 63)
#define EFI_ERROR(s) (((uint64_t)(s) & EFI_ERROR_BIT) != 0)
#define EFI_BUFFER_TOO_SMALL (EFI_ERROR_BIT | 5ULL)

#define EFI_FILE_MODE_READ   0x0000000000000001ULL
#define EFI_FILE_MODE_WRITE  0x0000000000000002ULL
#define EfiLoaderData        2
#define EfiResetCold         0
#define EfiResetWarm         1

#define ACLL_MIN_SAFE_VAL 30
#define ACLL_MAX_SAFE_VAL 250
#define ACLL_STOCK_VAL    170

typedef uint8_t  UINT8;
typedef uint16_t UINT16;
typedef uint32_t UINT32;
typedef uint64_t UINT64;
typedef uint64_t UINTN;
typedef uint16_t CHAR16;
typedef void    *EFI_HANDLE;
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
    void *GetPosition, *SetPosition, *GetInfo, *SetInfo;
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

static int parse_uint(const char *s, UINT64 *out) {
    UINT64 v = 0;
    while (*s == ' ' || *s == '\t') s++;
    if (s[0] == '0' && (s[1] == 'x' || s[1] == 'X')) {
        s += 2;
        if (hex_val(*s) < 0) return 0;
        for (; *s; s++) {
            int d = hex_val(*s);
            if (d < 0) break;
            if (v > ((~0ULL) >> 4)) return 0;
            v = (v << 4) | (UINT64)d;
        }
    } else {
        if (*s < '0' || *s > '9') return 0;
        for (; *s >= '0' && *s <= '9'; s++) {
            UINT64 d = (UINT64)(*s - '0');
            if (v > (((~0ULL) - d) / 10)) return 0;
            v = v * 10 + d;
        }
    }
    while (*s == ' ' || *s == '\t') s++;
    if (*s != '\0') return 0;
    *out = v;
    return 1;
}

static int str_ieq(const char *a, const char *b) {
    for (; *a && *b; a++, b++) {
        char ca = (*a >= 'A' && *a <= 'Z') ? (char)(*a + 32) : *a;
        char cb = (*b >= 'A' && *b <= 'Z') ? (char)(*b + 32) : *b;
        if (ca != cb) return 0;
    }
    return *a == *b;
}

static int wstr_ieq(const CHAR16 *a, const CHAR16 *b) {
    for (; *a && *b; a++, b++) {
        CHAR16 ca = (*a >= 'A' && *a <= 'Z') ? (CHAR16)(*a + 32) : *a;
        CHAR16 cb = (*b >= 'A' && *b <= 'Z') ? (CHAR16)(*b + 32) : *b;
        if (ca != cb) return 0;
    }
    return *a == *b;
}

static int parse_guid(const char *s, EFI_GUID *g) {
    UINT8 b[16];
    int bi = 0, i = 0;
    while (s[i] && bi < 16) {
        if (s[i] == '-') { i++; continue; }
        int hi = hex_val(s[i]), lo = hex_val(s[i + 1]);
        if (hi < 0 || lo < 0) return 0;
        b[bi++] = (UINT8)((hi << 4) | lo);
        i += 2;
    }
    while (s[i] == ' ' || s[i] == '\t') i++;
    if (bi != 16 || s[i] != '\0') return 0;
    g->Data1 = ((UINT32)b[0] << 24) | ((UINT32)b[1] << 16) | ((UINT32)b[2] << 8) | b[3];
    g->Data2 = (UINT16)(((UINT16)b[4] << 8) | b[5]);
    g->Data3 = (UINT16)(((UINT16)b[6] << 8) | b[7]);
    for (int j = 0; j < 8; j++) g->Data4[j] = b[8 + j];
    return 1;
}

static int copy_norm_path(const char *src, CHAR16 *dst, UINTN max_chars) {
    UINTN di = 0;
    if (src[0] && src[0] != '\\' && src[0] != '/') {
        if (di + 1 >= max_chars) return 0;
        dst[di++] = L'\\';
    }
    for (UINTN si = 0; src[si]; si++) {
        if (di + 1 >= max_chars) { dst[0] = 0; return 0; }
        dst[di++] = (src[si] == '/') ? L'\\' : (CHAR16)(UINT8)src[si];
    }
    dst[di] = 0;
    return 1;
}

static void con_print(EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *con, const CHAR16 *msg) {
    if (con && con->OutputString) con->OutputString(con, (CHAR16 *)msg);
}

static void con_hex64(EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *con, UINT64 v) {
    CHAR16 out[19];
    out[0] = L'0';
    out[1] = L'x';
    for (int i = 0; i < 16; i++) {
        UINT8 nib = (UINT8)((v >> ((15 - i) * 4)) & 0xF);
        out[2 + i] = (nib < 10) ? (CHAR16)(L'0' + nib) : (CHAR16)(L'A' + nib - 10);
    }
    out[18] = 0;
    con_print(con, out);
}

static void warn_msg(EFI_BOOT_SERVICES *BS, EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *con, const CHAR16 *msg) {
    con_print(con, msg);
    con_print(con, L"\r\n");
    BS->Stall(2000000);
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
    return f->Delete(f) == EFI_SUCCESS;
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
    UINT32 attrs = 0;
    UINTN data_size = 0;
    EFI_STATUS st = RT->GetVariable(var_name, var_guid, &attrs, &data_size, NULL);
    if (st != EFI_BUFFER_TOO_SMALL && EFI_ERROR(st)) {
        con_print(con, L"acll_shim: GetVariable failed ");
        con_hex64(con, st);
        warn_msg(BS, con, L"");
        return 0;
    }
    if (data_size == 0 || offset > data_size || size > data_size - offset) {
        warn_msg(BS, con, L"acll_shim: NVRAM variable offset out of bounds");
        return 0;
    }

    UINT8 *data = NULL;
    if (EFI_ERROR(BS->AllocatePool(EfiLoaderData, data_size, (void **)&data)) || !data) {
        warn_msg(BS, con, L"acll_shim: AllocatePool failed");
        return 0;
    }

    int ok = 0;
    st = RT->GetVariable(var_name, var_guid, &attrs, &data_size, data);
    if (EFI_ERROR(st) || offset > data_size || size > data_size - offset) {
        con_print(con, L"acll_shim: GetVariable read failed ");
        con_hex64(con, st);
        warn_msg(BS, con, L"");
    } else {
        int changed = 0;
        if (size == 1) {
            UINT8 t = (UINT8)(val & 0xFF);
            if (data[offset] != t) { data[offset] = t; changed = 1; }
        } else {
            UINT16 cur = (UINT16)((UINT16)data[offset] | ((UINT16)data[offset + 1] << 8));
            if (cur != val) {
                data[offset]     = (UINT8)(val & 0xFF);
                data[offset + 1] = (UINT8)((val >> 8) & 0xFF);
                changed = 1;
            }
        }
        if (!changed) {
            ok = 1;
        } else {
            st = RT->SetVariable(var_name, var_guid, attrs, data_size, data);
            if (EFI_ERROR(st)) {
                con_print(con, L"acll_shim: SetVariable failed ");
                con_hex64(con, st);
                warn_msg(BS, con, L"");
            } else {
                ok = 1;
            }
        }
    }

    BS->FreePool(data);
    return ok;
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
            UINT16 nlen = (UINT16)((UINT16)cur->Length[0] | ((UINT16)cur->Length[1] << 8));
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
    if (EFI_ERROR(st) || !next) return EFI_ERROR(st) ? st : (EFI_ERROR_BIT | 3);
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

    UINT8 enabled = 0, allow_unsafe = 0, rearm_mode = 1;
    UINTN offset = 0, size = 2;
    UINT16 value = ACLL_STOCK_VAL;
    CHAR16 var_name[64] = L"CpuSetup";
    EFI_GUID var_guid = {0xB08F97FF, 0xE6E8, 0x4193, {0xA9, 0x97, 0x5E, 0x9E, 0x9B, 0x0A, 0xDB, 0x32}};
    CHAR16 chainload[128] = L"";
    int cfg_bad = 0, value_bad = 0;

    EFI_SIMPLE_FILE_SYSTEM_PROTOCOL *fs = NULL;
    EFI_FILE_PROTOCOL *root = NULL;
    if (!EFI_ERROR(BS->HandleProtocol(loaded->DeviceHandle, &fs_guid, (void **)&fs)) && fs &&
        !EFI_ERROR(fs->OpenVolume(fs, &root)) && root) {
        EFI_FILE_PROTOCOL *cfg = NULL;
        if (!EFI_ERROR(root->Open(root, &cfg, L"\\EFI\\acll\\acll.conf", EFI_FILE_MODE_READ, 0)) && cfg) {
            char buf[2049];
            UINTN rsize = sizeof(buf) - 1;
            if (!EFI_ERROR(cfg->Read(cfg, &rsize, buf))) {
                if (rsize == sizeof(buf) - 1) {
                    char extra = 0;
                    UINTN esize = 1;
                    if (!EFI_ERROR(cfg->Read(cfg, &esize, &extra)) && esize > 0) {
                        cfg_bad = 1;
                        warn_msg(BS, con, L"acll_shim: acll.conf exceeds 2048 bytes");
                    }
                }
                if (!cfg_bad) {
                    buf[rsize] = '\0';
                    for (char *p = buf; *p;) {
                        char *line = p;
                        while (*p && *p != '\n' && *p != '\r') p++;
                        char *end = p;
                        if (*p) *p++ = '\0';
                        while (*p == '\n' || *p == '\r') p++;
                        while (end > line && (end[-1] == ' ' || end[-1] == '\t')) *--end = '\0';
                        while (*line == ' ' || *line == '\t') line++;
                        if (line[0] == '#' || line[0] == '\0') continue;

                        char *eq = line;
                        while (*eq && *eq != '=') eq++;
                        if (*eq != '=') continue;
                        char *ke = eq;
                        while (ke > line && (ke[-1] == ' ' || ke[-1] == '\t')) ke--;
                        *ke = '\0';
                        char *vs = eq + 1;
                        while (*vs == ' ' || *vs == '\t') vs++;

                        UINT64 u64 = 0;
                        if (str_ieq(line, "enabled") && parse_uint(vs, &u64)) {
                            enabled = (UINT8)(u64 != 0);
                        } else if (str_ieq(line, "allow_unsafe") && parse_uint(vs, &u64)) {
                            allow_unsafe = (UINT8)(u64 != 0);
                        } else if (str_ieq(line, "offset") && parse_uint(vs, &u64)) {
                            offset = (UINTN)u64;
                        } else if (str_ieq(line, "size") && parse_uint(vs, &u64)) {
                            size = (UINTN)u64;
                        } else if (str_ieq(line, "value")) {
                            if (parse_uint(vs, &u64) && u64 <= 0xFFFF) {
                                value = (UINT16)u64;
                                value_bad = 0;
                            } else {
                                value_bad = 1;
                            }
                        } else if (str_ieq(line, "guid")) {
                            EFI_GUID g;
                            if (parse_guid(vs, &g)) var_guid = g;
                        } else if (str_ieq(line, "rearm_mode")) {
                            if (str_ieq(vs, "off") || str_ieq(vs, "0")) rearm_mode = 0;
                            else if (str_ieq(vs, "warm")) rearm_mode = 2;
                            else rearm_mode = 1;
                        } else if (str_ieq(line, "var") && *vs) {
                            UINTN i = 0;
                            for (; vs[i] && i < 63; i++) var_name[i] = (CHAR16)(UINT8)vs[i];
                            var_name[i] = 0;
                        } else if (str_ieq(line, "chainload")) {
                            if (!copy_norm_path(vs, chainload, 128)) {
                                con_print(con, L"acll_shim: warning: chainload path too long\r\n");
                            }
                        }
                    }
                }
            }
            cfg->Close(cfg);
        }
    }

    int do_reset = 0;
    if (enabled && !cfg_bad) {
        int safe_off = (offset > 0x10) || allow_unsafe;
        int safe_val = !value_bad && ((value >= ACLL_MIN_SAFE_VAL && value <= ACLL_MAX_SAFE_VAL) || allow_unsafe);
        if (!safe_off) {
            warn_msg(BS, con, L"acll_shim: unsafe or unset offset blocked");
        } else if (size != 1 && size != 2) {
            warn_msg(BS, con, L"acll_shim: invalid size (expected 1 or 2)");
        } else if (!safe_val) {
            warn_msg(BS, con, value_bad ? L"acll_shim: invalid value blocked" : L"acll_shim: unsafe value blocked");
        } else {
            int has_rearm = root && file_exists(root, L"\\EFI\\acll\\.rearm");
            if (apply_nvram_value(RT, BS, con, var_name, &var_guid, offset, size, value) &&
                has_rearm && delete_file(root, L"\\EFI\\acll\\.rearm") && rearm_mode != 0) {
                do_reset = 1;
            }
        }
    }

    if (root) root->Close(root);

    if (do_reset) {
        BS->Stall(100000);
        RT->ResetSystem((rearm_mode == 2) ? EfiResetWarm : EfiResetCold, EFI_SUCCESS, 0, NULL);
    }

    EFI_STATUS primary_st = EFI_ERROR_BIT | 2;
    int has_primary = chainload[0] != 0;
    if (has_primary) {
        primary_st = try_chainload(BS, ImageHandle, loaded->DeviceHandle, chainload);
        if (!EFI_ERROR(primary_st)) return primary_st;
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

    EFI_STATUS st = primary_st;
    for (UINTN i = 0; fallbacks[i]; i++) {
        if (has_primary && wstr_ieq(chainload, fallbacks[i])) continue;
        st = try_chainload(BS, ImageHandle, loaded->DeviceHandle, fallbacks[i]);
        if (!EFI_ERROR(st)) return st;
    }

    EFI_STATUS report_st = has_primary ? primary_st : st;
    con_print(con, L"acll_shim: failed to chainload ");
    con_print(con, has_primary ? chainload : L"(none)");
    con_print(con, L" ");
    con_hex64(con, report_st);
    warn_msg(BS, con, L"");
    BS->Stall(1000000);
    return report_st;
}
