# tests/slop-face-check.ps1
$ErrorActionPreference = 'Stop'
Import-Module Pester -MinimumVersion 6.0
try { Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase -ErrorAction Stop } catch {}
. (Join-Path $PSScriptRoot '..\src\Slop.Face.ps1')

$script:SlopChecks = [System.Collections.Generic.List[object]]::new()
function Assert-True {
    param([bool]$Condition, [string]$Message)
    $script:SlopChecks.Add([pscustomobject]@{ Name = $Message; Passed = [bool]$Condition })
}

$face = New-SlopFaceLayer
$script:InitFill = @($face.Children | ForEach-Object { $_.Fill.ToString() })
Assert-True ($face.Children.Count -eq 32) "face has 32 dots (got $($face.Children.Count))"

foreach ($pattern in @('scattered','ring','cluster','line','spiral')) {
    Update-SlopFaceLayer -Target $face -Time 1.0 -Speed 1.0 -Width 484 -Height 330 -Inset 3.0 -Pattern $pattern
    $xs = @($face.Children | ForEach-Object { [System.Windows.Controls.Canvas]::GetLeft($_) })
    $ys = @($face.Children | ForEach-Object { [System.Windows.Controls.Canvas]::GetTop($_) })
    Assert-True (($xs | Where-Object { [double]::IsNaN($_) }).Count -eq 0) "$pattern X positions are finite"
    Assert-True (($ys | Where-Object { [double]::IsNaN($_) }).Count -eq 0) "$pattern Y positions are finite"
    Assert-True (($xs | Measure-Object -Minimum).Minimum -ge 0) "$pattern stays inside the region on the left"
    Assert-True (($ys | Measure-Object -Minimum).Minimum -ge 0) "$pattern stays inside the region on the top"
    Assert-True (($xs | Measure-Object -Maximum).Maximum -le 484) "$pattern stays inside the region on the right"
    Assert-True (($ys | Measure-Object -Maximum).Maximum -le 330) "$pattern stays inside the region on the bottom"
}

# Explicit out-of-range drift is clamped, including in a compact 48x48 region.
Initialize-SlopFaceDots -Seed 42
$script:FaceDots[0].X = 5.0
$script:FaceDots[0].Y = -5.0
Update-SlopFaceLayer -Target $face -Time 1.0 -Speed 1.0 -Width 48 -Height 48 -Inset 3.0 -Pattern 'scattered'
$first = $face.Children[0]
$firstLeft = [System.Windows.Controls.Canvas]::GetLeft($first)
$firstTop  = [System.Windows.Controls.Canvas]::GetTop($first)
Assert-True ($firstLeft -ge 0 -and ($firstLeft + $first.Width) -le 48) 'out-of-range X drift is clamped into 48x48'
Assert-True ($firstTop -ge 0 -and ($firstTop + $first.Height) -le 48) 'out-of-range Y drift is clamped into 48x48'

# Frozen means byte-for-byte identical positions across different times.
Update-SlopFaceLayer -Target $face -Time 1.0 -Speed 1.0 -Width 484 -Height 330 -Frozen $true -Pattern 'spiral'
$frozenA = @($face.Children | ForEach-Object { '{0:F4},{1:F4}' -f [System.Windows.Controls.Canvas]::GetLeft($_), [System.Windows.Controls.Canvas]::GetTop($_) }) -join '|'
Update-SlopFaceLayer -Target $face -Time 9.0 -Speed 1.0 -Width 484 -Height 330 -Frozen $true -Pattern 'spiral'
$frozenB = @($face.Children | ForEach-Object { '{0:F4},{1:F4}' -f [System.Windows.Controls.Canvas]::GetLeft($_), [System.Windows.Controls.Canvas]::GetTop($_) }) -join '|'
Assert-True ($frozenA -eq $frozenB) 'frozen spiral holds positions constant across time'
Assert-True ($face.Children.Count -eq 32) 'frozen pattern keeps 32 dots'

