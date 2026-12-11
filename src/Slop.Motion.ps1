# S.L.O.P. motion math. Pure math only - no WPF types, safe to dot-source headlessly.
$ErrorActionPreference = 'Stop'

if (-not ('SlopSpring' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
public sealed class SlopSpring
{
    public double Value;
    public double Velocity;
    public double Target;
    public double Stiffness = 160.0;
    public double Damping = 20.0;

    public SlopSpring() { }
    public SlopSpring(double value) { Value = value; Target = value; }

    public void Step(double dt)
    {
        double accel = (Target - Value) * Stiffness - Velocity * Damping;
        Velocity += accel * dt;
        Value += Velocity * dt;
    }

    public void Snap(double value)
    {
        Value = value;
        Target = value;
        Velocity = 0.0;
    }
}
'@
}

$SlopColors = @{
    idle     = '#3B82F6'
    thinking = '#F59E0B'
    working  = '#22C55E'
    success  = '#22C55E'
    error    = '#EF4444'
}
$SlopShapeIndex = @{ circle = 0; square = 1; triangle = 2; rect = 3 }

function New-SlopSpring {
    param(
        [double]$Value = 0.0,
        [double]$Stiffness = 160.0,
        [double]$Damping = 20.0
    )
    $s = [SlopSpring]::new()
    $s.Snap($Value)
    $s.Stiffness = $Stiffness
    $s.Damping = $Damping
    return $s
}

function Step-SlopSpring {
    param(
        [Parameter(Mandatory)][SlopSpring]$Spring,
        [Parameter(Mandatory)][double]$Dt
    )
    $Spring.Step($Dt)
    return $Spring.Value
}

# Tricks that use the hop phase machine (anticipate -> airborne -> land).
$script:SlopJumpTricks = @('jump', 'flip', 'supernova')
$script:SlopHopTricks = @(
    'jump', 'dance', 'spin', 'celebrate', 'startle', 'peekaboo', 'flip',
    'supernova', 'fireworks', 'peekaboo-storm', 'meteor-shower',
    'jellyfish', 'tornado', 'black-hole'
)

function New-SlopMotionState {
    return @{
        Squash      = New-SlopSpring 1.0 150 18   # ScaleY; ScaleX is its inverse
        Lean        = New-SlopSpring 0.0 90 14    # degrees
        Puff        = New-SlopSpring 1.0 120 16   # breathing / success pulse
        Wobble      = New-SlopSpring 0.0 210 12   # landing jelly
        ShadowScale = New-SlopSpring 1.0 160 18
        ShadowAlpha = New-SlopSpring 0.40 140 18
        FrameScale  = New-SlopSpring 1.0 190 19
        FrameAlpha  = New-SlopSpring 0.0 260 28
        Open        = New-SlopSpring 0.0 150 19   # 0 = compact pea, 1 = expanded body
        OpenPulse   = New-SlopSpring 0.0 200 16   # streaming / success body pulse
        MoodPulse   = New-SlopSpring 0.0 170 13
        Weights     = @(
            New-SlopSpring 1.0 110 17
            New-SlopSpring 0.0 110 17
            New-SlopSpring 0.0 110 17
            New-SlopSpring 0.0 110 17
        )
        Phase       = 'idle'   # idle | anticipate | airborne | land
        PhaseTime   = 0.0
        NextHopIn   = 1.6
        Y           = 0.0
        VY          = 0.0
        HopCount    = 0
        WanderDx    = 0.0
        FaceExpression = 'scattered'
        TargetShape = 0
        Mood        = 'idle'
        Trick       = $null   # active command-driven performance, see Invoke-SlopTrick
        TrickTime   = 0.0
        TrickMood   = $null   # mood to restore when the trick ends
        TrickHopFired = $false
        TrickHopCount = 0
        FaceSpeed   = 1.0
        Signal      = @{
            Color          = 'idle'
            Shape          = 'circle'
            BaseState      = 'idle'
            Streaming      = $false
            ChatOpen       = $false
            Stalled        = $false
            Events         = @{}
            HoldRemaining  = 0.0
            State          = 'idle'
            Status         = 'Ready'
            Source         = 'baseline'
            Priority       = 7
            AppliedColor   = 'idle'
            AppliedShape   = 'circle'
            AppliedState   = 'idle'
            AppliedStatus  = 'Ready'
        }
    }
}

function Set-SlopMotionMood {
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [ValidateSet('idle','thinking','success','error')][string]$Mood
    )
    $State.Mood = $Mood
    if ($Mood -in @('success','error')) {
        $State.MoodPulse.Value = 1.0
        $State.MoodPulse.Velocity = 0.0
        $State.MoodPulse.Target = 0.0
    }
    else {
        $State.MoodPulse.Snap(0.0)
    }
}

function Set-SlopFrameTarget {
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [ValidateSet('open','closed')][string]$Target
    )
    if ($Target -eq 'open') {
        $State.FrameAlpha.Target = 1.0
        $State.FrameScale.Target = 1.0
        $State.Open.Target = 1.0
    }
    else {
        $State.FrameAlpha.Target = 0.0
        $State.FrameScale.Target = 0.94
        $State.Open.Target = 0.0
    }
}

function Set-SlopBaseCondition {
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [Parameter(Mandatory)][bool]$Streaming,
        [Parameter(Mandatory)][bool]$ChatOpen,
        [Parameter(Mandatory)][bool]$Stalled
    )
    $sig = $State.Signal
    $sig.Streaming = $Streaming
    $sig.ChatOpen = $ChatOpen
    $sig.Stalled = $Stalled
    $sig.BaseState = if ($Streaming) { 'working' } elseif ($ChatOpen) { 'chat-open' } else { 'idle' }
}

function Clear-SlopSignal {
    param([Parameter(Mandatory)][hashtable]$State)
    $sig = $State.Signal
    $sig.Events.Clear()
    $sig.HoldRemaining = 0.0
    $null = Get-SlopSignal -State $State
}

function Clear-SlopSignalEvent {
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [Parameter(Mandatory)][string]$Id
    )
    $removed = $State.Signal.Events.Remove($Id)
    $null = Get-SlopSignal -State $State
    return $removed
}

function Clear-SlopSignalEvents {
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [Parameter(Mandatory)][string]$Prefix
    )
    foreach ($id in @($State.Signal.Events.Keys)) {
        if ($id.StartsWith($Prefix, [StringComparison]::OrdinalIgnoreCase)) {
            $State.Signal.Events.Remove($id) | Out-Null
        }
    }
    $null = Get-SlopSignal -State $State
}

