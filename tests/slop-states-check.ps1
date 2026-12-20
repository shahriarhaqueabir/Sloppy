# tests/slop-states-check.ps1
$ErrorActionPreference = 'Stop'
Import-Module Pester -MinimumVersion 6.0
. (Join-Path $PSScriptRoot '..\src\Slop.States.ps1')

$script:SlopChecks = [System.Collections.Generic.List[object]]::new()
function Assert-True {
    param([bool]$Condition, [string]$Message)
    $script:SlopChecks.Add([pscustomobject]@{ Name = $Message; Passed = [bool]$Condition })
}

$expected = @('ready','busy','background','stuck','offline','pressure','listening','watching','needs-you','careful','problem','done')
Assert-True (@(Get-SlopStateCatalog).Count -eq 12) "catalog has 12 states (got $((Get-SlopStateCatalog).Count))"
Assert-True (((Get-SlopStateCatalog).Id | Sort-Object) -join ',' -eq (($expected | Sort-Object) -join ',')) 'catalog ids are exactly the designed 12'
foreach ($e in Get-SlopStateCatalog) {
    $missing = @(@('Id','Lane','Rank','Says','Hue','HueVariant','Fill','FillLevel','FillSeconds','Speed','Orbs','Body','Play','Performance','Duration','Source') | Where-Object { -not $e.ContainsKey($_) })
    Assert-True ($missing.Count -eq 0) "$($e.Id) has every schema key (missing: $($missing -join ','))"
    Assert-True ([string]$e.Source -ne '') "$($e.Id) declares a runtime source"
}

$collisions = @(Test-SlopStateUniqueness)
Assert-True ($collisions.Count -eq 0) "no two states share more than one signature axis ($($collisions -join '; '))"
# negative control: a fabricated duplicate must be detected
$script:SlopStateCatalog['done'].Fill = 'pulse'; $script:SlopStateCatalog['done'].Orbs = @('spiro-rose')
Assert-True (@(Test-SlopStateUniqueness).Count -gt 0) 'uniqueness rule detects a fabricated duplicate'
$script:SlopStateCatalog['done'].Fill = 'rising'; $script:SlopStateCatalog['done'].Orbs = @('spiro-bloom','burst')

Describe 'Slop state catalog' {
    foreach ($check in $script:SlopChecks) {
        $name = $check.Name
        $sb = { $check.Passed | Should -BeTrue }.GetNewClosure()
        It $name $sb
    }
}
