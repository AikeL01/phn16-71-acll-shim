param([Parameter(Position=0)][string]$Cmd = "status", [Parameter(Position=1)][string]$Arg1, [Parameter(Position=2)][string]$Arg2)

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $argStr = ($PSBoundParameters.GetEnumerator() | ForEach-Object { $_.Value }) -join " "
    Start-Process powershell -Verb RunAs -Wait -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" $argStr"
    exit
}

function Mount-Esp {
    $part = Get-Partition | Where-Object { $_.GptType -eq '{c12a7328-f81f-11d2-ba4b-00a0c93bc93b}' } | Select-Object -First 1
    if ($part) {
        $dl = $part.AccessPaths | Where-Object { $_ -match '^[A-Z]:\\$' } | Select-Object -First 1
        if ($dl) { return @{ Drive = $dl.TrimEnd('\'); MountedByUs = $false } }
    }
    $used = (Get-PSDrive -PSProvider FileSystem).Name
    $letter = ([char[]]([char]'Z'..[char]'S') | Where-Object { $used -notcontains $_ } | Select-Object -First 1)
    $drv = "${letter}:"
    & mountvol $drv /S | Out-Null
    return @{ Drive = $drv; MountedByUs = $true }
}

$espInfo = Mount-Esp
try {
    $conf = "$($espInfo.Drive)\EFI\acll\acll.conf"
    if (-not (Test-Path $conf)) { throw "Missing $conf (run install.ps1 first)" }

    function Set-Key($k, $v) {
        $lines = Get-Content $conf
        $found = $false
        $out = foreach ($l in $lines) {
            if ($l -like "$k=*") { "$k=$v"; $found = $true } else { $l }
        }
        if (-not $found) { $out += "$k=$v" }
        $out | Set-Content -Encoding Ascii $conf
    }

    if ($Cmd -match '^\d+$') { $Arg1 = $Cmd; $Cmd = "set" }
    switch ($Cmd.ToLower()) {
        "status" {
            Get-Content $conf
            Write-Host "---"
            & bcdedit /enum firmware | Select-String -Pattern "identifier|description|path|displayorder|bootsequence" -Context 0,0
        }
        "set" {
            $val = [int]$Arg1
            if ($val -lt 50 -or $val -gt 250) { throw "Value must be 50..250" }
            Set-Key "enabled" "1"
            Set-Key "value" "$val"
            Write-Host "AC Loadline -> $val"
        }
        "stock"   { Set-Key "value" "170"; Write-Host "AC Loadline -> 170 (stock)" }
        "on"      { Set-Key "enabled" "1"; Write-Host "ACLL shim enabled." }
        "off"     { Set-Key "enabled" "0"; Write-Host "ACLL shim bypassed." }
        "offset"  {
            if ($Arg1 -notmatch '^0x[0-9a-fA-F]+$' -or $Arg1 -eq '0x0') { throw "Usage: acll offset 0xHEX [1|2]" }
            Set-Key "offset" $Arg1
            if ($Arg2 -in @("1","2")) { Set-Key "size" $Arg2 }
            Write-Host "Updated offset=$Arg1"
        }
        "chainload" {
            $cl = $Arg1 -replace '/', '\'
            if (-not $cl.StartsWith('\')) { $cl = "\$cl" }
            Set-Key "chainload" $cl
            Write-Host "Updated chainload=$cl"
        }
        default { Write-Host "Usage: acll {status | <val> | set <val> | stock | on | off | offset <0xHEX> [1|2] | chainload <path>}" }
    }
} finally {
    if ($espInfo.MountedByUs) { & mountvol $espInfo.Drive /D | Out-Null }
}