function Set-SlopSignalEvent {
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [Parameter(Mandatory)][string]$Id,
        [Parameter(Mandatory)]
        [ValidateSet('approval','critical','stalled','warning','thinking','working','tool','success','error','cancelled','idle')]
        [string]$Kind,
        [string]$Status = '',
        [double]$DurationSeconds = 0.0,
        [switch]$Sticky,
        [switch]$Transient
    )

    $definition = switch ($Kind) {
        'approval'  { @{ Color = 'thinking'; Shape = 'rect'; Priority = 0; Sticky = $true; DefaultDuration = 0.0 } }
        'critical'  { @{ Color = 'error'; Shape = 'rect'; Priority = 1; Sticky = $true; DefaultDuration = 0.0 } }
        'stalled'   { @{ Color = 'thinking'; Shape = 'rect'; Priority = 2; Sticky = $true; DefaultDuration = 0.0 } }
        'warning'   { @{ Color = 'thinking'; Shape = 'rect'; Priority = 3; Sticky = $false; DefaultDuration = 6.0 } }
        'thinking'  { @{ Color = 'thinking'; Shape = 'circle'; Priority = 4; Sticky = $false; DefaultDuration = 0.0 } }
        'working'   { @{ Color = 'working'; Shape = 'triangle'; Priority = 4; Sticky = $false; DefaultDuration = 0.0 } }
        'tool'      { @{ Color = 'working'; Shape = 'triangle'; Priority = 4; Sticky = $false; DefaultDuration = 0.0 } }
        'success'   { @{ Color = 'success'; Shape = 'square'; Priority = 1; Sticky = $false; DefaultDuration = 1.5 } }
        'error'     { @{ Color = 'error'; Shape = 'rect'; Priority = 1; Sticky = $false; DefaultDuration = 2.0 } }
        'cancelled' { @{ Color = 'idle'; Shape = 'circle'; Priority = 6; Sticky = $false; DefaultDuration = 1.5 } }
        'idle'      { @{ Color = 'idle'; Shape = 'circle'; Priority = 7; Sticky = $false; DefaultDuration = 0.0 } }
    }

    $isSticky = if ($Transient) { $false } else { $Sticky.IsPresent -or $definition.Sticky }
    $duration = if ($DurationSeconds -gt 0) { $DurationSeconds } else { $definition.DefaultDuration }
    $remainingSeconds = $null
    if (-not $isSticky -and $duration -gt 0) { $remainingSeconds = $duration }
    $sig = $State.Signal
    $sig.Events[$Id] = @{
        Id = $Id
        Kind = $Kind
        Color = $definition.Color
        Shape = $definition.Shape
        Priority = $definition.Priority
        Status = if ($Status) { $Status } else { $Kind }
        Sticky = $isSticky
        RemainingSeconds = $remainingSeconds
        CreatedAt = [DateTime]::UtcNow
    }
    $null = Get-SlopSignal -State $State
}

function Set-SlopSignal {
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [ValidateSet('idle','thinking','working','success','error')][string]$Color,
        [ValidateSet('circle','square','triangle','rect')][string]$Shape,
        [double]$HoldSeconds = 0.0
    )
    $kind = switch ($Color) {
        'thinking' { 'thinking' }
        'working'  { 'working' }
        'success'  { 'success' }
        'error'    { 'error' }
        'idle'     { 'idle' }
    }
    # Compatibility adapter for existing call sites. New callers should use
    # Set-SlopSignalEvent so the event has an explicit identity and lifetime.
    $id = "legacy:$kind"
    Set-SlopSignalEvent -State $State -Id $id `
        -Kind $kind -Status $kind -DurationSeconds $HoldSeconds `
        -Sticky:($HoldSeconds -le 0) -Transient:($HoldSeconds -gt 0)
    $State.Signal.Events[$id].Color = $Color
    $State.Signal.Events[$id].Shape = $Shape
    $null = Get-SlopSignal -State $State
}

function Get-SlopSignal {
    param([Parameter(Mandatory)][hashtable]$State)
    $sig = $State.Signal

    $base = switch ($sig.BaseState) {
        'working' {
            if ($sig.Stalled) {
                @{ Id = 'base:stalled'; Kind = 'stalled'; Color = 'thinking'; Shape = 'rect'; Priority = 2; Status = 'No response yet'; Source = 'request'; CreatedAt = [DateTime]::MinValue }
            } else {
                @{ Id = 'base:working'; Kind = 'working'; Color = 'working'; Shape = 'triangle'; Priority = 4; Status = 'Working'; Source = 'request'; CreatedAt = [DateTime]::MinValue }
            }
        }
        'chat-open' { @{ Id = 'base:chat-open'; Kind = 'chat-open'; Color = 'idle'; Shape = 'square'; Priority = 7; Status = 'Chat open'; Source = 'baseline'; CreatedAt = [DateTime]::MinValue } }
        default     { @{ Id = 'base:idle'; Kind = 'idle'; Color = 'idle'; Shape = 'circle'; Priority = 7; Status = 'Ready'; Source = 'baseline'; CreatedAt = [DateTime]::MinValue } }
    }

    $winner = $base
    foreach ($event in $sig.Events.Values) {
        if (-not $event.Sticky -and $event.RemainingSeconds -le 0) { continue }
        if ($event.Priority -lt $winner.Priority -or
            ($event.Priority -eq $winner.Priority -and $event.CreatedAt -gt $winner.CreatedAt)) {
            $winner = $event
        }
    }
    $remaining = 0.0
    foreach ($event in $sig.Events.Values) {
        if (-not $event.Sticky -and $event.RemainingSeconds -gt 0) {
            $remaining = [Math]::Max($remaining, $event.RemainingSeconds)
        }
    }
    $sig.HoldRemaining = $remaining
    $sig.State = $winner.Kind
    $sig.Color = $winner.Color
    $sig.Shape = $winner.Shape
    $sig.Status = $winner.Status
    $sig.Source = if ($winner.ContainsKey('Source')) { $winner.Source } else { 'event' }
    $sig.Priority = $winner.Priority
    return @{
        Id = $winner.Id; Kind = $winner.Kind; Color = $winner.Color; Shape = $winner.Shape
        Priority = $winner.Priority; Status = $winner.Status; Source = $sig.Source
    }
}

function Update-SlopSignal {
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [Parameter(Mandatory)][double]$Dt
    )
    $sig = $State.Signal
    foreach ($id in @($sig.Events.Keys)) {
        $event = $sig.Events[$id]
        if (-not $event.Sticky) {
            $event.RemainingSeconds -= $Dt
        }
        if (-not $event.Sticky -and $event.RemainingSeconds -le 0) {
            $sig.Events.Remove($id) | Out-Null
        }
    }
    $null = Get-SlopSignal -State $State
}

function Set-SlopTargetShape {
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [ValidateSet('circle','square','triangle','rect')][string]$Shape
    )
    $idx = $SlopShapeIndex[$Shape]
    if ($State.TargetShape -eq $idx) { return }
    $State.TargetShape = $idx
    for ($i = 0; $i -lt 4; $i++) {
        $State.Weights[$i].Target = if ($i -eq $idx) { 1.0 } else { 0.0 }
    }
    if ($State.Phase -eq 'idle') { $State.NextHopIn = -1.0 }
}

function Sync-SlopSignal {
    param([Parameter(Mandatory)][hashtable]$State)
    $sig = $State.Signal
    $effective = Get-SlopSignal -State $State
    if ($sig.AppliedColor -eq $effective.Color -and $sig.AppliedShape -eq $effective.Shape -and
        $sig.AppliedState -eq $effective.Kind -and $sig.AppliedStatus -eq $effective.Status) {
        return $null
    }
    $sig.AppliedColor = $effective.Color
    $sig.AppliedShape = $effective.Shape
    $sig.AppliedState = $effective.Kind
    $sig.AppliedStatus = $effective.Status
    Set-SlopTargetShape -State $State -Shape $effective.Shape
    return $effective
}

