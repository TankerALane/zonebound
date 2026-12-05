<#
.SYNOPSIS
    Copies Zonebound into WoW: Forever's AddOns folder (adapted from Fellowship Ledger's sync).

.DESCRIPTION
    Mirrors the repo's addon files into <AddOns>\Zonebound with robocopy /MIR on that one
    folder (other addons are never touched). Repo-only folders and files (tests, scripts, docs,
    .github, markdown, lint config) are left out.

    Libs\ is git-ignored (releases get the libraries from .pkgmeta externals). When it is
    missing, the four libraries are copied in first from -LibsFrom (Tradebook's vendored copy
    by default).

    Refuses to run unless the destination ends in \Interface\AddOns and exists.

.PARAMETER DryRun
    Show what would change without copying anything.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts\sync.ps1 -DryRun
    powershell -ExecutionPolicy Bypass -File scripts\sync.ps1
#>
[CmdletBinding()]
param(
    [string]$AddOns = 'E:\Blizzard\World of Warcraft\_forever_\Interface\AddOns',
    [string]$LibsFrom = 'D:\Claude Code\tradebook\Tradebook\Libs',
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$scriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$repo = Split-Path -Parent $scriptDir
$addonName = 'Zonebound'

if (-not (Test-Path -LiteralPath (Join-Path $repo 'Zonebound_Camelot.toc'))) {
    throw "'$repo' does not look like the Zonebound repo (no Zonebound_Camelot.toc)."
}

# Libraries for local testing
$libs = @('LibStub', 'CallbackHandler-1.0', 'LibDataBroker-1.1', 'LibDBIcon-1.0')
$libDir = Join-Path $repo 'Libs'
foreach ($lib in $libs) {
    $dest = Join-Path $libDir $lib
    if (-not (Test-Path -LiteralPath $dest)) {
        $src = Join-Path $LibsFrom $lib
        if (-not (Test-Path -LiteralPath $src)) {
            throw "Libs\$lib is missing and '$src' does not exist. Pass -LibsFrom <a Libs folder that has it>."
        }
        if ($DryRun) {
            Write-Host "Would copy $lib from $src" -ForegroundColor Yellow
        } else {
            New-Item -ItemType Directory -Force -Path $libDir | Out-Null
            Copy-Item -Recurse -LiteralPath $src -Destination $dest
            Write-Host "Copied $lib from $src"
        }
    }
}

# Safety: destination must be an existing ...\Interface\AddOns folder.
$normalized = $AddOns.TrimEnd('\', '/')
if ($normalized -notmatch '\\Interface\\AddOns$') { throw "Refusing: '$AddOns' does not end in \Interface\AddOns." }
if (-not (Test-Path -LiteralPath $normalized -PathType Container)) { throw "Refusing: '$normalized' does not exist." }
$target = Join-Path $normalized $addonName
if ((Split-Path -Leaf $target) -ne $addonName -or (Split-Path -Parent $target) -ne $normalized) {
    throw "Internal safety check failed for destination '$target'."
}

Write-Host "From: $repo"
Write-Host "To:   $target"
if ($DryRun) { Write-Host '(dry run: nothing will be copied)' -ForegroundColor Yellow }

$excludeDirs = @('.git', '.github', '.release', 'tests', 'scripts', 'docs', 'build', '.vscode', '.claude')
$excludeFiles = @('*.md', '.gitignore', '.gitattributes', '.luacheckrc', '.busted', '.pkgmeta', '*.ps1', '*.py', '*.sh')
$rcArgs = @($repo, $target, '/MIR', '/XJ', '/FP', '/NJH', '/NJS', '/NDL', '/NP', '/R:1', '/W:1',
    '/XD') + ($excludeDirs | ForEach-Object { Join-Path $repo $_ }) + @('/XF') + $excludeFiles
if ($DryRun) { $rcArgs += '/L' }

$output = & robocopy @rcArgs
$code = $LASTEXITCODE
$output | Where-Object { $_.Trim() -ne '' } | ForEach-Object { Write-Host "  $($_.Trim())" }

# Robocopy: 0-7 = success (bit flags), 8+ = failure.
if ($code -ge 8) {
    Write-Host "robocopy failed with exit code $code" -ForegroundColor Red
    exit 1
}
Write-Host 'Done. Restart WoW (or /reload if only Lua files changed).' -ForegroundColor Green
exit 0
