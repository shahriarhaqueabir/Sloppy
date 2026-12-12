# Regenerates tests/slop-brand-baseline.json and docs/brand-audit.md from the
# current findings. The baseline key includes the source line, so any edit that
# inserts or removes lines in a tracked surface makes the gate report every
# shifted finding as new. Run this after such an edit, then review the diff:
# added entries are literals you are accepting, removed entries are cleanups.
#
# Reasons are carried over by file|rule|value (line-agnostic), so re-baselining
# never launders a finding into an unexplained one.
#
# Usage: pwsh -File tools/gen-brand-baseline.ps1 [-WhatIf]
[CmdletBinding()]
param([switch]$WhatIf)
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
. (Join-Path $repo 'src/Slop.BrandAudit.ps1')

$baselinePath = Join-Path $repo 'tests/slop-brand-baseline.json'
$reportPath = Join-Path $repo 'docs/brand-audit.md'

$defaultReasons = @{
    'token.literal' = 'legacy literal; reduce surface by surface'
    'copy.literal'  = 'static copy not mapped to canonical key'
    'type.floor'    = 'font size below type.floor token'
}

$reasons = @{}
if (Test-Path -LiteralPath $baselinePath) {
    foreach ($entry in @(Get-Content -LiteralPath $baselinePath -Raw | ConvertFrom-Json)) {
        $key = '{0}|{1}|{2}' -f $entry.File, $entry.Rule, ([string]$entry.Value).Trim() -replace '\s+', ' '
        if (-not $reasons.ContainsKey($key) -and -not [string]::IsNullOrWhiteSpace([string]$entry.Reason)) {
            $reasons[$key] = [string]$entry.Reason
        }
    }
}

$findings = @(Get-SlopBrandFindings -Root $repo)
$hard = @($findings | Where-Object { $_.Severity -eq 'hard' })
if ($hard.Count -gt 0) {
    foreach ($h in $hard) { Write-Warning ("hard finding: {0}:{1} {2} {3}" -f $h.File, $h.Line, $h.Rule, $h.Value) }
    throw "$($hard.Count) hard finding(s) must be fixed, not baselined"
}

$entries = [System.Collections.Generic.List[object]]::new()
foreach ($finding in $findings) {
    $key = '{0}|{1}|{2}' -f $finding.File, $finding.Rule, ([string]$finding.Value).Trim() -replace '\s+', ' '
    $reason = if ($reasons.ContainsKey($key)) { $reasons[$key] } else { $defaultReasons[[string]$finding.Rule] }
    if ([string]::IsNullOrWhiteSpace($reason)) { throw "no reason for new rule '$($finding.Rule)' at $($finding.File):$($finding.Line)" }
    $entries.Add([pscustomobject][ordered]@{
        Surface  = [string]$finding.Surface
        File     = [string]$finding.File
        Line     = [int]$finding.Line
        Rule     = [string]$finding.Rule
        Value    = [string]$finding.Value
        Severity = 'baselined'
        Reason   = $reason
    })
}

$sorted = @($entries | Sort-Object File, Line, Rule, Value)
$json = ConvertTo-Json -InputObject $sorted -Depth 4
$report = New-SlopBrandReport -Findings $findings

if ($WhatIf) {
    "would write $($sorted.Count) baseline entries and a $($report.Count)-line report"
    return
}
[IO.File]::WriteAllText($baselinePath, $json + "`n", [Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText($reportPath, (($report -join "`n") + "`n"), [Text.UTF8Encoding]::new($false))
"wrote $($sorted.Count) baseline entries and docs/brand-audit.md"