function Get-SlopIdleAction {
    param([Parameter(Mandatory)][double]$NextHopIn)
    # -0.5, not -0.005: at 30 fps a naturally expiring timer lands near -0.033,
    # so a -0.005 threshold made the forced hop swallow almost every random
    # action. Only explicit hop requests (Set-SlopTargetShape / tests) use a
    # value this negative; ordinary expiry must roll for real variety.
    if ($NextHopIn -le -0.5) { return 'anticipate' }
    $roll = Get-Random -Minimum 0 -Maximum 100
    if     ($roll -lt 22) { return 'anticipate' }
    elseif ($roll -lt 36) { return 'sit' }
    elseif ($roll -lt 48) { return 'stretch' }
    elseif ($roll -lt 60) { return 'wander' }
    elseif ($roll -lt 74) { return 'blink' }
    elseif ($roll -lt 84) { return 'tilt' }
    elseif ($roll -lt 92) { return 'bounce' }
    elseif ($roll -lt 97) { return 'peek' }
    else                  { return 'yawn' }
}

function Complete-SlopIdleAction {
    param([Parameter(Mandatory)][hashtable]$State)
    $State.Phase = 'idle'
    $State.PhaseTime = 0.0
    $State.Squash.Target = 1.0
    $State.Puff.Target = 1.0
    $State.Lean.Target = 0.0
    $State.Wobble.Target = 0.0
    $State.ShadowScale.Target = 1.0
    $State.ShadowAlpha.Target = 0.40
    $State.FaceExpression = 'scattered'
    # During a command trick the trick block owns expression/timing; don't wipe it.
    if (-not $State.Trick) {
        $State.NextHopIn = 1.0 + (Get-Random -Minimum 0 -Maximum 200) / 100.0
    }
}

