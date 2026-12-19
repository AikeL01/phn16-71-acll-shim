if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process powershell -Verb RunAs -Wait -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    exit
}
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
$mountedByUs = $false
$dl = if ($part) { $part.AccessPaths | Where-Object { $_ -match '^[A-Z]:\\$' } | Select-Object -First 1 } else { $null }
if ($dl) { $esp = $dl.TrimEnd('\') } elseif ($part) {
    $used = (Get-PSDrive -PSProvider FileSystem).Name
    $letter = ([char[]]([char]'Z'..[char]'S') | Where-Object { $used -notcontains $_ } | Select-Object -First 1)
    if ($letter) {
        $esp = "${letter}:"
        & mountvol $esp /S | Out-Null
        $mountedByUs = $true
    }
}
if ($esp) {
    try { Remove-Item "$esp\EFI\acll" -Recurse -Force -ErrorAction SilentlyContinue }
    finally { if ($mountedByUs) { & mountvol $esp /D | Out-Null } }
}
Remove-Item "C:\ProgramData\acll", "C:\Windows\System32\acll.cmd" -Recurse -Force -ErrorAction SilentlyContinue
Write-Host "Uninstalled ACLL-Boot."
