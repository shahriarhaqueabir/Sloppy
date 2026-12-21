# tests/slop-states-check.ps1
$ErrorActionPreference = 'Stop'
Import-Module Pester -MinimumVersion 6.0
. (Join-Path $PSScriptRoot '..\src\Slop.Design.ps1')
. (Join-Path $PSScriptRoot '..\src\Slop.States.ps1')
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase -ErrorAction SilentlyContinue
. (Join-Path $PSScriptRoot '..\src\Slop.Face.ps1')
. (Join-Path $PSScriptRoot '..\src\Slop.Motion.ps1')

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

$mk = { param($kind) @{ Kind=$kind; Color='idle'; Shape='circle'; Priority=7; Status=$kind; Source='test' } }
Register-SlopPerformanceState -Id 'trick:test' -Orbs @('star') -Body 'hop' -Duration 3.0
Assert-True ((Resolve-SlopState -Signal (& $mk 'approval')).Id -eq 'needs-you') 'approval resolves to needs-you'
Assert-True ((Resolve-SlopState -Signal (& $mk 'critical')).Id -eq 'problem') 'critical resolves to problem'
Assert-True ((Resolve-SlopState -Signal (& $mk 'warning')).Id -eq 'careful') 'warning resolves to careful'
Assert-True ((Resolve-SlopState -Signal (& $mk 'success')).Id -eq 'done') 'success resolves to done'
Assert-True ((Resolve-SlopState -Signal (& $mk 'approval') -ActiveTrick 'trick:test').Id -eq 'needs-you') 'attention beats a running trick'
Assert-True ((Resolve-SlopState -Signal (& $mk 'idle') -ActiveTrick 'trick:test').Id -eq 'trick:test') 'trick beats ambient'
Assert-True ((Resolve-SlopState -Signal (& $mk 'idle') -AmbientHint 'pressure').Id -eq 'pressure') 'ambient hint beats ambient signal'
Assert-True ((Resolve-SlopState -Signal (& $mk 'approval') -AmbientHint 'pressure').Id -eq 'needs-you') 'attention beats an ambient hint'
Assert-True ((Resolve-SlopState -Signal (& $mk 'thinking')).Id -eq 'busy') 'thinking resolves to busy'
Assert-True ((Resolve-SlopState -Signal (& $mk 'stalled')).Id -eq 'stuck') 'stalled resolves to stuck'
Assert-True ((Resolve-SlopState -Signal $null).Id -eq 'ready') 'null signal falls back to ready'
Assert-True ($null -ne (Get-SlopPerformanceState -Id 'trick:test')) 'performance entries are retrievable'
Assert-True ($null -eq (Get-SlopPerformanceState -Id 'trick:nope')) 'unknown performance ids resolve to null'

$busy = Get-SlopStateById 'busy'
Assert-True ([Math]::Abs((Get-SlopStateFill -State $busy -Seconds 1.5) - 0.5) -lt 0.001) 'ambient rising loops at half period'
Assert-True ([Math]::Abs((Get-SlopStateFill -State $busy -Seconds 0.0) - 0.0) -lt 0.001) 'rising starts at zero'
Assert-True ((Get-SlopStateOrbPattern -State $busy -Seconds 0.2) -eq 'spiro-draw') 'busy starts on spiro-draw'
Assert-True ([Math]::Abs([double]$script:SlopStateOrbSliceSeconds - 1.0) -lt 0.001) 'the state orb slice constant is 1 s'
Assert-True ((Get-SlopStateOrbPattern -State $busy -Seconds 1.2) -eq 'spiro-helix') 'busy advances to spiro-helix'
Assert-True ((Get-SlopStateOrbPattern -State $busy -Seconds 2.2) -eq 'spiro-draw') 'busy cycles'
Assert-True ($null -eq (Get-SlopStateOrbPattern -State (Get-SlopStateById 'ready') -Seconds 5.0)) 'ready defers to the idle repertoire'
$done = Get-SlopStateById 'done'
Assert-True ([Math]::Abs((Get-SlopStateFill -State $done -Seconds 1.5) - 0.5) -lt 0.001) 'attention rising is one-shot'
Assert-True ([Math]::Abs((Get-SlopStateFill -State $done -Seconds 9.0) - 1.0) -lt 0.001) 'attention rising holds full'
$stuck = Get-SlopStateById 'stuck'
Assert-True ((Get-SlopStateFill -State $stuck -Seconds 0.0) -gt (Get-SlopStateFill -State $stuck -Seconds 1.0)) 'draining falls over time'
$problem = Get-SlopStateById 'problem'
Assert-True ((Get-SlopStateFill -State $problem -Seconds 2.0) -eq (Get-SlopStateFill -State $problem -Seconds 2.0)) 'flicker is deterministic'
Assert-True ((Get-SlopStateFill -State $problem -Seconds 2.0) -ne (Get-SlopStateFill -State $problem -Seconds 2.1)) 'flicker changes per step'
$needsYou = Get-SlopStateById 'needs-you'
Assert-True ([Math]::Abs((Get-SlopStateFill -State $needsYou -Seconds 0.25) - 1.0) -lt 0.001) 'pulse peaks at a quarter period'
$careful = Get-SlopStateById 'careful'
Assert-True ([Math]::Abs((Get-SlopStateFill -State $careful -Seconds 5.0) - 0.5) -lt 0.001) 'steady uses the fixed fill level'
Assert-True ([Math]::Abs((Get-SlopStateOverlayAlpha -State $busy) - 0.35) -lt 0.001) 'ambient overlay alpha is 0.35'
Assert-True ([Math]::Abs((Get-SlopStateOverlayAlpha -State $done) - 0.90) -lt 0.001) 'attention overlay alpha is 0.90'
Assert-True (-not (Get-SlopStateHasBacking -State $busy)) 'ambient overlay has no neutral backing'
Assert-True (Get-SlopStateHasBacking -State $done) 'attention overlay carries a neutral backing stop'

