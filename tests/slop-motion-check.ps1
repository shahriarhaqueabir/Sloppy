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
Assert-True ($m.Open.Target -eq 0.0) 'closed target returns the body to the pea'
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
Assert-Signal 'idle' 'square' 'chat-open changes shape only'
Set-SlopBaseCondition -State $m -Streaming $true -ChatOpen $true -Stalled $false
Assert-Signal 'working' 'triangle' 'streaming outranks chat-open'
Set-SlopBaseCondition -State $m -Streaming $true -ChatOpen $false -Stalled $true
Assert-Signal 'thinking' 'rect' 'stalled signals attention in amber'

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

# 11. command-driven tricks
# A trick is a bounded performance: it must be visible (the idle phase keeps
# rewriting Lean/Face every frame, so any trick that only sets targets once is
# erased on the next frame) and it must settle back to a plain idle pet.
function Invoke-TrickWindow {
    param([string]$Trick, [double]$Seconds = 3.0, [double]$Dt = 1.0 / 30.0)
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
            Wobble = $t.Wobble.Value; Face = $t.FaceExpression; Mood = $t.Mood
            Active = (Test-SlopMotionActive -State $t)
        })
    }
    return @{ State = $t; Samples = $samples; Cleared = $cleared }
}

$jump = Invoke-TrickWindow -Trick 'jump'
Assert-True (($jump.Samples | Where-Object { $_.Phase -eq 'airborne' }).Count -gt 0) 'jump trick leaves the ground'
$jumpPeak = ($jump.Samples | Measure-Object -Property Y -Minimum).Minimum
Assert-True ($jumpPeak -lt -60.0) "jump trick gives a dramatic lift (min y=$([Math]::Round($jumpPeak,1)))"
Assert-True (($jump.Samples | Where-Object { $_.Active }).Count -gt 0) 'jump trick keeps the motion timer hot'
$jumpIdle = ($jump.Samples | Where-Object { $_.Phase -eq 'idle' } | Select-Object -First 1)
Assert-True ($null -ne $jumpIdle -and $jumpIdle.T -lt 2.5) 'jump trick lands and releases idle'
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
    if ($spinTilt.Phase -eq 'airborne' -or $spinTilt.Y -lt -5) { $spinTiltHopped = $true }
}
Assert-True $spinTiltHopped "spin launches its pop hop when started mid-ambient-action (phase=$($spinTilt.Phase) y=$([Math]::Round($spinTilt.Y,1)))"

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
$newTricks = @('nod','no','wiggle','bow','startle','sleepy','peekaboo','celebrate','flip','stretch','squish','beckon')
foreach ($name in $newTricks) {
    $rt = Resolve-SlopTrickCommand -Text "/$name"
    Assert-True ($rt -eq $name) "new trick command '$name' resolves (got '$rt')"
    $tw = Invoke-TrickWindow -Trick $name
    Assert-True (($tw.Samples | Where-Object { $_.Active }).Count -gt 0) "$name trick keeps motion active"
    Assert-True (-not $tw.State.Trick) "$name trick clears itself"
    Assert-True ($tw.State.Phase -eq 'idle') "$name trick settles to idle phase (phase=$($tw.State.Phase))"
    Assert-True ([Math]::Abs($tw.State.Y) -lt 1.0) "$name trick settles near origin (y=$([Math]::Round($tw.State.Y,2)))"
    Assert-True ([Math]::Abs($tw.State.Lean.Value) -lt 3.0) "$name trick settles lean (lean=$([Math]::Round($tw.State.Lean.Value,2)))"
    Assert-True ([Math]::Abs($tw.State.Wobble.Value) -lt 0.05) "$name trick settles wobble (wobble=$([Math]::Round($tw.State.Wobble.Value,3)))"
}
$aliases = @(@{Text='shake'; Trick='no'}, @{Text='yes'; Trick='nod'}, @{Text='come here'; Trick='beckon'}, @{Text='scared'; Trick='startle'}, @{Text='sleep'; Trick='sleepy'}, @{Text='yay'; Trick='celebrate'})
foreach ($a in $aliases) {
    $rt = Resolve-SlopTrickCommand -Text "/$($a.Text)"
    Assert-True ($rt -eq $a.Trick) "alias '/$($a.Text)' resolves to $($a.Trick) (got '$rt')"
}

