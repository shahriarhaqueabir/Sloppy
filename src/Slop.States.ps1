# src/Slop.States.ps1
# The semantic state catalog: one signature per situation. Pure data and math,
# no WPF. See docs/superpowers/specs/2026-12-20-state-visual-language-design.md.
#
# A signature is the triad (Hue/HueVariant, Fill, Orbs) plus Body motion.
# Uniqueness rule: any two semantic states share at most one of Hue, Fill,
# Orbs, Body. Test-SlopStateUniqueness enforces it.

# Orbs advance one slice at a time while a state is on screen. The shell uses
# the same value to cap face blends so a pattern change always settles inside
# its slice instead of restarting half-way through.
$script:SlopStateOrbSliceSeconds = 1.0

$script:SlopStateCatalog = [ordered]@{
    'ready'      = @{ Id='ready';      Lane='ambient';   Rank=7; Says="I'm fine.";                        Hue='self';    HueVariant=$null;        Fill='steady';   FillLevel='dynamic'; FillSeconds=3.0; Speed=0.3; Orbs=@();                         Body='breath'; Play=$false; Performance=$false; Duration=0.0; Source='idle' }
    'busy'       = @{ Id='busy';       Lane='ambient';   Rank=5; Says="I'm on it.";                       Hue='work';    HueVariant=$null;        Fill='rising';   FillLevel='dynamic'; FillSeconds=3.0; Speed=1.0; Orbs=@('spiro-draw','spiro-helix'); Body='sway';   Play=$false; Performance=$false; Duration=0.0; Source='thinking|working|tool' }
    'background' = @{ Id='background'; Lane='ambient';   Rank=6; Says="I'm doing something without you."; Hue='work';    HueVariant='dim';        Fill='sweep';    FillLevel='dynamic'; FillSeconds=4.0; Speed=0.5; Orbs=@('helix');                  Body='calm';   Play=$false; Performance=$false; Duration=0.0; Source='schedule' }
    'stuck'      = @{ Id='stuck';      Lane='ambient';   Rank=4; Says='No answer yet.';                   Hue='work';    HueVariant='desaturated'; Fill='draining'; FillLevel='dynamic'; FillSeconds=4.0; Speed=0.5; Orbs=@('spiro-fade');            Body='blink';  Play=$false; Performance=$false; Duration=0.0; Source='stalled' }
    'offline'    = @{ Id='offline';    Lane='ambient';   Rank=3; Says="I can't reach anything.";          Hue='net';     HueVariant='drained';     Fill='draining'; FillLevel='dynamic'; FillSeconds=5.0; Speed=0.5; Orbs=@('crescent');             Body='settle'; Play=$false; Performance=$false; Duration=0.0; Source='offline' }
    'pressure'   = @{ Id='pressure';   Lane='ambient';   Rank=2; Says='This machine is straining.';       Hue='machine'; HueVariant=$null;        Fill='rising';   FillLevel='dynamic'; FillSeconds=1.5; Speed=1.0; Orbs=@('grid');                 Body='wobble'; Play=$false; Performance=$false; Duration=0.0; Source='sense' }
    'listening'  = @{ Id='listening';  Lane='ambient';   Rank=0; Says='Mic or camera is live.';           Hue='private'; HueVariant=$null;        Fill='pulse';    FillLevel='dynamic'; FillSeconds=2.0; Speed=1.0; Orbs=@('ring');                 Body='still';  Play=$false; Performance=$false; Duration=0.0; Source='privacy:mic' }
    'watching'   = @{ Id='watching';   Lane='ambient';   Rank=1; Says='I can see screen or clipboard.';   Hue='private'; HueVariant='magenta';     Fill='sweep';    FillLevel='dynamic'; FillSeconds=4.0; Speed=0.5; Orbs=@('diamond');              Body='lean';   Play=$false; Performance=$false; Duration=0.0; Source='privacy:screen' }
    'needs-you'  = @{ Id='needs-you';  Lane='attention'; Rank=0; Says='Decide for me.';                  Hue='work';    HueVariant=$null;        Fill='pulse';    FillLevel='dynamic'; FillSeconds=2.0; Speed=1.0; Orbs=@('spiro-rose');           Body='rock';   Play=$false; Performance=$false; Duration=0.0; Source='approval' }
    'problem'    = @{ Id='problem';    Lane='attention'; Rank=1; Says='Something failed.';               Hue='alert';   HueVariant=$null;        Fill='flicker';  FillLevel='dynamic'; FillSeconds=1.0; Speed=1.0; Orbs=@('cross');               Body='shake';  Play=$false; Performance=$false; Duration=3.0; Source='error|critical' }
    'careful'    = @{ Id='careful';    Lane='attention'; Rank=2; Says='Degraded, still running.';        Hue='alert';   HueVariant='edge';       Fill='steady';   FillLevel=0.5;       FillSeconds=3.0; Speed=0.5; Orbs=@('spiro-shard');          Body='glance'; Play=$false; Performance=$false; Duration=4.0; Source='warning' }
    'done'       = @{ Id='done';       Lane='attention'; Rank=3; Says='It worked.';                      Hue='ok';      HueVariant=$null;        Fill='rising';   FillLevel=1.0;       FillSeconds=3.0; Speed=1.0; Orbs=@('spiro-bloom','burst'); Body='hop';    Play=$false; Performance=$false; Duration=3.0; Source='success' }
}