foreach ($t in @('hue.self','hue.work','hue.alert','hue.ok','hue.private','hue.machine','hue.net','text.private','text.machine','text.net','state.overlay.ambient.alpha','state.overlay.attention.alpha')) {
    $ok = $true
    try { $null = Get-SlopDesignToken -Name $t } catch { $ok = $false }
    Assert-True $ok "design token $t exists"
}
foreach ($e in Get-SlopStateCatalog) {
    $role = $null
    if (Get-Command Get-SlopStatePaletteRole -ErrorAction SilentlyContinue) { $role = Get-SlopStatePaletteRole -State $e }
    Assert-True ($null -ne $role -and $script:FacePalette.ContainsKey($role)) "$($e.Id) maps to a real face palette role ($role)"
}

Assert-True ((Get-SlopAmbientHint -SenseKind 'ram' -ReminderActive $false -Offline $false) -eq 'pressure') 'sense alert maps to pressure'
Assert-True ((Get-SlopPressureLevel -SenseKind 'ram') -eq 0.9) 'ram pressure is 0.9'
Assert-True ([Math]::Max((Get-SlopPressureLevel -SenseKind 'ram'), (Get-SlopPressureLevel -SenseKind 'cpu')) -eq 0.9) 'multiple alerts take the max'
# The spec's ambient ranks put pressure above offline; the plan's draft line said the reverse.
Assert-True ((Get-SlopAmbientHint -SenseKind 'ram' -ReminderActive $false -Offline $true) -eq 'pressure') 'pressure outranks offline per the ambient ranks'
Assert-True ((Get-SlopAmbientHint -SenseKind '' -ReminderActive $true -Offline $false) -eq 'background') 'reminder activity maps to background'
Assert-True ((Get-SlopAmbientHint -SenseKind '' -ReminderActive $false -Offline $false -PrivacyChannel 'mic') -eq 'listening') 'mic maps to listening'
Assert-True ((Get-SlopAmbientHint -SenseKind '' -ReminderActive $false -Offline $false) -eq '') 'nothing active maps to no hint'
Assert-True ([Math]::Abs((Get-SlopStateFill -State (Get-SlopStateById 'pressure') -Seconds 0.0 -Level 0.9) - 0.45) -lt 0.001) 'severity raises the pressure floor'

Initialize-SlopPerformanceStates -Durations $script:SlopTrickDurations -OrbPhases $script:SlopTrickOrbPhases
Assert-True ($null -ne (Get-SlopPerformanceState -Id 'trick:dance')) 'tricks register as performance entries'
Assert-True ((@(Get-SlopPerformanceState -Id 'trick:dance').Orbs -join '|') -eq 'ring|burst|spiro-bloom') 'performance orbs follow the trick phases'
Assert-True ((Get-SlopStateCatalog).Count -eq 12) 'performance entries do not inflate the semantic catalog'
$st = New-SlopMotionState
Set-SlopSignalEvent -State $st -Id 'req:1' -Kind 'approval' -Sticky
$st.Feel = 'happy'; $st.FeelTime = 0.0
Update-SlopFeelState -State $st -Dt 0.1
Assert-True ($st.FaceExpression -ne 'heart') 'a feel does not steal the face from an active semantic state'
$st2 = New-SlopMotionState
$st2.Feel = 'happy'; $st2.FeelTime = 0.0
Update-SlopFeelState -State $st2 -Dt 0.1
Assert-True ($st2.FaceExpression -eq 'heart') 'a feel still plays when nothing semantic is active'

Describe 'Slop state catalog' {
    foreach ($check in $script:SlopChecks) {
        $name = $check.Name
        $sb = { $check.Passed | Should -BeTrue }.GetNewClosure()
        It $name $sb
    }
}
