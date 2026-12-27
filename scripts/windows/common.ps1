#Requires -Version 7.4
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$Repo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$Version = '0.0.25'
$ArchiveName = "blood-$Version-windows-x86_64.zip"
$Toolchain = Join-Path $Repo ".local/windows-blood-$Version"
$Blood = Join-Path $Toolchain 'bin/blood.exe'
$Bin = Join-Path $Repo 'build/windows/bin'
$Product = 'BloodyWerk-windows-x86_64'

function Assert-WindowsHost {
    if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64' -or
        [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
        throw 'Run in 64-bit PowerShell 7.4 or later on x86-64 Windows.'
    }
}

function Assert-FileHash([string]$Path, [string]$Expected) {
    if ((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -ne $Expected) {
        throw "SHA-256 mismatch for $Path"
    }
}

function Assert-NativeExecutable([string]$Path) {
    $stream = [IO.File]::OpenRead($Path)
    try {
        $reader = [Reflection.PortableExecutable.PEReader]::new($stream)
        try {
            $headers = $reader.PEHeaders
            if (!$headers.IsExe -or $headers.IsDll -or $reader.HasMetadata -or
                $headers.CoffHeader.Machine -ne 'Amd64' -or $headers.PEHeader.Magic -ne 'PE32Plus') {
                throw "Expected a native AMD64 PE32+ executable in $Path"
            }
        } finally { $reader.Dispose() }
    } finally { $stream.Dispose() }
}

function Expand-BloodRelease([string]$Archive, [string]$Destination) {
    # Pinned from the upstream v0.0.25 SHA256SUMS.txt, independent of the download.
    Assert-FileHash $Archive '5a1b0c39c73243f5371d05e60f9f9880255f1d8e3b5069a86c4c77f4bf81b914'
    $zip = [IO.Compression.ZipFile]::OpenRead($Archive)
    try {
        [IO.Compression.ZipFileExtensions]::ExtractToDirectory($zip, $Destination)
        # Blood packs exact UTC ticks for K2 proofs separately. ZIP timestamps
        # alone lose that precision. Restore in archive order as install.ps1 does.
        $proofs = @($zip.Entries | Where-Object FullName -match '^share/blood/std-store/k2-std/[a-f0-9]+/proofs/')
        $meta = $zip.GetEntry('.blood-proof-mtimes')
        if (!$proofs.Count -or $meta.Length -ne (8 * $proofs.Count)) {
            throw 'Unexpected Blood proof metadata.'
        }
        $ticks = [IO.BinaryReader]::new($meta.Open())
        try {
            foreach ($proof in $proofs) {
                $time = [DateTime]::new($ticks.ReadInt64(), [DateTimeKind]::Utc)
                [IO.File]::SetLastWriteTimeUtc((Join-Path $Destination $proof.FullName), $time)
            }
        } finally { $ticks.Dispose() }
    } finally { $zip.Dispose() }
}

function Assert-BloodRelease([string]$Directory) {
    $exe = Join-Path $Directory 'bin/blood.exe'
    Assert-FileHash $exe '14ed48d623421642edd0cbd16265f00714286f0c1ad4c347a70a129a9a9b8973'
    Assert-NativeExecutable $exe
    $store = Join-Path $Directory 'share/blood/std-store'
    Assert-FileHash (Join-Path $store 'sysroot.k2') 'a6cfa6dec2733f8abcc5871c5be6d585280f0aad587efda93efc51a7f6029c84'
    $packs = @(Get-ChildItem -LiteralPath (Join-Path $store 'k2-std') -Recurse -File -Filter 'std.pack')
    if ($packs.Count -ne 1) { throw 'Expected a single sealed Blood standard library.' }
    Assert-FileHash $packs[0].FullName 'd587f5ec387491a495c2407ada7e711158c8e18ee87df19fd3640c221a993ed6'
}
