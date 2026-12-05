param(
    [int]$Value = 0,
    [string]$Offset = "",
    [string]$Chainload = "",
    [switch]$ApplyBootOrder,
    [switch]$Force
)

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process powershell -Verb RunAs -Wait -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" $($MyInvocation.BoundParameters.GetEnumerator() | ForEach-Object { "-$($_.Key) $($_.Value)" })"
    exit
}

$root = Split-Path -Parent $PSScriptRoot
$sys = Get-CimInstance Win32_ComputerSystemProduct
$bios = Get-CimInstance Win32_BIOS
if (-not $Force -and ($sys.Name -notmatch 'PHN16-71' -or $bios.SMBIOSBIOSVersion -notmatch '1\.20')) {
    $ans = Read-Host "Detected '$($sys.Name)' BIOS '$($bios.SMBIOSBIOSVersion)'. Continue? [y/N]"
    if ($ans -notin @('y','Y')) { exit 1 }
}

$efiBin = Join-Path $root "acll_shim.efi"
if (-not (Test-Path $efiBin)) {
    if ((Get-Command clang -ErrorAction SilentlyContinue) -and (Get-Command lld-link -ErrorAction SilentlyContinue)) {
        & clang -target x86_64-unknown-windows -ffreestanding -fno-stack-protector -fshort-wchar -mno-red-zone -mno-stack-arg-probe -mgeneral-regs-only -O2 -c (Join-Path $root "src\acll_shim.c") -o (Join-Path $root "acll_shim.obj")
        & lld-link -subsystem:efi_application -entry:efi_main -nodefaultlib -out:$efiBin (Join-Path $root "acll_shim.obj")
    } else {
        throw "Place acll_shim.efi (from GitHub Actions artifact) in repo root or install LLVM (winget install LLVM.LLVM)."
    }
}

$part = Get-Partition | Where-Object { $_.GptType -eq '{c12a7328-f81f-11d2-ba4b-00a0c93bc93b}' } | Select-Object -First 1
$mountedByUs = $false
$dl = $part.AccessPaths | Where-Object { $_ -match '^[A-Z]:\\$' } | Select-Object -First 1
if ($dl) { $esp = $dl.TrimEnd('\') } else {
    $used = (Get-PSDrive -PSProvider FileSystem).Name
    $letter = ([char[]]([char]'Z'..[char]'S') | Where-Object { $used -notcontains $_ } | Select-Object -First 1)
    $esp = "${letter}:"
    & mountvol $esp /S | Out-Null
    $mountedByUs = $true
}

try {
    if (-not $Chainload) {
        $found = Get-ChildItem "$esp\EFI" -Recurse -File -Include bootmgfw.efi,limine_x64.efi,systemd-bootx64.efi,refind_x64.efi,grubx64.efi -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -notmatch '\\EFI\\(acll|BOOT)\\' }
        if ($found.Count -eq 1) {
            $Chainload = $found[0].FullName.Substring($esp.Length)
        } elseif ($found.Count -gt 1) {
            for ($i=0; $i -lt $found.Count; $i++) { Write-Host "[$($i+1)] $($found[$i].FullName.Substring($esp.Length))" }
            $pick = Read-Host "Select bootloader [1]"
            if (-not $pick) { $pick = 1 }
            $Chainload = $found[[int]$pick - 1].FullName.Substring($esp.Length)
        } else {
            $Chainload = "\EFI\Microsoft\Boot\bootmgfw.efi"
        }
    }

    New-Item -ItemType Directory -Force "$esp\EFI\acll" | Out-Null
    Copy-Item $efiBin "$esp\EFI\acll\acll_shim.efi" -Force

    $conf = "$esp\EFI\acll\acll.conf"
    $src = if (Test-Path $conf) { $conf } else { Join-Path $root "acll.conf.example" }
    $lines = Get-Content $src | ForEach-Object {
        if ($_ -like "chainload=*") { "chainload=$Chainload" }
        elseif ($Offset -and $_ -like "offset=*") { "offset=$Offset" }
        elseif ($Value -gt 0 -and $_ -like "value=*") { "value=$Value" }
        else { $_ }
    }
    $lines | Set-Content -Encoding Ascii $conf

    # Remove previous ACLL-Boot firmware entry if present
    $fw = & bcdedit /enum firmware
    for ($i=0; $i -lt $fw.Count; $i++) {
        if ($fw[$i] -match 'description\s+ACLL-Boot') {
            $block = ($fw[([Math]::Max(0,$i-5))..$i] -join "`n")
            if ($block -match 'identifier\s+(\{[0-9a-fA-F-]+\})') {
                & bcdedit /set "{fwbootmgr}" displayorder $matches[1] /remove 2>$null | Out-Null
                & bcdedit /delete $matches[1] 2>$null | Out-Null
            }
        }
    }

    $copyOut = & bcdedit /copy "{bootmgr}" /d "ACLL-Boot"
    if ($copyOut -match '(\{[0-9a-fA-F-]+\})') { $guid = $matches[1] } else { throw "Failed creating BCD entry: $copyOut" }
    & bcdedit /set $guid device "partition=$esp" | Out-Null
    & bcdedit /set $guid path "\EFI\acll\acll_shim.efi" | Out-Null
    if ($ApplyBootOrder) {
        & bcdedit /set "{fwbootmgr}" displayorder $guid /addfirst | Out-Null
        Write-Host "Installed ACLL-Boot permanently at top of BootOrder."
    } else {
        & bcdedit /set "{fwbootmgr}" bootsequence $guid | Out-Null
        Write-Host "Installed ACLL-Boot for next reboot test (re-run with -ApplyBootOrder to make permanent)."
    }

    New-Item -ItemType Directory -Force "C:\ProgramData\acll" | Out-Null
    Copy-Item (Join-Path $PSScriptRoot "acll.ps1") "C:\ProgramData\acll\acll.ps1" -Force
    '@powershell -NoProfile -ExecutionPolicy Bypass -File "C:\ProgramData\acll\acll.ps1" %*' | Set-Content -Encoding Ascii "C:\Windows\System32\acll.cmd"
} finally {
    if ($mountedByUs) { & mountvol $esp /D | Out-Null }
}
