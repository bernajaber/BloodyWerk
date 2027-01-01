#Requires -Version 7.4
[CmdletBinding()]
param(
    [ValidateSet('all', 'cli', 'desktop', 'web', 'parity')][string]$Target = 'all',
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
            $clang = (Get-Command clang.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
        }
    }
    $env:BLOOD_CC = (Get-Command $clang -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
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

# Blood 0.0.25 scans all preprocessed external headers for inline assembly.
# Clang's Windows SDK headers include __asm__ even for the stock UI packages.
# Use the official --emit ir bootstrap for targets that link Blood UI.
function New-DesktopBootstrap([string]$Directory) {
    $seed = Join-Path $Directory 'bootstrap.ps1'
    Assert-FileHash $seed '5884f851dd646af4ac18c16d29f98e06629b3a32876b9828eea95c5d7b59cab9'

    # Pin the complete native input set (including headers and shaders)
    # independently of package.lock before compiling any of it with Clang.
    $expected = @{}
    foreach ($line in Get-Content -LiteralPath (Join-Path $Repo 'packaging/windows/ui.sha256')) {
        if ($line -cnotmatch '^([0-9a-f]{64})  ([a-z0-9_.]+)$') { throw 'Malformed Windows UI checksum.' }
        $expected.Add($Matches[2], $Matches[1])
    }
    $native = Join-Path $Directory 'native'
    foreach ($file in Get-ChildItem -LiteralPath $native -Force -File -Recurse) {
        if (!$expected.ContainsKey($file.Name)) { throw "Unexpected native input $($file.Name)." }
        Assert-FileHash $file.FullName $expected[$file.Name]
        $expected.Remove($file.Name)
    }
    if ($expected.Count) { throw "Incomplete Blood UI sources. Missing $($expected.Keys -join ', ')." }

    # The generator includes the compiler's runtime libraries only. Add the
    # SDK import libraries specified by the pinned ui and ui.desktop manifests.
    $libraries = @(
        'd3d12', 'dxgi', 'dwrite', 'dcomp', 'dwmapi', 'imm32', 'ole32', 'oleaut32',
        'dxguid', 'user32', 'gdi32', 'shell32', 'uuid'
    )
    $flags = ($libraries | ForEach-Object { "'-l$_'" }) -join ', '
    $template = [IO.File]::ReadAllText($seed)
    $script = Join-Path $Directory 'desktop.ps1'
    [IO.File]::WriteAllText($script, $template.Replace('$sysLibs = @(', ('$sysLibs = @(' + $flags + ', ')))
    $script
}

function Build-Desktop([string]$Entry, [string]$Profile, [string]$Destination) {
    $tmp = [IO.Directory]::CreateTempSubdirectory('werk-ui-')
    $oldCC = $env:CC
    try {
        $ir = Join-Path $tmp.FullName 'ir'
        & $Blood --frozen build $Entry $Profile --target x86_64-pc-windows-msvc --emit ir -o $ir
        $script = New-DesktopBootstrap $ir
        $env:CC = $env:BLOOD_CC
        & $script
        $exe = Join-Path $ir 'blood0.exe'
        Assert-NativeExecutable $exe
        [IO.File]::Copy($exe, $Destination, $true)
    } finally {
        $env:CC = $oldCC
        $tmp.Delete($true)
    }
}

function Build-Werk([string]$Entry, [string]$Destination) {
    $profile = if ($Dev) { '--dev' } else { '--release' }
    Write-Host "Building $Entry for native Windows x86-64 ($profile)"
    if ($Entry.StartsWith('desktop.')) {
        Build-Desktop $Entry $profile $Destination
    } else {
        & $Blood --frozen build $Entry $profile --target x86_64-pc-windows-msvc -o $Destination
    }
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
        & $Blood --frozen check werkcli.main desktop.main desktop.verify.main desktop.ui_evidence.main web.main
        & $Blood --frozen test --engine native packages/bw packages/protocol packages/winfiles @(
            'packages/sandbox/host_paths_tests.blood', 'packages/files/host_paths_tests.blood',
            'packages/connectors/windows_tests.blood', 'packages/core/windows_tests.blood',
            'packages/scriptkit/windows_tests.blood', 'apps/cli/windows_tests.blood',
            'apps/web/boundary_tests.blood', 'apps/web/views_tests.blood', 'apps/web/http_tests.blood',
            'apps/web/loopback_tests.blood', 'apps/web/recovery_tests.blood'
        )
    }
    if ($Target -in 'all', 'cli', 'desktop') { Build-Werk 'werkcli.main' (Join-Path $Bin 'werk.exe') }
    if ($Target -in 'all', 'desktop') { Build-Werk 'desktop.main' (Join-Path $Bin 'BloodyWerk.exe') }
    if ($Target -in 'all', 'web') { Build-Werk 'web.main' (Join-Path $Bin 'bloodywerk-web.exe') }
    if ($Regression) {
        Build-Werk 'desktop.verify.main' (Join-Path $Repo 'build/windows/verify-desktop.exe')
        Build-Werk 'desktop.ui_evidence.main' (Join-Path $Repo 'build/windows/verify-ui.exe')
    }
    if ($Target -eq 'parity') {
        Build-Werk 'pairwerk.windows.main' (Join-Path $Repo 'build/windows/pairwerk-windows.exe')
        Build-Werk 'parityreport.main' (Join-Path $Repo 'build/windows/parityreport.exe')
    }
    Assert-FileHash $lock $digest
} finally { Pop-Location }
