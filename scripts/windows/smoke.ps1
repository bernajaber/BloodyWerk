#Requires -Version 7.4
[CmdletBinding()]
param([string]$BinDir, [switch]$Regression)
. "$PSScriptRoot/common.ps1"
Assert-WindowsHost
if (!$BinDir) { $BinDir = $Bin }
$BinDir = (Resolve-Path -LiteralPath $BinDir).Path
$cli = Join-Path $BinDir 'werk.exe'
$desktop = Join-Path $BinDir 'BloodyWerk.exe'
$web = Join-Path $BinDir 'bloodywerk-web.exe'
foreach ($exe in $cli, $desktop, $web) { Assert-NativeExecutable $exe }
$verifier = Join-Path $Repo 'build/windows/verify-desktop.exe'
if ($Regression) { Assert-NativeExecutable $verifier }

# Give the real binaries their own home, fixed executable search path and
# empty environment. No developer profile, API keys or inherited proxies.
function New-FixtureProcess([string]$Program, [string[]]$Arguments) {
    $info = [Diagnostics.ProcessStartInfo]::new($Program)
    $info.UseShellExecute = $false
    $info.WorkingDirectory = $checkout
    $info.Environment.Clear()
    foreach ($entry in $fixture.GetEnumerator()) { $info.Environment[$entry.Key] = $entry.Value }
    foreach ($arg in $Arguments) { $info.ArgumentList.Add($arg) }
    $info.RedirectStandardInput = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $utf8 = [Text.UTF8Encoding]::new($false, $true)
    $info.StandardInputEncoding = $utf8
    $info.StandardOutputEncoding = $utf8
    $info.StandardErrorEncoding = $utf8
    $info
}

function Stop-FixtureProcess([Diagnostics.Process]$Process) {
    try {
        if (!$Process.HasExited) {
            $Process.Kill($true)
            if (!$Process.WaitForExit(5000)) { throw 'Could not stop the isolated smoke process.' }
        }
    } finally { $Process.Dispose() }
}

function Invoke-Fixture([string]$Program, [string[]]$Arguments, [string]$Stdin = '',
                        [int]$ExpectedExit = 0, [int]$Seconds = 45) {
    $process = [Diagnostics.Process]::Start((New-FixtureProcess $Program $Arguments))
    try {
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        if ($Stdin.Length) { $process.StandardInput.Write($Stdin) }
        $process.StandardInput.Close()
        if (!$process.WaitForExit($Seconds * 1000)) { throw "Timeout running $Program $Arguments" }
        if (!$stdout.Wait(5000) -or !$stderr.Wait(5000)) { throw "Output pipes remained open for $Program" }
        if ($process.ExitCode -ne $ExpectedExit) {
            throw "$Program $Arguments exited $($process.ExitCode), expected $ExpectedExit. $($stderr.Result) $($stdout.Result)"
        }
        $stdout.Result
    } finally { Stop-FixtureProcess $process }
}

function Invoke-WerkRpc([string]$Method, [object[]]$Values = @(), [switch]$Refused) {
    $request = ConvertTo-Json -InputObject $Values -Depth 12 -Compress
    $reply = Invoke-Fixture $cli @('rpc', $Method, '--cwd', $checkout) $request ([int]$Refused.IsPresent)
    $envelope = ConvertFrom-Json -InputObject $reply -AsHashtable -Depth 100
    if ($envelope.ok -isnot [bool] -or $envelope.ok -eq $Refused.IsPresent) { throw "Invalid $Method reply." }
    if ($Refused) {
        if ([string]::IsNullOrWhiteSpace($envelope.error)) { throw "Missing refusal for $Method." }
        return $envelope.error
    }
    if (!$envelope.Contains('value')) { throw "Missing result for $Method." }
    $envelope.value
}

