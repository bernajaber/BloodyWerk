#Requires -Version 7.4
# Run only on a reviewed revision, in a separate step from the offline UI checks.
[CmdletBinding()]
param()
. "$PSScriptRoot/common.ps1"
Assert-WindowsHost
if ($env:GITHUB_HEAD_REF -or $env:GITHUB_REF -like 'refs/pull/*' -or
    (($env:GITHUB_ACTIONS -or $env:GITHUB_EVENT_NAME) -and $env:GITHUB_EVENT_NAME -cnotin 'push', 'workflow_dispatch')) {
    throw 'Do not execute the reference runner on pull requests or other unreviewed events.'
}

$Utf8 = [Text.UTF8Encoding]::new($false, $true)
$Git = (Get-Command git.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
$Node = (Get-Command node.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
$Pair = Join-Path $Repo 'build/windows/pairwerk-windows.exe'
$Report = Join-Path $Repo 'build/windows/parityreport.exe'
$Out = 'build/parity/windows'

function New-PairEnvironment([string]$Name) {
    $profileDir = $scratch.CreateSubdirectory($Name)
    $temp = $profileDir.CreateSubdirectory('temp').FullName
    @{
        HOME = $profileDir.FullName
        USERPROFILE = $profileDir.FullName
        APPDATA = $profileDir.CreateSubdirectory('roaming').FullName
        LOCALAPPDATA = $profileDir.CreateSubdirectory('local').FullName
        TEMP = $temp
        TMP = $temp
        TMPDIR = $temp
        SystemRoot = $env:SystemRoot
        WINDIR = $env:SystemRoot
        PATH = Join-Path $env:SystemRoot 'System32'
        CI = '1'
        TZ = 'UTC'
    }
}

# ArgumentList avoids cmd.exe, quoting tricks and its 8191-character limit.
# Only the two Blood reporting tools may print their summaries in the CI log.
function Invoke-PairProcess([string]$Program, [string[]]$Arguments, [string]$Directory, [hashtable]$Environment,
                            [int]$Seconds = 60, [switch]$KeepExit, [switch]$Summary) {
    $info = [Diagnostics.ProcessStartInfo]::new($Program)
    $info.UseShellExecute = $false
    $info.WorkingDirectory = $Directory
    $info.Environment.Clear()
    foreach ($item in $Environment.GetEnumerator()) { $info.Environment[$item.Key] = $item.Value }
    foreach ($arg in $Arguments) { $info.ArgumentList.Add($arg) }
    $info.RedirectStandardInput = $true
    $info.RedirectStandardOutput = $true
    # Allow diagnostics only from PairWerk and parityreport. Discard raw
    # reference errors, compiler output and dependency logs in private runs.
    $info.RedirectStandardError = !$Summary
    $info.StandardOutputEncoding = $Utf8
    $process = [Diagnostics.Process]::Start($info)
    try {
        $process.StandardInput.Close()
        $stdout = $process.StandardOutput.ReadToEndAsync()
        if (!$Summary) { $stderr = $process.StandardError.BaseStream.CopyToAsync([IO.Stream]::Null) }
        if (!$process.WaitForExit($Seconds * 1000) -or !$stdout.Wait(5000) -or (!$Summary -and !$stderr.Wait(5000))) {
            throw "Timed out running $([IO.Path]::GetFileName($Program))."
        }
        if ($Summary) { Write-Host $stdout.Result.TrimEnd() }
        if (!$KeepExit -and $process.ExitCode -ne 0) {
            throw "$([IO.Path]::GetFileName($Program)) exited with code $($process.ExitCode)."
        }
        [pscustomobject]@{ Text = $stdout.Result; Code = $process.ExitCode }
    } finally {
        try {
            if (!$process.HasExited) { $process.Kill($true); [void]$process.WaitForExit(5000) }
        } finally { $process.Dispose() }
    }
}

function Get-ReviewedRevision {
    $status = Invoke-PairProcess $Git @('--no-optional-locks', 'status', '--porcelain=v1', '--untracked-files=all') $Repo $setup
    $head = (Invoke-PairProcess $Git @('rev-parse', '--verify', 'HEAD^{commit}') $Repo $setup).Text.Trim()
    if ($status.Text.Length -or $head -cnotmatch '^[0-9a-f]{40}$' -or
        (($env:GITHUB_ACTIONS -or $env:GITHUB_SHA) -and $head -cne $env:GITHUB_SHA)) {
        throw 'The implementation must be a clean checkout of the reviewed commit.'
    }
    $head
}

function Install-PairReference {
    $pin = [IO.File]::ReadAllText((Join-Path $Repo 'upstream/werk.rev'), $Utf8).Trim()
    if ($pin -cnotmatch '^[0-9a-f]{40}$') { throw 'Invalid Werk commit.' }
    $mirror = Join-Path $dir 'werk.git'
    $archive = Join-Path $dir 'werk.zip'
    $null = Invoke-PairProcess $Git @('init', '--bare', '--template=', $mirror) $dir $setup
    $null = Invoke-PairProcess $Git @('-c', 'http.sslBackend=schannel', 'fetch', '--no-tags', '--no-recurse-submodules', '--depth=1',
        'https://github.com/n8n-io/werk.git', $pin) $mirror $setup -Seconds 240
    foreach ($kind in 'commit', 'tree') {
        $result = Invoke-PairProcess $Git @('rev-parse', '--verify', "FETCH_HEAD^{$kind}") $mirror $setup
        [IO.File]::WriteAllText((Join-Path $dir "$kind.txt"), $result.Text, $Utf8)
    }
    $null = Invoke-PairProcess $Pair @('archive-windows', $dir) $Repo $setup -Summary
    $archiveArgs = @('--literal-pathspecs', 'archive', '--format=zip', "--output=$archive", $pin, '--')
    $archiveArgs += [IO.File]::ReadAllLines((Join-Path $dir 'archive.txt'), $Utf8)
    $null = Invoke-PairProcess $Git $archiveArgs $mirror $setup
    [IO.Compression.ZipFile]::ExtractToDirectory($archive, $ref)

    # The archive digest is the @pnpm/exe.win32-x64@12.4.2 tarball integrity
    # from this Werk pin's pnpm-lock.yaml. No npm lifecycle.
    $tgz = Join-Path $dir 'pnpm.tgz'
    $url = 'https://registry.npmjs.org/@pnpm/exe.win32-x64/-/exe.win32-x64-12.4.2.tgz'
    $null = Invoke-PairProcess (Join-Path $env:SystemRoot 'System32/curl.exe') @(
        '-q', '--fail', '--silent', '--retry', '3', '--output', $tgz, $url
    ) $dir $setup -Seconds 180
    $digest = 'fb11a8784d20e79ced5af97c8b942a76635f5b79c8ad355ca10acdb2110ec31b619bd020e3ca17b689f7bb1380dff480372cf90177b11238f628edb43673ab13'
    if ((Get-FileHash -LiteralPath $tgz -Algorithm SHA512).Hash -ne $digest) { throw 'Unexpected pnpm archive.' }
    $null = Invoke-PairProcess (Join-Path $env:SystemRoot 'System32/tar.exe') @('-xzf', $tgz, 'package/pnpm.exe') $dir $setup
    $pnpm = Join-Path $dir 'package/pnpm.exe'
    Assert-NativeExecutable $pnpm
    $pnpmVersion = Invoke-PairProcess $pnpm @('--version') $dir $setup
    $nodeHash = (Get-FileHash -LiteralPath $privateNode -Algorithm SHA256).Hash.ToLowerInvariant()
    $service = Join-Path $env:SystemRoot 'System32/mpssvc.dll'
    $firewallHash = (Get-FileHash -LiteralPath $service -Algorithm SHA256).Hash.ToLowerInvariant()
    $runtime = @('windows', 'x86_64', [Environment]::OSVersion.Version.ToString(), $nodeHash,
        $pnpmVersion.Text.Trim(), 'windows-firewall', $firewallHash) -join [char]9
    [IO.File]::WriteAllText((Join-Path $dir 'runtime.tsv'), $runtime + [char]10, $Utf8)
    # PairWerk prepares a test-only dependency graph in this private copy.
    # Never modify the checkout used to build the desktop and verifier.
    $source = Join-Path $dir 'implementation.zip'
    $null = Invoke-PairProcess $Git @('--literal-pathspecs', 'archive', '--format=zip', "--output=$source",
        $revision, '--', 'workspace.blood', 'package.lock', 'apps', 'packages', 'tools') $Repo $setup
    [IO.Compression.ZipFile]::ExtractToDirectory($source, $implementation)
    $null = Invoke-PairProcess $Pair @('plan-windows', $dir) $Repo $setup -Summary
    # The host closure holds every package whose tests run here, including
    # their development dependencies. No package scripts run.
    $null = Invoke-PairProcess $pnpm @('--filter', '@n8n-werk/host...', 'install', '--frozen-lockfile',
        '--ignore-scripts', '--store-dir', (Join-Path $dir 'store')) $ref $setup -Seconds 600
}

function Invoke-NativePairs {
    $native = New-PairEnvironment 'native'
    $native.PATH = "$(Split-Path -Parent $env:BLOOD_CC);$($native.PATH)"
    foreach ($key in 'BLOOD_STD_STORE', 'BLOOD_CC', 'BLOOD_CPU', 'BLOOD_WIN_DIRECT_LLD', 'LIB', 'INCLUDE',
                     'VCToolsInstallDir', 'WindowsSdkDir', 'WindowsSDKVersion') {
        $native[$key] = [Environment]::GetEnvironmentVariable($key)
    }
    $cache = $env:BLOOD_CACHE_DIR ?? (Join-Path $env:LOCALAPPDATA 'blood/cache')
    $native.BLOOD_PKG_CACHE = $env:BLOOD_PKG_CACHE ?? (Join-Path $cache 'v1/pkgs')
    $native.BLOOD_NO_VERDICT_CACHE = '1'
    # PairWerk splits the selection at the command-line limit. Every batch is
    # a complete run with its own verdict.
    for ($i = 0; ; $i++) {
        $slot = if ($i) { "-$i" } else { '' }
        if (!(Test-Path -LiteralPath (Join-Path $dir "native$slot.txt"))) { break }
        $arguments = @('--frozen', '--json', 'test', '--engine', 'native', '--exact')
        $arguments += [IO.File]::ReadAllLines((Join-Path $dir "targets$slot.txt"), $Utf8)
        foreach ($name in [IO.File]::ReadAllLines((Join-Path $dir "native$slot.txt"), $Utf8)) {
            $arguments += @('-k', $name)
        }
        # Preserve a complete failed verdict so PairWerk can report a divergence.
        $clock = [Diagnostics.Stopwatch]::StartNew()
        $run = Invoke-PairProcess $Blood $arguments $implementation $native -Seconds 600 -KeepExit
        Write-Host "Native run $($i + 1) took $([int]$clock.Elapsed.TotalSeconds) s"
        [IO.File]::WriteAllText((Join-Path $dir "native$slot.json"), $run.Text, $Utf8)
        [IO.File]::WriteAllText((Join-Path $dir "native$slot.exit"), "$($run.Code)`n", $Utf8)
    }
}

# Werk's own runner is tsx, which starts a worker. Resolve its extensionless
# TypeScript imports in process instead, so the permission model can stay on.
# That model also disables fsync. A flush to disk has no result that a test
# can read, so check the handle and skip only the flush.
$ReferenceHooks = @'
import fs from 'node:fs';
import {registerHooks, syncBuiltinESMExports} from 'node:module';

registerHooks({
  resolve(spec, context, next) {
    try {
      return next(spec, context);
    } catch (err) {
      if (!['ERR_MODULE_NOT_FOUND', 'ERR_UNSUPPORTED_DIR_IMPORT'].includes(err.code) ||
          !/^\.{1,2}\//.test(spec) || context.parentURL.includes('/node_modules/')) throw err;
      const base = spec.replace(/\.js$/, '');
      for (const end of ['.ts', '/index.ts']) {
        if (fs.existsSync(new URL(base + end, context.parentURL))) return next(base + end, context);
      }
      throw err;
    }
  },
});
for (const name of ['fsync', 'fdatasync']) {
  fs[name] = (fd, done) => fs.fstat(fd, err => done(err ?? null));
  fs[name + 'Sync'] = fd => { fs.fstatSync(fd); };
}
const self = await fs.promises.open(new URL(import.meta.url), 'r');
const handle = Object.getPrototypeOf(self);
await self.close();
handle.sync = handle.datasync = async function () { await this.stat(); };
syncBuiltinESMExports();
'@

function Invoke-ReferencePairs {
    # Node 24.22.3 refuses the reference folder when a second permitted path
    # starts with the same name, so neither path here starts with 'ref'.
    $hooks = Join-Path $dir 'hooks.mjs'
    [IO.File]::WriteAllText($hooks, $ReferenceHooks, $Utf8)
    $hooksUrl = [Uri]::new($hooks).AbsoluteUri
    $clock = [Diagnostics.Stopwatch]::StartNew()
    # Node 24's permission model restricts files and child processes, but
    # does not gate sockets. Block traffic for this run's private copy only.
    $rules = @()
    try {
        $profiles = @(Get-NetFirewallProfile -PolicyStore ActiveStore)
        if (!$profiles.Count -or @($profiles | Where-Object Enabled -ne 'True').Count) {
            throw 'Windows Defender Firewall must be enabled to run the Werk reference.'
        }
        foreach ($direction in 'Inbound', 'Outbound') {
            $name = "BloodyWerk-$([Guid]::NewGuid().ToString('N'))"
            $null = New-NetFirewallRule -Name $name -DisplayName $name -Direction $direction -Program $privateNode `
                -Profile Any -Action Block -Enabled True
            $rules += $name
            $rule = Get-NetFirewallRule -Name $name -PolicyStore ActiveStore
            if ($rule.Enabled -ne 'True' -or $rule.Action -ne 'Block') { throw 'Missing reference network restriction.' }
        }
        foreach ($row in [IO.File]::ReadAllLines((Join-Path $dir 'plan.tsv'), $Utf8)) {
            $id, $file, $pattern = $row.Split("`t")
            $testEnv = New-PairEnvironment "case-$id"
            Write-Host "Running $file"
            # Each file can write only to its own temporary profile.
            $own = $testEnv.HOME
            $result = Invoke-PairProcess $privateNode @('--permission', "--allow-fs-read=$ref", "--allow-fs-read=$hooks",
                "--allow-fs-read=$own", "--allow-fs-write=$own", '--experimental-transform-types',
                '--import', $hooksUrl, '--import', './packages/host/raw-loader.mjs', '--test', '--test-timeout=30000', '--test-isolation=none', '--test-reporter=tap',
                "--test-name-pattern=$pattern", $file) $ref $testEnv -Seconds 120 -KeepExit
            [IO.File]::WriteAllText((Join-Path $dir "$id.tap"), $result.Text, $Utf8)
            [IO.File]::WriteAllText((Join-Path $dir "$id.exit"), "$($result.Code)`n", $Utf8)
        }
        Write-Host "Werk reference took $([int]$clock.Elapsed.TotalSeconds) s"
    } finally {
        if ($rules.Count) { Remove-NetFirewallRule -Name $rules }
    }
}

$scratch = [IO.Directory]::CreateTempSubdirectory('bw-pair-')
try {
    $dir = $scratch.FullName
    $ref = Join-Path $dir 'ref'
    $implementation = Join-Path $dir 'implementation'
    $setup = New-PairEnvironment 'setup'
    $setup.GIT_CONFIG_NOSYSTEM = '1'
    $setup.GIT_CONFIG_GLOBAL = Join-Path $setup.HOME 'empty.gitconfig'
    $setup.GIT_TERMINAL_PROMPT = '0'
    $setup.GIT_NO_REPLACE_OBJECTS = '1'
    $setup.GIT_ALLOW_PROTOCOL = 'https'
    $revision = Get-ReviewedRevision
    if (Test-Path -LiteralPath (Join-Path $Repo $Out)) { throw "Use a fresh checkout with no existing $Out." }
    $privateNode = Join-Path $dir 'node.exe'
    [IO.File]::Copy($Node, $privateNode)
    Assert-NativeExecutable $privateNode
    $nodeVersion = Invoke-PairProcess $privateNode @('--version') $dir $setup
    if ($nodeVersion.Text.Trim() -cne 'v24.22.3') { throw 'Use Node v24.22.3 x64.' }
    [IO.File]::WriteAllText((Join-Path $dir 'node.txt'), $nodeVersion.Text, $Utf8)
    $setup.PATH = "$dir;$($setup.PATH)"
    & "$PSScriptRoot/build.ps1" -Target parity -Dev
    Write-Host 'Preparing the reviewed Werk files and frozen protocol dependencies'
    Install-PairReference
    Write-Host 'Running the exact uncached Windows selection'
    Invoke-NativePairs
    Invoke-ReferencePairs
    if ((Get-ReviewedRevision) -cne $revision) { throw 'The implementation changed during the run.' }
    $compare = Invoke-PairProcess $Pair @('compare-windows', $revision, $dir) $Repo $setup -KeepExit -Summary
    if ($compare.Code -notin 0, 2) { throw 'Invalid Windows comparison inputs.' }
    $null = Invoke-PairProcess $Report @('--platform', 'windows', '--revision', $revision, '--evidence', "$Out/results.tsv",
        '--out', $Out, '--baseline', 'parity/baseline.tsv') $Repo $setup -Summary
    if ($compare.Code -ne 0) { throw 'Incomplete Windows measurements.' }
} finally {
    # Git pack files can be read-only on Windows.
    Remove-Item -LiteralPath $scratch.FullName -Recurse -Force
}