function Update-SlopMotionState {
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [Parameter(Mandatory)][double]$Dt,
        [switch]$ReducedMotion
    )

    Update-SlopSignal -State $State -Dt $Dt

    $allSprings = @(
        $State.Squash, $State.Lean, $State.Puff, $State.Wobble,
        $State.ShadowScale, $State.ShadowAlpha,
        $State.FrameScale, $State.FrameAlpha, $State.MoodPulse,
        $State.Open, $State.OpenPulse
    )
    $t = [DateTime]::UtcNow.Ticks / 10000000.0

    if ($ReducedMotion) {
        foreach ($s in $allSprings) { $s.Snap($s.Target) }
        foreach ($w in $State.Weights) { $w.Snap($w.Target) }
        $State.Y = 0.0
        $State.VY = 0.0
        if ($State.Trick) {
            $baseline = if ($State.TrickMood) { $State.TrickMood } else { 'idle' }
            $trickOwnMood = if ($State.Trick -in @('dance','celebrate')) { 'success' } else { $null }
            $moodExternallyChanged = ($State.Mood -ne $baseline) -and ($null -eq $trickOwnMood -or $State.Mood -ne $trickOwnMood)
            $restoreMood = if ($moodExternallyChanged) { $State.Mood } else { $baseline }
            $State.Trick = $null
            $State.TrickTime = 0.0
            $State.TrickMood = $null
            $State.FaceSpeed = 1.0
            Set-SlopMotionMood -State $State -Mood $restoreMood
            $State.FaceExpression = 'scattered'
            $State.Phase = 'idle'
            $State.PhaseTime = 0.0
            $State.Y = 0.0
            $State.VY = 0.0
            # Neutralize targets so the pet does not freeze in a trick pose and the
            # idle scheduler does not remain parked far in the future.
            $State.Lean.Snap(0.0)
            $State.Wobble.Snap(0.0)
            $State.Squash.Snap(1.0)
            $State.Puff.Snap(1.0)
            $State.ShadowScale.Snap(1.0)
            $State.ShadowAlpha.Snap(0.4)
            $State.NextHopIn = 1.0 + (Get-Random -Minimum 0 -Maximum 200) / 100.0
        }
        # Reduced motion also ends any ambient action: otherwise sit/wander
        # persists forever and keeps reporting the pet active.
        if ($State.Phase -ne 'idle') {
            $State.Phase = 'idle'
            $State.PhaseTime = 0.0
        }
        return
    }

    $State.PhaseTime += $Dt
    $State.NextHopIn -= $Dt

    switch ($State.Phase) {
        'idle' {
            $State.Squash.Target = 1.0
            $State.FaceExpression = 'scattered'
            if ($State.Mood -eq 'thinking') {
                $State.Lean.Target = 3.5 * [Math]::Sin($t * 6.2)
                $State.Wobble.Target = 0.045 * [Math]::Sin($t * 9.1)
            }
            if ($State.Mood -eq 'idle' -and $State.Open.Value -lt 0.1 -and $State.NextHopIn -le 0) {
                $action = Get-SlopIdleAction -NextHopIn $State.NextHopIn
                $State.Phase = $action
                $State.PhaseTime = 0.0
                switch ($action) {
                    'anticipate' { $State.Squash.Target = 0.80; $State.ShadowScale.Target = 0.82 }
                    'sit'        { $State.Squash.Target = 0.85; $State.FaceExpression = 'cluster' }
                    'stretch'    { $State.Squash.Target = 1.15; $State.Puff.Target = 1.08; $State.FaceExpression = 'line' }
                    'yawn'       { $State.Squash.Target = 1.12; $State.Lean.Target = -6.0; $State.FaceExpression = 'ring' }
                    'blink'      { $State.Lean.Target = 4.0; $State.FaceExpression = 'line' }
                    'tilt'       { $State.FaceExpression = 'cluster' }
                    'bounce'     { $State.FaceExpression = 'ring' }
                    'peek'       { $State.Lean.Target = -5.0; $State.FaceExpression = 'spiral' }
                    'wander'     { $State.WanderDx = if ((Get-Random -Minimum 0 -Maximum 2) -eq 0) { -30.0 } else { 30.0 } }
                }
            }
        }
        'anticipate' {
            $trickJump = ($State.Trick -in $script:SlopJumpTricks)
            $trickHop = ($State.Trick -in $script:SlopHopTricks)
            $anticipateFor = if ($trickHop) { 0.14 } else { 0.12 }
            if ($trickHop) {
                $State.Squash.Target = if ($trickJump) { 0.40 } else { 0.50 }
                $State.ShadowScale.Target = 0.66
                $State.ShadowAlpha.Target = 0.55
                if ($trickJump) { $State.Lean.Target = 0.0 }
            }
            if ($State.PhaseTime -ge $anticipateFor) {
                $State.Phase = 'airborne'
                $State.PhaseTime = 0.0
                $State.Y = 0.0
                $State.VY = if ($trickJump) { -460.0 } elseif ($State.Trick -in $script:SlopHopTricks) { -300.0 } else { -165.0 }
                $State.FaceExpression = 'ring'
                if ($trickHop) {
                    $State.Squash.Target = if ($trickJump) { 1.50 } else { 1.30 }
                    $State.Wobble.Target = 0.26
                    $State.Puff.Target = if ($trickJump) { 1.30 } else { 1.16 }
                }
            }
        }
        'airborne' {
            $trickJump = ($State.Trick -in $script:SlopJumpTricks)
            $trickHop = ($State.Trick -in $script:SlopHopTricks)
            $State.VY += 620.0 * $Dt
            $State.Y += $State.VY * $Dt
            if ($trickHop) {
                # Stretch on the way up, settle toward neutral on the way down.
                $State.Squash.Target = if ($State.VY -lt 0) { $(if ($trickJump) { 1.42 } else { 1.26 }) } else { 0.88 }
                $State.ShadowScale.Target = 0.72
                $State.ShadowAlpha.Target = 0.18
                $State.FaceExpression = 'ring'
            }
            if ($State.Y -ge 0 -and $State.VY -gt 0) {
                $State.Y = 0.0
                $State.Phase = 'land'
                $State.PhaseTime = 0.0
                $State.Squash.Target = if ($trickHop) { $(if ($trickJump) { 0.38 } else { 0.48 }) } else { 0.72 }
                $State.Wobble.Target = if ($trickHop) { $(if ($trickJump) { 0.42 } else { 0.30 }) } else { 0.18 }
                $State.ShadowScale.Target = if ($trickHop) { 1.42 } else { 1.22 }
                $State.ShadowAlpha.Target = if ($trickHop) { 0.70 } else { 0.60 }
                $State.FaceExpression = 'ring'
                if ($State.Mood -ne 'thinking') { $State.Lean.Target = 0.0 }
                if ($trickHop) { $State.Puff.Target = 1.0 }
            }
        }
        'land' {
            $trickHop = ($State.Trick -in $script:SlopHopTricks)
            $landFor = if ($trickHop) { 0.18 } else { 0.10 }
            if ($State.PhaseTime -ge $landFor) {
                Complete-SlopIdleAction -State $State
                $State.HopCount++
            }
        }
        'sit'     { if ($State.PhaseTime -ge 1.8) { Complete-SlopIdleAction -State $State } }
        'stretch' { if ($State.PhaseTime -ge 1.2) { Complete-SlopIdleAction -State $State } }
        'wander'  { if ($State.PhaseTime -ge 3.0) { Complete-SlopIdleAction -State $State } }
        'blink'   { if ($State.PhaseTime -ge 0.35) { Complete-SlopIdleAction -State $State } }
        'tilt' {
            $State.Lean.Target = 7.0 * [Math]::Sin($State.PhaseTime * 5.0)
            if ($State.PhaseTime -ge 0.9) { Complete-SlopIdleAction -State $State }
        }
        'bounce' {
            $State.Squash.Target = 1.0 + 0.12 * [Math]::Sin($State.PhaseTime * 14.0)
            if ($State.PhaseTime -ge 0.8) { Complete-SlopIdleAction -State $State }
        }
        'peek' { if ($State.PhaseTime -ge 0.7) { Complete-SlopIdleAction -State $State } }
        'yawn' { if ($State.PhaseTime -ge 1.2) { Complete-SlopIdleAction -State $State } }
    }

    # Micro-motion never stops: breathing in all phases, sway except where a
    # phase owns the lean (tilt/peek/yawn) or an error pulse owns it.
    if ($State.Mood -notin @('thinking','error') -and $State.Phase -ne 'stretch') {
        $State.Puff.Target = 1.0 + 0.018 * [Math]::Sin($t * 2.1)
    }
    if ($State.Mood -notin @('thinking','error','success') -and
        $State.Phase -notin @('tilt','peek','yawn','airborne','land')) {
        $State.Lean.Target = 1.2 * [Math]::Sin($t * 0.5)
    }

    if ($State.Mood -eq 'error') {
        $State.Lean.Target = 7.0 * $State.MoodPulse.Value * [Math]::Sin($t * 42.0)
    }
    elseif ($State.Mood -eq 'success') {
        $State.Puff.Target += 0.10 * $State.MoodPulse.Value
    }

    if ($State.Signal.Streaming) {
        $State.OpenPulse.Target = 0.05 + 0.03 * [Math]::Sin($t * 5.0)
    }
    elseif ($State.Mood -eq 'success') {
        $State.OpenPulse.Target = 0.10 * $State.MoodPulse.Value
    }
    else {
        $State.OpenPulse.Target = 0.0
    }

    # Command tricks run last so the idle phase's ambient lean/face writes cannot
    # erase them on the next frame. Each trick owns a bounded window and then
    # restores a resting pet. Ambient liveliness stays untouched; these values are
    # intentionally dramatic because the user explicitly asked for the trick.
    if ($State.Trick) {
        $State.TrickTime += $Dt
        switch ($State.Trick) {
            'dance' {
                $beat = $State.TrickTime * 12.0
                $State.FaceExpression = if ([Math]::Sin($beat * 0.5) -gt 0) { 'ring' } else { 'burst' }
                # Let the hop phase machine own squash/wobble during the actual
                # jump/land so impacts read clearly; own lean/rhythm between hops.
                if ($State.Phase -in @('idle', 'anticipate')) {
                    $State.Lean.Target = 22.0 * [Math]::Sin($beat)
                }
                if ($State.Phase -eq 'idle') {
                    $State.Wobble.Target = 0.18
                    $State.Puff.Target = 1.0 + 0.10 * [Math]::Sin($beat * 1.7)
                }
                # Re-launch a hop when we land so the dance reads as a series of
                # joyful bounces, not a single ambient hop.
                if ($State.TrickTime -gt 0.18 -and $State.Phase -eq 'idle') {
                    $State.Phase = 'anticipate'
                    $State.PhaseTime = 0.0
                    $State.Squash.Target = 0.60
                    $State.ShadowScale.Target = 0.72
                }
            }
            'spin' {
                $spin = $State.TrickTime * 14.0
                $State.FaceExpression = 'spiral'
                $State.Lean.Target = 28.0 * [Math]::Sin($spin)
                $State.Wobble.Target = 0.24 * [Math]::Abs([Math]::Cos($spin * 0.5))
                if ($State.Phase -eq 'idle') {
                    $State.Squash.Target = 1.0 + 0.12 * [Math]::Sin($spin * 2.0)
                    $State.Puff.Target = 1.0 + 0.08 * [Math]::Sin($spin)
                }
                # One dramatic pop gives the spin a lift-off moment. If the pet is
                # mid-ambient action when the command arrives, launch once it returns
                # to idle instead of missing a narrow time window.
                if (-not $State.TrickHopFired -and $State.Phase -eq 'idle' -and $State.TrickTime -gt 0.12) {
                    $State.TrickHopFired = $true
                    $State.Phase = 'anticipate'
                    $State.PhaseTime = 0.0
                    $State.Squash.Target = 0.62
                    $State.ShadowScale.Target = 0.72
                }
            }
            'wave' {
                $wave = $State.TrickTime * 11.0
                $State.FaceExpression = 'spiral'
                # Big side-to-side wave with a little bob.
                $State.Lean.Target = 24.0 * [Math]::Sin($wave)
                $State.Wobble.Target = 0.12
                $State.Squash.Target = 1.0 + 0.06 * [Math]::Sin($wave * 2.0)
                $State.Puff.Target = 1.0 + 0.05 * [Math]::Sin($wave)
            }
            'nod' {
                $nod = $State.TrickTime * 10.0
                $State.FaceExpression = 'ring'
                $State.Squash.Target = 1.0 - 0.18 * [Math]::Abs([Math]::Sin($nod))
                $State.Puff.Target = 1.0 + 0.10 * [Math]::Sin($nod)
                $State.Lean.Target = 4.0 * [Math]::Sin($nod * 0.5)
            }
            'no' {
                $shake = $State.TrickTime * 14.0
                $State.FaceExpression = 'line'
                $State.Lean.Target = 22.0 * [Math]::Sin($shake)
                $State.Wobble.Target = 0.18
                $State.Squash.Target = 1.0 + 0.04 * [Math]::Sin($shake * 2.0)
            }
            'wiggle' {
                $wig = $State.TrickTime * 16.0
                $State.FaceExpression = 'ring'
                $State.Lean.Target = 16.0 * [Math]::Sin($wig)
                $State.Wobble.Target = 0.28
                $State.Squash.Target = 1.0 + 0.10 * [Math]::Sin($wig * 2.0)
                $State.Puff.Target = 1.0 + 0.06 * [Math]::Sin($wig)
            }
            'bow' {
                $t = $State.TrickTime
                $State.FaceExpression = 'cluster'
                if ($t -lt 0.35) {
                    $State.Squash.Target = 0.68
                    $State.Lean.Target = 14.0
                    $State.ShadowScale.Target = 1.18
                } elseif ($t -lt 1.1) {
                    $State.Squash.Target = 0.74
                    $State.Lean.Target = 16.0
                    $State.Puff.Target = 0.98
                } else {
                    $State.Squash.Target = 1.0
                    $State.Lean.Target = 0.0
                    $State.ShadowScale.Target = 1.0
                }
            }
            'startle' {
                $t = $State.TrickTime
                $State.FaceExpression = 'ring'
                if ($t -lt 0.18) {
                    $State.Squash.Target = 0.50
                    $State.Wobble.Target = 0.34
                    $State.Puff.Target = 1.22
                    $State.ShadowScale.Target = 1.20
                } else {
                    $State.FaceExpression = 'burst'
                    $State.Wobble.Target = 0.18
                    if (-not $State.TrickHopFired -and $State.Phase -eq 'idle') {
                        $State.TrickHopFired = $true
                        $State.Phase = 'anticipate'
                        $State.PhaseTime = 0.0
                        $State.Squash.Target = 0.60
                        $State.ShadowScale.Target = 0.72
                    }
                }
            }
            'sleepy' {
                $t = $State.TrickTime
                $State.FaceExpression = 'line'
                $State.Lean.Target = 8.0 + 2.0 * [Math]::Sin($t * 1.5)
                $State.Squash.Target = 0.84
                $State.Puff.Target = 0.95
                $State.Wobble.Target = 0.02
            }
            'peekaboo' {
                $t = $State.TrickTime
                if ($t -lt 0.5) {
                    $State.FaceExpression = 'cluster'
                    $State.Lean.Target = -24.0
                    $State.Squash.Target = 0.86
                    $State.Puff.Target = 0.96
                } elseif ($t -lt 0.8) {
                    $State.FaceExpression = 'scattered'
                    $State.Lean.Target = 0.0
                    $State.Squash.Target = 0.70
                } else {
                    $State.FaceExpression = 'burst'
                    $State.Lean.Target = 10.0
                    $State.Squash.Target = 1.12
                    $State.Puff.Target = 1.14
                    $State.Wobble.Target = 0.14
                    if (-not $State.TrickHopFired -and $State.Phase -eq 'idle') {
                        $State.TrickHopFired = $true
                        $State.Phase = 'anticipate'
                        $State.PhaseTime = 0.0
                        $State.Squash.Target = 0.64
                    }
                }
            }
            'celebrate' {
                $beat = $State.TrickTime * 13.0
                $State.FaceExpression = 'burst'
                $State.Lean.Target = 18.0 * [Math]::Sin($beat)
                $State.Wobble.Target = 0.24
                if ($State.Phase -eq 'idle') { $State.Puff.Target = 1.0 + 0.14 * [Math]::Sin($beat) }
                if ($State.TrickTime -gt 0.15 -and $State.Phase -eq 'idle') {
                    $State.Phase = 'anticipate'
                    $State.PhaseTime = 0.0
                    $State.Squash.Target = 0.56
                    $State.ShadowScale.Target = 0.72
                }
            }
            'flip' {
                $State.FaceExpression = 'spiral'
                $State.Lean.Target = 28.0 * [Math]::Sin($State.TrickTime * 18.0)
                $State.Wobble.Target = 0.20
                if (-not $State.TrickHopFired -and $State.Phase -eq 'idle' -and $State.TrickTime -gt 0.12) {
                    $State.TrickHopFired = $true
                    $State.Phase = 'anticipate'
                    $State.PhaseTime = 0.0
                    $State.Squash.Target = 0.52
                    $State.ShadowScale.Target = 0.72
                }
            }
            'stretch' {
                $t = $State.TrickTime
                $State.FaceExpression = 'line'
                $State.Squash.Target = if ($t -lt 1.0) { 1.32 } else { 1.0 }
                $State.Puff.Target = if ($t -lt 1.0) { 1.14 } else { 1.0 }
                $State.Lean.Target = -5.0 * [Math]::Sin($t * 2.0)
                $State.ShadowScale.Target = if ($t -lt 1.0) { 0.90 } else { 1.0 }
            }
            'squish' {
                $t = $State.TrickTime
                $State.FaceExpression = 'ring'
                $State.Squash.Target = if ($t -lt 1.0) { 0.56 } else { 1.0 }
                $State.Wobble.Target = if ($t -lt 0.3) { 0.28 } else { 0.10 }
                $State.ShadowScale.Target = if ($t -lt 1.0) { 1.28 } else { 1.0 }
                $State.Puff.Target = 0.96
            }
            'beckon' {
                $t = $State.TrickTime
                $State.FaceExpression = 'ring'
                $State.Lean.Target = -18.0 * [Math]::Sin($t * 6.0)
                $State.Squash.Target = 1.0 + 0.08 * [Math]::Sin($t * 10.0)
                $State.Puff.Target = 1.04
            }
            'supernova' {
                $t = $State.TrickTime
                if ($t -lt 0.55) {
                    $State.Squash.Target = 0.55
                    $State.ShadowScale.Target = 0.70
                    $State.Lean.Target = 0.0
                } elseif (-not $State.TrickHopFired -and $State.Phase -eq 'idle') {
                    $State.TrickHopFired = $true
                    $State.Phase = 'anticipate'
                    $State.PhaseTime = 0.0
                    $State.Squash.Target = 1.35
                    $State.Puff.Target = 1.25
                } else {
                    $State.Squash.Target = if ($State.Phase -eq 'airborne') { 1.10 } else { 0.90 }
                }
            }
            'black-hole' {
                $t = $State.TrickTime
                if ($t -lt 1.2) {
                    $State.Lean.Target = 14.0
                    $State.Squash.Target = 0.72
                    $State.Puff.Target = 0.85
                } elseif (-not $State.TrickHopFired -and $State.Phase -eq 'idle') {
                    $State.TrickHopFired = $true
                    $State.Phase = 'anticipate'
                    $State.PhaseTime = 0.0
                    $State.Squash.Target = 1.30
                    $State.Puff.Target = 1.20
                } else { $State.Lean.Target = 0.0 }
            }
            'heartbeat' {
                $beat = [Math]::Max(0.0, [Math]::Sin($State.TrickTime * 9.0))
                $State.Squash.Target = 1.0 - 0.18 * $beat
                $State.Puff.Target = 1.0 + 0.10 * $beat
                $State.Lean.Target = 8.0 * $beat
            }
            'saturn' {
                $State.Lean.Target = 20.0 * [Math]::Sin($State.TrickTime * 2.2)
                $State.Squash.Target = 1.06
                $State.Wobble.Target = 0.10
            }
            'fireworks' {
                $t = $State.TrickTime
                $hopAt = @(0.10, 1.30, 2.50)
                if ($State.TrickHopCount -lt $hopAt.Count -and $t -ge $hopAt[$State.TrickHopCount] -and $State.Phase -eq 'idle') {
                    $State.Phase = 'anticipate'
                    $State.PhaseTime = 0.0
                    $State.TrickHopCount++
                    $State.Squash.Target = 1.25
                    $State.Puff.Target = 1.15
                } elseif ($State.Phase -eq 'idle') {
                    $State.Squash.Target = 1.0
                    $State.Puff.Target = 1.0
                }
            }
            'tornado' {
                $t = $State.TrickTime
                # Keep the chirp under ~2 Hz (13 rad/s): the lean spring
                # (~1.5 Hz) cannot track anything faster, so a higher drive
                # just collapses to a near-static pose.
                $State.Lean.Target = 24.0 * [Math]::Sin(8.0 * $t + 0.5 * $t * $t)
                $State.Wobble.Target = 0.30
                $State.Squash.Target = 1.04
                if (-not $State.TrickHopFired -and $t -gt 0.15 -and $State.Phase -eq 'idle') { $State.TrickHopFired = $true; $State.Phase = 'anticipate'; $State.PhaseTime = 0.0 }
            }
            'jellyfish' {
                $t = $State.TrickTime
                if (-not $State.TrickHopFired -and $State.Phase -eq 'idle') { $State.TrickHopFired = $true; $State.Phase = 'anticipate'; $State.PhaseTime = 0.0 }
                $State.Puff.Target = 1.05 + 0.15 * [Math]::Sin($t * 4.0)
                $State.Squash.Target = 0.95
                $State.Lean.Target = 4.0 * [Math]::Sin($t * 3.0)
            }
            'constellation' {
                $t = $State.TrickTime
                $State.Lean.Target = 10.0 * [Math]::Sin($t * 2.4)
                $State.Squash.Target = 1.0 + 0.05 * [Math]::Sin($t * 6.0)
                $State.Wobble.Target = 0.06
            }
            'peekaboo-storm' {
                $t = $State.TrickTime
                if ($t -lt 1.0) {
                    $State.Squash.Target = 0.45
                    $State.Lean.Target = -12.0
                    $State.ShadowScale.Target = 0.55
                } elseif (-not $State.TrickHopFired -and $State.Phase -eq 'idle') {
                    $State.TrickHopFired = $true
                    $State.Phase = 'anticipate'
                    $State.PhaseTime = 0.0
                    $State.Squash.Target = 1.32
                    $State.Puff.Target = 1.2
                } else {
                    $State.Squash.Target = 1.0
                    $State.Lean.Target = 0.0
                    $State.ShadowScale.Target = 1.0
                }
            }
            'meteor-shower' {
                $t = $State.TrickTime
                # One launch, then continuous side-to-side dodging: deliberately
                # unlike fireworks' repeated hops.
                if ($State.Phase -eq 'idle') { $State.Squash.Target = 1.0 }
                $State.Lean.Target = 12.0 * [Math]::Sin($t * 5.0)
                foreach ($d in @(0.25, 1.05, 1.85, 2.65)) {
                    if ($t -ge $d -and $t -lt ($d + 0.18)) { $State.Squash.Target = 0.62 }
                }
                $hopAt = @(0.10)
                if ($State.TrickHopCount -lt $hopAt.Count -and $t -ge $hopAt[$State.TrickHopCount] -and $State.Phase -eq 'idle') {
                    $State.Phase = 'anticipate'
                    $State.PhaseTime = 0.0
                    $State.TrickHopCount++
                }
            }
        }
        # Orb choreography runs last so it wins over each case's one-off face
        # writes: every trick moves through its own pattern sequence.
        $orbStep = Get-SlopTrickFacePattern -Trick $State.Trick -T $State.TrickTime
        if ($orbStep) {
            $State.FaceExpression = [string]$orbStep.Pattern
            $State.FaceSpeed = [double]$orbStep.Speed
        }
        $trickDuration = switch ($State.Trick) {
            'jump'      { 1.8 }
            'dance'     { 2.4 }
            'spin'      { 1.8 }
            'wave'      { 1.8 }
            'nod'       { 1.4 }
            'no'        { 1.2 }
            'wiggle'    { 1.4 }
            'bow'       { 1.8 }
            'startle'   { 1.6 }
            'sleepy'    { 2.2 }
            'peekaboo'  { 1.8 }
            'celebrate' { 2.4 }
            'flip'      { 1.8 }
            'stretch'   { 1.8 }
            'squish'    { 1.6 }
            'beckon'    { 1.6 }
            'supernova' { 5.0 }
            'black-hole' { 5.0 }
            'heartbeat' { 5.0 }
            'saturn'    { 5.0 }
            'fireworks' { 5.0 }
            'jellyfish' { 5.0 }
            'constellation' { 5.0 }
            'tornado'   { 5.0 }
            'peekaboo-storm' { 5.0 }
            'meteor-shower'  { 5.0 }
            default     { 1.0 }
        }
        if ($State.TrickTime -ge $trickDuration) {
            $baseline = if ($State.TrickMood) { $State.TrickMood } else { 'idle' }
            $trickOwnMood = if ($State.Trick -in @('dance','celebrate')) { 'success' } else { $null }
            $moodExternallyChanged = ($State.Mood -ne $baseline) -and ($null -eq $trickOwnMood -or $State.Mood -ne $trickOwnMood)
            $restoreMood = if ($moodExternallyChanged) { $State.Mood } else { $baseline }
            $State.Trick = $null
            $State.TrickTime = 0.0
            $State.TrickMood = $null
            $State.FaceSpeed = 1.0
            Set-SlopMotionMood -State $State -Mood $restoreMood
            $State.FaceExpression = 'scattered'
            $State.Lean.Target = 0.0
            $State.Wobble.Target = 0.0
            $State.Squash.Target = 1.0
            $State.Puff.Target = 1.0
            $State.ShadowScale.Target = 1.0
            $State.ShadowAlpha.Target = 0.4
            # The trick parked the idle timer far out to suppress random actions;
            # hand the pet its normal 1-3s idle rhythm back.
            $State.NextHopIn = 1.0 + (Get-Random -Minimum 0 -Maximum 200) / 100.0
        }
    }

    foreach ($s in $allSprings) { $s.Step($Dt) }
    foreach ($w in $State.Weights) { $w.Step($Dt) }
}

