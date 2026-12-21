# tests/slop-sense-check.ps1
$ErrorActionPreference = 'Stop'
Import-Module Pester -MinimumVersion 6.0
. (Join-Path $PSScriptRoot '..\src\Slop.Sense.ps1')
. (Join-Path $PSScriptRoot '..\src\Slop.States.ps1')

$script:SlopChecks = [System.Collections.Generic.List[object]]::new()
function Assert-True {
    param([bool]$Condition, [string]$Message)
    $script:SlopChecks.Add([pscustomobject]@{ Name = $Message; Passed = [bool]$Condition })
}

$oldAppData = $env:APPDATA
$testRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('slop-sense-' + [guid]::NewGuid().ToString('N'))
$env:APPDATA = $testRoot
Assert-True (-not (Get-SlopSenseEnabled)) 'settings default to off'
Set-SlopSenseEnabled -Enabled $true
Assert-True (Get-SlopSenseEnabled) 'enable persists'
Set-SlopSenseEnabled -Enabled $false
Assert-True (-not (Get-SlopSenseEnabled)) 'disable persists'

$now = [DateTime]::UtcNow
$base = @{ CpuPct = 20.0; RamPct = 50.0; DiskFreePct = 60.0; Listeners = @(80,443); Connections = 10; Processes = 100; FailedLogins = 0; CpuHighStreak = 0 }
$quiet = @{ CpuPct = 20.0; RamPct = 50.0; DiskFreePct = 60.0; Listeners = @(80,443); Connections = 10; Processes = 100; FailedLogins = 0 }
Assert-True (@(Get-SlopSenseAlerts -Reading $quiet -Baseline $base -Now $now).Count -eq 0) 'normal readings produce no alerts'

$hot = @{ CpuPct = 91.0; RamPct = 88.0; DiskFreePct = 8.0; Listeners = @(80,443,8080); Connections = 20; Processes = 150; FailedLogins = 1 }
$alerts = @(Get-SlopSenseAlerts -Reading $hot -Baseline $base -Now $now)
Assert-True ($alerts.Count -ge 5) "threshold and delta alerts fire (got $($alerts.Count))"
Assert-True (($alerts -join ' ') -match 'RAM') 'RAM threshold alert present'
Assert-True (($alerts -join ' ') -match '8080') 'new listener alert present'
Assert-True (@(Get-SlopSenseAlerts -Reading $hot -Baseline $base -Now $now).Count -eq 0) 'cooldown suppresses repeat alerts'
Assert-True (@(Get-SlopSenseAlerts -Reading $hot -Baseline $base -Now $now.AddMinutes(6)).Count -ge 5) 'cooldown expires after five minutes'
Assert-True (($script:SlopSenseFreshKinds -contains 'ram') -and ($script:SlopSenseFreshKinds -contains 'disk')) 'all fresh pressure kinds are recorded'
Assert-True ((Get-SlopTopPressureKind -Kinds $script:SlopSenseFreshKinds) -eq 'ram') 'highest-severity kind wins over iteration order'
Assert-True ((Get-SlopTopPressureKind -Kinds @('cpu','disk')) -eq 'disk') 'top kind is order independent'

$streakReading = @{ CpuPct = 95.0; RamPct = 50.0; DiskFreePct = 60.0; Listeners = @(80,443); Connections = 10; Processes = 100; FailedLogins = 0 }
$first = @(Get-SlopSenseAlerts -Reading $streakReading -Baseline $base -Now $now.AddMinutes(20))
Assert-True (($first -join ' ') -notmatch 'CPU') 'single high-CPU sample is ignored'
# The second sample must see the streak recorded by the first one. Pass an
# explicit baseline with CpuHighStreak = 1; reusing $base resets it to 0.
$secondBase = @{ CpuPct = 95.0; RamPct = 50.0; DiskFreePct = 60.0; Listeners = @(80,443); Connections = 10; Processes = 100; FailedLogins = 0; CpuHighStreak = 1 }
$second = @(Get-SlopSenseAlerts -Reading $streakReading -Baseline $secondBase -Now $now.AddMinutes(21))
Assert-True (($second -join ' ') -match 'CPU') 'two consecutive high-CPU samples alert'

$senseFaceCases = @{ ram = 'spiro-heavy'; disk = 'spiro-contract'; cpu = 'spiro-fever'; listener = 'spiro-scan'; connections = 'spiro-scan'; processes = 'spiro-orbit'; logins = 'cross' }
foreach ($kind in $senseFaceCases.Keys) {
    Assert-True ((Get-SlopSenseFacePattern -Kind $kind) -eq $senseFaceCases[$kind]) "sense kind $kind maps to $($senseFaceCases[$kind])"
}
Assert-True ($null -eq (Get-SlopSenseFacePattern -Kind 'unknown')) 'unknown sense kind maps to no pattern'

