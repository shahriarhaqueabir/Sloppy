# Rewrites the architecture tour's line anchors from the expected fragments
# in tests/slop-tour-anchors.json. Run after moving code around in an anchored
# file; the tour check then passes without a manual line hunt.
#
# Usage: pwsh -File tools/refresh-tour-anchors.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$tourPath = Join-Path $root '.tours/architect-slop-architecture.tour'
$mapPath = Join-Path $root 'tests/slop-tour-anchors.json'

$map = Get-Content $mapPath -Raw | ConvertFrom-Json -AsHashtable
$raw = Get-Content $tourPath -Raw
$tour = $raw | ConvertFrom-Json
$i = 0
$changed = 0
foreach ($step in $tour.steps) {
    $i++
    if (-not $step.file -or -not $map.ContainsKey([string]$i)) { continue }
    $lines = @(Get-Content (Join-Path $root $step.file))
    $hit = -1
    for ($k = 0; $k -lt $lines.Count; $k++) {
        if ($lines[$k].Contains($map[[string]$i])) { $hit = $k + 1; break }
    }
    if ($hit -lt 0) { throw "step ${i}: anchor text not found in $($step.file): $($map[[string]$i])" }
    if ([int]$step.line -eq $hit) { continue }
    $rx = [regex]::new('"line":\s*\d+(\s*,\s*"title":\s*"' + [regex]::Escape([string]$step.title) + '")')
    if (-not $rx.IsMatch($raw)) { throw "step ${i}: could not locate the title in the tour file: $($step.title)" }
    $raw = $rx.Replace($raw, ('"line": ' + $hit + '$1'), 1)
    $changed++
}
Set-Content -LiteralPath $tourPath -Value $raw -Encoding utf8 -NoNewline
"anchors refreshed: $changed changed"
