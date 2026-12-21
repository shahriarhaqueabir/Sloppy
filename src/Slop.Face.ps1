# src/Slop.Face.ps1 — a soft field of alive pixels with switchable expression patterns.
# Geometry, colour and opacity come from the pure design-token layer.
$ErrorActionPreference = 'Stop'

$designModule = Join-Path $PSScriptRoot 'Slop.Design.ps1'
if (Test-Path -LiteralPath $designModule) { . $designModule }

$script:FaceDots = $null
$script:FaceLastPattern = $null
$script:FaceTransition = 1.0
$script:FaceLastTime = 0.0
$script:FaceFromNx = @()
$script:FaceFromNy = @()
$script:FaceToNx = @()
$script:FaceToNy = @()
# Last rendered normalised positions. A pattern change interrupted mid-blend
# restarts from here so the field never jumps to the old target formation.
$script:FaceCurrentNx = @()
$script:FaceCurrentNy = @()
$script:FacePatternStartTime = 0.0
$script:FaceDrawSeconds = 0.75
$script:FaceBaseColors = $null
# Spirograph rosettes: hypotrochoid x = (R-r)cos(t) + d cos((R-r)/r t),
# y = (R-r)sin(t) - d sin((R-r)/r t). Turns is how many times the pen wraps
# the ring across the 32 dots, hand-picked per pattern so no rosette aliases.
$script:FaceSpiro = @{
    'spiro-calm'     = @{ Ring = 7;  Inner = 3; Offset = 5; Turns = 3; Palette = 'focus' }
    'spiro-orbit'    = @{ Ring = 5;  Inner = 2; Offset = 4; Turns = 2; Palette = 'focus' }
    'spiro-tight'    = @{ Ring = 9;  Inner = 4; Offset = 6; Turns = 4; Palette = 'thinking' }
    'spiro-draw'     = @{ Ring = 8;  Inner = 3; Offset = 6; Turns = 3; Palette = 'focus' }
    'spiro-helix'    = @{ Ring = 11; Inner = 5; Offset = 3; Turns = 5; Palette = 'focus' }
    'spiro-rose'     = @{ Ring = 8;  Inner = 3; Offset = 7; Turns = 3; Palette = 'accent' }
    'spiro-fade'     = @{ Ring = 6;  Inner = 3; Offset = 4; Turns = 3; Palette = 'primary' }
    'spiro-shard'    = @{ Ring = 6;  Inner = 4; Offset = 6; Turns = 2; Palette = 'thinking' }
    'spiro-bloom'    = @{ Ring = 10; Inner = 4; Offset = 8; Turns = 2; Palette = 'success' }
    'spiro-heavy'    = @{ Ring = 4;  Inner = 3; Offset = 6; Turns = 3; Palette = 'thinking' }
    'spiro-fever'    = @{ Ring = 10; Inner = 3; Offset = 5; Turns = 3; Palette = 'error' }
    'spiro-contract' = @{ Ring = 6;  Inner = 5; Offset = 2; Turns = 5; Palette = 'thinking' }
    'spiro-scan'     = @{ Ring = 12; Inner = 1; Offset = 6; Turns = 2; Palette = 'focus' }
}
$script:FacePalette = @{
    focus    = @('text.focus', 'text.accent', 'text.primary')
    thinking = @('text.thinking', 'text.focus', 'text.primary')
    success  = @('text.success', 'text.focus', 'text.primary')
    error    = @('text.error', 'text.accent', 'text.primary')
    accent   = @('text.accent', 'text.focus', 'text.primary')
    primary  = @('text.primary', 'text.focus', 'text.accent')
    private  = @('text.private', 'text.accent', 'text.primary')
    machine  = @('text.machine', 'text.thinking', 'text.primary')
    net      = @('text.net', 'text.focus', 'text.primary')
}