# Spiral is rotationally distinct from ring. Each pattern settles before it
# is sampled: the blend starts from the dots' current positions, so an
# unsettled sample would still show the previous formation.
for ($tt = 9.1; $tt -le 11.0; $tt += 0.1) { Update-SlopFaceLayer -Target $face -Time $tt -Speed 1.0 -Width 484 -Height 330 -Pattern 'ring' }
$ringA = @($face.Children | ForEach-Object { '{0:F4},{1:F4}' -f [System.Windows.Controls.Canvas]::GetLeft($_), [System.Windows.Controls.Canvas]::GetTop($_) }) -join '|'
for ($tt = 11.1; $tt -le 13.0; $tt += 0.1) { Update-SlopFaceLayer -Target $face -Time $tt -Speed 1.0 -Width 484 -Height 330 -Pattern 'spiral' }
$spiralA = @($face.Children | ForEach-Object { '{0:F4},{1:F4}' -f [System.Windows.Controls.Canvas]::GetLeft($_), [System.Windows.Controls.Canvas]::GetTop($_) }) -join '|'
Assert-True ($ringA -ne $spiralA) 'spiral pattern is distinct from ring'

# Wider, richer aura: pinned token contract and measured behavior.
$faceSource = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '../src/Slop.Face.ps1')
Assert-True ($faceSource -match 'Slop\.Design\.ps1') 'face layer consumes design tokens'
Assert-True ($faceSource -match 'face\.scatter') 'scatter radius comes from the design token'
Initialize-SlopFaceDots -Seed 7
$sizes = @($script:FaceDots | ForEach-Object { [double]$_.Size })
Assert-True (($sizes | Measure-Object -Maximum).Maximum -le 2.6) 'dot size never exceeds 2.6'
Assert-True (($sizes | Measure-Object -Maximum).Maximum -gt 2.2) 'dot sizes are visibly varied'

# Compact aura in the 96x96 region with inset 4. Ring reach must exceed 0.40
# normalized radius; the old 0.36 scatter could not. Frozen mode settles the
# pattern transition so the measurement reads the target state, not a blend.
Update-SlopFaceLayer -Target $face -Time 2.0 -Speed 1.0 -Width 96 -Height 96 -Inset 4 -Frozen $true -Pattern 'ring'
$nxValues = @($face.Children | ForEach-Object {
    ([System.Windows.Controls.Canvas]::GetLeft($_) + $_.Width / 2.0 - 4.0) / 88.0
})
$extent = @($nxValues | ForEach-Object { [Math]::Abs($_ - 0.5) } | Measure-Object -Maximum).Maximum
Assert-True ($extent -ge 0.40) "ring scatter reaches 0.40+ normalized (got $([Math]::Round($extent,3)))"
$lefts = @($face.Children | ForEach-Object { [System.Windows.Controls.Canvas]::GetLeft($_) })
Assert-True (($lefts | Measure-Object -Minimum).Minimum -ge -3) 'compact aura stays inside 96x96 region'
Assert-True ($face.Children.Count -eq 32) 'compact aura keeps 32 dots'

$opacities = @($face.Children | ForEach-Object { [double]$_.Opacity })
Assert-True ((@($opacities | Select-Object -Unique)).Count -gt 1) 'radial falloff produces varied opacity'

Update-SlopFaceLayer -Target $face -Time 3.0 -Speed 1.0 -Width 96 -Height 96 -Inset 4 -Frozen $true -Pattern 'ring'
$frozenOpacityA = @($face.Children | ForEach-Object { '{0:F4}' -f $_.Opacity }) -join '|'
Update-SlopFaceLayer -Target $face -Time 11.0 -Speed 1.0 -Width 96 -Height 96 -Inset 4 -Frozen $true -Pattern 'ring'
$frozenOpacityB = @($face.Children | ForEach-Object { '{0:F4}' -f $_.Opacity }) -join '|'
Assert-True ($frozenOpacityA -eq $frozenOpacityB) 'frozen radial opacity is stable across time'

