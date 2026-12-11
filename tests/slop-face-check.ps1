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

# Spiral is rotationally distinct from ring.
Update-SlopFaceLayer -Target $face -Time 1.0 -Speed 1.0 -Width 484 -Height 330 -Pattern 'ring'
$ringA = @($face.Children | ForEach-Object { '{0:F4},{1:F4}' -f [System.Windows.Controls.Canvas]::GetLeft($_), [System.Windows.Controls.Canvas]::GetTop($_) }) -join '|'
Update-SlopFaceLayer -Target $face -Time 1.0 -Speed 1.0 -Width 484 -Height 330 -Pattern 'spiral'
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
    @{ T = 0.0;    Want = 'spiro-calm' }, @{ T = 4.99;  Want = 'spiro-calm' },
    @{ T = 5.0;    Want = 'smile' },      @{ T = 14.99; Want = 'smile' },
    @{ T = 15.0;   Want = 'heart' },      @{ T = 29.99; Want = 'heart' },
    @{ T = 30.0;   Want = 'wave' },       @{ T = 44.99; Want = 'wave' },
    @{ T = 45.0;   Want = 'spiro-calm' }, @{ T = 50.0;  Want = 'smile' },
    @{ T = 3600.0; Want = 'spiro-calm' })) {
    Assert-True ((Get-SlopIdleFacePattern -Seconds $case.T) -eq $case.Want) "idle at $($case.T)s is $($case.Want)"
}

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
Assert-True ($patterns.Count -eq 38) "orb catalog has 38 patterns (got $($patterns.Count))"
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