# The public pattern catalog. Keep in sync with Update-SlopFaceLayer's
# ValidateSet; a test compares the two so they cannot drift.
$script:SlopFacePatterns = @(
    'scattered', 'ring', 'cluster', 'line', 'spiral', 'wave', 'orbit', 'pulse',
    'double-ring', 'grid', 'cross', 'x', 'star', 'heart', 'figure8', 'vortex',
    'random-walk', 'breath', 'zigzag', 'flower', 'helix', 'diamond', 'triangle',
    'crescent', 'burst', 'smile',
    'spiro-calm', 'spiro-orbit', 'spiro-tight', 'spiro-draw', 'spiro-helix',
    'spiro-rose', 'spiro-fade', 'spiro-shard', 'spiro-bloom', 'spiro-heavy',
    'spiro-fever', 'spiro-contract', 'spiro-scan'
)

function Get-SlopFacePatternNames { return @($script:SlopFacePatterns) }

# Patterns with per-dot particle state. Everything else is a closed-form
# formation (or a rosette, which has its own draw-on branch).
$script:SlopFaceDynamicPatterns = @('burst', 'vortex', 'random-walk')

function Get-SlopFacePatternKind {
    param([AllowEmptyString()][string]$Pattern)
    if ($script:FaceSpiro.ContainsKey($Pattern)) { return 'rosette' }
    if ($script:SlopFaceDynamicPatterns -contains $Pattern) { return 'dynamic' }
    return 'formation'
}

# Transition profiles: a reaction should land fast, a rosette deserves time.
# Long holds (10 s per pattern) earn long, overlapping blends.
$script:SlopFaceTransitionProfiles = @{ fast = 1.00; normal = 1.00; elaborate = 1.60 }

function Get-SlopFaceTransitionSeconds {
    param([AllowEmptyString()][string]$Style = 'normal')
    if ($script:SlopFaceTransitionProfiles.ContainsKey($Style)) { return [double]$script:SlopFaceTransitionProfiles[$Style] }
    return 0.35
}

# Angular multipliers per pattern (experimental tuning from the 2026-12-11
# review). Lower is calmer. Patterns absent here keep their formula's own value.
$script:SlopFaceAngular = @{
    ring   = 0.55
    spiral = 0.35
    orbit  = 0.45
    star   = 0.30
    helix  = 0.45
}

function Get-SlopFacePatternAngular {
    param([AllowEmptyString()][string]$Pattern)
    if ($script:SlopFaceAngular.ContainsKey($Pattern)) { return [double]$script:SlopFaceAngular[$Pattern] }
    return 1.0
}

function Get-SlopFaceTransitionStyle {
    param([AllowEmptyString()][string]$Pattern)
    switch (Get-SlopFacePatternKind -Pattern $Pattern) {
        'dynamic' { return 'fast' }
        'rosette' { return 'elaborate' }
        default   { return 'normal' }
    }
}

function Get-SlopFacePatternSpeed {
    param([AllowEmptyString()][string]$Pattern)
    switch -Exact ($Pattern) {
        'spiro-calm' { 0.25 } 'smile' { 0.2 } 'heart' { 0.25 } 'wave' { 0.5 }
        'spiro-tight' { 0.8 } 'spiro-draw' { 1.5 } 'spiro-helix' { 1.5 } 'spiro-bloom' { 1.2 }
        'spiro-rose' { 0.5 } 'spiro-fade' { 0.15 } 'spiro-shard' { 0.6 } 'spiro-scan' { 0.6 }
        'spiro-heavy' { 0.2 } 'spiro-fever' { 1.0 } 'spiro-contract' { 0.4 } 'cross' { 0.8 }
        'ring' { 1.0 } 'line' { 1.0 } 'spiral' { 0.5 }
        default { 0.3 }
    }
}

function Get-SlopOrbCatalogText {
    # Grouped so /orbs is readable: shapes, motion, rosettes.
    $rosettes = @($script:SlopFacePatterns | Where-Object { $_ -like 'spiro-*' })
    $shapes = @('scattered','ring','cluster','line','cross','grid','star','heart','orbit','double-ring','burst','smile','diamond','triangle','crescent','flower')
    $motionPatterns = @($script:SlopFacePatterns | Where-Object { $_ -notlike 'spiro-*' -and $shapes -notcontains $_ })
    return ('Orb patterns - shapes: ' + ($shapes -join ', ') +
        ' | motion: ' + ($motionPatterns -join ', ') +
        ' | rosettes: ' + ($rosettes -join ', ') +
        '. Use /orb <name>; /wave is a trick.')
}