foreach ($case in @(
    @{ T = 0.0;    Want = 'spiro-calm' }, @{ T = 9.99;  Want = 'spiro-calm' },
    @{ T = 10.0;   Want = 'flower' },     @{ T = 19.99; Want = 'flower' },
    @{ T = 20.0;   Want = 'spiro-rose' }, @{ T = 29.99; Want = 'spiro-rose' },
    @{ T = 30.0;   Want = 'spiro-bloom' },@{ T = 39.99; Want = 'spiro-bloom' },
    @{ T = 40.0;   Want = 'double-ring' },@{ T = 49.99; Want = 'double-ring' },
    @{ T = 50.0;   Want = 'spiro-scan' }, @{ T = 59.99; Want = 'spiro-scan' },
    @{ T = 60.0;   Want = 'spiro-calm' }, @{ T = 3600.0; Want = 'spiro-calm' })) {
    Assert-True ((Get-SlopIdleFacePattern -Seconds $case.T) -eq $case.Want) "idle at $($case.T)s is $($case.Want)"
}

Assert-True ((Get-SlopChatFacePattern -Seconds 0.0) -eq (Get-SlopIdleFacePattern -Seconds 0.0)) 'chat-open shares the idle repertoire from the start'
Assert-True ((Get-SlopChatFacePattern -Seconds 2.99) -eq (Get-SlopIdleFacePattern -Seconds 2.99)) 'chat-open has no separate opening accent'
Assert-True ((Get-SlopChatFacePattern -Seconds 5.0) -eq (Get-SlopIdleFacePattern -Seconds 5.0)) 'chat-open keeps sharing the idle repertoire'

$spiroPatterns = @('smile','spiro-calm','spiro-orbit','spiro-tight','spiro-draw','spiro-helix',
    'spiro-rose','spiro-fade','spiro-shard','spiro-bloom','spiro-heavy','spiro-fever',
    'spiro-contract','spiro-scan')
foreach ($pattern in $spiroPatterns) {
    Update-SlopFaceLayer -Target $face -Time 2.0 -Speed 1.0 -Width 96 -Height 96 -Inset 4 -Frozen $true -Pattern $pattern
    $xs = @($face.Children | ForEach-Object { [System.Windows.Controls.Canvas]::GetLeft($_) })
    $ys = @($face.Children | ForEach-Object { [System.Windows.Controls.Canvas]::GetTop($_) })
    Assert-True (($xs | Where-Object { [double]::IsNaN($_) }).Count -eq 0) "$pattern X positions are finite"
    Assert-True (($ys | Where-Object { [double]::IsNaN($_) }).Count -eq 0) "$pattern Y positions are finite"
    Assert-True (($xs | Measure-Object -Minimum).Minimum -ge 0) "$pattern stays inside the region on the left"
    Assert-True (($xs | Measure-Object -Maximum).Maximum -le 96) "$pattern stays inside the region on the right"
    Assert-True (($ys | Measure-Object -Maximum).Maximum -le 96) "$pattern stays inside the region on the bottom"
}
# rotation: a rosette moves over time but a smile is static
Update-SlopFaceLayer -Target $face -Time 1.0 -Speed 1.0 -Width 96 -Height 96 -Pattern 'spiro-calm'
$rotA = @($face.Children | ForEach-Object { '{0:F3},{1:F3}' -f [System.Windows.Controls.Canvas]::GetLeft($_), [System.Windows.Controls.Canvas]::GetTop($_) }) -join '|'
Update-SlopFaceLayer -Target $face -Time 3.0 -Speed 1.0 -Width 96 -Height 96 -Pattern 'spiro-calm'
$rotB = @($face.Children | ForEach-Object { '{0:F3},{1:F3}' -f [System.Windows.Controls.Canvas]::GetLeft($_), [System.Windows.Controls.Canvas]::GetTop($_) }) -join '|'
Assert-True ($rotA -ne $rotB) 'spiro-calm rotates over time'
# draw-on: the pen lights the head of the curve first and finishes after 1.2 s
Update-SlopFaceLayer -Target $face -Time 100.0 -Speed 1.0 -Width 96 -Height 96 -Pattern 'spiro-draw'
Update-SlopFaceLayer -Target $face -Time 100.1 -Speed 1.0 -Width 96 -Height 96 -Pattern 'spiro-draw'
$litEarly = @($face.Children | Where-Object { $_.Opacity -gt 0.0 }).Count
Assert-True ($litEarly -le 8) "draw-on lights only the curve head early (got $litEarly)"
Update-SlopFaceLayer -Target $face -Time 102.0 -Speed 1.0 -Width 96 -Height 96 -Pattern 'spiro-draw'
$litFull = @($face.Children | Where-Object { $_.Opacity -gt 0.0 }).Count
Assert-True ($litFull -eq 32) "draw-on completes after 1.2 s (got $litFull)"
# palette: a spirograph pattern recolours the field
Update-SlopFaceLayer -Target $face -Time 5.0 -Speed 1.0 -Width 96 -Height 96 -Frozen $true -Pattern 'scattered'
$colorA = $face.Children[0].Fill.ToString()
Update-SlopFaceLayer -Target $face -Time 5.0 -Speed 1.0 -Width 96 -Height 96 -Frozen $true -Pattern 'spiro-rose'
$colorB = $face.Children[0].Fill.ToString()
Assert-True ($colorA -ne $colorB) 'spiro-rose recolours the field'
# leaving a rosette restores the base palette so an error cross is never pink
Update-SlopFaceLayer -Target $face -Time 6.0 -Speed 1.0 -Width 96 -Height 96 -Frozen $true -Pattern 'spiro-rose'
Update-SlopFaceLayer -Target $face -Time 6.0 -Speed 1.0 -Width 96 -Height 96 -Frozen $true -Pattern 'cross'
$crossColor = $face.Children[0].Fill.ToString()
Assert-True ($crossColor -eq $script:InitFill[0]) "leaving a rosette restores the base palette (got $crossColor, want $($script:InitFill[0]))"
# small region and time-zero safety
Update-SlopFaceLayer -Target $face -Time 0.0 -Speed 1.0 -Width 96 -Height 96 -Pattern 'spiro-draw'
Assert-True (-not [double]::IsNaN([System.Windows.Controls.Canvas]::GetLeft($face.Children[0]))) 'draw-on at time zero is finite'
Update-SlopFaceLayer -Target $face -Time 2.0 -Speed 1.0 -Width 48 -Height 48 -Inset 3.0 -Frozen $true -Pattern 'spiro-scan'
$smallXs = @($face.Children | ForEach-Object { [System.Windows.Controls.Canvas]::GetLeft($_) })
$smallYs = @($face.Children | ForEach-Object { [System.Windows.Controls.Canvas]::GetTop($_) })
Assert-True (($smallXs | Measure-Object -Minimum).Minimum -ge 0 -and ($smallXs | Measure-Object -Maximum).Maximum -le 48) 'spiro-scan stays inside a 48x48 region horizontally'
Assert-True (($smallYs | Measure-Object -Minimum).Minimum -ge 0 -and ($smallYs | Measure-Object -Maximum).Maximum -le 48) 'spiro-scan stays inside a 48x48 region vertically'