function Test-PackagedWeb {
    $info = New-FixtureProcess $web @()
    $info.Environment['BLOODYWERK_WEB_PORT'] = '0'
    $info.Environment['BLOODYWERK_WEB_TOKEN'] = [Guid]::NewGuid().ToString('N')
    $info.Environment['BLOODYWERK_WEB_ACCESS_KEY'] = [Guid]::NewGuid().ToString('N')
    $process = [Diagnostics.Process]::Start($info)
    try {
        $process.StandardInput.Close()
        $line = $process.StandardOutput.ReadLineAsync()
        if (!$line.Wait(15000) -or $line.Result -notmatch '^BloodyWerk web listening at http://127\.0\.0\.1:(\d{1,5})$') {
            throw 'The packaged web process did not announce its loopback listener.'
        }
        $origin = "http://127.0.0.1:$($Matches[1])"
        $handler = [Net.Http.HttpClientHandler]::new()
        $handler.UseProxy = $false
        $handler.AllowAutoRedirect = $false
        $client = [Net.Http.HttpClient]::new($handler)
        try {
            $client.Timeout = [TimeSpan]::FromSeconds(10)
            $ready = $client.GetStringAsync("$origin/healthz").GetAwaiter().GetResult()
            $login = $client.GetStringAsync("$origin/").GetAwaiter().GetResult()
            if ($ready -cne "ok`n" -or !$login.Contains('Web access key')) { throw 'Unexpected web response.' }
        } finally { $client.Dispose() }
    } finally { Stop-FixtureProcess $process }
}