Assert-True ((Convert-SlopThermalToCelsius -Value 3572 -Source 'acpi') -gt 83 -and (Convert-SlopThermalToCelsius -Value 3572 -Source 'acpi') -lt 85) 'ACPI thermal is converted from tenths of Kelvin'
Assert-True ((Convert-SlopThermalToCelsius -Value 368 -Source 'perf') -gt 94 -and (Convert-SlopThermalToCelsius -Value 368 -Source 'perf') -lt 96) 'perf thermal is converted from Kelvin'
Assert-True ($null -eq (Convert-SlopThermalToCelsius -Value $null -Source 'acpi')) 'a missing sensor is null, not zero'
$new = @(Select-SlopNewWindowedProcesses -Current @('Slop','chrome','chrome','pwsh','Code') -Baseline @('chrome') -Ignore @('Slop','pwsh','conhost'))
Assert-True ($new -join ',' -eq 'Code') "only new, non-ignored, deduped windowed apps (got $($new -join ','))"
$reading = Get-SlopSenseReading
foreach ($key in @('CpuPct','RamPct','DiskFreePct','Listeners','Connections','Processes','ProcessNames','FailedLogins','LogonEventsReadable','BatteryPercent','BatteryOnAc','ThermalC','GatewayLatencyMs','FirewallOff','FirewallBlocks','FirewallBlockNames')) {
    Assert-True ($reading.ContainsKey($key)) "reading exposes $key"
}

$nulls = @{ CpuPct = $null; RamPct = $null; DiskFreePct = $null; Listeners = $null; Connections = $null; Processes = $null; ProcessNames = $null; FailedLogins = $null; LogonEventsReadable = $false; BatteryPercent = $null; BatteryOnAc = $null; ThermalC = $null; GatewayLatencyMs = $null; FirewallOff = $false; FirewallBlocks = 0; FirewallBlockNames = @() }
Assert-True (@(Get-SlopSenseAlerts -Reading $nulls -Baseline $null -Now $now).Count -eq 0) 'missing sensors stay silent'
# A missing sensor must stay silent even when a baseline exists: [double]$null
# is 0, so an unguarded DiskFreePct check reads as "disk 0%" and a null
# Listeners list reads as a brand-new port.
$nullsWithBaseline = $nulls.Clone()
$listenerBase = @{ Listeners = @(80,443); Connections = 10; Processes = 100; ProcessNames = @('chrome'); CpuHighStreak = 0 }
Assert-True (@(Get-SlopSenseAlerts -Reading $nullsWithBaseline -Baseline $listenerBase -Now $now.AddHours(3)).Count -eq 0) 'missing sensors stay silent against a populated baseline'

$busy = @{ CpuPct = 20.0; RamPct = 50.0; DiskFreePct = 60.0; Listeners = @(80); Connections = 10; Processes = 100; ProcessNames = @('chrome'); FailedLogins = 2; LogonEventsReadable = $true; LogonTopProcess = 'chrome'; BatteryPercent = 12; BatteryOnAc = $false; ThermalC = 92.0; GatewayLatencyMs = 210; FirewallOff = $false; FirewallBlocks = 3; FirewallBlockNames = @('chrome') }
$busyText = (@(Get-SlopSenseAlerts -Reading $busy -Baseline $base -Now $now.AddHours(1)) -join ' | ')
Assert-True ($busyText -match 'Battery at 12%') 'battery alert'
Assert-True ($busyText -match '92') 'thermal alert'
Assert-True ($busyText -match '210 ms') 'network alert'
Assert-True ($busyText -match 'chrome') 'firewall-block and login alerts name the process'

$many = @('a','b','c','d')
$rollup = @(Get-SlopSenseRollup -Alerts $many)
Assert-True ($rollup.Count -eq 2) 'rollup caps at two bubbles'
Assert-True ($rollup[1] -match '2 more') 'rollup counts the rest'

Set-SlopSenseEnabled -Enabled $true
Set-SlopSenseSetting -Name 'Companion' -Value $true
Assert-True (Get-SlopSenseSetting -Name 'Companion' -Default $false) 'companion setting round-trips'
Set-SlopSenseSetting -Name 'WaterMinutes' -Value 45
Assert-True ((Get-SlopSenseSetting -Name 'WaterMinutes' -Default 60) -eq 45) 'numeric setting round-trips'
Assert-True ((Get-SlopSenseSetting -Name 'QuietStart' -Default 23) -eq 23) 'missing key returns the default'
Assert-True ((Get-SlopSenseSetting -Name 'SystemSense' -Default $false) -eq $true) 'writing one key preserves the others'

$env:APPDATA = $oldAppData
if (Test-Path $testRoot) { Remove-Item $testRoot -Recurse -Force }

Describe 'Slop System Sense' {
    foreach ($check in $script:SlopChecks) {
        $name = $check.Name
        $sb = { $check.Passed | Should -BeTrue }.GetNewClosure()
        It $name $sb
    }
}
