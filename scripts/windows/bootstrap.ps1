#Requires -Version 7.4
[CmdletBinding()]
param([string]$ArchivePath, [switch]$Offline)
. "$PSScriptRoot/common.ps1"
Assert-WindowsHost

if (!(Test-Path -LiteralPath $Toolchain)) {
    $parent = [IO.Directory]::CreateDirectory((Join-Path $Repo '.local'))
    $tmp = $parent.CreateSubdirectory("windows-install-$([Guid]::NewGuid().ToString('N'))")
    try {
        if (!$ArchivePath) {
            if ($Offline) { throw "Missing $Toolchain. Supply -ArchivePath or bootstrap online first." }
            $ArchivePath = Join-Path $tmp.FullName $ArchiveName
            $url = "https://github.com/anomalyco/blood/releases/download/v$Version/$ArchiveName"
            Invoke-WebRequest -Uri $url -OutFile $ArchivePath -MaximumRetryCount 3 -RetryIntervalSec 2
        }
        $install = Join-Path $tmp.FullName 'install'
        Expand-BloodRelease (Resolve-Path -LiteralPath $ArchivePath).Path $install
        Assert-BloodRelease $install
        [IO.Directory]::Move($install, $Toolchain)
    } finally { $tmp.Delete($true) }
} else {
    # Do not silently replace a different or damaged compiler.
    Assert-BloodRelease $Toolchain
}
$env:BLOOD_STD_STORE = Join-Path $Toolchain 'share/blood/std-store'
$result = & $Blood --version
if (!$result.StartsWith("blood $Version ")) { throw "Expected Blood $Version." }
Write-Host "$result ($Toolchain)"