function Get-SlopStateCatalog { return @($script:SlopStateCatalog.Values) }

function Get-SlopStateById {
    param([Parameter(Mandatory)][string]$Id)
    return $script:SlopStateCatalog[$Id]
}

# Performance states (tricks) live beside the semantic catalog: they take part
# in precedence but not in the 12-state uniqueness rule. Their timelines stay
# in Slop.Motion.ps1; this table only registers their identity.
$script:SlopPerformanceStates = [ordered]@{}

function Register-SlopPerformanceState {
    param(
        [Parameter(Mandatory)][string]$Id,
        [string[]]$Orbs = @(),
        [string]$Body = 'hop',
        [double]$Duration = 3.0
    )
    $script:SlopPerformanceStates[$Id] = @{
        Id = $Id; Lane = 'attention'; Rank = 9; Says = ''
        Hue = 'work'; HueVariant = $null; Fill = 'rising'; FillLevel = 1.0
        FillSeconds = $Duration; Speed = 1.0; Orbs = @($Orbs); Body = $Body
        Play = $false; Performance = $true; Duration = $Duration; Source = "trick:$Id"
    }
}

function Get-SlopPerformanceState {
    param([Parameter(Mandatory)][string]$Id)
    return $script:SlopPerformanceStates[$Id]
}

# Seeds the performance table from the trick registry that lives in
# Slop.Motion.ps1. The trick timelines stay there; this only registers their
# identity, orb vocabulary and duration for the resolver.
function Initialize-SlopPerformanceStates {
    param(
        [Parameter(Mandatory)][hashtable]$Durations,
        [hashtable]$OrbPhases = @{}
    )
    foreach ($name in $Durations.Keys) {
        $orbs = @()
        if ($OrbPhases.ContainsKey($name)) {
            $orbs = @($OrbPhases[$name] | ForEach-Object { [string]$_.Pattern })
        }
        Register-SlopPerformanceState -Id "trick:$name" -Orbs $orbs -Body 'hop' -Duration ([double]$Durations[$name])
    }
}

function Get-SlopStateBySource {
    param([string]$Kind, [string]$Lane)
    if (-not $Kind) { return $null }
    foreach ($e in Get-SlopStateCatalog) {
        if ($e.Lane -ne $Lane) { continue }
        if ($Kind -in @($e.Source -split '\|')) { return $e }
    }
    return $null
}

function Resolve-SlopState {
    param(
        [AllowNull()][hashtable]$Signal = $null,
        [string]$ActiveTrick = '',
        [string]$AmbientHint = ''
    )
    $kind = if ($Signal) { [string]$Signal.Kind } else { 'idle' }

    # 1. Explicit attention signals own the ball.
    $attention = Get-SlopStateBySource -Kind $kind -Lane 'attention'
    if ($attention) { return $attention }

    # 2. A performance (trick) outranks ambient life.
    if ($ActiveTrick) {
        $performance = Get-SlopPerformanceState -Id $ActiveTrick
        if ($performance) { return $performance }
    }

    # 3. OS/workstation hint from Sense, reminders or connectivity.
    if ($AmbientHint) {
        $hint = Get-SlopStateById -Id $AmbientHint
        if ($hint -and $hint.Lane -eq 'ambient') { return $hint }
    }

    # 4. The ambient meaning of the current signal.
    $ambient = Get-SlopStateBySource -Kind $kind -Lane 'ambient'
    if ($ambient) { return $ambient }

    return Get-SlopStateById -Id 'ready'
}

