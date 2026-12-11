# Kopierar addonet till WoW: Forever. Kör: powershell -ExecutionPolicy Bypass -File tools\install.ps1
param(
    [string]$WowDir = "C:\SPEL\World of Warcraft\_forever_"
)
$name = "Svettraid"
if (-not (Test-Path (Join-Path $WowDir "Wow.exe"))) { Write-Error "Hittar inte Wow.exe i $WowDir"; exit 1 }
$src = Join-Path $PSScriptRoot "..\$name"
$dst = Join-Path $WowDir "Interface\AddOns\$name"
if (-not (Test-Path (Join-Path $src "$name.toc"))) { Write-Error "Hittar inte $name\$name.toc"; exit 1 }
if (Test-Path $dst) { Remove-Item -Recurse -Force $dst }
New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
Copy-Item -Recurse $src $dst
Write-Host "$name installerat i $dst."
Write-Host "Skriv /reload i spelet (eller starta om)."
