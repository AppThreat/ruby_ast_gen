# Build a self-contained single executable application (SEA) of ruby_ast_gen
# for Windows (x64, ucrt64 runtime) using tebako <https://tebako.org>.
#
# The PowerShell counterpart of build/sea.sh: one native .exe that carries the
# CRuby runtime, the gems (parser + prism) and the application tree, so end
# users need neither Ruby nor Java installed.
#
# EXPERIMENTAL — the release workflow builds this leg but does not publish it.
#
# The build machine needs an MSYS2 ucrt64 gcc FIRST on PATH (the runtime is
# ucrt; the legacy msvcrt MinGW-Builds gcc has the wrong ABI) and a `make`.
# The gems are pure Ruby, precompiled or already in the runtime, but the press
# still runs Ruby's configure to provision the runtime SDK, and that needs a
# working compiler.
#
#   ./build/sea.ps1                     # press with the pinned defaults
#   ./build/sea.ps1 -RubyVersion 4.0.10
#
# SEA_RUBY_VERSION / TEBAKO_VERSION environment variables override the
# defaults when the parameters are omitted (that is how the release workflow
# feeds its dispatch input into this script). A tebako already on PATH is used
# only when it is the pinned version.
param(
    [string]$RubyVersion = "",
    [string]$TebakoVersion = "",
    [string]$Dist = ""
)

$ErrorActionPreference = "Stop"

if (-not $RubyVersion) { $RubyVersion = $env:SEA_RUBY_VERSION }
if (-not $RubyVersion) { $RubyVersion = "4.0.10" }
if (-not $TebakoVersion) { $TebakoVersion = $env:TEBAKO_VERSION }
if (-not $TebakoVersion) { $TebakoVersion = "v2.8.108" }
# The value must carry the v: it names the release tag in the download URLs.
$TebakoVersion = "v" + $TebakoVersion.TrimStart("v")