function Get-SlopStateFill {
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [double]$Seconds = 0.0,
        [double]$Level = 0.0
    )
    $period = [Math]::Max(0.001, [double]$State.FillSeconds)
    $t = if ($Seconds -lt 0) { 0.0 } else { $Seconds }
    switch ([string]$State.Fill) {
        'steady' {
            if ($State.FillLevel -is [ValueType] -and $State.FillLevel -ne 'dynamic') { return [double]$State.FillLevel }
            return 0.5
        }
        'rising' {
            $phase = if ($State.Lane -eq 'attention') { [Math]::Min(1.0, $t / $period) } else { ($t % $period) / $period }
            if ($Level -gt 0) { return $Level * 0.5 + 0.5 * $phase }
            return $phase
        }
        'draining' { return 1.0 - (($t % $period) / $period) }
        'pulse' {
            return 0.5 + 0.5 * [Math]::Sin(2.0 * [Math]::PI * [double]$State.Speed * $t)
        }
        'flicker' {
            $step = [Math]::Floor($t * 12.0)
            $h = (($step * 1103515245 + 12345) -band 0x7fffffff) / 0x7fffffff
            return [double]$h
        }
        'sweep' { return ($t % $period) / $period }
        default { return 0.5 }
    }
}

function Get-SlopStateOverlayAlpha {
    param([Parameter(Mandatory)][hashtable]$State)
    $lane = if ($State.Lane -eq 'attention') { 'attention' } else { 'ambient' }
    $token = "state.overlay.$lane.alpha"
    $value = $null
    if (Get-Command Get-SlopDesignToken -ErrorAction SilentlyContinue) {
        try { $value = Get-SlopDesignToken -Name $token } catch { $value = $null }
    }
    # The alpha tokens arrive with the design-token task; until then the
    # documented constants are the defaults and the tokens override them.
    if ($null -eq $value) { $value = if ($lane -eq 'attention') { 0.90 } else { 0.35 } }
    return [double]$value
}

function Get-SlopPressureLevel {
    param([string]$SenseKind = '')
    switch ($SenseKind) {
        'ram'  { return 0.9 }
        'disk' { return 0.8 }
        'cpu'  { return 0.7 }
        default { return 0.0 }
    }
}

function Get-SlopTopPressureKind {
    # The most severe fresh alert, independent of the order Sense reported it.
    param([string[]]$Kinds = @())
    $best = ''
    $bestLevel = -1.0
    foreach ($k in $Kinds) {
        $level = Get-SlopPressureLevel -SenseKind $k
        if ($level -gt $bestLevel) { $bestLevel = $level; $best = $k }
    }
    return $best
}

function Get-SlopStateHasBacking {
    # Attention overlays sit on a thin neutral backing so the user's base
    # colour cannot shift the state hue; ambient overlays blend instead.
    param([Parameter(Mandatory)][hashtable]$State)
    return ($State.Lane -eq 'attention')
}

function Get-SlopAmbientHint {
    param(
        [string]$SenseKind = '',
        [bool]$ReminderActive = $false,
        [bool]$Offline = $false,
        [string]$PrivacyChannel = ''
    )
    # Ordered by the catalog's ambient ranks: privacy (0/1), pressure (2),
    # offline (3), background (6).
    switch ($PrivacyChannel) {
        'mic'       { return 'listening' }
        'camera'    { return 'listening' }
        'screen'    { return 'watching' }
        'clipboard' { return 'watching' }
    }
    if ((Get-SlopPressureLevel -SenseKind $SenseKind) -gt 0) { return 'pressure' }
    if ($Offline) { return 'offline' }
    if ($ReminderActive) { return 'background' }
    return ''
}

function Get-SlopStateOrbPattern {
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [double]$Seconds = 0.0
    )
    $orbs = @($State.Orbs)
    if ($orbs.Count -eq 0) { return $null }
    $slice = $script:SlopStateOrbSliceSeconds
    $index = [int][Math]::Floor([Math]::Max(0.0, $Seconds) / $slice) % $orbs.Count
    return [string]$orbs[$index]
}

function Get-SlopStatePaletteRole {
    param([Parameter(Mandatory)][hashtable]$State)
    switch ([string]$State.Hue) {
        'self'    { return 'focus' }
        'work'    { return 'thinking' }
        'alert'   { return 'error' }
        'ok'      { return 'success' }
        'private' { return 'private' }
        'machine' { return 'machine' }
        'net'     { return 'net' }
        default   { return 'focus' }
    }
}

function Test-SlopStateUniqueness {
    $entries = Get-SlopStateCatalog
    $collisions = [System.Collections.Generic.List[string]]::new()
    for ($i = 0; $i -lt $entries.Count; $i++) {
        for ($j = $i + 1; $j -lt $entries.Count; $j++) {
            $a = $entries[$i]; $b = $entries[$j]
            $shared = 0
            if ($a.Hue -eq $b.Hue) { $shared++ }
            if ($a.Fill -eq $b.Fill) { $shared++ }
            if ((@($a.Orbs) -join '|') -eq (@($b.Orbs) -join '|')) { $shared++ }
            if ($a.Body -eq $b.Body) { $shared++ }
            if ($shared -gt 1) { $collisions.Add("$($a.Id) vs $($b.Id): $shared shared axes") }
        }
    }
    return @($collisions)
}