$temp = [IO.Directory]::CreateTempSubdirectory('BloodyWerk ü ')
try {
    $checkout = $temp.CreateSubdirectory('Checkout 仕事').FullName
    $profileDir = $temp.CreateSubdirectory('Home').FullName
    $fixture = @{
        SystemRoot = $env:SystemRoot
        WINDIR = $env:SystemRoot
        PATH = Join-Path $env:SystemRoot 'System32'
        HOME = $profileDir
        USERPROFILE = $profileDir
        APPDATA = $temp.CreateSubdirectory('Roaming').FullName
        LOCALAPPDATA = $temp.CreateSubdirectory('Local').FullName
        TEMP = $temp.FullName
        TMP = $temp.FullName
        BLOODYWERK_HOME = Join-Path $profileDir 'Test data'
        BLOOD_UI_FORCE_WARP = '1'
    }
    Write-Host 'Checking CLI discovery, settings and project persistence'
    if (!(Invoke-Fixture $cli @('--help')).Contains('werk rpc methods')) { throw 'Missing CLI help.' }
    $methods = @(Invoke-WerkRpc methods)
    foreach ($name in 'createProject', 'newThread', 'getSettings', 'readFile', 'listDir', 'searchCode', 'runTurn',
                       'saveFile', 'saveFileAsset', 'createEntry', 'searchFiles', 'watchFiles',
                       'listUserEdits', 'attachmentText', 'attachmentImage', 'listProjectArtifacts',
                       'stagePendingPage', 'stagePendingFile', 'readPreview', 'clearPendingPreviews',
                       'listComments', 'editComments', 'commitChanges', 'createWorktree', 'listBranches', 'addCredential', 'removeCredential') {
        if ($name -cnotin $methods) { throw "Missing Windows method $name." }
    }
    foreach ($name in 'deletePath', 'renamePath', 'openTerminalTab', 'terminalWrite', 'setGitThreads') {
        if ($name -cin $methods) { throw "Unexpected Windows method $name." }
    }
    $null = Invoke-WerkRpc updateSettings @(@{ policy = 'ask' })
    if ((Invoke-WerkRpc getSettings).policy -cne 'ask') { throw 'Settings were not saved.' }

    # As in Werk, keys are clear text in auth.json and nowhere else.
    $added = Invoke-WerkRpc addCredential @(@{ providerId = 'custom'; name = 'Fixture'; baseURL = 'http://127.0.0.1:9/v1'; apiKey = 'fixture-key' })
    $credential = $added.credentials[0]
    $auth = Join-Path $fixture.BLOODYWERK_HOME 'settings/auth.json'
    if (!$credential.hasKey -or ($added | ConvertTo-Json -Depth 20).Contains('fixture-key') -or
        (Get-Content -Raw -LiteralPath $auth | ConvertFrom-Json).credentials.($credential.id) -cne 'plain:fixture-key') {
        throw 'The provider key was not saved.'
    }
    if (@((Invoke-WerkRpc removeCredential @($credential.id)).credentials).Count -ne 0 -or
        (Get-Content -Raw -LiteralPath $auth).Contains('fixture-key')) { throw 'The provider key was not removed.' }

    $project = Invoke-WerkRpc createProject @(@{ name = 'Fixture'; folders = @($checkout) })
    $thread = Invoke-WerkRpc newThread @($project.id)
    if (!$thread.id -or (Invoke-WerkRpc getSession @($thread.id)).threadId -cne $thread.id) {
        throw 'Could not reopen a thread.'
    }

    Write-Host 'Checking bounded workspace reads and NTFS file operations'
    $file = Join-Path $checkout 'hello.txt'
    $text = "Olá from the checkout`n"
    [IO.File]::WriteAllText($file, $text)
    $mount = Split-Path -Leaf $checkout
    $entries = @(Invoke-WerkRpc listDir @($mount))
    if ($entries.Count -ne 1 -or $entries[0].name -cne 'hello.txt') { throw 'Unexpected directory listing.' }
    if ((Invoke-WerkRpc readFile @('hello.txt', 'source')).text -cne $text) { throw 'Incorrect file contents.' }
    $hits = @(Invoke-WerkRpc searchCode @('', 'checkout'))
    if ($hits.Count -ne 1 -or $hits[0].line -ne 1 -or $hits[0].path -cne "$mount/hello.txt") {
        throw 'Search did not find the fixture.'
    }
    foreach ($path in '../outside', '.git/config', 'git~1/config', 'hello.txt:stream', 'hello.txt.', 'NUL.txt') {
        $null = Invoke-WerkRpc readFile @($path) -Refused
    }
    $outside = $temp.CreateSubdirectory('Outside').FullName
    $other = Join-Path $outside 'other.txt'
    [IO.File]::WriteAllText($other, 'outside fixture')
    $junction = Join-Path $checkout 'junction'
    $null = New-Item -ItemType Junction -Path $junction -Target $outside
    try {
        $null = Invoke-WerkRpc readFile @('junction/other.txt') -Refused
        $null = Invoke-WerkRpc saveFile @('junction/other.txt', 'incorrect', 'outside fixture') -Refused
        $null = Invoke-WerkRpc saveFile @('junction/new.txt', 'incorrect', $null) -Refused
        if ([IO.File]::ReadAllText($other) -cne 'outside fixture' -or [IO.File]::Exists((Join-Path $outside 'new.txt'))) {
            throw 'A save traversed a junction.'
        }
    } finally { [IO.Directory]::Delete($junction) }

    $link = Join-Path $checkout 'link.txt'
    $null = New-Item -ItemType HardLink -Path $link -Target $file
    try {
        $null = Invoke-WerkRpc readFile @('link.txt') -Refused
        $null = Invoke-WerkRpc saveFile @('hello.txt', 'incorrect', $text) -Refused
    } finally { [IO.File]::Delete($link) }
    Set-Content -LiteralPath $file -Stream 'werk-fixture' -Value 'keep' -NoNewline
    try {
        $null = Invoke-WerkRpc saveFile @('hello.txt', 'incorrect', $text) -Refused
        if ((Get-Content -LiteralPath $file -Stream 'werk-fixture' -Raw) -cne 'keep') {
            throw 'A save discarded an alternate data stream.'
        }
    } finally { Remove-Item -LiteralPath $file -Stream 'werk-fixture' }

    $stale = Invoke-WerkRpc saveFile @('hello.txt', 'wrong', 'stale')
    if ($stale.saved -ne $false -or $stale.text -cne $text -or [IO.File]::ReadAllText($file) -cne $text) {
        throw 'A stale save changed a file or lost the current text.'
    }
    $null = Invoke-WerkRpc watchFiles @('')
    $saved = Invoke-WerkRpc saveFile @('hello.txt', 'updated', $text)
    if (!$saved.saved -or [IO.File]::ReadAllText($file) -cne 'updated') { throw 'Windows text replacement failed.' }
    if (!(Invoke-WerkRpc pollFiles).dirs.Contains($mount)) { throw 'The file watcher missed an edit.' }
    $null = Invoke-WerkRpc unwatchFiles
    $created = Invoke-WerkRpc saveFile @('src/新規.txt', 'new file', $null)
    if (!$created.saved -or [IO.File]::ReadAllText((Join-Path $checkout 'src/新規.txt')) -cne 'new file') {
        throw 'A new Unicode path did not save.'
    }
    $null = Invoke-WerkRpc warmFileSearch
    if ("$mount/src/新規.txt" -cnotin @(Invoke-WerkRpc searchFiles @('', '新規'))) {
        throw 'The filename index missed a saved file.'
    }

    if (@(Invoke-WerkRpc listProjectArtifacts @($project.id, $thread.id)).Count) {
        throw 'The excluded thread unexpectedly contributed project artifacts.'
    }
    Write-Host 'Checking pending preview bytes, stale URLs and comment persistence'
    $url = Invoke-WerkRpc stagePendingFile @('clip.pdf', @{ '$bytes' = 'JVBERi0xLjQ=' })
    $part = Invoke-WerkRpc readPreview @($url, 'bytes=0-3')
    if ($part.status -ne 206 -or $part.body['$bytes'] -cne 'JVBERg==') {
        throw 'The preview loader returned the wrong byte range.'
    }
    $page = Invoke-WerkRpc stagePendingPage @('<p>Résumé</p>')
    $snapshot = Invoke-WerkRpc readPreview @($page)
    if ($snapshot.status -ne 200 -or !$snapshot.headers['content-security-policy'].Contains('sandbox')) {
        throw 'Staged HTML lost its sandbox policy.'
    }
    # A served page starts with the preview script. The header gives its byte
    # range, end exclusive. Every other byte must be the page's own.
    $bytes = [Convert]::FromBase64String($snapshot.body['$bytes'])
    if ($snapshot.headers['x-preview-added'] -cnotmatch '^0-([1-9]\d{0,6})$' -or [int]$Matches[1] -gt $bytes.Length) {
        throw 'Staged HTML has no valid range for the preview script.'
    }
    $added = [int]$Matches[1]
    $script = [Text.Encoding]::UTF8.GetString($bytes, 0, $added)
    if (!$script.StartsWith('<script>', 'Ordinal') -or !$script.EndsWith('</script>', 'Ordinal') -or
        [Text.Encoding]::UTF8.GetString($bytes, $added, $bytes.Length - $added) -cne '<p>Résumé</p>') {
        throw 'Staged HTML lost its content.'
    }
    $null = Invoke-WerkRpc clearPendingPreviews
    if ((Invoke-WerkRpc readPreview @($page)).status -ne 404) { throw 'An expired preview was still readable.' }
    $add = @{
        op = 'add'
        group = 'test'
        page = 'index.html'
        version = 1
        anchor = @{ kind = 'point'; x = 1; y = 2 }
        text = 'Review this.'
    }
    $pins = @(Invoke-WerkRpc editComments @($thread.id, $add))
    $null = Invoke-WerkRpc editComments @($thread.id, @{ op = 'status'; id = $pins[0].id; status = 'resolved' })
    if (@(Invoke-WerkRpc listComments @($thread.id))[0].status -cne 'resolved') {
        throw 'Could not reopen the updated comment.'
    }

    $denial = Invoke-WerkRpc deletePath @('hello.txt') -Refused
    if (!$denial.Contains('unavailable on Windows') -or [IO.File]::ReadAllText($file) -cne 'updated') {
        throw 'An unsupported deletion was not rejected safely.'
    }
    $null = Invoke-WerkRpc getTabs @() -Refused
    Write-Host 'Checking packaged web listener and login page'
    Test-PackagedWeb
    if ($Regression) {
        Write-Host 'Exercising the desktop worker with a loopback model, cancellation and persisted records'
        $null = Invoke-Fixture $verifier @($cli) -Seconds 180
    }
    Write-Host 'Checking the native desktop window, D3D12 WARP and sibling worker'
    $uiProject = $temp.CreateSubdirectory('Desktop workspace').FullName
    $null = Invoke-Fixture $desktop @('--smoke', '--project', $uiProject, '--page', 'Files') -Seconds 60
    $workspace = Invoke-WerkRpc getWorkspace
    $folders = @($workspace.projects | ForEach-Object { $_.sources } | ForEach-Object { $_.path })
    if ($uiProject -notin $folders) { throw 'The desktop did not attach its project through the packaged CLI.' }
    Write-Host 'Windows executable smoke checks passed.'
} finally { $temp.Delete($true) }