function Test-SlopClientAreaAnimation {
    if (-not ('SlopNativeMotion' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class SlopNativeMotion
{
    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SystemParametersInfo(uint action, uint param, out bool value, uint flags);
}
'@
    }
    $enabled = $false
    [SlopNativeMotion]::SystemParametersInfo(0x1042, 0, [ref]$enabled, 0) | Out-Null
    return $enabled
}

function Test-SlopMotionActive {
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [switch]$WindowMoving
    )
    $sig = $State.Signal
    if ($sig.Streaming) { return $true }
    if ($sig.HoldRemaining -gt 0.0) { return $true }
    if ($State.Trick) { return $true }
    foreach ($event in $sig.Events.Values) {
        if ($event.Sticky -or $event.Priority -le 3) { return $true }
    }
    if ($State.Mood -ne 'idle') { return $true }
    if ($State.Phase -ne 'idle') { return $true }
    foreach ($spring in @($State.Open, $State.FrameScale, $State.FrameAlpha, $State.MoodPulse, $State.OpenPulse)) {
        if ([Math]::Abs($spring.Target - $spring.Value) -gt 0.01) { return $true }
        if ([Math]::Abs($spring.Velocity) -gt 0.01) { return $true }
    }
    # Body springs: use a slightly wider threshold so ambient breathing (tiny
    # sinusoidal tracking) does not force 30fps, but real settling does.
    foreach ($spring in @($State.Squash, $State.Lean, $State.Puff, $State.Wobble, $State.ShadowScale, $State.ShadowAlpha)) {
        if ([Math]::Abs($spring.Target - $spring.Value) -gt 0.04) { return $true }
        if ([Math]::Abs($spring.Velocity) -gt 0.04) { return $true }
    }
    foreach ($w in $State.Weights) {
        if ([Math]::Abs($w.Target - $w.Value) -gt 0.01) { return $true }
        if ([Math]::Abs($w.Velocity) -gt 0.01) { return $true }
    }
    if ($WindowMoving) { return $true }
    return $false
}

