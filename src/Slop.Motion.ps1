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
$script:SlopJumpTricks = @('jump', 'flip')
$script:SlopHopTricks = @(
    'jump', 'dance', 'spin', 'celebrate', 'startle', 'peekaboo', 'flip',
    'tornado', 'comet'
)

# Every trick runs at least 3 s: short performances were unreadable.
$script:SlopTrickDurations = @{
    jump = 3.0; dance = 3.0; spin = 3.0; wave = 4.0; nod = 3.0; no = 3.0
    wiggle = 5.0; bow = 3.0; startle = 3.0; sleepy = 3.0; peekaboo = 3.0
    celebrate = 3.0; flip = 3.0; stretch = 3.0; squish = 3.0; beckon = 3.0; pop = 3.0
    heartbeat = 5.0; saturn = 5.0; tornado = 5.0
    rosette = 5.0; lotus = 5.0; weave = 5.0; bloom = 5.0; comet = 5.0
    strobe = 5.0; cascade = 5.0
}

# Body amplitude gain. Every body motion is authored as a deviation from its
# rest pose (1.0 for the scale-like springs, 0 for lean and wobble). The render
# step scales that deviation here, so one knob raises the read of the whole
# body - idle, moods, feels and tricks - without touching spring rates, hold
# times or durations. 1.4 is the deliberate "+40% bolder" pass.
$script:SlopBodyAmplitudeGain = 1.4

function Get-SlopBodyAmplitude {
    param(
        [Parameter(Mandatory)][double]$Value,
        [double]$Rest = 0.0,
        [double]$Gain = $script:SlopBodyAmplitudeGain
    )
    return $Rest + ($Value - $Rest) * $Gain
}

function New-SlopMotionState {
    # Seed != 0 makes idle scheduling deterministic (tests). The app uses the
    # time-seeded default.
    param([int]$Seed = 0)
    $rng = if ($Seed -ne 0) { [System.Random]::new($Seed) } else { [System.Random]::new() }
    return @{
        Random      = $rng
        Squash      = New-SlopSpring 1.0 150 12   # ScaleY; ScaleX is its inverse (underdamped: inertia)
        Lean        = New-SlopSpring 0.0 90 9.5   # degrees (underdamped: overshoot and settle)
        Puff        = New-SlopSpring 1.0 120 11   # breathing / success pulse
        Wobble      = New-SlopSpring 0.0 210 12   # landing jelly
        ShadowScale = New-SlopSpring 1.0 160 12.5
        ShadowAlpha = New-SlopSpring 0.40 140 12
        FrameScale  = New-SlopSpring 1.0 190 19
        FrameAlpha  = New-SlopSpring 0.0 260 28
        Open        = New-SlopSpring 0.0 150 19   # 0 = compact Sloppy, 1 = expanded body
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
        TrickApexHold = 0.0   # seconds held at the top of a jump (inertia beat)
        TrickApexHeld = $false
        HeldKind    = $null  # current held signal kind (approval, stalled, ...)
        HeldTime    = 0.0    # how long that kind has been showing
        NextCriticalPulse = 0.0  # absolute HeldTime for the next critical re-arm
        MoodTime    = 0.0    # local clock since the mood changed (deterministic shake phase)
        FaceSpeed   = 1.0
        Feel        = $null   # active emotional/cognitive state, see Resolve-SlopFeelCommand
        FeelTime    = 0.0
        TrickPhase  = 'idle'
        TrickPhaseTime = 0.0
        TrickY      = 0.0
        TrickVY     = 0.0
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
    $State.MoodTime = 0.0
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

# Acknowledges a sticky failure: the user clicked Sloppy to see what happened.
# Returns $true only when something was actually cleared, so the click handler
# can tell "dismissed an alarm" from "just opened the chat".
function Confirm-SlopProblem {
    param([Parameter(Mandatory)][hashtable]$State)
    $sticky = @($State.Signal.Events.Values | Where-Object { $_.Kind -in @('error','critical') -and $_.Sticky })
    if ($sticky.Count -eq 0) { return $false }
    foreach ($e in $sticky) { Clear-SlopSignalEvent -State $State -Id $e.Id | Out-Null }
    return $true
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
        'warning'   { @{ Color = 'thinking'; Shape = 'rect'; Priority = 3; Sticky = $false; DefaultDuration = 4.0 } }
        'thinking'  { @{ Color = 'thinking'; Shape = 'circle'; Priority = 4; Sticky = $false; DefaultDuration = 0.0 } }
        'working'   { @{ Color = 'working'; Shape = 'triangle'; Priority = 4; Sticky = $false; DefaultDuration = 0.0 } }
        'tool'      { @{ Color = 'working'; Shape = 'triangle'; Priority = 4; Sticky = $false; DefaultDuration = 0.0 } }
        'success'   { @{ Color = 'success'; Shape = 'square'; Priority = 1; Sticky = $false; DefaultDuration = 3.0 } }
        'error'     { @{ Color = 'error'; Shape = 'rect'; Priority = 1; Sticky = $false; DefaultDuration = 3.0 } }
        'cancelled' { @{ Color = 'idle'; Shape = 'circle'; Priority = 6; Sticky = $false; DefaultDuration = 2.5 } }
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
        'chat-open' { @{ Id = 'base:chat-open'; Kind = 'chat-open'; Color = 'idle'; Shape = 'circle'; Priority = 7; Status = 'Chat open'; Source = 'baseline'; CreatedAt = [DateTime]::MinValue } }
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
    if ($State.Phase -eq 'idle' -and -not $State.Trick) { $State.NextHopIn = -1.0 }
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
    param(
        [Parameter(Mandatory)][double]$NextHopIn,
        [AllowNull()][System.Random]$Random = $null,
        [switch]$Expanded
    )
    # While the chat is expanded the pet still fidgets, but it must never hop
    # (vertical motion under the chat) or wander (moves the window).
    if ($Expanded) {
        $roll = if ($null -ne $Random) { $Random.Next(0, 100) } else { Get-Random -Minimum 0 -Maximum 100 }
        if     ($roll -lt 20) { return 'sit' }
        elseif ($roll -lt 35) { return 'stretch' }
        elseif ($roll -lt 55) { return 'blink' }
        elseif ($roll -lt 70) { return 'tilt' }
        elseif ($roll -lt 82) { return 'bounce' }
        elseif ($roll -lt 90) { return 'peek' }
        else                 { return 'yawn' }
    }
    # -0.5, not -0.005: at 30 fps a naturally expiring timer lands near -0.033,
    # so a -0.005 threshold made the forced hop swallow almost every random
    # action. Only explicit hop requests (Set-SlopTargetShape / tests) use a
    # value this negative; ordinary expiry must roll for real variety.
    if ($NextHopIn -le -0.5) { return 'anticipate' }
    $roll = if ($null -ne $Random) { $Random.Next(0, 100) } else { Get-Random -Minimum 0 -Maximum 100 }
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
        $State.NextHopIn = 1.0 + ($State.Random.Next(0, 200)) / 100.0
    }
}

function Test-SlopSemanticFace {
    # True when a semantic state owns the face, so a feel must yield. Only
    # called while a feel is active; without the catalog loaded it is inert.
    param([Parameter(Mandatory)][hashtable]$State)
    if (-not (Get-Command Resolve-SlopState -ErrorAction SilentlyContinue)) { return $false }
    return (Resolve-SlopState -Signal (Get-SlopSignal -State $State)).Id -ne 'ready'
}

function Update-SlopFeelState {
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [Parameter(Mandatory)][double]$Dt
    )
    # A /feel state runs its orb sequence with a bounded body behaviour. It
    # yields to an explicit trick, which is the stronger performance, and to
    # any active semantic state (the catalog owns the face then).
    if ($State.Feel -and -not $State.Trick -and -not (Test-SlopSemanticFace -State $State)) {
        $State.FeelTime += $Dt
        $spec = $script:SlopFeelCatalog[$State.Feel]
        if ($null -ne $spec) {
            $orbs = @($spec.Orbs)
            $slice = [double]$spec.Duration / [Math]::Max(1, $orbs.Count)
            $idx = [Math]::Min($orbs.Count - 1, [int][Math]::Floor($State.FeelTime / $slice))
            $State.FaceExpression = [string]$orbs[$idx]
            $ft = $State.FeelTime
            switch ([string]$spec.Body) {
                'bounce'  { $State.Squash.Target = 1.0 + 0.06 * [Math]::Sin($ft * 9.0); $State.Lean.Target = 3.0 * [Math]::Sin($ft * 4.5) }
                'lean'    { $State.Lean.Target = 8.0; $State.Squash.Target = 1.04 }
                'still'   { $State.Squash.Target = 1.0; $State.Lean.Target = 1.5 * [Math]::Sin($ft * 1.5) }
                'startle' { $State.Squash.Target = if ($ft -lt 0.15) { 0.6 } elseif ($ft -lt 0.3) { 1.2 } else { 1.0 } }
                'tilt'    { $State.Lean.Target = 8.0 * [Math]::Sin($ft * 3.0); $State.Wobble.Target = 0.10 }
                'deflate' { $State.Squash.Target = 0.92; $State.Lean.Target = -3.0 }
                'tense'   { $State.Lean.Target = 6.0 * [Math]::Sin($ft * 12.0); $State.Squash.Target = 0.96 }
                'calm'    { $State.Squash.Target = 1.0 + 0.03 * [Math]::Sin($ft * 2.0) }
                'hop'     {
                    if (-not $State.TrickHopFired) {
                        $State.TrickHopFired = $true
                        $State.Phase = 'anticipate'
                        $State.PhaseTime = 0.0
                    }
                }
            }
            if ($State.FeelTime -ge [double]$spec.Duration) {
                $State.Feel = $null
                $State.FeelTime = 0.0
                $State.FaceExpression = 'scattered'
                $State.Squash.Target = 1.0
                $State.Lean.Target = 0.0
                $State.Wobble.Target = 0.0
            }
        } else {
            $State.Feel = $null
            $State.FeelTime = 0.0
        }
    }

}

