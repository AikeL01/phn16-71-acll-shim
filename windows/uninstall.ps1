if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process powershell -Verb RunAs -Wait -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    exit
}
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
try { Remove-Item "$esp\EFI\acll" -Recurse -Force -ErrorAction SilentlyContinue }
finally { if ($mountedByUs) { & mountvol $esp /D | Out-Null } }
Remove-Item "C:\ProgramData\acll", "C:\Windows\System32\acll.cmd" -Recurse -Force -ErrorAction SilentlyContinue
Write-Host "Uninstalled ACLL-Boot."