# every shape stays alive: the pattern moves even when the shape itself is fixed
foreach ($pattern in @('smile','heart','cross','grid')) {
    # settle the morph first so only intrinsic motion can change the positions
    for ($t = 1.0; $t -le 3.0; $t += 0.5) {
        Update-SlopFaceLayer -Target $face -Time $t -Speed 1.0 -Width 96 -Height 96 -Pattern $pattern
    }
    Update-SlopFaceLayer -Target $face -Time 4.0 -Speed 1.0 -Width 96 -Height 96 -Pattern $pattern
    $mA = @($face.Children | ForEach-Object { '{0:F3},{1:F3}' -f [System.Windows.Controls.Canvas]::GetLeft($_), [System.Windows.Controls.Canvas]::GetTop($_) }) -join '|'
    Update-SlopFaceLayer -Target $face -Time 5.0 -Speed 1.0 -Width 96 -Height 96 -Pattern $pattern
    $mB = @($face.Children | ForEach-Object { '{0:F3},{1:F3}' -f [System.Windows.Controls.Canvas]::GetLeft($_), [System.Windows.Controls.Canvas]::GetTop($_) }) -join '|'
    Assert-True ($mA -ne $mB) "$pattern keeps moving over time"
}

# Orb catalog and the /orb resolver
$patterns = @(Get-SlopFacePatternNames)
Assert-True ($patterns.Count -eq 39) "orb catalog has 39 patterns (got $($patterns.Count))"
foreach ($p in @('scattered','heart','burst','spiro-bloom','spiro-scan')) {
    Assert-True ($patterns -contains $p) "orb catalog contains $p"
}
$valid = @((Get-Command Update-SlopFaceLayer).Parameters['Pattern'].Attributes |
    Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] } |
    ForEach-Object { $_.ValidValues })
