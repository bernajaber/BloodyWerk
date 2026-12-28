#Requires -Version 7.4
[CmdletBinding()]
param([switch]$Offline)
. "$PSScriptRoot/common.ps1"
Assert-WindowsHost

$lock = Join-Path $Repo 'package.lock'
$hash = (Get-FileHash -LiteralPath $lock -Algorithm SHA256).Hash
if ([IO.File]::ReadAllText($lock).Contains([char]13)) {
    throw 'Blood requires a checkout with LF line endings. See packaging/windows/README.md.'
}
& "$PSScriptRoot/build.ps1" -Regression -Offline:$Offline
Push-Location $Repo
try {
    Write-Host 'Checking native desktop UI events and snapshots with WARP'
    & (Join-Path $Repo 'build/windows/verify-ui.exe') (Join-Path $Bin 'BloodyWerk.exe')
    if ($LASTEXITCODE -ne 0) { throw 'Native desktop UI verification failed.' }
} finally { Pop-Location }
& "$PSScriptRoot/package.ps1" -FromBuild -Regression
Assert-FileHash $lock $hash
