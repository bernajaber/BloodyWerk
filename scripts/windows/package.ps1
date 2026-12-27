#Requires -Version 7.4
[CmdletBinding()]
param([switch]$FromBuild, [switch]$Offline, [switch]$Regression)
. "$PSScriptRoot/common.ps1"
Assert-WindowsHost
if (!$FromBuild) { & "$PSScriptRoot/build.ps1" -Offline:$Offline -Regression:$Regression }

# Only these files can enter the product. No compiler, test fixtures, profile,
# source checkout, arbitrary dependencies or other build outputs are included.
$files = [ordered]@{
    'bin/BloodyWerk.exe' = 'build/windows/bin/BloodyWerk.exe'
    'bin/werk.exe' = 'build/windows/bin/werk.exe'
    'bin/bloodywerk-web.exe' = 'build/windows/bin/bloodywerk-web.exe'
    'README.md' = 'packaging/windows/README.md'
    'LICENSE' = 'LICENSE'
    'NOTICE' = 'NOTICE'
    'assets/icon.svg' = 'assets/icon.svg'
    'notices/werk.txt' = 'notices/werk.txt'
    'notices/blood.txt' = 'notices/blood.txt'
    'notices/blood-dependencies.md' = 'notices/blood-dependencies.md'
    'notices/unicode.txt' = 'notices/unicode.txt'
}

function New-PortableArchive([string]$Path, [string]$Extracted) {
    $zip = [IO.Compression.ZipFile]::Open($Path, [IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($item in $files.GetEnumerator()) {
            $source = Join-Path $Repo $item.Value
            if ($source.EndsWith('.exe')) { Assert-NativeExecutable $source }
            $entry = $zip.CreateEntry("$Product/$($item.Key)", [IO.Compression.CompressionLevel]::Optimal)
            $entry.LastWriteTime = [DateTimeOffset]::new(1980, 1, 1, 0, 0, 0, [TimeSpan]::Zero)
            $output = $entry.Open()
            try {
                $inputFile = [IO.File]::OpenRead($source)
                try { $inputFile.CopyTo($output) }
                finally { $inputFile.Dispose() }
            } finally { $output.Dispose() }
        }
    } finally { $zip.Dispose() }

    [IO.Compression.ZipFile]::ExtractToDirectory($Path, $Extracted)
    $actual = @(Get-ChildItem -LiteralPath $Extracted -Recurse -File -Force)
    if ($actual.Count -ne $files.Count) { throw 'Unexpected ZIP contents.' }
    foreach ($item in $files.GetEnumerator()) {
        $hash = Get-FileHash -LiteralPath (Join-Path $Repo $item.Value) -Algorithm SHA256
        Assert-FileHash (Join-Path $Extracted "$Product/$($item.Key)") $hash.Hash
    }
}

$dist = [IO.Directory]::CreateDirectory((Join-Path $Repo 'dist'))
$temp = $dist.CreateSubdirectory("windows package $([Guid]::NewGuid().ToString('N'))")
try {
    $name = "$Product.zip"
    $zipPath = Join-Path $temp.FullName $name
    $extracted = Join-Path $temp.FullName 'Unpacked ü'
    New-PortableArchive $zipPath $extracted
    & "$PSScriptRoot/smoke.ps1" -BinDir (Join-Path $extracted "$Product/bin") -Regression:$Regression
    $digest = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $target = Join-Path $dist.FullName $name
    [IO.File]::WriteAllText("$zipPath.sha256", "$digest  $name" + [char]10, [Text.Encoding]::ASCII)
    [IO.File]::Move($zipPath, $target, $true)
    [IO.File]::Move("$zipPath.sha256", "$target.sha256", $true)
    Assert-FileHash $target $digest
    Write-Host "Verified $target and $target.sha256"
} finally { $temp.Delete($true) }
