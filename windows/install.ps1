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
        else { "-$($_.Key) `"$(([string]$_.Value).Replace('"', '\"'))`"" }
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
        $trimmedLine = $line.Trim()
        if (-not $trimmedLine -or $trimmedLine.StartsWith("#")) { continue }
        $cols = @($trimmedLine -split "," | ForEach-Object { $_.Trim() })
        if ($cols.Count -lt 7) { continue }
        $mAnchored = "(?<![A-Z0-9])(?:$($cols[0]))(?![A-Z0-9])"
        $bAnchored = "(?<![0-9.])(?:$($cols[1]))(?![0-9.])"
        if ($sys.Name -match $mAnchored -and $bios.SMBIOSBIOSVersion -match $bAnchored) {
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
        if ($LASTEXITCODE -ne 0) { throw "clang compilation failed (exit $LASTEXITCODE)." }
        & lld-link -subsystem:efi_application -entry:efi_main -nodefaultlib -out:$efiBin (Join-Path $root "acll_shim.obj")
        if ($LASTEXITCODE -ne 0) { throw "lld-link failed (exit $LASTEXITCODE)." }
    } else {
        throw "Place acll_shim.efi (from GitHub Actions artifact) in repo root or install LLVM (winget install LLVM.LLVM)."
    }
}

$espGuid = '{c12a7328-f81f-11d2-ba4b-00a0c93bc93b}'
$sysLetter = ($env:SystemDrive).TrimEnd(':')
$sysPart = Get-Partition -DriveLetter $sysLetter -ErrorAction SilentlyContinue
$part = $null
if ($sysPart) {
    $part = Get-Partition -DiskNumber $sysPart.DiskNumber -ErrorAction SilentlyContinue |
        Where-Object { $_.GptType -eq $espGuid } | Select-Object -First 1
}
if (-not $part) {
    $part = Get-Partition | Where-Object { $_.GptType -eq $espGuid } | Select-Object -First 1
}
if (-not $part) { throw "Could not locate EFI System Partition." }
$mountedByUs = $false
$dl = $part.AccessPaths | Where-Object { $_ -match '^[A-Z]:\\$' } | Select-Object -First 1
if ($dl) { $esp = $dl.TrimEnd('\') } else {
    $used = (Get-PSDrive -PSProvider FileSystem).Name
    $letter = ([char[]]([char]'Z'..[char]'S') | Where-Object { $used -notcontains $_ } | Select-Object -First 1)
    if (-not $letter) { throw "No free drive letter available to mount ESP." }
    $esp = "${letter}:"
    & mountvol $esp /S | Out-Null
    $mountedByUs = $true
}

try {
    if ($Chainload) {
        $Chainload = $Chainload -replace '/', '\'
        if (-not $Chainload.StartsWith('\')) { $Chainload = "\$Chainload" }
    } else {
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

    if ($Offset) {
        $offClean = $Offset.Trim()
        if ($offClean -match '^0[xX][0-9a-fA-F]+$') { $offInt = [Convert]::ToInt32($offClean, 16) }
        elseif ($offClean -match '^\d+$') { $offInt = [int]$offClean }
        else { throw "Invalid -Offset value: $Offset" }
        if ($offInt -le 16 -and -not $Force) { throw "Refusing offset <= 0x10 (pass -Force to override)." }
        $Offset = $offClean
    }

    $sawChainload = $false
    $sawOffset = $false
    $lines = @(Get-Content $conf | ForEach-Object {
        if ($_ -like "chainload=*") { $sawChainload = $true; "chainload=$Chainload" }
        elseif ($Offset -and $_ -like "offset=*") { $sawOffset = $true; "offset=$Offset" }
        else { $_ }
    })
    if ($Offset -and -not $sawOffset) { $lines += "offset=$Offset" }
    if (-not $sawChainload) { $lines += "chainload=$Chainload" }
    $lines | Set-Content -Encoding Ascii $conf

    New-Item -ItemType Directory -Force "C:\ProgramData\acll" | Out-Null
    Copy-Item (Join-Path $PSScriptRoot "acll.ps1") "C:\ProgramData\acll\acll.ps1" -Force
    '@powershell -NoProfile -ExecutionPolicy Bypass -File "C:\ProgramData\acll\acll.ps1" %*' | Set-Content -Encoding Ascii "C:\Windows\System32\acll.cmd"

    if ($Value) {
        & "C:\Windows\System32\acll.cmd" set $Value
        if ($LASTEXITCODE -ne 0) { throw "Failed to set ACLL value '$Value' (exit $LASTEXITCODE)." }
    }
    elseif ((Get-Content $conf | Where-Object { $_ -eq "enabled=1" })) { [IO.File]::WriteAllText("$esp\EFI\acll\.rearm", "") }

    $fw = @(& bcdedit /enum firmware)
    for ($i = 0; $i -lt $fw.Count; $i++) {
        if ($fw[$i] -match '^\s*description\s+(ACLL-Boot|ACLL-Limine)\s*$') {
            for ($j = $i - 1; $j -ge 0; $j--) {
                if ([string]::IsNullOrWhiteSpace($fw[$j])) { break }
                if ($fw[$j] -match '^\s*identifier\s+(\{[0-9a-fA-F-]+\})\s*$') {
                    & bcdedit /set "{fwbootmgr}" displayorder $matches[1] /remove 2>$null | Out-Null
                    & bcdedit /delete $matches[1] 2>$null | Out-Null
                    break
                }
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