function Get-SlopMotionIntervalMs {
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [switch]$WindowMoving,
        [switch]$Large
    )
    if (Test-SlopMotionActive -State $State -WindowMoving:$WindowMoving) { return 33 }
    if ($Large) { return 100 }
    return 66
}


function Invoke-SlopTrick {
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [Parameter(Mandatory)][ValidateSet('jump','dance','spin','wave','nod','no','wiggle','bow','startle','sleepy','peekaboo','celebrate','flip','stretch','squish','beckon','supernova','black-hole','heartbeat','saturn','fireworks','jellyfish','constellation','tornado','peekaboo-storm','meteor-shower')][string]$Trick
    )
    # Capture the mood the pet was in so the trick can hand it back. A trick is
    # a bounded performance, not a new base state. Preserve the original baseline
    # when one trick replaces another; only clear an outgoing trick's own
    # performance mood, not an external mood override.
    $performanceMoods = @('dance','celebrate')
    if (-not $State.Trick) {
        $State.TrickMood = $State.Mood
    } elseif ($State.Trick -in $performanceMoods -and $State.Mood -eq 'success') {
        Set-SlopMotionMood -State $State -Mood $(if ($State.TrickMood) { $State.TrickMood } else { 'idle' })
    }
    # A trick is foreground: drop an ambient idle action so its hop cannot be
    # skipped while wander/sit is still running.
    if ($State.Phase -notin @('idle', 'anticipate', 'airborne', 'land')) {
        Complete-SlopIdleAction -State $State
    }
    $State.Trick = $Trick
    $State.TrickTime = 0.0
    $State.TrickHopFired = $false
    $State.TrickHopCount = 0
    $State.NextHopIn = 1000.0
    $State.MoodPulse.Value = 1.0
    $State.MoodPulse.Velocity = 0.0
    $State.MoodPulse.Target = 0.0
    switch ($Trick) {
        'jump' {
            $State.Phase = 'anticipate'
            $State.PhaseTime = 0.0
            $State.Squash.Target = 0.52
            $State.Squash.Value = 0.78
            $State.ShadowScale.Target = 0.72
            $State.ShadowAlpha.Target = 0.60
            $State.FaceExpression = 'ring'
            $State.Wobble.Target = 0.10
        }
        'dance' {
            Set-SlopMotionMood -State $State -Mood 'success'
            $State.FaceExpression = 'ring'
            $State.Squash.Target = 0.62
            $State.Wobble.Target = 0.22
            $State.Lean.Target = 18.0
        }
        'spin' {
            $State.FaceExpression = 'spiral'
            $State.Lean.Target = 28.0
            $State.Wobble.Target = 0.24
            $State.Squash.Target = 1.12
            $State.Puff.Target = 1.10
        }
        'wave' {
            $State.FaceExpression = 'line'
            $State.Lean.Target = -24.0
            $State.Wobble.Target = 0.12
            $State.Squash.Target = 1.06
        }
        'nod' {
            $State.FaceExpression = 'ring'
            $State.Squash.Target = 0.82
            $State.Puff.Target = 1.08
        }
        'no' {
            $State.FaceExpression = 'line'
            $State.Lean.Target = -18.0
            $State.Wobble.Target = 0.16
        }
        'wiggle' {
            $State.FaceExpression = 'ring'
            $State.Wobble.Target = 0.28
            $State.Squash.Target = 0.92
        }
        'bow' {
            $State.FaceExpression = 'cluster'
            $State.Squash.Target = 0.72
            $State.Lean.Target = 10.0
            $State.ShadowScale.Target = 1.10
        }
        'startle' {
            $State.FaceExpression = 'ring'
            $State.Squash.Target = 0.55
            $State.Squash.Value = 0.85
            $State.Wobble.Target = 0.30
            $State.Puff.Target = 1.18
        }
        'sleepy' {
            $State.FaceExpression = 'line'
            $State.Squash.Target = 0.86
            $State.Puff.Target = 0.96
            $State.Lean.Target = 6.0
        }
        'peekaboo' {
            $State.FaceExpression = 'cluster'
            $State.Lean.Target = -20.0
            $State.Squash.Target = 0.88
        }
        'celebrate' {
            Set-SlopMotionMood -State $State -Mood 'success'
            $State.FaceExpression = 'burst'
            $State.Squash.Target = 0.58
            $State.Puff.Target = 1.20
            $State.Wobble.Target = 0.24
        }
        'flip' {
            $State.FaceExpression = 'ring'
            $State.Phase = 'anticipate'
            $State.PhaseTime = 0.0
            $State.Squash.Target = 0.55
            $State.ShadowScale.Target = 0.72
        }
        'stretch' {
            $State.FaceExpression = 'line'
            $State.Squash.Target = 1.28
            $State.Puff.Target = 1.10
            $State.Lean.Target = -4.0
        }
        'squish' {
            $State.FaceExpression = 'ring'
            $State.Squash.Target = 0.58
            $State.Wobble.Target = 0.18
            $State.ShadowScale.Target = 1.18
        }
        'beckon' {
            $State.FaceExpression = 'ring'
            $State.Lean.Target = -16.0
            $State.Squash.Target = 0.90
            $State.Puff.Target = 1.06
        }
    }
}