Assert-True ((($valid | Sort-Object) -join ',') -eq (($patterns | Sort-Object) -join ',')) 'orb catalog matches the renderer ValidateSet'
Assert-True ((Resolve-SlopOrbCommand -Text '/orb heart') -eq 'heart') '/orb heart resolves'
Assert-True ((Resolve-SlopOrbCommand -Text '/orbs spiro-rose') -eq 'spiro-rose') '/orbs spiro-rose resolves'
Assert-True ((Resolve-SlopOrbCommand -Text '/orb') -eq '__list__') 'bare /orb lists the catalog'
Assert-True ((Resolve-SlopOrbCommand -Text '/heart') -eq 'heart') '/heart previews the heart'
Assert-True ((Resolve-SlopOrbCommand -Text '/spiro-rose') -eq 'spiro-rose') '/spiro-rose previews the rosette'
Assert-True ((Resolve-SlopOrbCommand -Text '/wave') -eq 'wave') '/wave resolves to the orb (the app gives the trick priority)'
Assert-True ($null -eq (Resolve-SlopOrbCommand -Text '/orb nope')) 'unknown orb pattern resolves to nothing'
Assert-True ($null -eq (Resolve-SlopOrbCommand -Text '/dance')) 'a trick is not an orb command'
Assert-True ((Get-SlopFacePatternSpeed -Pattern 'spiro-fade') -eq 0.15) 'spiro-fade keeps its slow speed'
Assert-True ((Get-SlopFacePatternSpeed -Pattern 'ring') -eq 1.0) 'ring speed'

# Every rosette closes: Turns * (Ring - Inner) / Inner must be an integer.
foreach ($name in $script:FaceSpiro.Keys) {
    $s = $script:FaceSpiro[$name]
    Assert-True (((($s.Turns * ($s.Ring - $s.Inner)) % $s.Inner)) -eq 0) "$name rosette closes (Turns=$($s.Turns))"
}
# /orbs groups every pattern and notes the /wave shadow.
$catalogText = Get-SlopOrbCatalogText
Assert-True ($catalogText -match 'shapes:' -and $catalogText -match 'motion:' -and $catalogText -match 'rosettes:') 'orb catalog is grouped'
foreach ($p in $patterns) { Assert-True ($catalogText -match [regex]::Escape($p)) "orb catalog lists $p" }
Assert-True ($catalogText -match '/wave is a trick') 'orb catalog notes the /wave shadow'

# Particle behaviours: burst expands, vortex pulls inward and accelerates,
# random-walk is deterministic and per-dot distinct, everything stays bounded.
Initialize-SlopFaceDots -Seed 7
function Reset-Particles { foreach ($d in $script:FaceDots) { $d.PX = $d.X; $d.PY = $d.Y; $d.VX = 0.0; $d.VY = 0.0; $d.ParticleMode = '' } }
function Get-MeanRadius { return ($script:FaceDots | ForEach-Object { [Math]::Sqrt([Math]::Pow($_.PX - 0.5, 2) + [Math]::Pow($_.PY - 0.5, 2)) } | Measure-Object -Average).Average }
function Get-MeanSpeed { return ($script:FaceDots | ForEach-Object { [Math]::Sqrt([Math]::Pow($_.VX, 2) + [Math]::Pow($_.VY, 2)) } | Measure-Object -Average).Average }
function Get-MeanAngularSpeed {
    return ($script:FaceDots | ForEach-Object {
        $dx = $_.PX - 0.5; $dy = $_.PY - 0.5
        $r2 = [Math]::Max(0.0001, $dx * $dx + $dy * $dy)
        ($dx * $_.VY - $dy * $_.VX) / $r2
    } | Measure-Object -Average).Average
}

Reset-Particles
$r0 = Get-MeanRadius
for ($k = 0; $k -lt 120; $k++) { Update-SlopFaceParticles -Dots $script:FaceDots -Mode 'burst' -Time ($k / 60.0) -Dt (1.0 / 60.0) -Speed 1.0 }
Assert-True ((Get-MeanRadius) -gt $r0) "burst expands outward ($([Math]::Round($r0,2)) -> $([Math]::Round((Get-MeanRadius),2)))"

