# Smoke test for the Windows executable, run by build/sea.ps1 after the press
# and by the release workflow on machines that did not build it.
#
#   ./build/sea-smoke.ps1 -Exe dist/ruby_ast_gen-2.1.0-windows-ucrt64.exe
#
# The executable must be right twice. The pristine leg drops everything except
# the variables process creation on Windows needs, which is what a user without
# Ruby has. The hostile leg adds foreign GEM_HOME/GEM_PATH values and a RUBYLIB
# whose parser/source/buffer.rb and json.rb raise, which checks the environment
# scrub in sea/entry.rb.
param(
    [Parameter(Mandatory = $true)][string]$Exe,
    [string]$RubyVersion = ""
)

$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
$Exe = (Resolve-Path $Exe).Path
$GemVersion = (Select-String -Path (Join-Path $RepoRoot "lib/ruby_ast_gen/version.rb") `
    -Pattern 'VERSION = "(.*)"').Matches[0].Groups[1].Value
# The lowest prism the bundle accepts ("~> 2.3" -> 2.3). Checking only that a
# prism backend loaded would pass with the runtime's older default prism.
$PrismMin = [version]((Select-String -Path (Join-Path $RepoRoot "Gemfile") `
    -Pattern '^gem "prism", "~> (.*)"$').Matches[0].Groups[1].Value)

$work = Join-Path $env:TEMP ("sea-smoke-" + [guid]::NewGuid().ToString("N").Substring(0, 8))
$hostileDir = Join-Path $work "hostile"
$outDir = Join-Path $work "out"
New-Item -ItemType Directory -Force -Path (Join-Path $hostileDir "parser\source"), $outDir | Out-Null
Set-Content -Path (Join-Path $hostileDir "parser\source\buffer.rb") `
    -Value 'raise "hostile RUBYLIB shadowed the packaged parser gem"'
Set-Content -Path (Join-Path $hostileDir "json.rb") `
    -Value 'raise "hostile RUBYLIB shadowed the packaged stdlib"'

# Runs the executable and returns its stdout. Windows PowerShell 5.1 turns
# redirected stderr into a terminating error under "Stop", and the launcher
# writes notes to stderr, so the preference is relaxed for the call.
function Invoke-Exe {
    $ErrorActionPreference = "Continue"
    & $Exe @args 2> $null
}

function Assert-ParserInfo([string]$Leg) {
    $info = @(Invoke-Exe --parser-info)
    if (-not ($info -match "Parser backend: Prism")) { throw "sea-smoke.ps1: prism backend not selected ($Leg)" }
    if ($RubyVersion -and -not ($info -contains "Ruby version: $RubyVersion")) {
        throw "sea-smoke.ps1: runtime is not $RubyVersion ($Leg)"
    }
    $prismVersion = "$(@($info -match '^Prism gem: ')[0])" -replace '^Prism gem: ', ''
    if ($prismVersion -notmatch '^\d+(\.\d+)+$' -or [version]$prismVersion -lt $PrismMin) {
        throw "sea-smoke.ps1: prism is '$prismVersion', the Gemfile asks for ~> $PrismMin ($Leg)"
    }
}

$saved = @{}
foreach ($e in Get-ChildItem Env:) { $saved[$e.Name] = $e.Value }
$keep = @("SYSTEMROOT", "SYSTEMDRIVE", "WINDIR", "COMSPEC", "PATHEXT", "TEMP", "TMP",
    "HOMEDRIVE", "HOMEPATH", "USERPROFILE", "APPDATA", "LOCALAPPDATA", "PROGRAMDATA",
    "NUMBER_OF_PROCESSORS", "PROCESSOR_ARCHITECTURE", "PATH", "PSModulePath")
try {
    foreach ($name in $saved.Keys) {
        if ($keep -notcontains $name.ToUpper()) {
            Remove-Item -Path "Env:\$name" -ErrorAction SilentlyContinue
        }
    }

    $version = @(Invoke-Exe --version)[-1]
    if ($version -ne $GemVersion) { throw "sea-smoke.ps1: --version returned '$version', expected '$GemVersion'" }
    Assert-ParserInfo "pristine"
    Invoke-Exe "-i" (Join-Path $RepoRoot "lib/ruby_ast_gen/version.rb") "-o" $outDir | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "sea-smoke.ps1: parse run failed (exit $LASTEXITCODE)" }
    if (-not (Test-Path (Join-Path $outDir "version.rb.json"))) { throw "sea-smoke.ps1: no JSON emitted" }

    $env:GEM_HOME = "C:\sea-smoke-gem-home"
    $env:GEM_PATH = "C:\sea-smoke-gem-path"
    $env:RUBYLIB = $hostileDir
    Assert-ParserInfo "hostile GEM_*/RUBYLIB"
} finally {
    foreach ($name in "GEM_HOME", "GEM_PATH", "RUBYLIB") {
        Remove-Item "Env:\$name" -ErrorAction SilentlyContinue
    }
    foreach ($k in $saved.Keys) { Set-Item -Path "Env:\$k" -Value $saved[$k] }
    Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}
Write-Host "sea-smoke.ps1: smoke test passed"