function Update-SlopTrickState {
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [Parameter(Mandatory)][double]$Dt
    )
    # Command tricks run last so the idle phase's ambient lean/face writes cannot
    # erase them on the next frame. Each trick owns a bounded window and then
    # restores a resting pet. Ambient liveliness stays untouched; these values are
    # intentionally dramatic because the user explicitly asked for the trick.
    if ($State.Trick) {
        $State.TrickTime += $Dt
        switch ($State.Trick) {
            'dance' {
                $beat = $State.TrickTime * 12.0
                # Let the hop phase machine own squash/wobble during the actual
                # jump/land so impacts read clearly; own lean/rhythm between hops.
                if ($State.TrickPhase -in @('idle', 'anticipate')) {
                    $State.Lean.Target = 22.0 * [Math]::Sin($beat)
                }
                if ($State.TrickPhase -eq 'idle') {
                    $State.Wobble.Target = 0.18
                    $State.Puff.Target = 1.0 + 0.10 * [Math]::Sin($beat * 1.7)
                }
                # Re-launch a hop when we land so the dance reads as a series of
                # joyful bounces, not a single ambient hop.
                if ($State.TrickTime -gt 0.18 -and $State.TrickPhase -eq 'idle') {
                    $State.TrickPhase = 'anticipate'
                    $State.TrickPhaseTime = 0.0
                    $State.Squash.Target = 0.60
                    $State.ShadowScale.Target = 0.72
                }
            }
            'spin' {
                # A real spin: one full eased turn across the trick, assigned
                # directly so the angle advances instead of rocking. The eased
                # curve supplies the inertia: wind up, blur, slow to a stop.
                $spinDuration = [double]$script:SlopTrickDurations['spin']
                $p = [Math]::Min(1.0, $State.TrickTime / $spinDuration)
                $ease = if ($p -lt 0.5) { 4.0 * $p * $p * $p } else { 1.0 - [Math]::Pow(-2.0 * $p + 2.0, 3.0) / 2.0 }
                $State.Lean.Value = (360.0 * $ease) % 360.0
                $State.Lean.Velocity = 0.0
                $State.Lean.Target = $State.Lean.Value
                $State.Wobble.Target = 0.24 * (1.0 - $p)
                if ($State.TrickPhase -eq 'idle') {
                    $State.Squash.Target = 1.0 + 0.12 * [Math]::Sin($State.TrickTime * 28.0)
                    $State.Puff.Target = 1.0 + 0.08 * [Math]::Sin($State.TrickTime * 14.0)
                }
                # One dramatic pop gives the spin a lift-off moment. If the pet is
                # mid-ambient action when the command arrives, launch once it returns
                # to idle instead of missing a narrow time window.
                if (-not $State.TrickHopFired -and $State.TrickPhase -eq 'idle' -and $State.TrickTime -gt 0.12) {
                    $State.TrickHopFired = $true
                    $State.TrickPhase = 'anticipate'
                    $State.TrickPhaseTime = 0.0
                    $State.Squash.Target = 0.62
                    $State.ShadowScale.Target = 0.72
                }
            }
            'wave' {
                $wave = $State.TrickTime * 11.0
                # Big side-to-side wave with a little bob.
                $State.Lean.Target = 24.0 * [Math]::Sin($wave)
                $State.Wobble.Target = 0.12
                $State.Squash.Target = 1.0 + 0.06 * [Math]::Sin($wave * 2.0)
                $State.Puff.Target = 1.0 + 0.05 * [Math]::Sin($wave)
            }
            'nod' {
                # Exaggerated agreement bob: deeper squash, bigger puff.
                $nod = $State.TrickTime * 8.0
                $State.Squash.Target = 1.0 - 0.34 * [Math]::Abs([Math]::Sin($nod))
                $State.Puff.Target = 1.0 + 0.16 * [Math]::Sin($nod)
                $State.Lean.Target = 6.0 * [Math]::Sin($nod * 0.5)
            }
            'no' {
                $shake = $State.TrickTime * 14.0
                $State.Lean.Target = 22.0 * [Math]::Sin($shake)
                $State.Wobble.Target = 0.18
                $State.Squash.Target = 1.0 + 0.04 * [Math]::Sin($shake * 2.0)
            }
            'wiggle' {
                $wig = $State.TrickTime * 16.0
                $State.Lean.Target = 16.0 * [Math]::Sin($wig)
                $State.Wobble.Target = 0.28
                $State.Squash.Target = 1.0 + 0.10 * [Math]::Sin($wig * 2.0)
                $State.Puff.Target = 1.0 + 0.06 * [Math]::Sin($wig)
            }
            'bow' {
                $t = $State.TrickTime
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
                if ($t -lt 0.18) {
                    $State.Squash.Target = 0.50
                    $State.Wobble.Target = 0.34
                    $State.Puff.Target = 1.22
                    $State.ShadowScale.Target = 1.20
                } else {
                    $State.Wobble.Target = 0.18
                    if (-not $State.TrickHopFired -and $State.TrickPhase -eq 'idle') {
                        $State.TrickHopFired = $true
                        $State.TrickPhase = 'anticipate'
                        $State.TrickPhaseTime = 0.0
                        $State.Squash.Target = 0.60
                        $State.ShadowScale.Target = 0.72
                    }
                }
            }
            'sleepy' {
                $t = $State.TrickTime
                $State.Lean.Target = 8.0 + 2.0 * [Math]::Sin($t * 1.5)
                $State.Squash.Target = 0.84
                $State.Puff.Target = 0.95
                $State.Wobble.Target = 0.02
            }
            'peekaboo' {
                $t = $State.TrickTime
                if ($t -lt 0.5) {
                    $State.Lean.Target = -24.0
                    $State.Squash.Target = 0.86
                    $State.Puff.Target = 0.96
                } elseif ($t -lt 0.8) {
                    $State.FaceExpression = 'scattered'
                    $State.Lean.Target = 0.0
                    $State.Squash.Target = 0.70
                } else {
                    $State.Lean.Target = 10.0
                    $State.Squash.Target = 1.12
                    $State.Puff.Target = 1.14
                    $State.Wobble.Target = 0.14
                    if (-not $State.TrickHopFired -and $State.TrickPhase -eq 'idle') {
                        $State.TrickHopFired = $true
                        $State.TrickPhase = 'anticipate'
                        $State.TrickPhaseTime = 0.0
                        $State.Squash.Target = 0.64
                    }
                }
            }
            'celebrate' {
                $beat = $State.TrickTime * 13.0
                $State.Lean.Target = 18.0 * [Math]::Sin($beat)
                $State.Wobble.Target = 0.24
                if ($State.TrickPhase -eq 'idle') { $State.Puff.Target = 1.0 + 0.14 * [Math]::Sin($beat) }
                if ($State.TrickTime -gt 0.15 -and $State.TrickPhase -eq 'idle') {
                    $State.TrickPhase = 'anticipate'
                    $State.TrickPhaseTime = 0.0
                    $State.Squash.Target = 0.56
                    $State.ShadowScale.Target = 0.72
                }
            }
            'flip' {
                $State.Lean.Target = 28.0 * [Math]::Sin($State.TrickTime * 18.0)
                $State.Wobble.Target = 0.20
                if (-not $State.TrickHopFired -and $State.TrickPhase -eq 'idle' -and $State.TrickTime -gt 0.12) {
                    $State.TrickHopFired = $true
                    $State.TrickPhase = 'anticipate'
                    $State.TrickPhaseTime = 0.0
                    $State.Squash.Target = 0.52
                    $State.ShadowScale.Target = 0.72
                }
            }
            'stretch' {
                $t = $State.TrickTime
                # A long, visible stretch: tall for two thirds of the trick.
                $State.Squash.Target = if ($t -lt 2.0) { 1.45 } else { 1.0 }
                $State.Puff.Target = if ($t -lt 2.0) { 1.18 } else { 1.0 }
                $State.Lean.Target = -6.0 * [Math]::Sin($t * 1.5)
                $State.ShadowScale.Target = if ($t -lt 2.0) { 0.85 } else { 1.0 }
            }
            'squish' {
                $t = $State.TrickTime
                # Flatter and wider: 0.40 is the widening floor (ScaleX = 1/Squash).
                $State.Squash.Target = if ($t -lt 2.0) { 0.40 } else { 1.0 }
                $State.Wobble.Target = if ($t -lt 0.4) { 0.30 } else { 0.08 }
                $State.ShadowScale.Target = if ($t -lt 2.0) { 1.50 } else { 1.0 }
                $State.Puff.Target = 0.96
            }
            'beckon' {
                $t = $State.TrickTime
                $State.Lean.Target = -18.0 * [Math]::Sin($t * 6.0)
                $State.Squash.Target = 1.0 + 0.08 * [Math]::Sin($t * 10.0)
                $State.Puff.Target = 1.04
            }
            'pop' {
                $t = $State.TrickTime
                if ($t -lt 0.75) {
                    # Fast, huge inflate: it runs out of room in the frame.
                    $g = $t / 0.75
                    $State.Puff.Target = 1.0 + 1.5 * $g
                    $State.Squash.Target = 1.0 + 0.08 * $g
                    $State.ShadowScale.Target = 1.0 + 0.5 * $g
                    $State.Wobble.Target = 0.03 + 0.05 * $g * [Math]::Abs([Math]::Sin($t * 18.0))
                } elseif ($t -lt 0.87) {
                    # Held tight at maximum for a beat (120 ms, like the jump holds).
                    $State.Puff.Target = 2.5
                    $State.Squash.Target = 1.08
                    $State.ShadowScale.Target = 1.5
                    $State.Wobble.Target = 0.02
                } elseif ($t -lt 0.95) {
                    # Burst: gone. Snap so Sloppy actually disappears instead of
                    # easing down, while the shadow and jelly take the impact.
                    $State.Puff.Snap(0.0)
                    $State.Squash.Target = 0.35
                    $State.Wobble.Target = 0.70
                    $State.ShadowScale.Target = 1.90
                } else {
                    # Reappear as a tiny dot and inflate back to the base size;
                    # the vanish and the refill share the same spring, so they blend.
                    $State.Puff.Target = 1.0
                    $State.Squash.Target = 1.0
                    $State.ShadowScale.Target = 1.0
                    $State.Wobble.Target = 0.0
                }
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
            'tornado' {
                $t = $State.TrickTime
                # Keep the chirp under ~2 Hz (13 rad/s): the lean spring
                # (~1.5 Hz) cannot track anything faster, so a higher drive
                # just collapses to a near-static pose.
                $State.Lean.Target = 24.0 * [Math]::Sin(8.0 * $t + 0.5 * $t * $t)
                $State.Wobble.Target = 0.30
                $State.Squash.Target = 1.04
                if (-not $State.TrickHopFired -and $t -gt 0.15 -and $State.TrickPhase -eq 'idle') { $State.TrickHopFired = $true; $State.TrickPhase = 'anticipate'; $State.TrickPhaseTime = 0.0 }
            }
            # Spiro spectacles: each traces its rosette with a slow, readable
            # body sway. All lean drives stay under ~2 Hz so the underdamped
            # spring can actually follow the curve instead of sitting still.
            'rosette' {
                $t = $State.TrickTime
                $State.Lean.Target = 18.0 * [Math]::Sin(1.9 * $t)
                $State.Squash.Target = 1.03 + 0.03 * [Math]::Sin(3.8 * $t)
                $State.Wobble.Target = 0.08
            }
            'lotus' {
                $t = $State.TrickTime
                $State.Puff.Target = 1.0 + 0.12 * [Math]::Sin(1.6 * $t)
                $State.Squash.Target = 1.02
                $State.Lean.Target = 6.0 * [Math]::Sin(0.9 * $t)
            }
            'weave' {
                $t = $State.TrickTime
                $State.Lean.Target = 16.0 * [Math]::Sin(2.4 * $t)
                $State.ShadowScale.Target = 1.06
                $State.Squash.Target = 1.05
            }
            'bloom' {
                $t = $State.TrickTime
                $State.Puff.Target = 1.0 + 0.18 * [Math]::Sin(1.2 * $t)
                $State.Squash.Target = 1.0 - 0.06 * [Math]::Sin(1.2 * $t)
                $State.ShadowScale.Target = 1.12
            }
            'comet' {
                $t = $State.TrickTime
                $State.Lean.Target = 22.0 * [Math]::Sin(2.0 * $t)
                $State.Squash.Target = 1.04
                $State.Wobble.Target = 0.12
                # One launch, late in the performance: the comet leaves and
                # comes home. Fired once, then the timeline owns the hop.
                if (-not $State.TrickHopFired -and $t -gt 1.2 -and $State.TrickPhase -eq 'idle') { $State.TrickHopFired = $true; $State.TrickPhase = 'anticipate'; $State.TrickPhaseTime = 0.0 }
            }
            # Other-family spectacles: particle bursts rather than rosettes.
            'strobe' {
                $t = $State.TrickTime
                $State.Puff.Target = 1.0 + 0.16 * (0.5 + 0.5 * [Math]::Sin(11.0 * $t))
                $State.Lean.Target = 4.0 * [Math]::Sin(7.0 * $t)
                $State.Wobble.Target = 0.20
            }
            'cascade' {
                $t = $State.TrickTime
                $State.Lean.Target = 20.0 * [Math]::Sin(1.7 * $t)
                $State.Wobble.Target = 0.24
                $State.Squash.Target = 1.06 - 0.10 * [Math]::Sin(3.1 * $t)
            }
        }
        # Trick-owned hop timeline: independent of the ambient idle/hop phase.
        if ($State.TrickPhase -ne 'idle') {
            $State.TrickPhaseTime += $Dt
            $trickJump = ($State.Trick -in $script:SlopJumpTricks)
            $trickHop = ($State.Trick -in $script:SlopHopTricks)
            switch ($State.TrickPhase) {
                'anticipate' {
                    $anticipateFor = if ($trickHop) { 0.14 } else { 0.12 }
                    # A jump holds the crouch for a beat so the launch reads.
                    if ($State.Trick -eq 'jump') { $anticipateFor += 0.12 }
                    if ($trickHop) {
                        $State.Squash.Target = if ($trickJump) { 0.40 } else { 0.50 }
                        $State.ShadowScale.Target = 0.66
                        $State.ShadowAlpha.Target = 0.55
                        if ($trickJump) { $State.Lean.Target = 0.0 }
                    }
                    if ($State.TrickPhaseTime -ge $anticipateFor) {
                        $State.TrickPhase = 'airborne'
                        $State.TrickPhaseTime = 0.0
                        $State.TrickY = 0.0
                        $State.TrickVY = if ($trickJump) { -460.0 } elseif ($trickHop) { -300.0 } else { -165.0 }
                        if ($trickHop) {
                            $State.Squash.Target = if ($trickJump) { 1.50 } else { 1.30 }
                            $State.Wobble.Target = 0.26
                            $State.Puff.Target = if ($trickJump) { 1.30 } else { 1.16 }
                        }
                    }
                }
                'airborne' {
                    # A jump hangs at the apex for a beat (inertia), then falls.
                    if ($State.Trick -eq 'jump' -and -not $State.TrickApexHeld -and $State.TrickVY -ge 0) {
                        $State.TrickVY = 0.0
                        $State.TrickApexHold += $Dt
                        if ($State.TrickApexHold -ge 0.12) { $State.TrickApexHeld = $true }
                    } else {
                        $State.TrickVY += 620.0 * $Dt
                        $State.TrickY += $State.TrickVY * $Dt
                    }
                    if ($trickHop) {
                        $State.Squash.Target = if ($State.TrickVY -lt 0) { $(if ($trickJump) { 1.42 } else { 1.26 }) } else { 0.88 }
                        $State.ShadowScale.Target = 0.72
                        $State.ShadowAlpha.Target = 0.18
                    }
                    if ($State.TrickY -ge 0 -and $State.TrickVY -gt 0) {
                        $State.TrickY = 0.0
                        $State.TrickPhase = 'land'
                        $State.TrickPhaseTime = 0.0
                        $State.Squash.Target = if ($trickHop) { $(if ($trickJump) { 0.38 } else { 0.48 }) } else { 0.72 }
                        $State.Wobble.Target = if ($trickHop) { $(if ($trickJump) { 0.42 } else { 0.30 }) } else { 0.18 }
                        $State.ShadowScale.Target = if ($trickHop) { 1.42 } else { 1.22 }
                        $State.ShadowAlpha.Target = if ($trickHop) { 0.70 } else { 0.60 }
                        if ($State.Mood -ne 'thinking' -and $State.Trick -ne 'spin') { $State.Lean.Target = 0.0 }
                        if ($trickHop) { $State.Puff.Target = 1.0 }
                    }
                }
                'land' {
                    $landFor = if ($trickHop) { 0.18 } else { 0.10 }
                    if ($State.TrickPhaseTime -ge $landFor) {
                        $State.TrickPhase = 'idle'
                        $State.TrickPhaseTime = 0.0
                        # Landing impact is over: hand the springs back neutral,
                        # as the ambient machine's Complete-SlopIdleAction does.
                        $State.Squash.Target = 1.0
                        $State.Puff.Target = 1.0
                        $State.Wobble.Target = 0.0
                        $State.ShadowScale.Target = 1.0
                        $State.ShadowAlpha.Target = 0.4
                    }
                }
            }
        }
        # Orb choreography runs last so it wins over each case's one-off face
        # writes: every trick moves through its own pattern sequence.
        $orbStep = Get-SlopTrickFacePattern -Trick $State.Trick -T $State.TrickTime
        if ($orbStep) {
            $State.FaceExpression = [string]$orbStep.Pattern
            $State.FaceSpeed = [double]$orbStep.Speed * (Get-SlopTrickFaceSpeedScale -Trick $State.Trick)
        }
        $trickDuration = if ($script:SlopTrickDurations.ContainsKey($State.Trick)) {
            [double]$script:SlopTrickDurations[$State.Trick]
        } else { 1.0 }
        # Never end mid-air: stop new hops at the deadline, finish once landed.
        if ($State.TrickTime -ge $trickDuration -and $State.TrickPhase -eq 'anticipate' -and $State.TrickPhaseTime -eq 0.0) {
            $State.TrickPhase = 'idle'
        }
        if ($State.TrickTime -ge $trickDuration -and $State.TrickPhase -eq 'idle') {
            $baseline = if ($State.TrickMood) { $State.TrickMood } else { 'idle' }
            $trickOwnMood = if ($State.Trick -in @('dance','celebrate')) { 'success' } else { $null }
            $moodExternallyChanged = ($State.Mood -ne $baseline) -and ($null -eq $trickOwnMood -or $State.Mood -ne $trickOwnMood)
            $restoreMood = if ($moodExternallyChanged) { $State.Mood } else { $baseline }
            $State.Trick = $null
            $State.TrickTime = 0.0
            $State.TrickMood = $null
            $State.FaceSpeed = 1.0
            $State.TrickPhase = 'idle'
            $State.TrickPhaseTime = 0.0
            $State.TrickY = 0.0
            $State.TrickVY = 0.0
            $State.TrickHopFired = $false
            $State.TrickHopCount = 0
            $State.TrickApexHold = 0.0
            $State.TrickApexHeld = $false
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
            $State.NextHopIn = 1.0 + ($State.Random.Next(0, 200)) / 100.0
        }
    }

}