# Only the explicit slash phrase performs a trick. Bare words - even "no",
# "yes" or "sleep" - and ordinary prose always reach the brain, so the pet
# never has to guess whether a message was meant as a command.
function Resolve-SlopTrickCommand {
    param([AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    $pattern = '^/(?:trick\s+)?(jump|dance|spin|wave|nod|yes|no|shake|wiggle|bow|startle|scared|sleepy|sleep|peekaboo|celebrate|yay|party|flip|stretch|squish|beckon|come(?:\s+here)?|supernova|black-hole|heartbeat|saturn|fireworks|jellyfish|constellation|tornado|peekaboo-storm|meteor-shower)\s*$'
    $match = [regex]::Match($Text.Trim().ToLowerInvariant(), $pattern)
    if (-not $match.Success) { return $null }
    $raw = $match.Groups[1].Value
    switch ($raw) {
        'yes'       { return 'nod' }
        'shake'     { return 'no' }
        'scared'    { return 'startle' }
        'sleep'     { return 'sleepy' }
        'yay'       { return 'celebrate' }
        'party'     { return 'celebrate' }
        'come'      { return 'beckon' }
        'come here' { return 'beckon' }
        default     { return $raw }
    }
}

# Orb choreography per trick: each phase runs until T reaches Until. Patterns
# must exist in Slop.Face.ps1's ValidateSet; a test pins that. Existing tricks
# are retrofitted here so the whole catalog moves its face, not just the new ones.
$script:SlopTrickOrbPhases = @{
    'jump'           = @(@{ Until = 0.75; Pattern = 'ring'; Speed = 0.8 }, @{ Until = 99; Pattern = 'burst'; Speed = 1.6 })
    'dance'          = @(@{ Until = 0.75; Pattern = 'ring'; Speed = 1.2 }, @{ Until = 1.4; Pattern = 'burst'; Speed = 1.8 }, @{ Until = 99; Pattern = 'spiro-bloom'; Speed = 0.9 })
    'spin'           = @(@{ Until = 0.75; Pattern = 'spiral'; Speed = 1.4 }, @{ Until = 99; Pattern = 'vortex'; Speed = 1.8 })
    'wave'           = @(@{ Until = 0.8; Pattern = 'spiral'; Speed = 0.8 }, @{ Until = 99; Pattern = 'wave'; Speed = 1.1 })
    'nod'            = @(@{ Until = 0.75; Pattern = 'ring'; Speed = 1.0 }, @{ Until = 99; Pattern = 'smile'; Speed = 0.4 })
    'no'             = @(@{ Until = 0.75; Pattern = 'cross'; Speed = 1.0 }, @{ Until = 99; Pattern = 'line'; Speed = 0.8 })
    'wiggle'         = @(@{ Until = 0.75; Pattern = 'zigzag'; Speed = 1.2 }, @{ Until = 99; Pattern = 'wave'; Speed = 1.0 })
    'bow'            = @(@{ Until = 0.75; Pattern = 'crescent'; Speed = 0.6 }, @{ Until = 99; Pattern = 'cluster'; Speed = 0.5 })
    'startle'        = @(@{ Until = 0.75; Pattern = 'burst'; Speed = 2.0 }, @{ Until = 99; Pattern = 'cross'; Speed = 1.0 })
    'sleepy'         = @(@{ Until = 1.0; Pattern = 'breath'; Speed = 0.4 }, @{ Until = 99; Pattern = 'crescent'; Speed = 0.3 })
    'peekaboo'       = @(@{ Until = 0.75; Pattern = 'cluster'; Speed = 0.6 }, @{ Until = 1.0; Pattern = 'scattered'; Speed = 0.8 }, @{ Until = 99; Pattern = 'burst'; Speed = 1.4 })
    'celebrate'      = @(@{ Until = 0.75; Pattern = 'burst'; Speed = 1.6 }, @{ Until = 1.5; Pattern = 'star'; Speed = 1.2 }, @{ Until = 99; Pattern = 'spiro-bloom'; Speed = 0.9 })
    'flip'           = @(@{ Until = 0.75; Pattern = 'line'; Speed = 1.2 }, @{ Until = 99; Pattern = 'helix'; Speed = 1.0 })
    'stretch'        = @(@{ Until = 0.75; Pattern = 'helix'; Speed = 0.8 }, @{ Until = 99; Pattern = 'pulse'; Speed = 0.8 })
    'squish'         = @(@{ Until = 0.75; Pattern = 'pulse'; Speed = 1.0 }, @{ Until = 99; Pattern = 'cluster'; Speed = 0.6 })
    'beckon'         = @(@{ Until = 0.75; Pattern = 'heart'; Speed = 0.8 }, @{ Until = 99; Pattern = 'orbit'; Speed = 0.9 })
    'supernova'      = @(@{ Until = 0.75; Pattern = 'cluster'; Speed = 0.8 }, @{ Until = 1.3; Pattern = 'burst'; Speed = 2.6 }, @{ Until = 99; Pattern = 'spiro-bloom'; Speed = 0.8 })
    'black-hole'     = @(@{ Until = 1.2; Pattern = 'vortex'; Speed = 1.8 }, @{ Until = 99; Pattern = 'burst'; Speed = 2.2 })
    'heartbeat'      = @(@{ Until = 0.8; Pattern = 'heart'; Speed = 1.0 }, @{ Until = 99; Pattern = 'pulse'; Speed = 0.9 })
    'saturn'         = @(@{ Until = 1.2; Pattern = 'orbit'; Speed = 1.2 }, @{ Until = 99; Pattern = 'double-ring'; Speed = 0.8 })
    'fireworks'      = @(@{ Until = 0.75; Pattern = 'burst'; Speed = 2.2 }, @{ Until = 1.4; Pattern = 'star'; Speed = 1.6 }, @{ Until = 99; Pattern = 'burst'; Speed = 2.0 })
    'jellyfish'      = @(@{ Until = 1.2; Pattern = 'helix'; Speed = 1.0 }, @{ Until = 99; Pattern = 'breath'; Speed = 0.5 })
    'constellation'  = @(@{ Until = 0.8; Pattern = 'star'; Speed = 0.8 }, @{ Until = 1.8; Pattern = 'figure8'; Speed = 1.0 }, @{ Until = 99; Pattern = 'spiro-scan'; Speed = 0.6 })
    'tornado'        = @(@{ Until = 0.8; Pattern = 'spiral'; Speed = 1.6 }, @{ Until = 99; Pattern = 'vortex'; Speed = 2.2 })
    'peekaboo-storm' = @(@{ Until = 1.0; Pattern = 'random-walk'; Speed = 1.6 }, @{ Until = 99; Pattern = 'burst'; Speed = 1.8 })
    'meteor-shower'  = @(@{ Until = 0.75; Pattern = 'zigzag'; Speed = 1.4 }, @{ Until = 1.6; Pattern = 'wave'; Speed = 1.6 }, @{ Until = 99; Pattern = 'star'; Speed = 1.0 })
}

function Get-SlopTrickFacePattern {
    param([AllowEmptyString()][string]$Trick, [double]$T)
    if ([string]::IsNullOrWhiteSpace($Trick) -or -not $script:SlopTrickOrbPhases.ContainsKey($Trick)) { return $null }
    foreach ($phase in $script:SlopTrickOrbPhases[$Trick]) {
        if ($T -lt [double]$phase.Until) { return @{ Pattern = [string]$phase.Pattern; Speed = [double]$phase.Speed } }
    }
    return $null
}
