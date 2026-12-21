# Headless checks for S.L.O.P. motion math. No WPF; Pester-backed.
$ErrorActionPreference = 'Stop'
Import-Module Pester -MinimumVersion 6.0
$motion = Join-Path $PSScriptRoot '../src/Slop.Motion.ps1'
if (-not (Test-Path $motion)) { throw "missing motion module: $motion" }
. $motion

$script:SlopChecks = [System.Collections.Generic.List[object]]::new()
function Assert-True {
    param([bool]$Condition, [string]$Message)
    $script:SlopChecks.Add([pscustomobject]@{ Name = $Message; Passed = [bool]$Condition })
}

# 1. spring factory + convergence
$s = New-SlopSpring 0.0 160 20
Assert-True ($s.Value -eq 0.0 -and $s.Target -eq 0.0 -and $s.Velocity -eq 0.0) 'spring starts settled'
$s.Target = 1.0
for ($i = 0; $i -lt 240; $i++) { Step-SlopSpring $s (1.0 / 120.0) | Out-Null }
Assert-True ([Math]::Abs($s.Value - 1.0) -lt 0.01) "spring converges to target (value=$([Math]::Round($s.Value,4)))"

# 2. hop cycle completes and returns to ground
$m = New-SlopMotionState
$m.NextHopIn = -1.0
# shape changes are signal-driven now (no random idle morph), so request one via
# the same resolver the app uses and let it land mid-hop.
Set-SlopBaseCondition -State $m -Streaming $true -ChatOpen $false -Stalled $false
$sawAir = $false; $sawSquat = $false; $sawCrossfade = $false; $endY = 99.0
$signalSynced = $false
for ($i = 0; $i -lt 480; $i++) {
    Update-SlopMotionState -State $m -Dt (1.0 / 120.0)
    # first hop is forced immediate below; a random short second hop made the
    # end-of-window ground assertion flaky, so pin idle once one hop completes.
    if ($m.HopCount -ge 1) { $m.NextHopIn = 99.0 }
    if ($m.Phase -eq 'airborne' -and -not $signalSynced) {
        Sync-SlopSignal -State $m | Out-Null
        $signalSynced = $true
    }
    if ($m.Phase -eq 'airborne') { $sawAir = $true }
    if ($m.Squash.Value -lt 0.9) { $sawSquat = $true }
    if ($m.Phase -eq 'airborne' -and ($m.Weights | Where-Object { $_.Value -gt 0.02 }).Count -ge 2) { $sawCrossfade = $true }
    $endY = $m.Y
}
Assert-True $sawSquat 'hop has anticipation squash'
Assert-True $sawAir 'hop has airborne phase'
Assert-True ($m.HopCount -ge 1) "hop count advances (count=$($m.HopCount))"
Assert-True ([Math]::Abs($endY) -lt 0.5) "blob lands back at ground (y=$([Math]::Round($endY,3)))"
Assert-True $sawCrossfade 'shape weights crossfade during hop'

# 3. exactly one shape wins after settling
$live = @($m.Weights | Where-Object { $_.Value -gt 0.9 })
Assert-True ($live.Count -eq 1) "one shape dominates after morph (live=$($live.Count))"

# 4. mood pulse decays
Set-SlopMotionMood -State $m -Mood 'error'
Assert-True ($m.MoodPulse.Value -eq 1.0) 'error mood starts a pulse'
for ($i = 0; $i -lt 240; $i++) { Update-SlopMotionState -State $m -Dt (1.0 / 120.0) }
Assert-True ([Math]::Abs($m.MoodPulse.Value) -lt 0.05) "mood pulse decays (value=$([Math]::Round($m.MoodPulse.Value,4)))"

# 5. frame targets flip
Set-SlopFrameTarget -State $m -Target 'open'
Assert-True ($m.FrameAlpha.Target -eq 1.0 -and $m.FrameScale.Target -eq 1.0) 'open targets'
Set-SlopFrameTarget -State $m -Target 'closed'
Assert-True ($m.FrameAlpha.Target -eq 0.0 -and $m.FrameScale.Target -lt 1.0) 'closed targets'

# 6. reduced motion snaps instead of animating
$r = New-SlopMotionState
$r.NextHopIn = -1.0
Update-SlopMotionState -State $r -Dt (1.0 / 120.0) -ReducedMotion
Assert-True ($r.Y -eq 0.0 -and $r.Squash.Value -eq $r.Squash.Target) 'reduced motion snaps springs'

# 6b. organic body springs
Set-SlopFrameTarget -State $m -Target 'open'
Assert-True ($m.Open.Target -eq 1.0) 'open target expands the organic body'
Set-SlopFrameTarget -State $m -Target 'closed'
Assert-True ($m.Open.Target -eq 0.0) 'closed target returns the body to Sloppy'
$r2 = New-SlopMotionState
Set-SlopFrameTarget -State $r2 -Target 'open'
Update-SlopMotionState -State $r2 -Dt (1.0 / 120.0) -ReducedMotion
Assert-True ($r2.Open.Value -eq 1.0) 'reduced motion snaps the body open'
$s2 = New-SlopMotionState
Set-SlopBaseCondition -State $s2 -Streaming $true -ChatOpen $true -Stalled $false
Update-SlopMotionState -State $s2 -Dt (1.0 / 120.0)
Assert-True ($s2.OpenPulse.Target -gt 0.0) 'streaming drives a body pulse'