function Update-SlopMotionState {
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [Parameter(Mandatory)][double]$Dt,
        [switch]$ReducedMotion
    )

    Update-SlopSignal -State $State -Dt $Dt
    $State.MoodTime += $Dt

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
            $State.TrickPhase = 'idle'
            $State.TrickPhaseTime = 0.0
            $State.TrickY = 0.0
            $State.TrickVY = 0.0
            $State.TrickHopFired = $false
            $State.TrickHopCount = 0
            $State.TrickApexHold = 0.0
            $State.TrickApexHeld = $false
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
            $State.NextHopIn = 1.0 + ($State.Random.Next(0, 200)) / 100.0
        }
        # Reduced motion also ends any ambient action: otherwise sit/wander
        # persists forever and keeps reporting the pet active.
        if ($State.Phase -ne 'idle') {
            $State.Phase = 'idle'
            $State.PhaseTime = 0.0
        }
        # ...and any active feel, which would otherwise hang forever and resume
        # minutes later when motion is re-enabled.
        if ($State.Feel) {
            $State.Feel = $null
            $State.FeelTime = 0.0
            $State.FaceExpression = 'scattered'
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
            $expandedBody = ($State.Open.Value -ge 0.1)
            if ($State.Mood -eq 'idle' -and $State.NextHopIn -le 0 -and -not $State.Trick) {
                $action = Get-SlopIdleAction -NextHopIn $State.NextHopIn -Random $State.Random -Expanded:$expandedBody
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
                    'wander'     { $State.WanderDx = if (($State.Random.Next(0, 2)) -eq 0) { -30.0 } else { 30.0 } }
                }
                # In the expanded chat the same fidgets play at 60% strength so
                # they read as life, not distraction.
                if ($expandedBody) {
                    $State.Squash.Target = 1.0 + ($State.Squash.Target - 1.0) * 0.6
                    $State.Lean.Target *= 0.6
                    $State.Puff.Target = 1.0 + ($State.Puff.Target - 1.0) * 0.6
                }
            }
        }
        'anticipate' {
            # Ambient hop only: command tricks run their own TrickPhase timeline
            # and Invoke-SlopTrick returns Phase to idle.
            if ($State.PhaseTime -ge 0.12) {
                $State.Phase = 'airborne'
                $State.PhaseTime = 0.0
                $State.Y = 0.0
                $State.VY = -165.0
                $State.FaceExpression = 'ring'
            }
        }
        'airborne' {
            $State.VY += 620.0 * $Dt
            $State.Y += $State.VY * $Dt
            if ($State.Y -ge 0 -and $State.VY -gt 0) {
                $State.Y = 0.0
                $State.Phase = 'land'
                $State.PhaseTime = 0.0
                $State.Squash.Target = 0.72
                $State.Wobble.Target = 0.18
                $State.ShadowScale.Target = 1.22
                $State.ShadowAlpha.Target = 0.60
                $State.FaceExpression = 'ring'
                if ($State.Mood -ne 'thinking') { $State.Lean.Target = 0.0 }
            }
        }
        'land' {
            if ($State.PhaseTime -ge 0.10) {
                Complete-SlopIdleAction -State $State
                $State.HopCount++
            }
        }
        # Every ambient action runs at least 3 s so it is readable.
        'sit'     { if ($State.PhaseTime -ge 3.0) { Complete-SlopIdleAction -State $State } }
        'stretch' { if ($State.PhaseTime -ge 3.0) { Complete-SlopIdleAction -State $State } }
        'wander'  { if ($State.PhaseTime -ge 3.0) { Complete-SlopIdleAction -State $State } }
        'blink'   { if ($State.PhaseTime -ge 3.0) { Complete-SlopIdleAction -State $State } }
        'tilt' {
            $amp = if ($State.Open.Value -ge 0.1) { 0.6 } else { 1.0 }
            $State.Lean.Target = 7.0 * $amp * [Math]::Sin($State.PhaseTime * 5.0)
            if ($State.PhaseTime -ge 3.0) { Complete-SlopIdleAction -State $State }
        }
        'bounce' {
            $amp = if ($State.Open.Value -ge 0.1) { 0.6 } else { 1.0 }
            $State.Squash.Target = 1.0 + 0.12 * $amp * [Math]::Sin($State.PhaseTime * 14.0)
            if ($State.PhaseTime -ge 3.0) { Complete-SlopIdleAction -State $State }
        }
        'peek' { if ($State.PhaseTime -ge 3.0) { Complete-SlopIdleAction -State $State } }
        'yawn' { if ($State.PhaseTime -ge 3.0) { Complete-SlopIdleAction -State $State } }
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
        # A 42 rad/s target is filtered away by the Lean spring (k=90, c=9.5):
        # it rendered as ~0.4 deg instead of the authored 7. Apply the shake
        # directly, like the spin trick's angle, so the alarm actually reads.
        # The phase runs on the mood's own clock, not wall time: the shake
        # starts at a zero crossing and every take looks the same.
        # A running trick owns the lean (Update-SlopTrickState runs later).
        if (-not $State.Trick) {
            $State.Lean.Value = 7.0 * $State.MoodPulse.Value * [Math]::Sin($State.MoodTime * 42.0)
            $State.Lean.Velocity = 0.0
            $State.Lean.Target = $State.Lean.Value
        }
    }
    elseif ($State.Mood -eq 'success') {
        $State.Puff.Target += 0.10 * $State.MoodPulse.Value
    }

    # Held-state calibration: states that stay on screen get a cadence of their
    # own instead of one static pose (see animationmatrix.md - When and why).
    $held = [string]$State.Signal.State
    if ($held -eq 'idle') {
        $State.HeldKind = $null
        $State.HeldTime = 0.0
    } else {
        if ($held -ne $State.HeldKind) {
            $State.HeldKind = $held
            $State.HeldTime = 0.0
            $State.NextCriticalPulse = 0.0
        }
        $State.HeldTime += $Dt
        switch ($held) {
            'approval' {
                # Waiting on the human: slow rock plus a soft pulse every 4 s.
                # Absolute targets, never += : Puff and ShadowScale are not reset
                # every frame, so accumulation grew the body without bound.
                $State.Lean.Target = 2.5 * [Math]::Sin($t * 2.0)
                $p = $State.HeldTime % 4.0
                $k = if ($p -lt 0.6) { [Math]::Sin($p / 0.6 * [Math]::PI) } else { 0.0 }
                $State.Squash.Target = 1.0 + 0.06 * $k
                $State.Puff.Target = 1.0 + 0.08 * $k
                $State.ShadowScale.Target = 1.0 + 0.10 * $k
            }
            'stalled' {
                # No answer yet: slow sway and a lazy blink every 3 s.
                $State.Lean.Target = 1.5 * [Math]::Sin($t * 1.5)
                if (($State.HeldTime % 3.0) -lt 0.3) { $State.Squash.Target = 0.96 }
            }
            'critical' {
                # Sticky alarm: re-arm the shake pulse every 2.5 s. Compare
                # against an explicit deadline so the cadence does not depend on
                # the step size (the old modulo window was coupled to Dt).
                if ($State.HeldTime -ge $State.NextCriticalPulse) {
                    $State.MoodPulse.Value = 1.0
                    $State.MoodPulse.Velocity = 0.0
                    $State.MoodPulse.Target = 0.0
                    $State.NextCriticalPulse = $State.HeldTime + 2.5
                }
            }
            'warning' {
                # One glance toward the problem, then settle.
                if ($State.HeldTime -lt 0.5) { $State.Lean.Target = -8.0 }
            }
        }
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

    Update-SlopFeelState -State $State -Dt $Dt
    Update-SlopTrickState -State $State -Dt $Dt
    # Safety rail: no animation may hand the renderer a runaway scale. A body
    # scaled by tens of times has hung the UI before; clamp the two springs
    # that multiply the whole pet (Puff) or the shadow.
    $State.Puff.Target = [Math]::Min(2.5, [Math]::Max(0.0, [double]$State.Puff.Target))
    $State.ShadowScale.Target = [Math]::Min(4.0, [Math]::Max(0.0, [double]$State.ShadowScale.Target))
    foreach ($s in $allSprings) { $s.Step($Dt) }
    foreach ($w in $State.Weights) { $w.Step($Dt) }
    # Clamp the values too: an underdamped spring can overshoot its clamped
    # target (Puff reached 2.73 on a 2.5 target), which the renderer would show.
    if ($State.Puff.Value -gt 2.5) { $State.Puff.Value = 2.5; if ($State.Puff.Velocity -gt 0.0) { $State.Puff.Velocity = 0.0 } }
    elseif ($State.Puff.Value -lt 0.0) { $State.Puff.Value = 0.0; if ($State.Puff.Velocity -lt 0.0) { $State.Puff.Velocity = 0.0 } }
    if ($State.ShadowScale.Value -gt 4.0) { $State.ShadowScale.Value = 4.0; if ($State.ShadowScale.Velocity -gt 0.0) { $State.ShadowScale.Velocity = 0.0 } }
    elseif ($State.ShadowScale.Value -lt 0.0) { $State.ShadowScale.Value = 0.0; if ($State.ShadowScale.Velocity -lt 0.0) { $State.ShadowScale.Velocity = 0.0 } }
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

function Get-SlopRenderY {
    # Which vertical timeline is on screen: a running trick owns Sloppy's Y,
    # otherwise the ambient hop does.
    param([Parameter(Mandatory)][hashtable]$State)
    if ($State.Trick) { return [double]$State.TrickY }
    return [double]$State.Y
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
    # Body springs: use a wider threshold so ambient micro-motion (breathing and
    # the slow sway, which can reach ~0.6 deg/s) does not force 30fps, while a
    # real impact or settle still does.
    foreach ($spring in @($State.Squash, $State.Lean, $State.Puff, $State.Wobble, $State.ShadowScale, $State.ShadowAlpha)) {
        if ([Math]::Abs($spring.Target - $spring.Value) -gt 0.04) { return $true }
        if ([Math]::Abs($spring.Velocity) -gt 0.75) { return $true }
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
        [Parameter(Mandatory)][ValidateSet('jump','dance','spin','wave','nod','no','wiggle','bow','startle','sleepy','peekaboo','celebrate','flip','stretch','squish','beckon','pop','heartbeat','saturn','tornado','rosette','lotus','weave','bloom','comet','strobe','cascade')][string]$Trick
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
    # A trick is foreground and owns its own timeline: drop any ambient idle
    # action and any inherited mid-air pose before it starts.
    if ($State.Phase -ne 'idle') {
        Complete-SlopIdleAction -State $State
        $State.Y = 0.0
        $State.VY = 0.0
    }
    $State.Trick = $Trick
    $State.TrickTime = 0.0
    $State.TrickHopFired = $false
    $State.TrickHopCount = 0
    $State.TrickApexHold = 0.0
    $State.TrickApexHeld = $false
    $State.TrickPhase = 'idle'
    $State.TrickPhaseTime = 0.0
    $State.TrickY = 0.0
    $State.TrickVY = 0.0
    $State.NextHopIn = 1000.0
    $State.MoodPulse.Value = 1.0
    $State.MoodPulse.Velocity = 0.0
    $State.MoodPulse.Target = 0.0
    switch ($Trick) {
        'jump' {
            $State.TrickPhase = 'anticipate'
            $State.TrickPhaseTime = 0.0
            $State.Squash.Target = 0.52
            $State.Squash.Value = 0.78
            $State.ShadowScale.Target = 0.72
            $State.ShadowAlpha.Target = 0.60
            $State.Wobble.Target = 0.10
        }
        'dance' {
            Set-SlopMotionMood -State $State -Mood 'success'
            $State.Squash.Target = 0.62
            $State.Wobble.Target = 0.22
            $State.Lean.Target = 18.0
        }
        'spin' {
            $State.Lean.Target = 28.0
            $State.Wobble.Target = 0.24
            $State.Squash.Target = 1.12
            $State.Puff.Target = 1.10
        }
        'wave' {
            $State.Lean.Target = -24.0
            $State.Wobble.Target = 0.12
            $State.Squash.Target = 1.06
        }
        'nod' {
            $State.Squash.Target = 0.82
            $State.Puff.Target = 1.08
        }
        'no' {
            $State.Lean.Target = -18.0
            $State.Wobble.Target = 0.16
        }
        'wiggle' {
            $State.Wobble.Target = 0.28
            $State.Squash.Target = 0.92
        }
        'bow' {
            $State.Squash.Target = 0.72
            $State.Lean.Target = 10.0
            $State.ShadowScale.Target = 1.10
        }
        'startle' {
            $State.Squash.Target = 0.55
            $State.Squash.Value = 0.85
            $State.Wobble.Target = 0.30
            $State.Puff.Target = 1.18
        }
        'sleepy' {
            $State.Squash.Target = 0.86
            $State.Puff.Target = 0.96
            $State.Lean.Target = 6.0
        }
        'peekaboo' {
            $State.Lean.Target = -20.0
            $State.Squash.Target = 0.88
        }
        'celebrate' {
            Set-SlopMotionMood -State $State -Mood 'success'
            $State.Squash.Target = 0.58
            $State.Puff.Target = 1.20
            $State.Wobble.Target = 0.24
        }
        'flip' {
            $State.TrickPhase = 'anticipate'
            $State.TrickPhaseTime = 0.0
            $State.Squash.Target = 0.55
            $State.ShadowScale.Target = 0.72
        }
        'stretch' {
            $State.Squash.Target = 1.28
            $State.Puff.Target = 1.10
            $State.Lean.Target = -4.0
        }
        'squish' {
            $State.Squash.Target = 0.58
            $State.Wobble.Target = 0.18
            $State.ShadowScale.Target = 1.18
        }
        'beckon' {
            $State.Lean.Target = -16.0
            $State.Squash.Target = 0.90
            $State.Puff.Target = 1.06
        }
        'pop' {
            $State.Puff.Target = 1.12
            $State.Squash.Target = 1.02
            $State.ShadowScale.Target = 1.06
        }
    }
}

# Only the explicit slash phrase performs a trick. Bare words - even "no",
# "yes" or "sleep" - and ordinary prose always reach the brain, so the pet
# never has to guess whether a message was meant as a command.
function Resolve-SlopTrickCommand {
    param([AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    $pattern = '^/(?:trick\s+)?(jump|dance|spin|wave|nod|yes|no|shake|wiggle|bow|startle|scared|sleepy|sleep|peekaboo|celebrate|yay|party|flip|stretch|squish|beckon|come(?:\s+here)?|pop|heartbeat|saturn|tornado|rosette|lotus|weave|bloom|comet|strobe|cascade)\s*$'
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

# Tricks that keep a deliberately slower orb character; everything else runs
# its phases at the tabled speed.
$script:SlopSlowOrbTricks = @('sleepy', 'heartbeat')

function Get-SlopTrickFaceSpeedScale {
    param([AllowEmptyString()][string]$Trick)
    if ($script:SlopSlowOrbTricks -contains $Trick) { return 0.5 }
    return 1.0
}

# Orb choreography per trick: each phase runs until T reaches Until. Patterns
# must exist in Slop.Face.ps1's ValidateSet; a test pins that. Existing tricks
# are retrofitted here so the whole catalog moves its face, not just the new ones.
$script:SlopTrickOrbPhases = @{
    'jump'           = @(@{ Until = 0.75; Pattern = 'ring'; Speed = 0.8 }, @{ Until = 99; Pattern = 'burst'; Speed = 1.6 })
    'dance'          = @(@{ Until = 0.75; Pattern = 'ring'; Speed = 1.2 }, @{ Until = 1.4; Pattern = 'burst'; Speed = 1.8 }, @{ Until = 99; Pattern = 'spiro-bloom'; Speed = 0.9 })
    'spin'           = @(@{ Until = 0.75; Pattern = 'spiral'; Speed = 1.4 }, @{ Until = 99; Pattern = 'vortex'; Speed = 1.8 })
    'wave'           = @(@{ Until = 0.75; Pattern = 'spiral'; Speed = 0.8 }, @{ Until = 2.8; Pattern = 'wave'; Speed = 0.8 }, @{ Until = 99; Pattern = 'orbit'; Speed = 0.7 })
    'nod'            = @(@{ Until = 0.9; Pattern = 'ring'; Speed = 1.0 }, @{ Until = 99; Pattern = 'double-ring'; Speed = 0.7 })
    'no'             = @(@{ Until = 99; Pattern = 'x'; Speed = 0.9 })
    'wiggle'         = @(@{ Until = 1.2; Pattern = 'zigzag'; Speed = 1.2 }, @{ Until = 3.0; Pattern = 'wave'; Speed = 1.0 }, @{ Until = 99; Pattern = 'zigzag'; Speed = 1.3 })
    'bow'            = @(@{ Until = 0.75; Pattern = 'crescent'; Speed = 0.6 }, @{ Until = 99; Pattern = 'cluster'; Speed = 0.5 })
    'startle'        = @(@{ Until = 0.75; Pattern = 'burst'; Speed = 2.0 }, @{ Until = 99; Pattern = 'cross'; Speed = 1.0 })
    'sleepy'         = @(@{ Until = 1.0; Pattern = 'breath'; Speed = 0.4 }, @{ Until = 99; Pattern = 'crescent'; Speed = 0.3 })
    'peekaboo'       = @(@{ Until = 0.75; Pattern = 'cluster'; Speed = 0.6 }, @{ Until = 1.0; Pattern = 'scattered'; Speed = 0.8 }, @{ Until = 99; Pattern = 'burst'; Speed = 1.4 })
    'celebrate'      = @(@{ Until = 0.75; Pattern = 'burst'; Speed = 1.6 }, @{ Until = 1.5; Pattern = 'star'; Speed = 1.2 }, @{ Until = 99; Pattern = 'spiro-bloom'; Speed = 0.9 })
    'flip'           = @(@{ Until = 0.75; Pattern = 'line'; Speed = 1.2 }, @{ Until = 99; Pattern = 'helix'; Speed = 1.0 })
    'stretch'        = @(@{ Until = 0.75; Pattern = 'helix'; Speed = 0.8 }, @{ Until = 99; Pattern = 'pulse'; Speed = 0.8 })
    'squish'         = @(@{ Until = 0.75; Pattern = 'pulse'; Speed = 1.0 }, @{ Until = 99; Pattern = 'cluster'; Speed = 0.6 })
    'beckon'         = @(@{ Until = 0.75; Pattern = 'heart'; Speed = 0.8 }, @{ Until = 99; Pattern = 'orbit'; Speed = 0.9 })
    'pop'            = @(@{ Until = 0.75; Pattern = 'cluster'; Speed = 0.6 }, @{ Until = 0.87; Pattern = 'pulse'; Speed = 1.2 }, @{ Until = 2.2; Pattern = 'burst'; Speed = 2.4 }, @{ Until = 99; Pattern = 'spiro-bloom'; Speed = 1.0 })
    'heartbeat'      = @(@{ Until = 0.8; Pattern = 'heart'; Speed = 1.0 }, @{ Until = 99; Pattern = 'pulse'; Speed = 0.9 })
    'saturn'         = @(@{ Until = 1.2; Pattern = 'orbit'; Speed = 1.2 }, @{ Until = 99; Pattern = 'double-ring'; Speed = 0.8 })
    'tornado'        = @(@{ Until = 0.8; Pattern = 'spiral'; Speed = 1.6 }, @{ Until = 99; Pattern = 'vortex'; Speed = 2.2 })
    # Spiro spectacles: two-phase rosette tours, five seconds each.
    'rosette'        = @(@{ Until = 0.9; Pattern = 'spiro-calm'; Speed = 0.9 }, @{ Until = 99; Pattern = 'spiro-rose'; Speed = 0.7 })
    'lotus'          = @(@{ Until = 0.9; Pattern = 'spiro-contract'; Speed = 0.9 }, @{ Until = 99; Pattern = 'spiro-bloom'; Speed = 0.7 })
    'weave'          = @(@{ Until = 1.1; Pattern = 'spiro-draw'; Speed = 1.3 }, @{ Until = 99; Pattern = 'spiro-helix'; Speed = 1.0 })
    'bloom'          = @(@{ Until = 1.3; Pattern = 'spiro-bloom'; Speed = 0.7 }, @{ Until = 99; Pattern = 'flower'; Speed = 0.8 })
    'comet'          = @(@{ Until = 1.2; Pattern = 'spiro-shard'; Speed = 1.8 }, @{ Until = 99; Pattern = 'spiro-scan'; Speed = 1.2 })
    # Other-family spectacles: particle bursts instead of rosettes.
    'strobe'         = @(@{ Until = 0.8; Pattern = 'burst'; Speed = 2.4 }, @{ Until = 1.6; Pattern = 'star'; Speed = 1.6 }, @{ Until = 99; Pattern = 'pulse'; Speed = 1.8 })
    'cascade'        = @(@{ Until = 1.0; Pattern = 'vortex'; Speed = 1.6 }, @{ Until = 2.6; Pattern = 'double-ring'; Speed = 1.0 }, @{ Until = 99; Pattern = 'zigzag'; Speed = 1.4 })
}

function Get-SlopTrickFacePattern {
    param([AllowEmptyString()][string]$Trick, [double]$T)
    if ([string]::IsNullOrWhiteSpace($Trick) -or -not $script:SlopTrickOrbPhases.ContainsKey($Trick)) { return $null }
    foreach ($phase in $script:SlopTrickOrbPhases[$Trick]) {
        if ($T -lt [double]$phase.Until) { return @{ Pattern = [string]$phase.Pattern; Speed = [double]$phase.Speed } }
    }
    return $null
}

# Emotional / cognitive / system identities: an orb sequence plus one bounded
# body behaviour, played by /feel <state> and listed by /feels.
$script:SlopFeelCatalog = [ordered]@{
    # Emotional
    happy      = @{ Orbs = @('heart', 'flower', 'orbit');       Body = 'bounce';  Duration = 3.0 }
    curious    = @{ Orbs = @('figure8', 'orbit', 'flower');     Body = 'lean';    Duration = 3.0 }
    thinking   = @{ Orbs = @('spiral', 'spiro-tight', 'orbit'); Body = 'still';   Duration = 3.0 }
    surprised  = @{ Orbs = @('burst', 'cross', 'ring');         Body = 'startle'; Duration = 3.0 }
    confused   = @{ Orbs = @('zigzag', 'random-walk', 'cluster'); Body = 'tilt';  Duration = 3.0 }
    sad        = @{ Orbs = @('crescent', 'breath', 'cluster');  Body = 'deflate'; Duration = 4.0 }
    frustrated = @{ Orbs = @('vortex', 'zigzag', 'cross');      Body = 'tense';   Duration = 3.0 }
    sleepy     = @{ Orbs = @('breath', 'crescent', 'cluster');  Body = 'calm';    Duration = 4.0 }
    excited    = @{ Orbs = @('burst', 'star', 'spiro-bloom');   Body = 'hop';     Duration = 3.0 }
    # Cognitive
    listening  = @{ Orbs = @('ring', 'breath');                 Body = 'lean';    Duration = 3.0 }
    'deep-reasoning' = @{ Orbs = @('spiro-tight', 'pulse');       Body = 'still';   Duration = 3.0 }
    searching  = @{ Orbs = @('orbit', 'figure8');               Body = 'lean';    Duration = 3.0 }
    processing = @{ Orbs = @('helix', 'pulse');                 Body = 'bounce';  Duration = 3.0 }
    generating = @{ Orbs = @('wave', 'spiro-scan');             Body = 'lean';    Duration = 3.0 }
    waiting    = @{ Orbs = @('breath', 'cluster');              Body = 'calm';    Duration = 3.0 }
    paused     = @{ Orbs = @('cluster');                        Body = 'still';   Duration = 3.0 }
    interrupted = @{ Orbs = @('burst', 'ring');                 Body = 'startle'; Duration = 3.0 }
    learning   = @{ Orbs = @('flower', 'spiro-bloom');          Body = 'bounce';  Duration = 3.0 }
    # System
    ready      = @{ Orbs = @('ring', 'orbit');                  Body = 'bounce';  Duration = 3.0 }
    working    = @{ Orbs = @('orbit', 'helix');                 Body = 'bounce';  Duration = 3.0 }
    'tool-executing' = @{ Orbs = @('helix', 'spiro-draw');        Body = 'lean';    Duration = 3.0 }
    'tool-completed' = @{ Orbs = @('star', 'spiro-bloom');        Body = 'bounce';  Duration = 3.0 }
    success    = @{ Orbs = @('spiro-bloom', 'star');            Body = 'hop';     Duration = 3.0 }
    error      = @{ Orbs = @('cross', 'cluster');               Body = 'deflate'; Duration = 2.5 }
    retry      = @{ Orbs = @('vortex', 'ring');                 Body = 'tense';   Duration = 3.0 }
    disconnected = @{ Orbs = @('cluster', 'crescent');          Body = 'deflate'; Duration = 3.0 }
    reconnecting = @{ Orbs = @('spiral', 'orbit');              Body = 'bounce';  Duration = 3.0 }
    'permission-required' = @{ Orbs = @('diamond', 'ring');       Body = 'still';   Duration = 3.0 }
    cancelled  = @{ Orbs = @('cluster', 'breath');              Body = 'deflate'; Duration = 3.0 }
    'privacy-mode' = @{ Orbs = @('crescent', 'cluster');          Body = 'calm';    Duration = 3.0 }
    sleeping   = @{ Orbs = @('breath', 'crescent');             Body = 'calm';    Duration = 4.0 }
}

function Invoke-SlopFeel {
    # Start a feel from a clean latch so a preceding trick or feel cannot
    # suppress its hop body.
    param([Parameter(Mandatory)][hashtable]$State, [Parameter(Mandatory)][string]$Name)
    $State.Feel = $Name
    $State.FeelTime = 0.0
    $State.TrickHopFired = $false
}

function Resolve-SlopFeelCommand {
    # '/feel <state>' plays one state; a bare /feel or /feels lists them.
    param([AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    $m = [regex]::Match($Text.Trim(), '^/feels?(?:\s+(.+))?$', 'IgnoreCase')
    if (-not $m.Success) { return $null }
    $name = $m.Groups[1].Value.Trim().ToLowerInvariant()
    if ([string]::IsNullOrWhiteSpace($name)) { return '__list__' }
    if ($script:SlopFeelCatalog.Keys -contains $name) { return $name }
    return $null
}