# Ten choreographed tricks: resolve, animate, move the orb field, settle.
$choreographed = @('supernova','black-hole','heartbeat','saturn','fireworks','jellyfish','constellation','tornado','peekaboo-storm','meteor-shower')
foreach ($name in $choreographed) {
    $rt = Resolve-SlopTrickCommand -Text "/$name"
    Assert-True ($rt -eq $name) "choreographed trick '$name' resolves (got '$rt')"
    Assert-True ((Resolve-SlopTrickCommand -Text "/trick $name") -eq $name) "choreographed trick '/trick $name' resolves"
    $tw = Invoke-TrickWindow -Trick $name -Seconds 6.0
    Assert-True (-not $tw.State.Trick) "$name trick clears itself"
    Assert-True ($tw.State.Phase -eq 'idle') "$name trick settles to idle phase (phase=$($tw.State.Phase))"
    $faces = @($tw.Samples | ForEach-Object { $_.Face } | Sort-Object -Unique)
    Assert-True ($faces.Count -ge 2) "$name trick moves the orbs through $($faces.Count) patterns ($($faces -join ','))"
    if ($name -in @('supernova','black-hole','fireworks','jellyfish','tornado','peekaboo-storm','meteor-shower')) {
        $minY = ($tw.Samples | Measure-Object -Property Y -Minimum).Minimum
        Assert-True ($minY -lt -20.0) "$name trick actually leaves the ground (minY=$([Math]::Round($minY,1)))"
    }
}

# A trick is foreground: invoking it mid-ambient-action must still hop.
$midAmbient = New-SlopMotionState
$midAmbient.Phase = 'wander'
$midAmbient.PhaseTime = 0.0
Invoke-SlopTrick -State $midAmbient -Trick 'startle'
$midMinY = 0.0
for ($i = 0; $i -lt 150; $i++) {
    Update-SlopMotionState -State $midAmbient -Dt (1.0 / 30.0)
    if ($midAmbient.Y -lt $midMinY) { $midMinY = $midAmbient.Y }
    if (-not $midAmbient.Trick) { break }
}
Assert-True ($midMinY -lt -20.0) "a trick invoked mid-wander still hops (minY=$([Math]::Round($midMinY,1)))"

# Distinct hop shapes: fireworks repeats, meteor-shower launches once and dodges.
function Get-HopEpisodes($Samples) {
    $n = 0; $was = $false
    foreach ($s in $Samples) { $is = ($s.Y -lt -5.0); if ($is -and -not $was) { $n++ }; $was = $is }
    return $n
}
$fw = Invoke-TrickWindow -Trick 'fireworks' -Seconds 6.0
$mt = Invoke-TrickWindow -Trick 'meteor-shower' -Seconds 6.0
Assert-True ((Get-HopEpisodes $fw.Samples) -ge 2) "fireworks repeats its hops ($(Get-HopEpisodes $fw.Samples) episodes)"
Assert-True ((Get-HopEpisodes $mt.Samples) -eq 1) "meteor-shower launches once then dodges ($(Get-HopEpisodes $mt.Samples) episodes)"

# Every opening orb phase must outlast the ~0.7 s crossfade, and phases increase.
foreach ($name in $script:SlopTrickOrbPhases.Keys) {
    $phases = @($script:SlopTrickOrbPhases[$name])
    Assert-True ($phases[0].Until -ge 0.75) "$name opening orb phase outlasts the crossfade (Until=$($phases[0].Until))"
    for ($p = 1; $p -lt $phases.Count; $p++) {
        Assert-True ($phases[$p].Until -gt $phases[$p - 1].Until) "$name orb phases increase"
    }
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
foreach ($name in @('jump','dance','spin','wave','nod','no','wiggle','bow','startle','sleepy','peekaboo','celebrate','flip','stretch','squish','beckon')) {
    $faces = @(0..30 | ForEach-Object { (Get-SlopTrickFacePattern -Trick $name -T ($_ * 0.1)).Pattern } | Where-Object { $_ } | Sort-Object -Unique)
    Assert-True ($faces.Count -ge 2) "existing trick $name was retrofitted with orb phases ($($faces -join ','))"
}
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

Describe 'Slop motion math' {
    foreach ($check in $script:SlopChecks) {
        $name = $check.Name
        $sb = { $check.Passed | Should -BeTrue }.GetNewClosure()
        It $name $sb
    }
}