Reset-Particles
for ($k = 0; $k -lt 30; $k++) { Update-SlopFaceParticles -Dots $script:FaceDots -Mode 'vortex' -Time ($k / 60.0) -Dt (1.0 / 60.0) -Speed 1.0 }
$rEarly = Get-MeanRadius; $aEarly = Get-MeanAngularSpeed
for ($k = 30; $k -lt 150; $k++) { Update-SlopFaceParticles -Dots $script:FaceDots -Mode 'vortex' -Time ($k / 60.0) -Dt (1.0 / 60.0) -Speed 1.0 }
Assert-True ((Get-MeanRadius) -lt $rEarly) "vortex pulls inward ($([Math]::Round($rEarly,2)) -> $([Math]::Round((Get-MeanRadius),2)))"
Assert-True ((Get-MeanAngularSpeed) -gt $aEarly) "vortex accelerates angularly as it pulls inward ($([Math]::Round($aEarly,2)) -> $([Math]::Round((Get-MeanAngularSpeed),2)))"

function Invoke-WalkRun {
    Reset-Particles
    for ($k = 0; $k -lt 60; $k++) { Update-SlopFaceParticles -Dots $script:FaceDots -Mode 'random-walk' -Time ($k / 60.0) -Dt (1.0 / 60.0) -Speed 1.0 }
    return @($script:FaceDots | ForEach-Object { '{0:F4},{1:F4}' -f $_.PX, $_.PY })
}
$walkA = Invoke-WalkRun
$walkB = Invoke-WalkRun
Assert-True (($walkA -join '|') -eq ($walkB -join '|')) 'random-walk is deterministic for a seed'
Assert-True ($walkA[0] -ne $walkA[1]) 'random-walk dots follow independent paths'

foreach ($mode in @('burst', 'vortex', 'random-walk')) {
    Reset-Particles
    for ($k = 0; $k -lt 600; $k++) { Update-SlopFaceParticles -Dots $script:FaceDots -Mode $mode -Time ($k / 60.0) -Dt (1.0 / 60.0) -Speed 1.0 }
    $bad = @($script:FaceDots | Where-Object { [double]::IsNaN($_.PX) -or [double]::IsNaN($_.PY) -or $_.PX -lt 0 -or $_.PX -gt 1 -or $_.PY -lt 0 -or $_.PY -gt 1 })
    Assert-True ($bad.Count -eq 0) "$mode stays bounded and finite after 10 s"
}

# /feel catalog: every state maps to real orb patterns and a bounded duration.
. (Join-Path $PSScriptRoot '..\src\Slop.Motion.ps1')
$feelNames = @($script:SlopFeelCatalog.Keys)
Assert-True ($feelNames.Count -ge 30) "feel catalog covers emotional, cognitive and system states (got $($feelNames.Count))"
foreach ($feelName in $feelNames) {
    $spec = $script:SlopFeelCatalog[$feelName]
    Assert-True (@($spec.Orbs).Count -ge 1) "$feelName has at least one orb"
    foreach ($feelOrb in @($spec.Orbs)) { Assert-True ($patterns -contains $feelOrb) "$feelName orb '$feelOrb' is in the face catalog" }
    Assert-True ([double]$spec.Duration -ge 1.5 -and [double]$spec.Duration -le 6.0) "$feelName duration is bounded ($($spec.Duration))"
    Assert-True ([string]$spec.Body -in @('bounce','lean','still','startle','tilt','deflate','tense','calm','hop')) "$feelName body behaviour is known"
}
Assert-True ((Resolve-SlopFeelCommand -Text '/feel happy') -eq 'happy') '/feel happy resolves'
Assert-True ((Resolve-SlopFeelCommand -Text '/feels') -eq '__list__') '/feels lists'
Assert-True ((Resolve-SlopFeelCommand -Text '/feel') -eq '__list__') 'bare /feel lists'
Assert-True ($null -eq (Resolve-SlopFeelCommand -Text '/feel nope')) 'unknown feel resolves to nothing'
Assert-True ($null -eq (Resolve-SlopFeelCommand -Text '/dance')) 'a trick is not a feel command'