function Resolve-SlopOrbCommand {
    # Every pattern is its own slash command (/heart, /spiro-rose, ...), and
    # '/orb <pattern>' is the explicit form. Returns the pattern name,
    # '__list__' for a bare /orb or /orbs, or $null. The caller checks tricks
    # first, so a name shared with a trick (/wave) keeps the trick.
    param([AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    $trim = $Text.Trim()
    $m = [regex]::Match($trim, '^/orbs?(?:\s+(.+))?$', 'IgnoreCase')
    if ($m.Success) {
        $name = $m.Groups[1].Value.Trim().ToLowerInvariant()
        if ([string]::IsNullOrWhiteSpace($name)) { return '__list__' }
        if ($script:SlopFacePatterns -contains $name) { return $name }
        return $null
    }
    $bare = [regex]::Match($trim, '^/([a-z0-9][a-z0-9-]*)$', 'IgnoreCase')
    if ($bare.Success) {
        $name = $bare.Groups[1].Value.ToLowerInvariant()
        if ($script:SlopFacePatterns -contains $name) { return $name }
    }
    return $null
}

function Update-SlopFaceParticles {
    # Lightweight per-dot physics for dynamic patterns. Deterministic: every
    # force derives from the dot's seeded Phase/Freq, never from Get-Random.
    param(
        [Parameter(Mandatory)][object[]]$Dots,
        [Parameter(Mandatory)][string]$Mode,
        [double]$Time = 0.0,
        [double]$Dt = 0.016,
        [double]$Speed = 1.0
    )
    $step = [Math]::Min(0.1, [Math]::Max(0.0, $Dt)) * [Math]::Max(0.1, $Speed)
    foreach ($d in $Dots) {
        if ($d.ParticleMode -ne $Mode) {
            $d.PX = [double]$d.X
            $d.PY = [double]$d.Y
            $d.VX = 0.0
            $d.VY = 0.0
            $d.ParticleMode = $Mode
        }
        $dx = [double]$d.PX - 0.5
        $dy = [double]$d.PY - 0.5
        $r = [Math]::Sqrt($dx * $dx + $dy * $dy)
        $seed = [double]$d.Phase
        switch ($Mode) {
            'burst' {
                # Radial impulse that decays: an actual explosion, then drift.
                $dirX = if ($r -lt 0.001) { [Math]::Cos($seed) } else { $dx / $r }
                $dirY = if ($r -lt 0.001) { [Math]::Sin($seed) } else { $dy / $r }
                $impulse = 4.0 * [Math]::Exp(-2.0 * $Time)
                $d.VX += $dirX * $impulse * $step
                $d.VY += $dirY * $impulse * $step
                $d.VX *= (1.0 - 1.5 * $step)
                $d.VY *= (1.0 - 1.5 * $step)
            }
            'vortex' {
                # Steer toward a rotating ring whose radius shrinks and whose
                # angular rate rises: velocity-based attraction with damping,
                # so the spirals tighten instead of flying outward.
                $targetR = 0.06 + 0.34 * [Math]::Exp(-0.5 * $Time)
                $omega = 1.6 + 3.0 * (0.40 - [Math]::Min(0.40, $targetR))
                $angle = $seed + $Time * $omega
                $targetX = 0.5 + [Math]::Cos($angle) * $targetR
                $targetY = 0.5 + [Math]::Sin($angle) * $targetR
                $d.VX += ($targetX - [double]$d.PX) * 10.0 * $step
                $d.VY += ($targetY - [double]$d.PY) * 10.0 * $step
                $d.VX *= (1.0 - 3.0 * $step)
                $d.VY *= (1.0 - 3.0 * $step)
            }
            'random-walk' {
                # Smooth bounded noise per dot: independent, not a rigid rotation.
                $n1 = [Math]::Sin($Time * (0.9 + [double]$d.Freq) + $seed)
                $n2 = [Math]::Cos($Time * (0.8 + [double]$d.Freq * 0.7) + $seed * 1.7)
                $d.VX += $n1 * 0.8 * $step
                $d.VY += $n2 * 0.8 * $step
                $d.VX *= (1.0 - 1.5 * $step)
                $d.VY *= (1.0 - 1.5 * $step)
            }
        }
        $d.PX = [Math]::Min(1.0, [Math]::Max(0.0, [double]$d.PX + [double]$d.VX * $step))
        $d.PY = [Math]::Min(1.0, [Math]::Max(0.0, [double]$d.PY + [double]$d.VY * $step))
    }
}

function Initialize-SlopFaceDots {
    param(
        [int]$Count = ([int](Get-SlopDesignToken -Name 'face.count')),
        [int]$Seed = 1337
    )
    $rng = New-Object System.Random($Seed)
    $dots = @()
    # Light text roles double as particle colours: they stay legible over the
    # dark glass backplate and match the status palette used elsewhere.
    $palette = @(
        (Get-SlopDesignToken -Name 'text.focus'),
        (Get-SlopDesignToken -Name 'text.thinking'),
        (Get-SlopDesignToken -Name 'text.success'),
        (Get-SlopDesignToken -Name 'text.error'),
        (Get-SlopDesignToken -Name 'text.accent'),
        (Get-SlopDesignToken -Name 'text.primary')
    )
    $minSize = [double](Get-SlopDesignToken -Name 'face.size.min')
    $maxSize = [double](Get-SlopDesignToken -Name 'face.size.max')
    for ($i = 0; $i -lt $Count; $i++) {
        $dots += @{
            X = $rng.NextDouble()
            Y = $rng.NextDouble()
            Phase = $rng.NextDouble() * 6.283
            Freq = 0.6 + $rng.NextDouble() * 1.4
            Size = $minSize + $rng.NextDouble() * ($maxSize - $minSize)
            Color = $palette[$rng.Next($palette.Count)]
            # Particle state for dynamic patterns (normalized units, per second).
            PX = 0.5; PY = 0.5; VX = 0.0; VY = 0.0; ParticleMode = ''
        }
    }
    $script:FaceDots = $dots
}

# Idle repertoire. A 60 s loop that tours the interesting patterns - warm
# shapes, moving formations and rosettes - so a long idle stretch keeps
# changing character instead of repeating one motif. Each pattern holds for
# 10 s. Any non-idle signal resets the clock in the shell, so the sequence
# always starts fresh.
$script:IdleFacePatternSeconds = 10.0
$script:IdleFaceRepertoire = @(
    'spiro-calm', 'flower', 'spiro-rose',
    'spiro-bloom', 'double-ring', 'spiro-scan'
)
function Get-SlopIdleFacePattern {
    param([double]$Seconds = 0.0)
    $loop = $script:IdleFacePatternSeconds * $script:IdleFaceRepertoire.Count
    $phase = if ($Seconds -lt 0) { 0.0 } else { $Seconds % $loop }
    $index = [int][Math]::Floor($phase / $script:IdleFacePatternSeconds)
    if ($index -ge $script:IdleFaceRepertoire.Count) { $index = $script:IdleFaceRepertoire.Count - 1 }
    return $script:IdleFaceRepertoire[$index]
}

function Get-SlopChatFacePattern {
    # The expanded chat shares the idle repertoire exactly: one 10 s pattern at a
    # time, no extra opening accent that would shift the sequence.
    param([double]$Seconds = 0.0)
    return Get-SlopIdleFacePattern -Seconds $Seconds
}

function New-SlopFaceLayer {
    param([int]$Seed = 1337)
    if (-not $script:FaceDots) { Initialize-SlopFaceDots -Seed $Seed }
    $canvas = New-Object System.Windows.Controls.Canvas
    $canvas.IsHitTestVisible = $false
    foreach ($d in $script:FaceDots) {
        $e = New-Object System.Windows.Shapes.Ellipse
        $e.Width = $d.Size * 2
        $e.Height = $d.Size * 2
        $e.Fill = [System.Windows.Media.BrushConverter]::new().ConvertFromString($d.Color)
        $canvas.Children.Add($e) | Out-Null
    }
    return $canvas
}

function Update-SlopFaceLayer {
    param(
        [Parameter(Mandatory)]$Target,
        [double]$Time = 0.0,
        [double]$Speed = 1.0,
        [double]$Width = 100.0,
        [double]$Height = 100.0,
        [bool]$Frozen = $false,
        [ValidateSet('scattered','ring','cluster','line','spiral','wave','orbit','pulse','double-ring','grid','cross','x','star','heart','figure8','vortex','random-walk','breath','zigzag','flower','helix','diamond','triangle','crescent','burst',
            'smile','spiro-calm','spiro-orbit','spiro-tight','spiro-draw','spiro-helix','spiro-rose','spiro-fade','spiro-shard','spiro-bloom','spiro-heavy','spiro-fever','spiro-contract','spiro-scan')][string]$Pattern = 'scattered',
        [double]$Inset = 3.0,
        [double]$MaxBlendSeconds = 0.0
    )
    if (-not $script:FaceDots) { Initialize-SlopFaceDots }
    $phaseTime = if ($Frozen) { 0.0 } else { $Time }
    $w = [Math]::Max(10.0, $Width - 2 * $Inset)
    $h = [Math]::Max(10.0, $Height - 2 * $Inset)
    $count = [double]$script:FaceDots.Count
    $scatter = [double](Get-SlopDesignToken -Name 'face.scatter')

    # Transition tracking: blend between pattern states (1.0-1.6 s by profile,
    # capped by the caller when a state's orbs swap inside their slice).
    $patternChanged = ($script:FaceLastPattern -ne $Pattern)
    if ($patternChanged) {
        if ($script:FaceCurrentNx.Count -eq $script:FaceDots.Count) {
            $script:FaceFromNx = @($script:FaceCurrentNx)
            $script:FaceFromNy = @($script:FaceCurrentNy)
        } elseif ($script:FaceToNx.Count -eq $script:FaceDots.Count) {
            $script:FaceFromNx = @($script:FaceToNx)
            $script:FaceFromNy = @($script:FaceToNy)
        } else {
            $script:FaceFromNx = @(); $script:FaceFromNy = @()
            for ($i = 0; $i -lt $script:FaceDots.Count; $i++) {
                $script:FaceFromNx += $script:FaceDots[$i].X
                $script:FaceFromNy += $script:FaceDots[$i].Y
            }
        }
        $script:FaceTransition = 0.0
        $script:FaceLastPattern = $Pattern
    }
    if ($Frozen) {
        $script:FaceTransition = 1.0
        $tEase = 1.0
        $opacity = 1.0
    } else {
        $dt = if ($script:FaceLastTime -gt 0 -and $Time -gt $script:FaceLastTime) { [Math]::Min(0.25, $Time - $script:FaceLastTime) } else { 0.0 }
        $script:FaceLastTime = $Time
        if ($script:FaceTransition -lt 1.0) {
            $blendSeconds = Get-SlopFaceTransitionSeconds -Style (Get-SlopFaceTransitionStyle -Pattern $Pattern)
            if ($MaxBlendSeconds -gt 0.0) { $blendSeconds = [Math]::Min($blendSeconds, $MaxBlendSeconds) }
            $script:FaceTransition = [Math]::Min(1.0, $script:FaceTransition + $dt / $blendSeconds)
        }
        $tEase = 1.0 - [Math]::Pow(1.0 - $script:FaceTransition, 3)
        $opacity = 1.0 - 0.75 * [Math]::Sin($script:FaceTransition * [Math]::PI)
    }
    # Draw-on pen: a rosette is drawn in curve order instead of popping in.
    if ($patternChanged) { $script:FacePatternStartTime = $Time }
    $drawProgress = if ($Frozen) { 1.0 } else { [Math]::Min(1.0, [Math]::Max(0.0, ($Time - $script:FacePatternStartTime) / $script:FaceDrawSeconds)) }
    $drawOn = $script:FaceSpiro.ContainsKey($Pattern)
    if ($null -eq $script:FaceBaseColors) {
        # Remember the seeded palette so leaving a rosette can restore it: an
        # error cross must never inherit the previous rosette's colour.
        $script:FaceBaseColors = @($Target.Children | ForEach-Object { $_.Fill })
    }
    if ($patternChanged) {
        if ($drawOn) {
            # Palette per rosette: recolour the field once per change, never per tick.
            $role = $script:FaceSpiro[$Pattern].Palette
            $cols = @($script:FacePalette[$role] | ForEach-Object { Get-SlopDesignToken -Name $_ })
            for ($k = 0; $k -lt $Target.Children.Count; $k++) {
                $Target.Children[$k].Fill = [System.Windows.Media.BrushConverter]::new().ConvertFromString($cols[$k % $cols.Count])
            }
        } else {
            for ($k = 0; $k -lt $Target.Children.Count; $k++) {
                $Target.Children[$k].Fill = $script:FaceBaseColors[$k]
            }
        }
    }

    $kind = Get-SlopFacePatternKind -Pattern $Pattern
    $ang = Get-SlopFacePatternAngular -Pattern $Pattern
    if ($kind -eq 'dynamic' -and -not $Frozen) {
        $particleDt = if ($null -ne $dt) { $dt } else { 0.0 }
        # Elapsed time since this pattern started, not wall-clock epoch: the
        # particle decay envelopes underflow to zero at epoch scale.
        $particleTime = [Math]::Max(0.0, $Time - $script:FacePatternStartTime)
        Update-SlopFaceParticles -Dots $script:FaceDots -Mode $Pattern -Time $particleTime -Dt $particleDt -Speed $Speed
    }
    $toNx = New-Object double[] $script:FaceDots.Count
    $toNy = New-Object double[] $script:FaceDots.Count
    for ($i = 0; $i -lt $script:FaceDots.Count; $i++) {
        $d = $script:FaceDots[$i]
        $el = $Target.Children[$i]
        $nx = $d.X
        $ny = $d.Y
        if ($Frozen) { $driftX = 0.0; $driftY = 0.0 }
        else {
            $driftX = 0.45 * [Math]::Sin($Time * $d.Freq * $Speed + $d.Phase)
            $driftY = 0.32 * [Math]::Cos($Time * $d.Freq * 0.7 * $Speed + $d.Phase)
        }
        if ($drawOn) {
            $sp = $script:FaceSpiro[$Pattern]
            $maxR = [double](($sp.Ring - $sp.Inner) + $sp.Offset)
            $scale = 0.40 / $maxR
            $t = 6.2831853 * $sp.Turns * ($i / $count) + $phaseTime * 0.35 * $Speed
            $nx = 0.5 + $scale * ((($sp.Ring - $sp.Inner) * [Math]::Cos($t)) + $sp.Offset * [Math]::Cos((($sp.Ring - $sp.Inner) / [double]$sp.Inner) * $t))
            $ny = 0.5 + 0.85 * $scale * ((($sp.Ring - $sp.Inner) * [Math]::Sin($t)) - $sp.Offset * [Math]::Sin((($sp.Ring - $sp.Inner) / [double]$sp.Inner) * $t))
        }
        switch ($Pattern) {
            'ring' { $a=(6.2831853*$i/$count)+$phaseTime*$ang*$Speed; $nx=0.5+$scatter*[Math]::Cos($a); $ny=0.5+$scatter*0.72*[Math]::Sin($a) }
            'spiral' { $a=$i*2.39996323+$phaseTime*$ang*$Speed; $r=$scatter*[Math]::Sqrt(($i+0.5)/$count); $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*[Math]::Sin($a) }
            'cluster' { $nx=0.5+($d.X-0.5)*0.28+$driftX*0.3; $ny=0.5+($d.Y-0.5)*0.28+$driftY*0.3 }
            'line' { $nx=if($count -gt 1){0.16+0.68*($i/($count-1))}else{0.5}; $ny=0.46+$driftY*0.4 }
            'wave' { $nx=if($count -gt 1){0.10+0.80*($i/($count-1))}else{0.5}; $ny=0.5+0.22*[Math]::Sin($nx*6.283+$phaseTime*1.2*$Speed)+$driftY*0.3 }
            'orbit' { $ring=if($i%2-eq 0){0}else{1}; $r=if($ring-eq 0){0.22}else{$scatter}; $dir=if($ring-eq 0){1.0}else{-1.0}; $a=(6.2831853*[Math]::Floor($i/2)/([Math]::Ceiling($count/2.0)))+$phaseTime*$ang*$dir*$Speed; $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
            'pulse' { $a=6.2831853*$i/$count; $r=0.18+0.22*(0.5+0.5*[Math]::Sin($phaseTime*2.0*$Speed)); $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
            'double-ring' { $ring=if($i%2-eq 0){0}else{1}; $r=if($ring-eq 0){0.20}else{0.38}; $a=(6.2831853*[Math]::Floor($i/2)/([Math]::Ceiling($count/2.0)))+$phaseTime*0.15*$Speed; $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
            'grid' { $cols=[Math]::Ceiling([Math]::Sqrt($count)); $row=[Math]::Floor($i/$cols); $col=$i%$cols; $nx=0.15+0.70*($col/[Math]::Max(1.0,$cols-1)); $ny=0.15+0.70*($row/[Math]::Max(1.0,$cols-1)) }
            'cross' { if($i%2-eq 0){ $nx=0.5; $ny=0.12+0.76*($i/[Math]::Max(1.0,$count-1)) } else { $nx=0.12+0.76*($i/[Math]::Max(1.0,$count-1)); $ny=0.5 } }
            'x' { $u=($i/[Math]::Max(1.0,$count-1)); if($i%2-eq 0){ $nx=0.18+0.64*$u; $ny=0.18+0.64*$u } else { $nx=0.82-0.64*$u; $ny=0.18+0.64*$u } }
            'star' { $a=6.2831853*$i/$count; $r=if($i%2-eq 0){0.40}else{0.20}; $nx=0.5+$r*[Math]::Cos($a+$phaseTime*$ang*$Speed); $ny=0.5+$r*0.85*[Math]::Sin($a+$phaseTime*$ang*$Speed) }
            'heart' { $a=6.2831853*$i/$count; $hx=16*[Math]::Pow([Math]::Sin($a),3); $hy=13*[Math]::Cos($a)-5*[Math]::Cos(2*$a)-2*[Math]::Cos(3*$a)-[Math]::Cos(4*$a); $nx=0.5+$hx/40.0; $ny=0.5-$hy/40.0 }
            'figure8' { $a=6.2831853*$i/$count+$phaseTime*0.15*$Speed; $nx=0.5+0.36*[Math]::Sin($a); $ny=0.5+0.18*[Math]::Sin(2*$a) }
            'vortex' { $a=6.2831853*$i/$count+$phaseTime*0.4*$Speed; $r=0.12+0.30*($i/$count); $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
            'random-walk' { $a=($i*137.508)%360; $r=0.15+0.25*(($i*7919)%100/100.0); $nx=0.5+$r*[Math]::Cos($a*0.01745+$phaseTime*0.3*$Speed); $ny=0.5+$r*0.85*[Math]::Sin($a*0.01745+$phaseTime*0.3*$Speed) }
            'breath' { $a=6.2831853*$i/$count; $r=0.28+0.12*(0.5+0.5*[Math]::Sin($phaseTime*1.2*$Speed)); $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
            'zigzag' { if($count -gt 1){ $nx=0.10+0.80*($i/($count-1)); $ny=0.30+0.40*($i%2) } else { $nx=0.5;$ny=0.5 }; $ny += $driftY*0.3 }
            'flower' { $a=6.2831853*$i/$count; $r=0.32*(0.6+0.4*[Math]::Cos(6*$a+$phaseTime*0.5*$Speed)); $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
            'helix' { $pairs=[Math]::Max(1.0,[Math]::Ceiling($count/2.0)); $pair=[Math]::Floor($i/2); $strand=if($i%2-eq 0){0.0}else{[Math]::PI}; $a=6.2831853*$pair/$pairs+$phaseTime*$ang*$Speed+$strand; $r=0.24; $nx=0.5+$r*[Math]::Cos($a); $ny=0.15+0.70*($pair/[Math]::Max(1.0,$pairs-1)) }
            'diamond' { $t=($i/$count); $side=[Math]::Floor($t*4); $st=($t*4)-$side; switch($side){ 0{$nx=0.5+0.35*$st;$ny=0.15+0.35*$st} 1{$nx=0.85-0.35*$st;$ny=0.5+0.35*$st} 2{$nx=0.5-0.35*$st;$ny=0.85-0.35*$st} default{$nx=0.15+0.35*$st;$ny=0.5-0.35*$st} } }
            'triangle' { $t=($i/$count); $side=[Math]::Floor($t*3); $st=($t*3)-$side; switch($side){ 0{$nx=0.5-0.30*$st;$ny=0.15+0.60*$st} 1{$nx=0.20+0.60*$st;$ny=0.75} default{$nx=0.80-0.30*$st;$ny=0.75-0.60*$st} } }
            'crescent' { $a=6.2831853*$i/$count; $r=0.35; $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a); if($nx -gt 0.55){ $nx=0.55-($nx-0.55)*0.6 } }
            'burst' { $a=6.2831853*$i/$count+$phaseTime*0.05*$Speed; $r=0.10+0.34*(($i%3)/2.0); $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
            'smile' { $a = [Math]::PI + [Math]::PI * ($i / [Math]::Max(1.0, $count - 1)); $nx = 0.5 + 0.34 * [Math]::Cos($a); $ny = 0.55 - 0.14 * [Math]::Sin($a) }
            default { if (-not $drawOn) { $nx=$d.X+$driftX; $ny=$d.Y+$driftY } }
        }
        if ($kind -eq 'dynamic') { $nx = [double]$d.PX; $ny = [double]$d.PY }
        # Nothing sits still: the whole shape sways like a pendulum and each dot
        # orbits its slot a little, so even a fixed shape (heart, cross, grid,
        # smile) stays alive without losing its identity. Reduced motion keeps
        # phaseTime at 0 and stays static. Particles already carry their motion.
        if ($phaseTime -ne 0.0 -and $kind -ne 'dynamic') {
            $rot = 0.12 * [Math]::Sin($phaseTime * 0.7 * $Speed)
            $rdx = $nx - 0.5
            $rdy = ($ny - 0.5) / 0.85
            $rc = [Math]::Cos($rot); $rs = [Math]::Sin($rot)
            $nx = 0.5 + $rdx * $rc - $rdy * $rs
            $ny = 0.5 + 0.85 * ($rdx * $rs + $rdy * $rc)
            $nx += 0.020 * [Math]::Cos($phaseTime * 0.9 + $i * 0.75)
            $ny += 0.020 * [Math]::Sin($phaseTime * 1.1 + $i * 0.55)
        }
        $nx = [Math]::Min(1.0, [Math]::Max(0.0, $nx))
        $ny = [Math]::Min(1.0, [Math]::Max(0.0, $ny))
        $toNx[$i] = $nx; $toNy[$i] = $ny
    }
    $script:FaceToNx = $toNx; $script:FaceToNy = $toNy
    $curNx = New-Object double[] $script:FaceDots.Count
    $curNy = New-Object double[] $script:FaceDots.Count

    for ($i = 0; $i -lt $script:FaceDots.Count; $i++) {
        $el = $Target.Children[$i]
        $nx = $toNx[$i]; $ny = $toNy[$i]
        if ($script:FaceTransition -lt 1.0 -and $script:FaceFromNx.Count -eq $script:FaceDots.Count) {
            $nx = $script:FaceFromNx[$i] + ($nx - $script:FaceFromNx[$i]) * $tEase
            $ny = $script:FaceFromNy[$i] + ($ny - $script:FaceFromNy[$i]) * $tEase
        }
        $curNx[$i] = $nx; $curNy[$i] = $ny
        $px = $Inset + $nx * $w
        $py = $Inset + $ny * $h
        [System.Windows.Controls.Canvas]::SetLeft($el, $px - $el.Width / 2)
        [System.Windows.Controls.Canvas]::SetTop($el, $py - $el.Height / 2)

        # Soft radial falloff: the field is brightest at the centre and fades
        # toward the rim. Position is untouched, so all placement contracts
        # stay valid, and a frozen field keeps a byte-identical opacity map.
        $dx = $nx - 0.5
        $dy = $ny - 0.5
        $distance = [Math]::Sqrt($dx * $dx + $dy * $dy) / 0.5
        if ($distance -gt 1.0) { $distance = 1.0 }
        $dotOpacity = [Math]::Max(0.05, $opacity * (1.0 - 0.55 * $distance))
        if ($drawOn -and ((($i + 0.5) / $count) -gt $drawProgress)) { $dotOpacity = 0.0 }
        if ([Math]::Abs($el.Opacity - $dotOpacity) -gt 0.002) { $el.Opacity = $dotOpacity }
    }
    $script:FaceCurrentNx = $curNx
    $script:FaceCurrentNy = $curNy
}
