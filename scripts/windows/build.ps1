#Requires -Version 7.4
[CmdletBinding()]
param(
    [ValidateSet('all', 'cli', 'desktop', 'web')][string]$Target = 'all',
    [switch]$Dev,
    [switch]$Offline,
    [switch]$Regression
)
. "$PSScriptRoot/common.ps1"
Assert-WindowsHost
if ($Regression -and $Target -ne 'all') { throw 'Regression checks require the complete Windows build.' }

function Enable-WindowsBuildTools {
    if (!$env:VCToolsInstallDir -or !$env:WindowsSdkDir -or !$env:LIB -or $env:VSCMD_ARG_TGT_ARCH -ne 'x64') {
        $installer = Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Microsoft Visual Studio/Installer/vswhere.exe'
        if (!(Test-Path -LiteralPath $installer -PathType Leaf)) { throw 'Install Visual Studio Build Tools with Desktop development with C++.' }
        $vs = & $installer -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
        if (!$vs) { throw 'Visual Studio x64 C++ build tools are missing.' }
        Import-Module (Join-Path $vs 'Common7/Tools/Microsoft.VisualStudio.DevShell.dll')
        Enter-VsDevShell -VsInstallPath $vs -Arch amd64 -HostArch amd64 -SkipAutomaticLocation | Out-Null
    }
    if (!$env:WindowsSdkDir -or !$env:WindowsSDKVersion -or !$env:LIB -or !$env:INCLUDE) {
        throw 'An active Windows 10 or 11 SDK with x64 import libraries and headers is required.'
    }

    $clang = $env:BLOOD_CC
    if (!$clang) {
        $clang = Join-Path $env:ProgramFiles 'LLVM/bin/clang.exe'
        if (!(Test-Path -LiteralPath $clang -PathType Leaf)) {
            $clang = (Get-Command clang.exe -CommandType Application -ErrorAction Stop).Source
        }
    }
    $env:BLOOD_CC = (Get-Command $clang -CommandType Application -ErrorAction Stop).Source
    $llvm = Split-Path -Parent $env:BLOOD_CC
    $lld = Join-Path $llvm 'lld-link.exe'
    if (!(Test-Path -LiteralPath $lld -PathType Leaf)) { throw "Missing $lld. Install Clang and LLD together." }
    $env:PATH = "$llvm;$env:PATH"
    $env:BLOOD_WIN_DIRECT_LLD = '1'
    $env:BLOOD_CPU = 'x86-64'
    Write-Host "Windows SDK $env:WindowsSDKVersion"
    & $env:BLOOD_CC --version
    & $lld --version
}

function Build-Werk([string]$Entry, [string]$Destination) {
    $profile = if ($Dev) { '--dev' } else { '--release' }
    Write-Host "Building $Entry for native Windows x86-64 ($profile)"
    & $Blood --frozen build $Entry $profile --target x86_64-pc-windows-msvc -o $Destination
    Assert-NativeExecutable $Destination
}

Push-Location $Repo
try {
    & "$PSScriptRoot/bootstrap.ps1" -Offline:$Offline
    Enable-WindowsBuildTools
    $lock = Join-Path $Repo 'package.lock'
    $digest = (Get-FileHash -LiteralPath $lock -Algorithm SHA256).Hash
    if (!$Offline) { & $Blood pkg fetch }
    Assert-FileHash $lock $digest
    [void][IO.Directory]::CreateDirectory($Bin)
    if ($Regression) {
        $env:BLOOD_NO_VERDICT_CACHE = '1'
        & $Blood --frozen check werkcli.main desktop.main desktop.verify.main web.main
        & $Blood --frozen test --engine native packages/bw packages/protocol packages/sandbox/host_paths_tests.blood @(
            'apps/web/boundary_tests.blood', 'apps/web/views_tests.blood', 'apps/web/http_tests.blood',
            'apps/web/loopback_tests.blood', 'apps/web/recovery_tests.blood'
        )
    }
    if ($Target -in 'all', 'cli', 'desktop') { Build-Werk 'werkcli.main' (Join-Path $Bin 'werk.exe') }
    if ($Target -in 'all', 'desktop') { Build-Werk 'desktop.main' (Join-Path $Bin 'BloodyWerk.exe') }
    if ($Target -in 'all', 'web') { Build-Werk 'web.main' (Join-Path $Bin 'bloodywerk-web.exe') }
    if ($Regression) { Build-Werk 'desktop.verify.main' (Join-Path $Repo 'build/windows/verify-desktop.exe') }
    Assert-FileHash $lock $digest
} finally { Pop-Location }