# Angular multipliers and draw-on timing (Phase 3 tuning).
Assert-True ((Get-SlopFacePatternAngular -Pattern 'ring') -eq 0.55) 'ring angular multiplier'
Assert-True ((Get-SlopFacePatternAngular -Pattern 'spiral') -eq 0.35) 'spiral angular multiplier'
Assert-True ((Get-SlopFacePatternAngular -Pattern 'orbit') -eq 0.45) 'orbit angular multiplier'
Assert-True ((Get-SlopFacePatternAngular -Pattern 'star') -eq 0.30) 'star angular multiplier'
Assert-True ((Get-SlopFacePatternAngular -Pattern 'helix') -eq 0.45) 'helix angular multiplier'
Assert-True ((Get-SlopFacePatternAngular -Pattern 'heart') -eq 1.0) 'unlisted patterns keep their own formula value'
Assert-True ($script:FaceDrawSeconds -eq 0.75) 'rosette draw-on shortened to 0.75 s'

# Burst must expand even when the app has been running a long time: the
# particle clock is elapsed-since-pattern, not wall-clock epoch.
for ($tt = 3600.0; $tt -le 3600.5; $tt += 0.1) { Update-SlopFaceLayer -Target $face -Time $tt -Speed 1.0 -Width 96 -Height 96 -Pattern 'scattered' }
$scatteredPos = @($face.Children | ForEach-Object { [System.Windows.Controls.Canvas]::GetLeft($_) }) -join ','
for ($tt = 3600.6; $tt -le 3602.0; $tt += 0.1) { Update-SlopFaceLayer -Target $face -Time $tt -Speed 1.0 -Width 96 -Height 96 -Pattern 'burst' }
$burstPos = @($face.Children | ForEach-Object { [System.Windows.Controls.Canvas]::GetLeft($_) }) -join ','
Assert-True ($scatteredPos -ne $burstPos) 'burst expands at large wall-clock time'

# Every orb a trick can show must exist in the renderer catalog.
foreach ($trickName in $script:SlopTrickOrbPhases.Keys) {
    foreach ($orbPhase in @($script:SlopTrickOrbPhases[$trickName])) {
        Assert-True ($patterns -contains $orbPhase.Pattern) "trick $trickName orb '$($orbPhase.Pattern)' exists in the face catalog"
    }
}

# Pattern kinds: formations stay geometric, three patterns get particle physics.
Assert-True ((Get-SlopFacePatternKind -Pattern 'heart') -eq 'formation') 'heart is a formation'
Assert-True ((Get-SlopFacePatternKind -Pattern 'burst') -eq 'dynamic') 'burst is dynamic'
Assert-True ((Get-SlopFacePatternKind -Pattern 'vortex') -eq 'dynamic') 'vortex is dynamic'
Assert-True ((Get-SlopFacePatternKind -Pattern 'random-walk') -eq 'dynamic') 'random-walk is dynamic'
Assert-True ((Get-SlopFacePatternKind -Pattern 'spiro-rose') -eq 'rosette') 'spiro-rose is a rosette'
Assert-True ((Get-SlopFaceTransitionSeconds -Style 'fast') -eq 1.00) 'fast transition profile'
Assert-True ((Get-SlopFaceTransitionSeconds -Style 'normal') -eq 1.00) 'normal transition profile'
Assert-True ((Get-SlopFaceTransitionSeconds -Style 'elaborate') -eq 1.60) 'elaborate transition profile'

# The blend uses the profile: a dynamic switch settles sooner, a formation does not.
Update-SlopFaceLayer -Target $face -Time 20.0 -Speed 1.0 -Width 96 -Height 96 -Pattern 'scattered'
Update-SlopFaceLayer -Target $face -Time 20.1 -Speed 1.0 -Width 96 -Height 96 -Pattern 'burst'
for ($tt = 20.2; $tt -le 21.1; $tt += 0.1) { Update-SlopFaceLayer -Target $face -Time $tt -Speed 1.0 -Width 96 -Height 96 -Pattern 'burst' }
Assert-True ($script:FaceTransition -ge 1.0) "fast blend completes within 1.0 s (got $([Math]::Round($script:FaceTransition,2)))"
Update-SlopFaceLayer -Target $face -Time 21.2 -Speed 1.0 -Width 96 -Height 96 -Pattern 'heart'
Update-SlopFaceLayer -Target $face -Time 21.4 -Speed 1.0 -Width 96 -Height 96 -Pattern 'heart'
Assert-True ($script:FaceTransition -lt 1.0) "formation blend is slower (got $([Math]::Round($script:FaceTransition,2)))"

