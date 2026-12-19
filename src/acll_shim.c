#include <stddef.h>
#include <stdint.h>

#define EFIAPI __attribute__((ms_abi))
#define EFI_SUCCESS          0ULL
#define EFI_ERROR_BIT        (1ULL << 63)
#define EFI_ERROR(s)         (((uint64_t)(s) & EFI_ERROR_BIT) != 0)
#define EFI_BUFFER_TOO_SMALL (EFI_ERROR_BIT | 5ULL)

#define EFI_FILE_MODE_READ   0x1ULL
#define EFI_FILE_MODE_WRITE  0x2ULL
#define EfiLoaderData        2
#define EfiResetCold         0

#define ACLL_MIN_VAL   30
#define ACLL_MAX_VAL   250
#define ACLL_STOCK_VAL 170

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
    void *RaiseTPL, *RestoreTPL, *AllocatePages, *FreePages, *GetMemoryMap;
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
    void *GetPosition, *SetPosition, *GetInfo, *SetInfo, *Flush;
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

static int parse_uint(const char *s, UINT64 *out) {
    UINT64 v = 0;
    while (*s == ' ' || *s == '\t') s++;
    if (s[0] == '0' && (s[1] == 'x' || s[1] == 'X')) {
        s += 2;
        if (!*s) return 0;
        for (; *s; s++) {
            int d = (*s >= '0' && *s <= '9') ? (*s - '0') :
                    (*s >= 'a' && *s <= 'f') ? (*s - 'a' + 10) :
                    (*s >= 'A' && *s <= 'F') ? (*s - 'A' + 10) : -1;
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
    if (*s) return 0;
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

static void copy_norm_path(const char *src, CHAR16 *dst, UINTN max_chars) {
    UINTN di = 0;
    if (src[0] && src[0] != '\\' && src[0] != '/' && di + 1 < max_chars) dst[di++] = L'\\';
    for (UINTN si = 0; src[si]; si++) {
        if (di + 1 >= max_chars) { dst[0] = 0; return; }
        dst[di++] = (src[si] == '/') ? L'\\' : (CHAR16)(UINT8)src[si];
    }
    dst[di] = 0;
}

static void con_msg(EFI_BOOT_SERVICES *BS, EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *con, const CHAR16 *msg) {
    if (con && con->OutputString) con->OutputString(con, (CHAR16 *)msg);
    BS->Stall(2000000);
}

static int patch_cpusetup(EFI_RUNTIME_SERVICES *RT, EFI_BOOT_SERVICES *BS, EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *con, UINTN offset, UINT16 val) {
    EFI_GUID guid = {0xB08F97FF, 0xE6E8, 0x4193, {0xA9, 0x97, 0x5E, 0x9E, 0x9B, 0x0A, 0xDB, 0x32}};
    CHAR16 name[] = L"CpuSetup";
    UINT32 attrs = 0;
    UINTN sz = 0;

    EFI_STATUS st = RT->GetVariable(name, &guid, &attrs, &sz, NULL);
    if (st != EFI_BUFFER_TOO_SMALL && EFI_ERROR(st)) {
        con_msg(BS, con, L"acll_shim: CpuSetup lookup failed\r\n");
        return 0;
    }
    if (sz < 2 || offset > sz - 2) {
        con_msg(BS, con, L"acll_shim: CpuSetup offset out of range\r\n");
        return 0;
    }

    UINT8 *buf = NULL;
    if (EFI_ERROR(BS->AllocatePool(EfiLoaderData, sz, (void **)&buf)) || !buf) return 0;

    int ok = 0;
    if (!EFI_ERROR(RT->GetVariable(name, &guid, &attrs, &sz, buf)) && offset <= sz - 2) {
        UINT16 cur = (UINT16)buf[offset] | ((UINT16)buf[offset + 1] << 8);
        if (cur == val) {
            ok = 1;
        } else {
            buf[offset]     = (UINT8)(val & 0xFF);
            buf[offset + 1] = (UINT8)((val >> 8) & 0xFF);
            ok = !EFI_ERROR(RT->SetVariable(name, &guid, attrs, sz, buf));
            if (!ok) con_msg(BS, con, L"acll_shim: SetVariable failed\r\n");
        }
    }
    BS->FreePool(buf);
    return ok;
}

static EFI_STATUS try_chainload(EFI_BOOT_SERVICES *BS, EFI_HANDLE img, EFI_HANDLE dev, const CHAR16 *path16) {
    if (!path16[0]) return EFI_ERROR_BIT | 2;
    EFI_GUID dp_guid = {0x09576e91, 0x6d3f, 0x11d2, {0x8e, 0x39, 0x00, 0xa0, 0xc9, 0x69, 0x72, 0x3b}};
    EFI_DEVICE_PATH_PROTOCOL *base = NULL;
    BS->HandleProtocol(dev, &dp_guid, (void **)&base);

    UINTN base_len = 0;
    if (base) {
        for (EFI_DEVICE_PATH_PROTOCOL *c = base; !(c->Type == 0x7F && c->SubType == 0xFF);) {
            UINT16 n = (UINT16)c->Length[0] | ((UINT16)c->Length[1] << 8);
            if (n < 4) break;
            base_len += n;
            c = (EFI_DEVICE_PATH_PROTOCOL *)((UINT8 *)c + n);
        }
    }

    UINTN chars = 0;
    while (path16[chars]) chars++;
    UINTN pbytes = (chars + 1) * sizeof(CHAR16);
    UINTN nlen = 4 + pbytes;
    UINT8 *dp = NULL;
    if (EFI_ERROR(BS->AllocatePool(EfiLoaderData, base_len + nlen + 4, (void **)&dp)) || !dp) return EFI_ERROR_BIT | 2;
    if (base_len) memcpy(dp, base, base_len);

    EFI_DEVICE_PATH_PROTOCOL *fp = (EFI_DEVICE_PATH_PROTOCOL *)(dp + base_len);
    fp->Type = 0x04; fp->SubType = 0x04;
    fp->Length[0] = (UINT8)(nlen & 0xFF); fp->Length[1] = (UINT8)((nlen >> 8) & 0xFF);
    memcpy(dp + base_len + 4, path16, pbytes);

    EFI_DEVICE_PATH_PROTOCOL *end = (EFI_DEVICE_PATH_PROTOCOL *)(dp + base_len + nlen);
    end->Type = 0x7F; end->SubType = 0xFF; end->Length[0] = 4; end->Length[1] = 0;

    EFI_HANDLE next = NULL;
    EFI_STATUS st = BS->LoadImage(0, img, (EFI_DEVICE_PATH_PROTOCOL *)dp, NULL, 0, &next);
    BS->FreePool(dp);
    if (EFI_ERROR(st) || !next) return EFI_ERROR(st) ? st : (EFI_ERROR_BIT | 3);
    return BS->StartImage(next, NULL, NULL);
}

EFI_STATUS EFIAPI efi_main(EFI_HANDLE ImageHandle, EFI_SYSTEM_TABLE *SystemTable) {
    EFI_BOOT_SERVICES *BS = SystemTable->BootServices;
    EFI_RUNTIME_SERVICES *RT = SystemTable->RuntimeServices;
    EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *con = SystemTable->ConOut;

    EFI_GUID li_guid = {0x5B1B31A1, 0x9562, 0x11d2, {0x8E, 0x3F, 0x00, 0xA0, 0xC9, 0x69, 0x72, 0x3B}};
    EFI_GUID fs_guid = {0x964e5b22, 0x6459, 0x11d2, {0x8e, 0x39, 0x00, 0xa0, 0xc9, 0x69, 0x72, 0x3b}};

    EFI_LOADED_IMAGE_PROTOCOL *loaded = NULL;
    if (EFI_ERROR(BS->HandleProtocol(ImageHandle, &li_guid, (void **)&loaded)) || !loaded) return EFI_ERROR_BIT | 1;

    UINT8 enabled = 0;
    UINTN offset = 0;
    UINT16 value = ACLL_STOCK_VAL;
    CHAR16 chainload[128] = L"";
    int value_ok = 1;

    EFI_SIMPLE_FILE_SYSTEM_PROTOCOL *fs = NULL;
    EFI_FILE_PROTOCOL *root = NULL;
    if (!EFI_ERROR(BS->HandleProtocol(loaded->DeviceHandle, &fs_guid, (void **)&fs)) && fs &&
        !EFI_ERROR(fs->OpenVolume(fs, &root)) && root) {
        EFI_FILE_PROTOCOL *cfg = NULL;
        if (!EFI_ERROR(root->Open(root, &cfg, L"\\EFI\\acll\\acll.conf", EFI_FILE_MODE_READ, 0)) && cfg) {
            char buf[1025];
            UINTN rsize = sizeof(buf) - 1;
            if (!EFI_ERROR(cfg->Read(cfg, &rsize, buf))) {
                buf[rsize] = '\0';
                for (char *p = buf; *p;) {
                    char *line = p;
                    while (*p && *p != '\n' && *p != '\r') p++;
                    char *end = p;
                    if (*p) *p++ = '\0';
                    while (*p == '\n' || *p == '\r') p++;
                    while (end > line && (end[-1] == ' ' || end[-1] == '\t')) *--end = '\0';
                    while (*line == ' ' || *line == '\t') line++;
                    if (!*line || *line == '#') continue;

                    char *eq = line;
                    while (*eq && *eq != '=') eq++;
                    if (*eq != '=') continue;
                    char *ke = eq;
                    while (ke > line && (ke[-1] == ' ' || ke[-1] == '\t')) ke--;
                    *ke = '\0';
                    char *vs = eq + 1;
                    while (*vs == ' ' || *vs == '\t') vs++;

                    UINT64 u = 0;
                    if (str_ieq(line, "enabled") && parse_uint(vs, &u)) enabled = (UINT8)(u != 0);
                    else if (str_ieq(line, "offset") && parse_uint(vs, &u)) offset = (UINTN)u;
                    else if (str_ieq(line, "value")) {
                        value_ok = parse_uint(vs, &u) && u >= ACLL_MIN_VAL && u <= ACLL_MAX_VAL;
                        if (value_ok) value = (UINT16)u;
                    } else if (str_ieq(line, "chainload")) {
                        copy_norm_path(vs, chainload, 128);
                    }
                }
            }
            cfg->Close(cfg);
        }
    }

    int do_reset = 0;
    if (enabled) {
        if (offset <= 0x10 || !value_ok) {
            con_msg(BS, con, L"acll_shim: invalid offset or value blocked\r\n");
        } else if (patch_cpusetup(RT, BS, con, offset, value) && root) {
            EFI_FILE_PROTOCOL *rf = NULL;
            if (!EFI_ERROR(root->Open(root, &rf, L"\\EFI\\acll\\.rearm", EFI_FILE_MODE_READ | EFI_FILE_MODE_WRITE, 0)) && rf) {
                if (rf->Delete(rf) == EFI_SUCCESS) do_reset = 1;
            }
        }
    }

    if (root) root->Close(root);
    if (do_reset) {
        BS->Stall(100000);
        RT->ResetSystem(EfiResetCold, EFI_SUCCESS, 0, NULL);
    }

    if (chainload[0]) {
        EFI_STATUS st = try_chainload(BS, ImageHandle, loaded->DeviceHandle, chainload);
        if (!EFI_ERROR(st)) return st;
    }

    static const CHAR16 *const fallbacks[] = {
        L"\\EFI\\limine\\limine_x64.efi",
        L"\\EFI\\systemd\\systemd-bootx64.efi",
        L"\\EFI\\GRUB\\grubx64.efi",
        L"\\EFI\\refind\\refind_x64.efi",
        L"\\EFI\\BOOT\\BOOTX64.EFI",
        NULL
    };
    EFI_STATUS st = EFI_ERROR_BIT | 2;
    for (UINTN i = 0; fallbacks[i]; i++) {
        if (chainload[0] && wstr_ieq(chainload, fallbacks[i])) continue;
        st = try_chainload(BS, ImageHandle, loaded->DeviceHandle, fallbacks[i]);
        if (!EFI_ERROR(st)) return st;
    }

    con_msg(BS, con, L"acll_shim: failed to chainload OS bootloader\r\n");
    return st;
}