# 7. two-axis signal table
function Assert-Signal {
    param([string]$Color, [string]$Shape, [string]$Label)
    $e = Get-SlopSignal -State $m
    Assert-True ($e.Color -eq $Color -and $e.Shape -eq $Shape) `
        "$Label => $Color/$Shape (got $($e.Color)/$($e.Shape))"
}

$s = New-SlopMotionState
$script:m = $s
Set-SlopBaseCondition -State $m -Streaming $false -ChatOpen $false -Stalled $false
Assert-Signal 'idle' 'circle' 'idle'
Set-SlopBaseCondition -State $m -Streaming $false -ChatOpen $true -Stalled $false
Assert-Signal 'idle' 'circle' 'chat-open stays round'
Set-SlopBaseCondition -State $m -Streaming $true -ChatOpen $true -Stalled $false
Assert-Signal 'working' 'triangle' 'streaming outranks chat-open'
Set-SlopBaseCondition -State $m -Streaming $true -ChatOpen $false -Stalled $true
Assert-Signal 'thinking' 'rect' 'stalled signals attention in amber'

# 7b. held-state calibration: each long-lived state gets its own cadence.
$heldApproval = New-SlopMotionState
$heldApproval.NextHopIn = 1000.0
Set-SlopSignalEvent -State $heldApproval -Id 'test:approval' -Kind approval -Sticky
$maxPuff = 0.0; $maxLean = 0.0
for ($i = 0; $i -lt 480; $i++) {
    Update-SlopMotionState -State $heldApproval -Dt (1.0 / 30.0)
    $maxPuff = [Math]::Max($maxPuff, $heldApproval.Puff.Target)
    $maxLean = [Math]::Max($maxLean, [Math]::Abs($heldApproval.Lean.Target))
}
Assert-True ($maxPuff -gt 1.05) "approval pulses for attention (max puff=$([Math]::Round($maxPuff,2)))"
Assert-True ($maxLean -le 3.0) "approval rocks slowly (max lean=$([Math]::Round($maxLean,2)))"

# The approval pulse must stay bounded: an accumulating target grew the body
# without limit and hung the UI.
$approvalLong = New-SlopMotionState
$approvalLong.NextHopIn = 1000.0
Set-SlopMotionMood -State $approvalLong -Mood 'thinking'
Set-SlopSignalEvent -State $approvalLong -Id 'test:approval-long' -Kind approval -Sticky
$maxPuffTarget = 0.0; $maxShadowTarget = 0.0
for ($i = 0; $i -lt 900; $i++) {
    Update-SlopMotionState -State $approvalLong -Dt (1.0 / 30.0)
    $maxPuffTarget = [Math]::Max($maxPuffTarget, $approvalLong.Puff.Target)
    $maxShadowTarget = [Math]::Max($maxShadowTarget, $approvalLong.ShadowScale.Target)
}
Assert-True ($maxPuffTarget -le 1.1) "approval pulse stays bounded (max puff target=$([Math]::Round($maxPuffTarget,2)))"
Assert-True ($maxShadowTarget -le 1.2) "approval shadow stays bounded (max shadow target=$([Math]::Round($maxShadowTarget,2)))"

# /pop: fast huge inflate, a tight hold, a real vanish, then a dot-to-base refill.
$popRun = New-SlopMotionState
$popRun.NextHopIn = 1000.0
Invoke-SlopTrick -State $popRun -Trick 'pop'
$popMax = 0.0; $popPeakAt = 0.0; $popMinAfter = 99.0; $popElapsed = 0.0
for ($i = 0; $i -lt 240; $i++) {
    Update-SlopMotionState -State $popRun -Dt (1.0 / 60.0)
    $popElapsed += 1.0 / 60.0
    if ($popRun.Puff.Value -gt $popMax) { $popMax = $popRun.Puff.Value; $popPeakAt = $popElapsed }
    if ($popMax -gt 2.0 -and $popElapsed -gt $popPeakAt) { $popMinAfter = [Math]::Min($popMinAfter, $popRun.Puff.Value) }
}
Assert-True ($popMax -ge 2.0) "pop inflates big (max puff=$([Math]::Round($popMax,2)))"
Assert-True ($popPeakAt -lt 1.0) "pop inflates fast (peak at $([Math]::Round($popPeakAt,2))s)"
Assert-True ($popMinAfter -lt 0.2) "pop vanishes after the burst (min=$([Math]::Round($popMinAfter,2)))"
Assert-True ($popRun.Puff.Value -gt 0.8) "pop refills to base size (puff=$([Math]::Round($popRun.Puff.Value,2)))"

# Safety rail: no animation may hand the renderer a runaway scale.
$clampState = New-SlopMotionState
$clampState.NextHopIn = 1000.0
Set-SlopMotionMood -State $clampState -Mood 'thinking'
$clampState.Puff.Target = 50.0
$clampState.ShadowScale.Target = 50.0
Update-SlopMotionState -State $clampState -Dt (1.0 / 30.0)
Assert-True ($clampState.Puff.Target -le 2.5) "runaway puff target is clamped (got $([Math]::Round($clampState.Puff.Target,2)))"
Assert-True ($clampState.ShadowScale.Target -le 4.0) "runaway shadow target is clamped (got $([Math]::Round($clampState.ShadowScale.Target,2)))"
for ($i = 0; $i -lt 180; $i++) { Update-SlopMotionState -State $clampState -Dt (1.0 / 120.0) }
Assert-True ($clampState.Puff.Value -le 2.5) "puff value never overshoots the safety rail (got $([Math]::Round($clampState.Puff.Value,2)))"
Assert-True ($clampState.ShadowScale.Value -le 4.0) "shadow value never overshoots the safety rail (got $([Math]::Round($clampState.ShadowScale.Value,2)))"

# The error shake must survive the Lean spring's inertia: a 42 rad/s target
# was filtered down to ~0.4 deg, which reads as nothing on screen.
$shakeState = New-SlopMotionState
$shakeState.NextHopIn = 1000.0
Set-SlopMotionMood -State $shakeState -Mood 'error'
$shakePeak = 0.0
for ($i = 0; $i -lt 120; $i++) {
    Update-SlopMotionState -State $shakeState -Dt (1.0 / 120.0)
    $shakePeak = [Math]::Max($shakePeak, [Math]::Abs($shakeState.Lean.Value))
}
Assert-True ($shakePeak -gt 4.0) "error shake renders a visible swing (peak=$([Math]::Round($shakePeak,2)) deg)"
Assert-True ($shakePeak -le 7.5) "error shake stays within the authored swing (peak=$([Math]::Round($shakePeak,2)) deg)"

# Critical re-arm cadence must not depend on the step size: the app steps the
# body at a fixed 1/120 s, other callers use coarser ticks.
foreach ($stepDt in @((1.0 / 120.0), (1.0 / 30.0))) {
    $critFast = New-SlopMotionState
    $critFast.NextHopIn = 1000.0
    Set-SlopSignalEvent -State $critFast -Id 'test:critical-fast' -Kind critical -Sticky
    $fires = @(); $prev = 0.0; $elapsed = 0.0
    $steps = [int][Math]::Ceiling(6.0 / $stepDt)
    for ($i = 0; $i -lt $steps; $i++) {
        Update-SlopMotionState -State $critFast -Dt $stepDt
        $elapsed += $stepDt
        $p = $critFast.MoodPulse.Value
        # The spring decays inside the same step, so a coarse step lands below
        # 0.9 on the re-arm frame: detect the rising edge instead of a peak.
        if ($p -gt 0.5 -and $prev -lt 0.3) { $fires += $elapsed }
        $prev = $p
    }
    Assert-True ($fires.Count -ge 3) "critical re-arms at dt=$([Math]::Round($stepDt,4)) (got $($fires.Count) in 6 s)"
    if ($fires.Count -ge 2) {
        $gap = $fires[1] - $fires[0]
        Assert-True ([Math]::Abs($gap - 2.5) -lt 0.05) "critical re-arm gap is 2.5 s at dt=$([Math]::Round($stepDt,4)) (got $([Math]::Round($gap,3)))"
    }
}

$heldStall = New-SlopMotionState
$heldStall.NextHopIn = 1000.0
Set-SlopSignalEvent -State $heldStall -Id 'test:stalled' -Kind stalled -Sticky
$minSquash = 1.0
for ($i = 0; $i -lt 300; $i++) {
    Update-SlopMotionState -State $heldStall -Dt (1.0 / 30.0)
    $minSquash = [Math]::Min($minSquash, $heldStall.Squash.Target)
}
Assert-True ($minSquash -lt 0.99) "stalled blinks lazily (min squash=$([Math]::Round($minSquash,2)))"

$heldCrit = New-SlopMotionState
$heldCrit.NextHopIn = 1000.0
Set-SlopSignalEvent -State $heldCrit -Id 'test:critical' -Kind critical -Sticky
$rearms = 0; $wasLow = $false
for ($i = 0; $i -lt 300; $i++) {
    Update-SlopMotionState -State $heldCrit -Dt (1.0 / 30.0)
    if ($heldCrit.MoodPulse.Value -lt 0.2) { $wasLow = $true }
    elseif ($wasLow -and $heldCrit.MoodPulse.Value -gt 0.6) { $rearms++; $wasLow = $false }
}
Assert-True ($rearms -ge 1) "critical re-arms its alarm pulse ($rearms re-arms)"

$heldWarn = New-SlopMotionState
$heldWarn.NextHopIn = 1000.0
Set-SlopSignalEvent -State $heldWarn -Id 'test:warning' -Kind warning
for ($i = 0; $i -lt 6; $i++) { Update-SlopMotionState -State $heldWarn -Dt (1.0 / 30.0) }
Assert-True ($heldWarn.Lean.Target -lt -5.0) "warning glances toward the problem (lean=$([Math]::Round($heldWarn.Lean.Target,1)))"

# 8. transient overlay wins, expires, and returns to base
Set-SlopSignal -State $m -Color 'success' -Shape 'square' -HoldSeconds 1.0
Assert-Signal 'success' 'square' 'success overlay'
for ($i=0;$i -lt 150;$i++) { Update-SlopMotionState -State $m -Dt (1.0/120.0) }
Assert-Signal 'thinking' 'rect' 'overlay expires to stalled attention'

# 8b. success (priority 1) deliberately outranks a stalled base (priority 2)
Set-SlopBaseCondition -State $m -Streaming $true -ChatOpen $false -Stalled $true
Set-SlopSignal -State $m -Color 'success' -Shape 'square' -HoldSeconds 1.0
Assert-Signal 'success' 'square' 'success outranks stalled attention'
$null = Clear-SlopSignal -State $m

# 8c. sticky approval (0) outranks transient priority-1 events, clears by id/prefix
Set-SlopSignalEvent -State $m -Id 'permission:7:p7' -Kind approval -Status 'Approval needed'
Set-SlopSignalEvent -State $m -Id 'request:7:success' -Kind success -Status 'Done'
Assert-Signal 'thinking' 'rect' 'sticky approval outranks success'
$null = Clear-SlopSignalEvent -State $m -Id 'permission:7:p7'
Assert-Signal 'success' 'square' 'approval clear reveals success'
$null = Clear-SlopSignal -State $m

Set-SlopSignalEvent -State $m -Id 'permission:8:p8' -Kind approval -Status 'Approval needed'
Set-SlopSignalEvent -State $m -Id 'request:8:error' -Kind error -Status 'Request failed'
Assert-Signal 'thinking' 'rect' 'sticky approval outranks error'
$null = Clear-SlopSignalEvents -State $m -Prefix 'permission:'
Assert-Signal 'error' 'rect' 'approval prefix clear reveals error'
$null = Clear-SlopSignal -State $m

# 8d. derived fields refresh immediately after an event mutation
$derived = New-SlopMotionState
Set-SlopSignalEvent -State $derived -Id 'request:9:phase' -Kind working -DurationSeconds 2.0
Assert-True ($derived.Signal.State -eq 'working' -and $derived.Signal.Color -eq 'working' -and
    $derived.Signal.Priority -eq 4 -and $derived.Signal.HoldRemaining -eq 2.0 -and
    $derived.Signal.Source -eq 'event') 'derived signal fields refresh immediately'

# 8e. status-only changes sync once; sticky approval survives base churn
$sync = New-SlopMotionState
Set-SlopSignalEvent -State $sync -Id 'sense:1' -Kind warning -Status 'CPU high'
$changed = Sync-SlopSignal -State $sync
Assert-True ($null -ne $changed -and $changed.Status -eq 'CPU high') 'status-only signal change syncs'
Assert-True ($null -eq (Sync-SlopSignal -State $sync)) 'unchanged signal does not re-sync'

$sticky = New-SlopMotionState
Set-SlopSignalEvent -State $sticky -Id 'permission:10:p10' -Kind approval -Status 'Approval needed'
for ($i=0; $i -lt 25; $i++) {
    Set-SlopBaseCondition -State $sticky -Streaming $true -ChatOpen $true -Stalled $false
}
$e = Get-SlopSignal -State $sticky
Assert-True ($e.Kind -eq 'approval' -and $e.Color -eq 'thinking') 'sticky approval survives base churn'
$null = Clear-SlopSignalEvents -State $sticky -Prefix 'permission:'
$e = Get-SlopSignal -State $sticky
Assert-True ($e.Kind -eq 'working') 'approval prefix clear restores the working base'

# 8f. the legacy adapter must not mint random ids
$adapterSrc = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Motion.ps1') -Raw
Assert-True ($adapterSrc -match '\$id = "legacy:\$kind"') 'legacy adapter uses a deterministic id'

# 9. a new request pre-empts an active overlay
Set-SlopSignal -State $m -Color 'error' -Shape 'rect' -HoldSeconds 2.0
Clear-SlopSignal -State $m
Set-SlopBaseCondition -State $m -Streaming $true -ChatOpen $false -Stalled $false
Assert-Signal 'working' 'triangle' 'new request clears overlay'

# 10. canonical shape index mapping
Set-SlopTargetShape -State $m -Shape 'rect'
Assert-True ($m.TargetShape -eq 3 -and $m.Weights[3].Target -eq 1.0 -and $m.Weights[0].Target -eq 0.0) `
    'canonical shape index maps rect to weights[3]'

$seen = @{}
for ($i = 0; $i -lt 400; $i++) { $seen[(Get-SlopIdleAction -NextHopIn 1.0)] = $true }
foreach ($p in @('anticipate','sit','stretch','wander','blink','tilt','bounce','peek','yawn')) {
    Assert-True ($seen.ContainsKey($p)) "idle action $p is reachable"
}
Assert-True ((Get-SlopIdleAction -NextHopIn -1.0) -eq 'anticipate') 'explicit hop request overrides random action'
$m2 = New-SlopMotionState
Complete-SlopIdleAction -State $m2
Assert-True ($m2.NextHopIn -ge 1.0 -and $m2.NextHopIn -le 3.0) "idle gap is 1-3s (got $([Math]::Round($m2.NextHopIn,2)))"
Assert-True ($m2.FaceExpression -eq 'scattered') 'settle resets the face expression'

# Seeded RNG: the idle schedule is deterministic per seed.
$seedA = New-SlopMotionState -Seed 42
$seedB = New-SlopMotionState -Seed 42
$seedC = New-SlopMotionState -Seed 43
$seqA = @(); $seqB = @(); $seqC = @()
for ($i = 0; $i -lt 8; $i++) {
    Complete-SlopIdleAction -State $seedA; $seqA += $seedA.NextHopIn
    Complete-SlopIdleAction -State $seedB; $seqB += $seedB.NextHopIn
    Complete-SlopIdleAction -State $seedC; $seqC += $seedC.NextHopIn
}
Assert-True (($seqA -join ',') -eq ($seqB -join ',')) 'same seed replays the idle schedule'
Assert-True (($seqA -join ',') -ne ($seqC -join ',')) 'different seeds diverge'
$rngTest = [System.Random]::new(7)
$actionSample = @(1..60 | ForEach-Object { Get-SlopIdleAction -NextHopIn 1.0 -Random $rngTest })
Assert-True (@($actionSample | Sort-Object -Unique).Count -gt 1) 'seeded idle action still varies'

# Expanded chat state keeps a safe subset of ambient life: no hop, no window move.
$rngExpanded = [System.Random]::new(11)
$expandedActions = @(1..300 | ForEach-Object { Get-SlopIdleAction -NextHopIn 1.0 -Random $rngExpanded -Expanded })
Assert-True (($expandedActions | Where-Object { $_ -in @('anticipate','wander') }).Count -eq 0) 'expanded idle never hops or wanders'
Assert-True (@($expandedActions | Sort-Object -Unique).Count -ge 4) "expanded idle still varies ($(@($expandedActions | Sort-Object -Unique).Count) kinds)"
$expandedState = New-SlopMotionState -Seed 7
$expandedState.Open.Snap(1.0)
$expandedState.NextHopIn = -1.0
Update-SlopMotionState -State $expandedState -Dt (1.0 / 30.0)
Assert-True ($expandedState.Phase -ne 'idle') "an idle action starts while expanded (phase=$($expandedState.Phase))"
Assert-True ($expandedState.Phase -notin @('anticipate','wander')) "expanded action is safe (phase=$($expandedState.Phase))"

# 11. command-driven tricks
# A trick is a bounded performance: it must be visible (the idle phase keeps
# rewriting Lean/Face every frame, so any trick that only sets targets once is
# erased on the next frame) and it must settle back to a plain idle pet.
function Invoke-TrickWindow {
    param([string]$Trick, [double]$Seconds = 8.0, [double]$Dt = 1.0 / 30.0)
    $t = New-SlopMotionState
    $t.NextHopIn = 1000.0
    Update-SlopMotionState -State $t -Dt $Dt
    Invoke-SlopTrick -State $t -Trick $Trick
    $samples = [System.Collections.Generic.List[object]]::new()
    $cleared = $null
    $elapsed = 0.0
    while ($elapsed -lt $Seconds) {
        $wasTricking = [bool]$t.Trick
        Update-SlopMotionState -State $t -Dt $Dt
        if ($wasTricking -and -not $t.Trick) {
            $cleared = [pscustomobject]@{
                Phase = $t.Phase; Lean = $t.Lean.Value; Wobble = $t.Wobble.Value
                Face = $t.FaceExpression; Mood = $t.Mood; NextHopIn = $t.NextHopIn
            }
        }
        # Keep randomness out of the settle window so assertions stay stable;
        # the value captured at clear proves the idle rhythm was restored.
        if ($t.Trick -or $cleared) { $t.NextHopIn = 1000.0 }
        $elapsed += $Dt
        $samples.Add([pscustomobject]@{
            T = $elapsed; Phase = $t.Phase; Y = $t.Y; Lean = $t.Lean.Value
            TrickPhase = $t.TrickPhase; TrickY = $t.TrickY
            Wobble = $t.Wobble.Value; Face = $t.FaceExpression; Mood = $t.Mood
            Active = (Test-SlopMotionActive -State $t)
        })
    }
    return @{ State = $t; Samples = $samples; Cleared = $cleared }
}

$jump = Invoke-TrickWindow -Trick 'jump'
Assert-True (($jump.Samples | Where-Object { $_.TrickPhase -eq 'airborne' }).Count -gt 0) 'jump trick leaves the ground'
$jumpPeak = ($jump.Samples | Measure-Object -Property TrickY -Minimum).Minimum
Assert-True ($jumpPeak -lt -60.0) "jump trick gives a dramatic lift (min y=$([Math]::Round($jumpPeak,1)))"
Assert-True (($jump.Samples | Where-Object { $_.Active }).Count -gt 0) 'jump trick keeps the motion timer hot'
$jumpIdle = ($jump.Samples | Where-Object { $_.TrickPhase -eq 'idle' } | Select-Object -First 1)
Assert-True ($null -ne $jumpIdle -and $jumpIdle.T -lt 4.0) 'jump trick lands and releases idle'
Assert-True (-not $jump.State.Trick) 'jump trick clears itself'

$dance = Invoke-TrickWindow -Trick 'dance'
$danceLean = ($dance.Samples | Measure-Object -Property Lean -Minimum).Minimum
Assert-True ([Math]::Abs($danceLean) -ge 10.0) "dance trick leans dramatically (min lean=$([Math]::Round($danceLean,1)))"
Assert-True (($dance.Samples | Where-Object { $_.Wobble -gt 0.12 }).Count -gt 0) 'dance trick adds pronounced body wobble'
Assert-True (($dance.Samples | Where-Object { $_.Mood -eq 'success' }).Count -gt 0) 'dance trick celebrates'
Assert-True ($dance.State.Mood -eq 'idle') "dance trick restores the mood (mood=$($dance.State.Mood))"
Assert-True (-not $dance.State.Trick) 'dance trick clears itself'
Assert-True ($dance.Cleared.NextHopIn -ge 1.0 -and $dance.Cleared.NextHopIn -le 3.0) `
    "dance trick restores the idle rhythm (next hop in $([Math]::Round($dance.Cleared.NextHopIn,2))s)"

$spin = Invoke-TrickWindow -Trick 'spin'
$spinLean = ($spin.Samples | Measure-Object -Property Lean -Minimum).Minimum
$spinLeanMax = ($spin.Samples | Measure-Object -Property Lean -Maximum).Maximum
Assert-True ([Math]::Max([Math]::Abs($spinLean), [Math]::Abs($spinLeanMax)) -ge 8.0) `
    "spin trick swings wide (lean $([Math]::Round($spinLean,1))..$([Math]::Round($spinLeanMax,1)))"
Assert-True (($spin.Samples | Where-Object { $_.Face -eq 'spiral' }).Count -gt 0) 'spin trick shows a spiral face'
Assert-True (($spin.Samples | Where-Object { $_.Active }).Count -gt 0) 'spin trick keeps the motion timer hot'
Assert-True ([Math]::Abs($spin.State.Lean.Value) -lt 2.0) "spin trick settles its lean (lean=$([Math]::Round($spin.State.Lean.Value,1)))"
Assert-True ([Math]::Abs($spin.State.Wobble.Value) -lt 0.03) "spin trick settles its wobble (wobble=$([Math]::Round($spin.State.Wobble.Value,3)))"

$wave = Invoke-TrickWindow -Trick 'wave'
$waveLean = ($wave.Samples | Measure-Object -Property Lean -Minimum).Minimum
Assert-True ([Math]::Abs($waveLean) -ge 12.0) "wave trick leans dramatically (min lean=$([Math]::Round($waveLean,1)))"
Assert-True (($wave.Samples | Where-Object { $_.Face -eq 'spiral' }).Count -gt 0) 'wave trick shows a spiral face'
Assert-True ([Math]::Abs($wave.State.Lean.Value) -lt 2.0) "wave trick settles its lean (lean=$([Math]::Round($wave.State.Lean.Value,1)))"
Assert-True ($wave.Cleared.Face -eq 'scattered') "wave trick restores the resting face (cleared face=$($wave.Cleared.Face))"

$reduced = New-SlopMotionState
Invoke-SlopTrick -State $reduced -Trick 'jump'
Update-SlopMotionState -State $reduced -Dt (1.0 / 30.0) -ReducedMotion
Assert-True (-not $reduced.Trick -and $reduced.Phase -eq 'idle' -and $reduced.Y -eq 0.0) `
    'reduced motion cancels a trick instead of freezing it'

# Trick mood restoration (F-03/F-04): preserve original baseline across
# replacement, and don't clobber an external mood change that happened mid-trick.
$replace = New-SlopMotionState
Invoke-SlopTrick -State $replace -Trick 'dance'   # captures idle, sets success
Invoke-SlopTrick -State $replace -Trick 'jump'    # replaces dance
for ($i = 0; $i -lt 400; $i++) { Update-SlopMotionState -State $replace -Dt (1.0 / 30.0); if (-not $replace.Trick) { break } }
Assert-True ($replace.Mood -eq 'idle') "replacing a trick restores original baseline mood (mood=$($replace.Mood))"

$externalMood = New-SlopMotionState
Invoke-SlopTrick -State $externalMood -Trick 'wave'
Set-SlopMotionMood -State $externalMood -Mood 'error'
for ($i = 0; $i -lt 400; $i++) { Update-SlopMotionState -State $externalMood -Dt (1.0 / 30.0); if (-not $externalMood.Trick) { break } }
Assert-True ($externalMood.Mood -eq 'error') "external mood change during trick is preserved on completion (mood=$($externalMood.Mood))"

$thinkingRestore = New-SlopMotionState
Set-SlopMotionMood -State $thinkingRestore -Mood 'thinking'
Invoke-SlopTrick -State $thinkingRestore -Trick 'jump'
for ($i = 0; $i -lt 400; $i++) { Update-SlopMotionState -State $thinkingRestore -Dt (1.0 / 30.0); if (-not $thinkingRestore.Trick) { break } }
Assert-True ($thinkingRestore.Mood -eq 'thinking') "trick completion restores pre-trick mood (mood=$($thinkingRestore.Mood))"

# Spin should still launch its pop hop when invoked mid-ambient-action (F-05).
$spinTilt = New-SlopMotionState
$spinTilt.NextHopIn = 1000.0
$spinTilt.Phase = 'tilt'
$spinTilt.PhaseTime = 0.1
Invoke-SlopTrick -State $spinTilt -Trick 'spin'
$spinTiltHopped = $false
for ($i = 0; $i -lt 120; $i++) {
    Update-SlopMotionState -State $spinTilt -Dt (1.0 / 30.0)
    if ($spinTilt.TrickPhase -eq 'airborne' -or $spinTilt.TrickY -lt -5) { $spinTiltHopped = $true }
}
Assert-True $spinTiltHopped "spin launches its pop hop when started mid-ambient-action (phase=$($spinTilt.TrickPhase) y=$([Math]::Round($spinTilt.TrickY,1)))"

# Activity detector must keep ticking while visible springs are still settling (F-07).
$movingSpring = New-SlopMotionState
$movingSpring.NextHopIn = 1000.0
Update-SlopMotionState -State $movingSpring -Dt (1.0 / 30.0)
$movingSpring.Squash.Target = 1.2
$movingSpring.Squash.Value = 1.0
$movingSpring.Squash.Velocity = 0.5
Assert-True (Test-SlopMotionActive -State $movingSpring) 'moving squash spring keeps motion active'
$movingLean = New-SlopMotionState
$movingLean.NextHopIn = 1000.0
Update-SlopMotionState -State $movingLean -Dt (1.0 / 30.0)
$movingLean.Lean.Target = 10.0
$movingLean.Lean.Value = 0.0
$movingLean.Lean.Velocity = 0.0
Assert-True (Test-SlopMotionActive -State $movingLean) 'lean spring target mismatch keeps motion active'

# Reduced-motion cancel must leave a neutral, schedulable resting pose (F-01/F-02).
$reducedDance = New-SlopMotionState
$reducedDance.NextHopIn = 1000.0
Invoke-SlopTrick -State $reducedDance -Trick 'dance'
for ($i = 0; $i -lt 10; $i++) { Update-SlopMotionState -State $reducedDance -Dt (1.0 / 30.0) }
Update-SlopMotionState -State $reducedDance -Dt (1.0 / 30.0) -ReducedMotion
Assert-True ($reducedDance.Lean.Target -eq 0.0 -and $reducedDance.Lean.Value -eq 0.0) `
    "reduced motion cancels trick to neutral lean (target=$($reducedDance.Lean.Target) value=$($reducedDance.Lean.Value))"
Assert-True ($reducedDance.Wobble.Target -eq 0.0 -and $reducedDance.Wobble.Value -eq 0.0) `
    "reduced motion cancels trick to neutral wobble (target=$($reducedDance.Wobble.Target))"
Assert-True ($reducedDance.Squash.Target -eq 1.0 -and $reducedDance.Squash.Value -eq 1.0) `
    "reduced motion cancels trick to neutral squash (target=$($reducedDance.Squash.Target))"
Assert-True ([Math]::Abs($reducedDance.Puff.Target - 1.0) -lt 0.001 -and [Math]::Abs($reducedDance.Puff.Value - 1.0) -lt 0.001) `
    "reduced motion cancels trick to neutral puff (target=$($reducedDance.Puff.Target))"
Assert-True ($reducedDance.ShadowScale.Target -eq 1.0 -and $reducedDance.ShadowAlpha.Target -eq 0.4) `
    "reduced motion cancels trick to neutral shadow (scale=$($reducedDance.ShadowScale.Target) alpha=$($reducedDance.ShadowAlpha.Target))"
Assert-True ($reducedDance.NextHopIn -ge 1.0 -and $reducedDance.NextHopIn -le 3.0) `
    "reduced motion restores idle schedule after trick cancel (nextHopIn=$([Math]::Round($reducedDance.NextHopIn,2)))"
# After reduced motion is turned off, the pet should resume normal idle life.
for ($i = 0; $i -lt 30; $i++) { Update-SlopMotionState -State $reducedDance -Dt (1.0 / 30.0) }
Assert-True ($reducedDance.NextHopIn -lt 3.5) `
    "resuming after reduced motion keeps idle scheduler alive (nextHopIn=$([Math]::Round($reducedDance.NextHopIn,2)))"

# New trick pack: every named trick should be command-resolvable through the
# explicit slash phrase, produce visible motion, and settle back to a resting pet.
$newTricks = @('nod','no','wiggle','bow','startle','sleepy','peekaboo','celebrate','flip','stretch','squish','beckon','pop')
foreach ($name in $newTricks) {
    $rt = Resolve-SlopTrickCommand -Text "/$name"
    Assert-True ($rt -eq $name) "new trick command '$name' resolves (got '$rt')"
    $tw = Invoke-TrickWindow -Trick $name
    Assert-True (($tw.Samples | Where-Object { $_.Active }).Count -gt 0) "$name trick keeps motion active"
    Assert-True (-not $tw.State.Trick) "$name trick clears itself"
    Assert-True ($tw.State.Phase -eq 'idle') "$name trick settles to idle phase (phase=$($tw.State.Phase))"
    Assert-True ([Math]::Abs($tw.State.TrickY) -lt 1.0) "$name trick settles near origin (y=$([Math]::Round($tw.State.TrickY,2)))"
    Assert-True ([Math]::Abs($tw.State.Lean.Value) -lt 3.0) "$name trick settles lean (lean=$([Math]::Round($tw.State.Lean.Value,2)))"
    Assert-True ([Math]::Abs($tw.State.Wobble.Value) -lt 0.05) "$name trick settles wobble (wobble=$([Math]::Round($tw.State.Wobble.Value,3)))"
}
$pop = Invoke-TrickWindow -Trick 'pop'
$popFaces = @($pop.Samples | ForEach-Object { $_.Face } | Sort-Object -Unique)
Assert-True ($popFaces -contains 'burst') "/pop ends in a burst ($($popFaces -join ','))"
$aliases = @(@{Text='shake'; Trick='no'}, @{Text='yes'; Trick='nod'}, @{Text='come here'; Trick='beckon'}, @{Text='scared'; Trick='startle'}, @{Text='sleep'; Trick='sleepy'}, @{Text='yay'; Trick='celebrate'})
foreach ($a in $aliases) {
    $rt = Resolve-SlopTrickCommand -Text "/$($a.Text)"
    Assert-True ($rt -eq $a.Trick) "alias '/$($a.Text)' resolves to $($a.Trick) (got '$rt')"
}

# Kept spectacle tricks: resolve, animate, move the orb field, settle.
$choreographed = @('heartbeat','saturn','tornado','rosette','lotus','weave','bloom','comet','strobe','cascade')
foreach ($name in $choreographed) {
    $rt = Resolve-SlopTrickCommand -Text "/$name"
    Assert-True ($rt -eq $name) "choreographed trick '$name' resolves (got '$rt')"
    Assert-True ((Resolve-SlopTrickCommand -Text "/trick $name") -eq $name) "choreographed trick '/trick $name' resolves"
    $tw = Invoke-TrickWindow -Trick $name
    Assert-True (-not $tw.State.Trick) "$name trick clears itself"
    Assert-True ($tw.State.Phase -eq 'idle') "$name trick settles to idle phase (phase=$($tw.State.Phase))"
    $faces = @($tw.Samples | ForEach-Object { $_.Face } | Sort-Object -Unique)
    Assert-True ($faces.Count -ge 2) "$name trick moves the orbs through $($faces.Count) patterns ($($faces -join ','))"
    if ($name -in @('tornado', 'comet')) {
        $minY = ($tw.Samples | Measure-Object -Property TrickY -Minimum).Minimum
        Assert-True ($minY -lt -20.0) "$name trick actually leaves the ground (minY=$([Math]::Round($minY,1)))"
    }
}

# Body amplitude gain: one knob at the draw call raises every authored
# amplitude by the same factor, so rest poses stay fixed and the springs,
# holds and durations are untouched.
Assert-True ($script:SlopBodyAmplitudeGain -eq 1.4) 'body amplitude gain is the +40% pass'
Assert-True ([Math]::Abs((Get-SlopBodyAmplitude -Value 1.0 -Rest 1.0) - 1.0) -lt 1e-9) 'rest pose is a fixed point of the gain'
Assert-True ([Math]::Abs((Get-SlopBodyAmplitude -Value 0.85 -Rest 1.0) - 0.79) -lt 1e-9) 'scale amplitude widens its deviation from rest'
Assert-True ([Math]::Abs((Get-SlopBodyAmplitude -Value 10.0) - 14.0) -lt 1e-9) 'lean amplitude scales from zero'

# A trick is foreground: invoking it mid-ambient-action must still hop.
$midAmbient = New-SlopMotionState
$midAmbient.Phase = 'wander'
$midAmbient.PhaseTime = 0.0
Invoke-SlopTrick -State $midAmbient -Trick 'startle'
$midMinY = 0.0
for ($i = 0; $i -lt 150; $i++) {
    Update-SlopMotionState -State $midAmbient -Dt (1.0 / 30.0)
    if ($midAmbient.TrickY -lt $midMinY) { $midMinY = $midAmbient.TrickY }
    if (-not $midAmbient.Trick) { break }
}
Assert-True ($midMinY -lt -20.0) "a trick invoked mid-wander still hops (minY=$([Math]::Round($midMinY,1)))"

# Distinct hop shapes: dance keeps bouncing, tornado launches once.
function Get-HopEpisodes($Samples) {
    $n = 0; $was = $false
    foreach ($s in $Samples) { $is = ($s.TrickY -lt -5.0); if ($is -and -not $was) { $n++ }; $was = $is }
    return $n
}
$dn = Invoke-TrickWindow -Trick 'dance'
$tr = Invoke-TrickWindow -Trick 'tornado'
Assert-True ((Get-HopEpisodes $dn.Samples) -ge 2) "dance repeats its hops ($(Get-HopEpisodes $dn.Samples) episodes)"
Assert-True ((Get-HopEpisodes $tr.Samples) -eq 1) "tornado launches once ($(Get-HopEpisodes $tr.Samples) episodes)"

# Every opening orb phase must outlast the ~0.7 s crossfade, and phases increase.
foreach ($name in $script:SlopTrickOrbPhases.Keys) {
    $phases = @($script:SlopTrickOrbPhases[$name])
    Assert-True ($phases[0].Until -ge 0.75) "$name opening orb phase outlasts the crossfade (Until=$($phases[0].Until))"
    for ($p = 1; $p -lt $phases.Count; $p++) {
        Assert-True ($phases[$p].Until -gt $phases[$p - 1].Until) "$name orb phases increase"
    }
}

# /feel walks its orb sequence and hands the face back when it finishes.
$feelState = New-SlopMotionState
$feelState.NextHopIn = 1000.0
$feelState.Feel = 'happy'
$feelState.FeelTime = 0.0
$feelFaces = @()
for ($i = 0; $i -lt 600; $i++) {
    Update-SlopMotionState -State $feelState -Dt (1.0 / 30.0)
    $feelFaces += [string]$feelState.FaceExpression
    if (-not $feelState.Feel) { break }
}
Assert-True (@($feelFaces | Sort-Object -Unique).Count -ge 2) "feel moves through its orb sequence ($(@($feelFaces | Sort-Object -Unique) -join ','))"
Assert-True ($null -eq $feelState.Feel -and $feelState.FaceExpression -eq 'scattered') 'feel clears back to the resting face'

# E2: a trick starts from a clean hop timeline, never inheriting a mid-air pose.
$midAir = New-SlopMotionState
$midAir.Phase = 'airborne'
$midAir.PhaseTime = 0.2
$midAir.Y = -50.0
$midAir.VY = -120.0
Invoke-SlopTrick -State $midAir -Trick 'heartbeat'
Assert-True ($midAir.Phase -eq 'idle' -and $midAir.Y -eq 0.0 -and $midAir.VY -eq 0.0) `
    "a trick invoked mid-hop starts from a clean timeline (phase=$($midAir.Phase) y=$($midAir.Y) vy=$($midAir.VY))"

# Render arbitration: the running trick owns the vertical position.
$renderState = New-SlopMotionState
$renderState.Y = -30.0
$renderState.TrickY = -70.0
$renderState.Trick = 'jump'
Assert-True ((Get-SlopRenderY -State $renderState) -eq -70.0) 'renderer uses the trick timeline during a trick'
$renderState.Trick = $null
Assert-True ((Get-SlopRenderY -State $renderState) -eq -30.0) 'renderer uses the ambient timeline otherwise'

# Every hop lands before its trick ends (no mid-air snap).
foreach ($name in @('dance','celebrate','peekaboo','tornado')) {
    $hopState = New-SlopMotionState
    $hopState.NextHopIn = 1000.0
    Invoke-SlopTrick -State $hopState -Trick $name
    $prevPhase = ''; $lastY = 0.0
    for ($i = 0; $i -lt 1500 -and $hopState.Trick; $i++) {
        $prevPhase = $hopState.TrickPhase
        $lastY = $hopState.TrickY
        Update-SlopMotionState -State $hopState -Dt (1.0 / 120.0)
        $hopState.NextHopIn = 1000.0
    }
    Assert-True ($prevPhase -notin @('airborne','anticipate')) "$name does not end mid-air (last phase=$prevPhase)"
    Assert-True ([Math]::Abs($lastY) -lt 2.0) "$name is grounded on its last trick frame (y=$([Math]::Round($lastY,1)))"
}

# Landing impact hands the springs back neutral.
$landState = New-SlopMotionState
$landState.NextHopIn = 1000.0
Invoke-SlopTrick -State $landState -Trick 'tornado'
$sawLanding = $false
$sawAir = $false
for ($i = 0; $i -lt 900 -and $landState.Trick; $i++) {
    Update-SlopMotionState -State $landState -Dt (1.0 / 120.0)
    $landState.NextHopIn = 1000.0
    if ($landState.TrickPhase -eq 'airborne') { $sawAir = $true }
    if ($sawAir -and $landState.TrickPhase -eq 'idle' -and $landState.Trick) {
        $sawLanding = $true
        Assert-True ($landState.Wobble.Target -eq 0.0 -and $landState.ShadowScale.Target -eq 1.0) 'landing resets the impact targets'
        break
    }
}
Assert-True $sawLanding 'tornado spends time landed before it ends'

# A feel's hop latch is re-armed by the feel itself.
$feelHopState = New-SlopMotionState
$feelHopState.NextHopIn = 1000.0
for ($round = 1; $round -le 2; $round++) {
    Invoke-SlopFeel -State $feelHopState -Name 'excited'
    for ($i = 0; $i -lt 300 -and $feelHopState.Feel; $i++) {
        Update-SlopMotionState -State $feelHopState -Dt (1.0 / 30.0)
        $feelHopState.NextHopIn = 1000.0
    }
}
Assert-True ($feelHopState.HopCount -ge 2) "a feel can hop twice in a row (hops=$($feelHopState.HopCount))"

# Reduced motion cancels a feel instead of freezing it.
$reducedFeel = New-SlopMotionState
$reducedFeel.Feel = 'happy'
$reducedFeel.FeelTime = 0.0
Update-SlopMotionState -State $reducedFeel -Dt (1.0 / 30.0) -ReducedMotion
Assert-True ($null -eq $reducedFeel.Feel -and $reducedFeel.FaceExpression -eq 'scattered') 'reduced motion cancels a feel'

# The ambient hop machine stays parked during a trick.
$gateState = New-SlopMotionState
Invoke-SlopTrick -State $gateState -Trick 'heartbeat'
$gateState.NextHopIn = 0.0
for ($i = 0; $i -lt 30; $i++) { Update-SlopMotionState -State $gateState -Dt (1.0 / 30.0) }
Assert-True ($gateState.Phase -eq 'idle' -and $gateState.Y -eq 0.0) 'ambient hop machine stays idle during a trick'
Set-SlopTargetShape -State $gateState -Shape 'triangle'
Assert-True ($gateState.NextHopIn -ne -1.0) 'a shape change does not queue an ambient hop during a trick'

# E3: during a trick, the orb table is the only face owner.
$motionSrc = Get-Content (Join-Path $PSScriptRoot '..' 'src' 'Slop.Motion.ps1') -Raw
$trickFn = [regex]::Match($motionSrc, 'function Update-SlopTrickState[\s\S]*?(?=\r?\nfunction )').Value
$startFn = [regex]::Match($motionSrc, 'function Invoke-SlopTrick[\s\S]*?(?=\r?\nfunction )').Value
foreach ($fnText in @($trickFn, $startFn)) {
    $offenders = @([regex]::Matches($fnText, '(?m)^[ \t]*\$State\.FaceExpression[ \t]*=[ \t]*(.+)$') | Where-Object {
        $value = $_.Groups[1].Value.Trim()
        $value -ne "'scattered'" -and $value -notmatch '^\[string\]\$orbStep'
    })
    Assert-True ($offenders.Count -eq 0) "no dead face writes in the trick path (found $($offenders.Count))"
}

# Slow-character tricks keep a halved orb speed; everyone else runs full.
foreach ($name in @('sleepy', 'heartbeat')) {
    Assert-True ((Get-SlopTrickFaceSpeedScale -Trick $name) -eq 0.5) "$name keeps a slower orb character"
}
Assert-True ((Get-SlopTrickFaceSpeedScale -Trick 'tornado') -eq 1.0) 'other tricks run their orbs at full speed'

# Every terminal rosette phase must have time to finish drawing (0.75 s).
$durationMap = $script:SlopTrickDurations
foreach ($name in $script:SlopTrickOrbPhases.Keys) {
    $phases = @($script:SlopTrickOrbPhases[$name])
    $last = $phases[$phases.Count - 1]
    if ($last.Pattern -notlike 'spiro-*') { continue }
    $start = if ($phases.Count -ge 2) { [double]$phases[$phases.Count - 2].Until } else { 0.0 }
    $available = $durationMap[$name] - $start
    Assert-True ($available -ge $script:FaceDrawSeconds) "$name's final rosette finishes drawing ($([Math]::Round($available,2))s >= $($script:FaceDrawSeconds)s)"
}

# Reduced motion ends an ambient action instead of freezing it forever.
$reducedAmbient = New-SlopMotionState
$reducedAmbient.Phase = 'wander'
$reducedAmbient.PhaseTime = 0.0
Update-SlopMotionState -State $reducedAmbient -Dt (1.0 / 30.0) -ReducedMotion
Assert-True ($reducedAmbient.Phase -eq 'idle') 'reduced motion snaps an ambient phase to idle'

# Retired duplicates must be gone from the catalog and the machine.
Assert-True ($null -eq (Resolve-SlopTrickCommand -Text '/dizzy')) 'retired /dizzy no longer resolves'
Assert-True ($null -eq (Resolve-SlopTrickCommand -Text '/excited')) 'retired /excited no longer resolves'
$retiredThrew = $false
try { Invoke-SlopTrick -State (New-SlopMotionState) -Trick 'dizzy' } catch { $retiredThrew = $true }
Assert-True $retiredThrew 'retired /dizzy is rejected by the trick machine'

# Every surviving trick was retrofitted with orb phases, all from the face catalog.
foreach ($name in @('jump','dance','spin','wave','nod','no','wiggle','bow','startle','sleepy','peekaboo','celebrate','flip','stretch','squish','beckon','pop')) {
    $faces = @(0..30 | ForEach-Object { (Get-SlopTrickFacePattern -Trick $name -T ($_ * 0.1)).Pattern } | Where-Object { $_ } | Sort-Object -Unique)
    # /no is deliberately one sustained X, so it only needs one pattern.
    $minPatterns = if ($name -eq 'no') { 1 } else { 2 }
    Assert-True ($faces.Count -ge $minPatterns) "existing trick $name was retrofitted with orb phases ($($faces -join ','))"
}
Assert-True ((Get-SlopTrickFacePattern -Trick 'no' -T 0.5).Pattern -eq 'x') '/no forms an X with its orbs'
Assert-True ($null -eq (Get-SlopTrickFacePattern -Trick 'not-a-trick' -T 0.5)) 'unknown trick has no orb phase'

# Trick command resolution: only the explicit slash phrase performs a trick.
# Bare words and ordinary prose must reach the model, including words that are
# also trick names ("no", "yes", "sleep").
$cases = @(
    @{ Text = '/jump'; Trick = 'jump' }
    @{ Text = '/trick jump'; Trick = 'jump' }
    @{ Text = '/DANCE'; Trick = 'dance' }
    @{ Text = '/nod'; Trick = 'nod' }
    @{ Text = '/celebrate'; Trick = 'celebrate' }
    @{ Text = '/bow'; Trick = 'bow' }
    @{ Text = '/pop'; Trick = 'pop' }
    @{ Text = '/dance please'; Trick = $null }
    @{ Text = 'dance'; Trick = $null }
    @{ Text = 'no'; Trick = $null }
    @{ Text = 'yes'; Trick = $null }
    @{ Text = 'sleep'; Trick = $null }
    @{ Text = '/unknown'; Trick = $null }
    @{ Text = 'why did the build jump to 3.0?'; Trick = $null }
    @{ Text = 'jump to line 20'; Trick = $null }
    @{ Text = 'explain the wave function'; Trick = $null }
    @{ Text = 'list folders in my downloads folder'; Trick = $null }
)
foreach ($case in $cases) {
    $got = Resolve-SlopTrickCommand -Text $case.Text
    $label = if ($case.Trick) { $case.Trick } else { 'none' }
    Assert-True ($got -eq $case.Trick) "trick command '$($case.Text)' resolves to $label (got '$got')"
}

$st = New-SlopMotionState
Set-SlopSignalEvent -State $st -Id 'req:1' -Kind 'error' -Sticky
Assert-True ((Get-SlopSignal -State $st).Kind -eq 'error') 'sticky error is active'
Assert-True (Confirm-SlopProblem -State $st) 'acknowledgement reports it cleared a problem'
Assert-True ((Get-SlopSignal -State $st).Kind -ne 'error') 'sticky error clears on acknowledgement'
Assert-True (-not (Confirm-SlopProblem -State $st)) 'second acknowledgement is a no-op'

Describe 'Slop motion math' {
    foreach ($check in $script:SlopChecks) {
        $name = $check.Name
        $sb = { $check.Passed | Should -BeTrue }.GetNewClosure()
        It $name $sb
    }
}