$RepoRoot = Split-Path -Parent (Split-Path -Parent $PSCommandPath)
if (-not $Dist) { $Dist = Join-Path $RepoRoot "dist" }
$Platform = "windows-ucrt64"
$GemVersion = (Select-String -Path (Join-Path $RepoRoot "lib/ruby_ast_gen/version.rb") `
    -Pattern 'VERSION = "(.*)"').Matches[0].Groups[1].Value
$Out = Join-Path $Dist "ruby_ast_gen-$GemVersion-$Platform.exe"

Write-Host "sea.ps1: ruby_ast_gen $GemVersion for $Platform (runtime $RubyVersion)"

# ---------------------------------------------------------------------------
# 1. tebako itself, unless the pinned version is already on PATH: the four .exe
#    assets of the pinned release, SHA256-verified (the same procedure
#    build/sea.sh performs on unix). Any other tebako version is ignored.
# ---------------------------------------------------------------------------
$TebakoBin = Join-Path $env:USERPROFILE ".local\bin"
$vnum = $TebakoVersion.TrimStart("v")
function Test-PinnedTebako {
    if (-not (Get-Command tebako -ErrorAction SilentlyContinue)) { return $false }
    $tokens = (@(& tebako --version 2>$null) -join " ") -split '\s+' | ForEach-Object { $_.TrimStart("v") }
    return ($tokens -contains $vnum)
}
# A pinned copy installed by an earlier run wins over another version elsewhere on PATH.
if (Test-Path (Join-Path $TebakoBin "tebako.exe")) { $env:PATH = "$TebakoBin;$env:PATH" }
if (-not (Test-PinnedTebako)) {
    Write-Host "sea.ps1: installing tebako $TebakoVersion"
    $base = "https://github.com/tamatebako/tebako/releases/download/$TebakoVersion"
    New-Item -ItemType Directory -Force -Path $TebakoBin | Out-Null
    $tmp = New-Item -ItemType Directory -Force -Path (Join-Path $env:TEMP "tebako-install")
    try {
        curl.exe -fsSL -o "$tmp\SHA256SUMS" "$base/SHA256SUMS"
        foreach ($name in "tebako", "tebako-pkg", "tfs", "tebako-bootstrap") {
            $asset = "$name-$vnum-$Platform.exe"
            curl.exe -fsSL -o "$tmp\$asset" "$base/$asset"
            $want = (Select-String -Path "$tmp\SHA256SUMS" -Pattern ([regex]::Escape($asset)) |
                Select-Object -First 1).Line.Split(" ")[0]
            $got = (Get-FileHash -Algorithm SHA256 "$tmp\$asset").Hash.ToLower()
            if ($got -ne $want) { throw "sha256 mismatch for $asset (want $want, got $got)" }
            Copy-Item "$tmp\$asset" "$TebakoBin\$name.exe" -Force
        }
    } finally {
        Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
    }
}
$env:PATH = "$TebakoBin;$env:PATH"
if (-not (Test-PinnedTebako)) {
    throw "sea.ps1: tebako $TebakoVersion installed, but PATH does not resolve to it"
}

# ---------------------------------------------------------------------------
# 1b. Toolchain preflight (see the header).
# ---------------------------------------------------------------------------
$gcc = Get-Command gcc -ErrorAction SilentlyContinue
if (-not $gcc) {
    throw "sea.ps1: no gcc on PATH. Install the MSYS2 ucrt64 toolchain (mingw-w64-ucrt-x86_64-gcc) and put its ucrt64\bin first on PATH."
}
if ($gcc.Source -notmatch "ucrt64") {
    throw "sea.ps1: gcc resolved to $($gcc.Source), which is not the ucrt64 ABI the runtime is built for. Put the MSYS2 ucrt64\bin directory ahead of it."
}
$make = Get-Command make -ErrorAction SilentlyContinue
if (-not $make) {
    throw "sea.ps1: no make on PATH. Install the MSYS2 make package and put msys2's usr\bin on PATH."
}
Write-Host "sea.ps1: gcc $($gcc.Source), make $($make.Source)"

# ---------------------------------------------------------------------------
# 2. Build tree: a Gemfile root (see build/sea.sh for why the gemspec layout is
#    not pressable). press installs the gems inside the pinned runtime, so no
#    Ruby is needed on this machine either.
# ---------------------------------------------------------------------------
$BuildRoot = Join-Path $env:TEMP ("ruby-ast-gen-sea-" + [guid]::NewGuid().ToString("N").Substring(0, 8))
New-Item -ItemType Directory -Force -Path $BuildRoot | Out-Null
try {
    foreach ($dir in "lib", "exe", "sea") {
        Copy-Item -Recurse (Join-Path $RepoRoot $dir) (Join-Path $BuildRoot $dir)
    }
    @"
# frozen_string_literal: true

# Runtime-only view of the repository Gemfile for the pressed executable: the
# parser/prism constraints must stay in sync with the Gemfile in the repo root
# (spec/sea_bundle_spec.rb fails the suite when they drift).
source "https://rubygems.org"

gem "ostruct", "~> 0.6.3"
gem "parser", "~> 3.3.14.0"
gem "prism", "~> 2.3"
"@ | Set-Content (Join-Path $BuildRoot "Gemfile")
    # -----------------------------------------------------------------------
    # 3. Press
    # -----------------------------------------------------------------------
    New-Item -ItemType Directory -Force -Path $Dist | Out-Null
    if (Test-Path $Out) { Remove-Item $Out }
    # tebako appends .exe to whatever -o names on Windows, so hand it the
    # stem: passing $Out (which already ends in .exe) yields a file called
    # ...windows-ucrt64.exe.exe that nothing downstream here looks for.
    $OutStem = Join-Path (Split-Path -Parent $Out) `
        ([System.IO.Path]::GetFileNameWithoutExtension($Out))
    tebako press -r $BuildRoot -e sea/entry.rb -o $OutStem -R $RubyVersion -m self-contained
    # A native command's non-zero exit does not trip $ErrorActionPreference, so
    # without this check a failed press falls through into the smoke tests and
    # reports a missing executable instead of the press error that caused it.
    if ($LASTEXITCODE -ne 0) { throw "sea.ps1: tebako press failed (exit $LASTEXITCODE)" }
    if (-not (Test-Path $Out)) { throw "sea.ps1: press reported success but $Out does not exist" }

    # -----------------------------------------------------------------------
    # 4. Smoke tests
    # -----------------------------------------------------------------------
    & (Join-Path $PSScriptRoot "sea-smoke.ps1") -Exe $Out -RubyVersion $RubyVersion

    # -----------------------------------------------------------------------
    # 5. Checksum
    # -----------------------------------------------------------------------
    $hash = (Get-FileHash -Algorithm SHA256 $Out).Hash.ToLower()
    "$hash  $(Split-Path -Leaf $Out)" | Set-Content "$Out.sha256"
    Write-Host ("sea.ps1: built {0} ({1:N1} MB)" -f (Split-Path -Leaf $Out), ((Get-Item $Out).Length / 1MB))
} finally {
    Remove-Item -Recurse -Force $BuildRoot -ErrorAction SilentlyContinue
}
