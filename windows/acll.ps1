param([Parameter(Position=0)][string]$Cmd = "status", [Parameter(Position=1)][string]$Arg1, [Parameter(Position=2)][string]$Arg2, [Parameter(Position=3)][string]$Arg3)

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $ordered = @()
    foreach ($name in @("Cmd", "Arg1", "Arg2", "Arg3")) {
        if ($PSBoundParameters.ContainsKey($name)) {
            $escaped = ([string]$PSBoundParameters[$name]).Replace('"', '\"')
            $ordered += "`"$escaped`""
        }
    }
    $argStr = $ordered -join " "
    $proc = Start-Process powershell -Verb RunAs -Wait -PassThru -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" $argStr"
    exit $proc.ExitCode
}

function Parse-IntOrHex([string]$s) {
    $s = $s.Trim()
    if ($s -match '^0x[0-9a-fA-F]+$') { return [Convert]::ToInt32($s, 16) }
    if ($s -match '^\d+$') { return [int]$s }
    throw "Invalid number: $s"
}

function Mount-Esp {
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
    if ($part) {
        $dl = $part.AccessPaths | Where-Object { $_ -match '^[A-Z]:\\$' } | Select-Object -First 1
        if ($dl) { return @{ Drive = $dl.TrimEnd('\'); MountedByUs = $false } }
    }
    $used = (Get-PSDrive -PSProvider FileSystem).Name
    $letter = ([char[]]([char]'Z'..[char]'S') | Where-Object { $used -notcontains $_ } | Select-Object -First 1)
    if (-not $letter) { throw "No free drive letter available to mount ESP." }
    $drv = "${letter}:"
    & mountvol $drv /S | Out-Null
    return @{ Drive = $drv; MountedByUs = $true }
}

$espInfo = Mount-Esp
try {
    $conf = "$($espInfo.Drive)\EFI\acll\acll.conf"
    $rearm = "$($espInfo.Drive)\EFI\acll\.rearm"
    if (-not (Test-Path $conf)) { throw "Missing $conf (run windows\install.ps1 first)" }

    function Get-Key($k) {
        $line = Get-Content $conf | Where-Object { $_ -like "$k=*" } | Select-Object -First 1
        if ($line) { return $line.Substring($k.Length + 1).Trim() }
        return ""
    }
    function Set-Key($k, $v) {
        $lines = @(Get-Content $conf)
        $found = $false
        $out = @(foreach ($l in $lines) {
            if ($l -like "$k=*") { "$k=$v"; $found = $true } else { $l }
        })
        if (-not $found) { $out += "$k=$v" }
        $out | Set-Content -Encoding Ascii $conf
    }
    function Should-Rearm {
        $mode = (Get-Key "rearm_mode").ToLower()
        return ($mode -notin @("off", "0"))
    }

    if ($Cmd -match '^(0x[0-9a-fA-F]+|\d+)$') { $Arg2 = $Arg1; $Arg1 = $Cmd; $Cmd = "set" }
    switch ($Cmd.ToLower()) {
        "status" {
            Get-Content $conf
            Write-Host "---"
            if (Test-Path $rearm) { Write-Host "Pending 1-reboot rearm sentinel: present" }
            & bcdedit /enum firmware | Select-String -Pattern "identifier|description|path|displayorder|bootsequence"
        }
        "set" {
            $val = Parse-IntOrHex $Arg1
            if ($val -lt 50 -or $val -gt 250) { throw "Value must be 50..250" }
            $off = Parse-IntOrHex (Get-Key "offset")
            if ($off -le 16 -and (Get-Key "allow_unsafe") -ne "1") { throw "Unsafe/unset offset. Run: acll offset 0x132 2" }
            Set-Key "enabled" "1"
            Set-Key "value" "$val"
            if ($Arg2 -ne "--no-rearm" -and (Should-Rearm)) {
                [IO.File]::WriteAllText($rearm, "")
            }
            Write-Host ("AC Loadline -> {0} (0x{0:X2}). Reboot once to apply." -f $val)
        }
        "stock" {
            $off = Parse-IntOrHex (Get-Key "offset")
            if ($off -le 16 -and (Get-Key "allow_unsafe") -ne "1") { throw "Unsafe/unset offset. Run: acll offset 0x132 2" }
            Set-Key "enabled" "1"
            Set-Key "value" "170"
            if ($Arg1 -ne "--no-rearm" -and (Should-Rearm)) { [IO.File]::WriteAllText($rearm, "") }
            Write-Host "AC Loadline -> 170 (stock). Reboot once to apply."
        }
        "on" {
            $off = Parse-IntOrHex (Get-Key "offset")
            if ($off -le 16 -and (Get-Key "allow_unsafe") -ne "1") { throw "Unsafe/unset offset." }
            Set-Key "enabled" "1"
            if (Should-Rearm) { [IO.File]::WriteAllText($rearm, "") }
            Write-Host "ACLL shim enabled. Reboot once to apply."
        }
        "off" {
            Set-Key "enabled" "0"
            Remove-Item $rearm -Force -ErrorAction SilentlyContinue
            Write-Host "ACLL shim bypassed."
        }
        "offset" {
            $off = Parse-IntOrHex $Arg1
            if ($Arg2 -and $Arg2 -notin @("1", "2", "--unsafe")) { throw "Invalid size '$Arg2' (expected 1 or 2)" }
            if ($Arg3 -and $Arg3 -ne "--unsafe") { throw "Invalid argument '$Arg3' (expected --unsafe)" }
            if ($off -le 16 -and $Arg2 -ne "--unsafe" -and $Arg3 -ne "--unsafe") { throw "Refusing offset <= 0x10 (pass --unsafe to override)" }
            Set-Key "offset" $Arg1
            if ($Arg2 -in @("1","2")) { Set-Key "size" $Arg2 }
            if ($Arg2 -eq "--unsafe" -or $Arg3 -eq "--unsafe") { Set-Key "allow_unsafe" "1" }
            Write-Host "Updated offset=$Arg1"
        }
        "chainload" {
            $cl = $Arg1 -replace '/', '\'
            if (-not $cl.StartsWith('\')) { $cl = "\$cl" }
            Set-Key "chainload" $cl
            Write-Host "Updated chainload=$cl"
        }
        "doctor" {
            $cl = Get-Key "chainload"
            $clOk = $false
            if ($cl) {
                $clFull = "$($espInfo.Drive)$cl"
                $clOk = Test-Path -PathType Leaf $clFull
            }
            $off = Parse-IntOrHex (Get-Key "offset")
            Write-Host "Offset: $(Get-Key 'offset') (OK=$($off -gt 16))"
            Write-Host "Chainload exists: $clOk ($cl)"
            Write-Host "Shim exists: $(Test-Path -PathType Leaf "$($espInfo.Drive)\EFI\acll\acll_shim.efi")"
        }
        default { Write-Host "Usage: acll {status | <120|0x78> | set <val> | stock | on | off | offset <0xHEX> [1|2] | chainload <path> | doctor}" }
    }
} finally {
    if ($espInfo.MountedByUs) { & mountvol $espInfo.Drive /D | Out-Null }
}
