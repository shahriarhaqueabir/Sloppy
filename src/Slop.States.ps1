# src/Slop.States.ps1
# The semantic state catalog: one signature per situation. Pure data and math,
# no WPF. See docs/superpowers/specs/2026-12-20-state-visual-language-design.md.
#
# A signature is the triad (Hue/HueVariant, Fill, Orbs) plus Body motion.
# Uniqueness rule: any two semantic states share at most one of Hue, Fill,
# Orbs, Body. Test-SlopStateUniqueness enforces it.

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
