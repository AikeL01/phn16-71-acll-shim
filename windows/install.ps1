param(
    [string]$Value = "",
    [string]$Offset = "",
    [string]$Chainload = "",
    [switch]$ApplyBootOrder,
    [switch]$Force
)

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $fwd = $MyInvocation.BoundParameters.GetEnumerator() | ForEach-Object {
        if ($_.Value -is [switch]) { if ($_.Value) { "-$($_.Key)" } }
        else { "-$($_.Key) `"$($_.Value)`"" }
    }
    Start-Process powershell -Verb RunAs -Wait -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" $($fwd -join ' ')"
    exit
}

$root = Split-Path -Parent $PSScriptRoot
$sys = Get-CimInstance Win32_ComputerSystemProduct
$bios = Get-CimInstance Win32_BIOS

$matched = $null
$profilePath = ""
$csvPath = Join-Path $root "profiles\offsets.csv"
if (Test-Path $csvPath) {
    foreach ($line in (Get-Content $csvPath)) {
        if (-not $line -or $line.StartsWith("#")) { continue }
        $cols = $line -split ","
        if ($sys.Name -match $cols[0] -and $bios.SMBIOSBIOSVersion -match $cols[1]) {
            $matched = $cols
            Write-Host "Matched profile ($($cols[6])): $($sys.Name) / $($bios.SMBIOSBIOSVersion) -> offset=$($cols[2])"
            break
        }
    }
} elseif ($sys.Name -match 'PHN16-71' -and ($bios.SMBIOSBIOSVersion -match '1\.(18|19|20)' -or $Force)) {
    $cand = Join-Path $root "profiles\PHN16-71.conf"
    if (Test-Path $cand) { $profilePath = $cand; Write-Host "Matched hardware profile: $cand" }
}

if (-not $matched -and -not $profilePath -and -not $Force) {
    $ans = Read-Host "No verified profile for '$($sys.Name)' BIOS '$($bios.SMBIOSBIOSVersion)'. Continue? [y/N]"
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
        if ($found.Count -eq 1) { $Chainload = $found[0].FullName.Substring($esp.Length) }
        elseif ($found.Count -gt 1) {
            for ($i=0; $i -lt $found.Count; $i++) { Write-Host "[$($i+1)] $($found[$i].FullName.Substring($esp.Length))" }
            $pick = Read-Host "Select bootloader [1]"
            if (-not $pick) { $pick = 1 }
            $Chainload = $found[[int]$pick - 1].FullName.Substring($esp.Length)
        } else { $Chainload = "\EFI\Microsoft\Boot\bootmgfw.efi" }
    }

    New-Item -ItemType Directory -Force "$esp\EFI\acll" | Out-Null
    Copy-Item $efiBin "$esp\EFI\acll\acll_shim.efi" -Force
    Remove-Item "$esp\EFI\acll\.trial_arm", "$esp\EFI\acll\.trial_active", "$esp\EFI\acll\.trial_failed" -Force -ErrorAction SilentlyContinue

    $conf = "$esp\EFI\acll\acll.conf"
    if (-not (Test-Path $conf)) {
        if ($matched) {
            $en = if ($matched[6] -eq "verified") { "1" } else { "0" }
            @(
                "enabled=$en",
                "offset=$($matched[2])",
                "size=$($matched[3])",
                "value=120",
                "var=$($matched[4])",
                "guid=$($matched[5])",
                "rearm_mode=cold",
                "chainload=$Chainload"
            ) | Set-Content -Encoding Ascii $conf
        } elseif ($profilePath) {
            (Get-Content $profilePath | Where-Object { $_ -notmatch '^(#|bios_match=|$)' }) + "chainload=$Chainload" | Set-Content -Encoding Ascii $conf
        } else {
            Copy-Item (Join-Path $root "acll.conf.example") $conf
        }
    }

    $lines = Get-Content $conf | ForEach-Object {
        if ($_ -like "chainload=*") { "chainload=$Chainload" }
        elseif ($Offset -and $_ -like "offset=*") { "offset=$Offset" }
        else { $_ }
    }
    $lines | Set-Content -Encoding Ascii $conf

    New-Item -ItemType Directory -Force "C:\ProgramData\acll" | Out-Null
    Copy-Item (Join-Path $PSScriptRoot "acll.ps1") "C:\ProgramData\acll\acll.ps1" -Force
    '@powershell -NoProfile -ExecutionPolicy Bypass -File "C:\ProgramData\acll\acll.ps1" %*' | Set-Content -Encoding Ascii "C:\Windows\System32\acll.cmd"

    if ($Value) { & "C:\Windows\System32\acll.cmd" set $Value }
    elseif ((Get-Content $conf | Where-Object { $_ -eq "enabled=1" })) { [IO.File]::WriteAllText("$esp\EFI\acll\.rearm", "") }

    $fw = & bcdedit /enum firmware
    for ($i=0; $i -lt $fw.Count; $i++) {
        if ($fw[$i] -match 'description\s+(ACLL-Boot|ACLL-Limine)') {
            $block = ($fw[([Math]::Max(0,$i-5))..$i] -join "`n")
            if ($block -match 'identifier\s+(\{[0-9a-fA-F-]+\})') {
                & bcdedit /set "{fwbootmgr}" displayorder $matches[1] /remove 2>$null | Out-Null
                & bcdedit /delete $matches[1] 2>$null | Out-Null
            }
        }
    }

    $copyOut = (& bcdedit /copy "{bootmgr}" /d "ACLL-Boot") -join "`n"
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
} finally {
    if ($mountedByUs) { & mountvol $esp /D | Out-Null }
}