# A state whose orbs swap every second must finish its blend inside the slice:
# the caller caps the blend to slice * 0.6 so an elaborate rosette blend no
# longer restarts half-way through and never completes.
Update-SlopFaceLayer -Target $face -Time 30.0 -Speed 1.0 -Width 96 -Height 96 -Pattern 'scattered'
Update-SlopFaceLayer -Target $face -Time 30.1 -Speed 1.0 -Width 96 -Height 96 -Pattern 'spiro-rose' -MaxBlendSeconds 0.6
for ($tt = 30.2; $tt -le 30.9; $tt += 0.1) { Update-SlopFaceLayer -Target $face -Time $tt -Speed 1.0 -Width 96 -Height 96 -Pattern 'spiro-rose' -MaxBlendSeconds 0.6 }
Assert-True ($script:FaceTransition -ge 1.0) "capped blend completes within the orb slice (transition=$([Math]::Round($script:FaceTransition,2)))"

# Interrupting a blend must continue from the dots' rendered positions, not
# snap back to the previous pattern's target formation.
Update-SlopFaceLayer -Target $face -Time 40.0 -Speed 1.0 -Width 96 -Height 96 -Pattern 'scattered'
Update-SlopFaceLayer -Target $face -Time 40.1 -Speed 1.0 -Width 96 -Height 96 -Pattern 'spiro-calm' -MaxBlendSeconds 0.6
foreach ($k in 2..4) { Update-SlopFaceLayer -Target $face -Time (40.0 + 0.1 * $k) -Speed 1.0 -Width 96 -Height 96 -Pattern 'spiro-calm' -MaxBlendSeconds 0.6 }
$beforeX = @(0..31 | ForEach-Object { [System.Windows.Controls.Canvas]::GetLeft($face.Children[$_]) })
$beforeY = @(0..31 | ForEach-Object { [System.Windows.Controls.Canvas]::GetTop($face.Children[$_]) })
# A 1 ms tick into the new pattern: only the opening sliver of the blend may
# show. Snapping to the old pattern's target formation would jump tens of px.
Update-SlopFaceLayer -Target $face -Time 40.401 -Speed 1.0 -Width 96 -Height 96 -Pattern 'spiro-rose' -MaxBlendSeconds 0.6
$maxJump = 0.0
for ($i = 0; $i -lt 32; $i++) {
    $dx = [System.Windows.Controls.Canvas]::GetLeft($face.Children[$i]) - $beforeX[$i]
    $dy = [System.Windows.Controls.Canvas]::GetTop($face.Children[$i]) - $beforeY[$i]
    $maxJump = [Math]::Max($maxJump, [Math]::Sqrt($dx * $dx + $dy * $dy))
}
Assert-True ($maxJump -lt 5.0) "interrupted blend continues from rendered positions (max jump=$([Math]::Round($maxJump,2)) px)"

# smile must curve downward in the middle (a smile, not an arch)
Update-SlopFaceLayer -Target $face -Time 1.0 -Speed 0.4 -Width 200 -Height 200 -Frozen $true -Pattern 'smile'
$smileTops = @($face.Children | ForEach-Object { [System.Windows.Controls.Canvas]::GetTop($_) })
$smileMid = [int]($smileTops.Count / 2)
Assert-True ($smileTops[$smileMid] -gt $smileTops[0]) "smile curves down in the middle (mid=$([Math]::Round($smileTops[$smileMid],1)) end=$([Math]::Round($smileTops[0],1)))"

Describe 'Slop face layer' {
    foreach ($check in $script:SlopChecks) {
        $name = $check.Name
        $sb = { $check.Passed | Should -BeTrue }.GetNewClosure()
        It $name $sb
    }
}
