# Updates launcher/src-tauri/src/pcsetup.rs SHADER_PACK_SHA256 to the hash of the
# shader pack that THIS machine's DXC actually compiled, then rebuilds the launcher
# with the same VODKA_BUILD_ID that vodka.exe carries.
#
# Needed because GitHub Actions runners ship a different DXC version than the one
# the upstream release used, which changes the compiled .dxil bytes and therefore
# the shader pack hash (build-release.ps1 refuses to package on the mismatch).
#
# Usage (from anywhere, after scripts/build-release.ps1 has built vodka.exe once):
#   pwsh -NoProfile -File fix-shader-hash.ps1 -RepoRoot C:\path\to\vodka

param(
    [Parameter(Mandatory = $true)][string]$RepoRoot
)

$ErrorActionPreference = 'Stop'
$RepoRoot = (Resolve-Path -LiteralPath $RepoRoot).ProviderPath
Set-Location -LiteralPath $RepoRoot

$source = Join-Path $RepoRoot 'shaders\replace'
$output = Join-Path $RepoRoot 'target\shader-replace'
if (-not (Test-Path -LiteralPath $output -PathType Container)) {
    throw "Missing shader output folder '$output'. Run scripts/build-release.ps1 once first."
}

# Same retired-shader parsing as scripts/build-release.ps1.
$retiredPath = Join-Path $RepoRoot 'crates\larp-gpu\src\retired_shaders.rs'
$retiredText = (Get-Content -Raw -LiteralPath $retiredPath) -replace '(?m)//.*$', ''
$retiredMatch = [regex]::Match($retiredText, '(?ms)^[ \t]*const RETIRED:\s*&\[&str\]\s*=\s*&\[(.*?)\];')
if (-not $retiredMatch.Success) { throw 'Could not find RETIRED in retired_shaders.rs.' }
$retiredBlock = $retiredMatch.Groups[1].Value.Trim() -replace ',$', ''
$retiredShaders = @()
foreach ($entry in $retiredBlock.Split(',')) {
    $name = $entry.Trim().Trim('"')
    if ($name) { $retiredShaders += $name }
}

$shadowName = '191ecaed66eea3b1.compute.dxil'
$names = New-Object System.Collections.Generic.List[string]
$extensions = @('.hlsl', '.views', '.interface', '.cbvs', '.srvs', '.tsrvs', '.tuavs')
foreach ($file in Get-ChildItem -LiteralPath $source -File) {
    if ($extensions -notcontains $file.Extension) { continue }
    $stem = [IO.Path]::GetFileNameWithoutExtension($file.Name).ToLowerInvariant()
    if ($retiredShaders -contains $stem) { continue }
    $shaderName = if ($file.Extension -eq '.hlsl') { [IO.Path]::ChangeExtension($file.Name, '.dxil') } else { $file.Name }
    if (-not (Test-Path -LiteralPath (Join-Path $output $shaderName) -PathType Leaf)) {
        throw "Missing shader output '$shaderName'. Rebuild vodka.exe first."
    }
    $names.Add($shaderName)
    if ($shaderName -eq $shadowName) { $names.Add("nvidia-od/$shadowName") }
}

$sorted = [string[]]$names.ToArray()
[Array]::Sort($sorted, [StringComparer]::Ordinal)

$packHasher = [Security.Cryptography.IncrementalHash]::CreateHash([Security.Cryptography.HashAlgorithmName]::SHA256)
$fileHasher = [Security.Cryptography.SHA256]::Create()
$nul = [byte[]]@(0)
foreach ($name in $sorted) {
    $stream = [IO.File]::OpenRead((Join-Path $output $name))
    try { $digest = $fileHasher.ComputeHash($stream) } finally { $stream.Dispose() }
    $packHasher.AppendData([Text.Encoding]::UTF8.GetBytes($name))
    $packHasher.AppendData($nul)
    $packHasher.AppendData($digest)
}
$hash = ([BitConverter]::ToString($packHasher.GetHashAndReset()) -replace '-', '').ToLowerInvariant()
Write-Host "Actual shader pack SHA-256: $hash ($($sorted.Count) files)"

$pcsetup = Join-Path $RepoRoot 'launcher\src-tauri\src\pcsetup.rs'
$text = Get-Content -Raw -LiteralPath $pcsetup
$pattern = '(?m)^([ \t]*const SHADER_PACK_SHA256:\s*&str\s*=\s*")[0-9a-f]{64}(";)'
$m = [regex]::Match($text, $pattern)
if (-not $m.Success) { throw 'Could not find SHADER_PACK_SHA256 in pcsetup.rs.' }
if ($m.Groups[0].Value -match $hash) {
    Write-Host 'SHADER_PACK_SHA256 already matches. Nothing to do.'
    exit 0
}
$updated = $text.Substring(0, $m.Index) + $m.Groups[1].Value + $hash + $m.Groups[2].Value + $text.Substring($m.Index + $m.Length)
[IO.File]::WriteAllText($pcsetup, $updated, (New-Object Text.UTF8Encoding($false)))

# Same build ID as the vodka.exe this machine just built (build-release.ps1 embeds it).
$exePath = Join-Path $RepoRoot 'target\x86_64-pc-windows-msvc\release\vodka.exe'
if (-not (Test-Path -LiteralPath $exePath -PathType Leaf)) { throw "Missing '$exePath'." }
$bytes = [IO.File]::ReadAllBytes($exePath)
$exeText = [Text.Encoding]::GetEncoding(28591).GetString($bytes)
$ids = @([regex]::Matches($exeText, 'VODKA-BUILD-ID:([0-9a-f]{12}-\d{14});') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
if ($ids.Count -ne 1) { throw "Expected one build ID in vodka.exe, found $($ids.Count)." }

$env:VODKA_BUILD_ID = $ids[0]
$env:RUSTFLAGS = $null
$env:CARGO_ENCODED_RUSTFLAGS = $null
$env:CARGO_TARGET_DIR = Join-Path $RepoRoot 'target\launcher'

Push-Location -LiteralPath (Join-Path $RepoRoot 'launcher\src-tauri')
try {
    cargo build --release --locked
    if ($LASTEXITCODE -ne 0) { throw "Launcher rebuild failed with exit code $LASTEXITCODE." }
} finally {
    Pop-Location
}
Write-Host "Rebuilt larp-launcher.exe with build ID $($ids[0])."