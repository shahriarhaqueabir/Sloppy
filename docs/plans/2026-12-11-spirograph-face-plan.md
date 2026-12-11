# Spirograph face + idle repertoire Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the 32-orb face into a spirograph instrument with per-state rosettes, palettes and speeds, and give idle a timed breathe → smile → heart → wave repertoire.

**Architecture:** All geometry stays pure in `src/Slop.Face.ps1` (no WPF types beyond the existing Canvas/Ellipse): a pattern metadata table drives hypotrochoid rosettes, a draw-on pen, and palette reassignment; `Get-SlopIdleFacePattern` is a pure time→pattern helper. `src/Slop.ps1` owns the idle timer, the signal→pattern switch, and a transient face override used by Sense alerts and success. `src/Slop.Sense.ps1` gains a pure kind→pattern map.

**Tech Stack:** PowerShell 7.6, WPF (Canvas/Ellipse only), Pester 6, the Slop design-token layer.

**Spec:** `docs/plans/2026-12-11-spirograph-face-design.md`

## Global Constraints

- `#requires -Version 7.6` stays in `src/Slop.ps1`; pure modules stay WPF-free (`Slop.Face.ps1` may only use the existing Canvas/Ellipse types).
- Dot count stays 32 (`face.count`), the compact region stays 96 px (`face.region.compact`), inset stays a token. Do not change `Slop.Design.ps1` values.
- All normalized coordinates are clamped to `0..1` (existing lines in `Update-SlopFaceLayer`).
- Reduced motion (`$Frozen $true`) must keep positions and opacities byte-identical across time.
- Pattern changes keep the existing ~0.7 s morph and the mid-blend opacity dip.
- Tests: Pester 6, `pwsh -NoProfile -Command "Invoke-Pester -Path ./tests -Output Normal"` must end `Failed: 0`.
- Never `git add -A`; commit only the files named in each task (README.md has unrelated user WIP).

## Review Focus

- Time going backwards or `Time = 0` on the first face update: draw-on progress must clamp to `0..1`, never go negative or divide by zero.
- Rapid pattern changes (working → tool → working within one second): draw-on start time, palette and transition state must reset per change without flicker or stale colour.
- Frozen mode combined with a pattern change: draw-on must be forced complete and palette still deterministic.
- Very small region (48×48, used by the existing clamp test): rosette radius (0.40 of width) plus dot size must stay inside after clamping.
- Large idle seconds (e.g. 3600 s) and exact boundaries: modulo must land on the documented stage.
- Sense override arriving while an approval/error is active: the override must not mask the urgent state.

---

### Task 1: Idle sequence helper

**Files:**
- Modify: `src/Slop.Face.ps1` (after `Initialize-SlopFaceDots`)
- Test: `tests/slop-face-check.ps1`

**Interfaces:**
- Produces: `Get-SlopIdleFacePattern -Seconds <double>` → one of `'spiro-calm' | 'smile' | 'heart' | 'wave'`; 45 s period, boundaries 5 / 15 / 30 / 45.

- [ ] **Step 1: Write the failing test** (append to `tests/slop-face-check.ps1` before the `Describe` block)

```powershell
foreach ($case in @(
    @{ T = 0.0;    Want = 'spiro-calm' }, @{ T = 4.99;  Want = 'spiro-calm' },
    @{ T = 5.0;    Want = 'smile' },      @{ T = 14.99; Want = 'smile' },
    @{ T = 15.0;   Want = 'heart' },      @{ T = 29.99; Want = 'heart' },
    @{ T = 30.0;   Want = 'wave' },       @{ T = 44.99; Want = 'wave' },
    @{ T = 45.0;   Want = 'spiro-calm' }, @{ T = 50.0;  Want = 'smile' },
    @{ T = 3600.0; Want = 'spiro-calm' })) {
    Assert-True ((Get-SlopIdleFacePattern -Seconds $case.T) -eq $case.Want) "idle at $($case.T)s is $($case.Want)"
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `pwsh -NoProfile -Command "Invoke-Pester -Path ./tests/slop-face-check.ps1 -Output Normal"`
Expected: FAIL with "Get-SlopIdleFacePattern is not recognized".

- [ ] **Step 3: Implement in `src/Slop.Face.ps1`**

```powershell
function Get-SlopIdleFacePattern {
    param([double]$Seconds = 0.0)
    $phase = if ($Seconds -lt 0) { 0.0 } else { $Seconds % 45.0 }
    if ($phase -lt 5.0)  { return 'spiro-calm' }
    if ($phase -lt 15.0) { return 'smile' }
    if ($phase -lt 30.0) { return 'heart' }
    return 'wave'
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `pwsh -NoProfile -Command "Invoke-Pester -Path ./tests/slop-face-check.ps1 -Output Normal"`
Expected: PASS for all eleven idle cases.

- [ ] **Step 5: Commit**

`git add tests/slop-face-check.ps1 src/Slop.Face.ps1` then commit `feat: idle face sequence helper`.

---

### Task 2: Spirograph rosettes, smile, draw-on pen, palette

**Files:**
- Modify: `src/Slop.Face.ps1` (`$script:` state block, ValidateSet on `-Pattern`, `Update-SlopFaceLayer`)
- Test: `tests/slop-face-check.ps1`

**Interfaces:**
- Produces: patterns `smile`, `spiro-calm`, `spiro-orbit`, `spiro-tight`, `spiro-draw`, `spiro-helix`, `spiro-rose`, `spiro-fade`, `spiro-shard`, `spiro-bloom`, `spiro-heavy`, `spiro-fever`, `spiro-contract`, `spiro-scan` accepted by `-Pattern`.
- Produces: `$script:FaceSpiro` (pattern → `R`, `r`, `d`, `Turns`, `Palette`), `$script:FacePalette` (role → token names), `$script:FacePatternStartTime` (draw-on clock).

- [ ] **Step 1: Write the failing tests** (append to `tests/slop-face-check.ps1`)

```powershell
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
# small region and time-zero safety
Update-SlopFaceLayer -Target $face -Time 0.0 -Speed 1.0 -Width 96 -Height 96 -Pattern 'spiro-draw'
Assert-True (-not [double]::IsNaN([System.Windows.Controls.Canvas]::GetLeft($face.Children[0]))) 'draw-on at time zero is finite'
Update-SlopFaceLayer -Target $face -Time 2.0 -Speed 1.0 -Width 48 -Height 48 -Inset 3.0 -Frozen $true -Pattern 'spiro-scan'
$smallXs = @($face.Children | ForEach-Object { [System.Windows.Controls.Canvas]::GetLeft($_) })
$smallYs = @($face.Children | ForEach-Object { [System.Windows.Controls.Canvas]::GetTop($_) })
Assert-True (($smallXs | Measure-Object -Minimum).Minimum -ge 0 -and ($smallXs | Measure-Object -Maximum).Maximum -le 48) 'spiro-scan stays inside a 48x48 region horizontally'
Assert-True (($smallYs | Measure-Object -Minimum).Minimum -ge 0 -and ($smallYs | Measure-Object -Maximum).Maximum -le 48) 'spiro-scan stays inside a 48x48 region vertically'
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `pwsh -NoProfile -Command "Invoke-Pester -Path ./tests/slop-face-check.ps1 -Output Normal"`
Expected: FAIL — `spiro-calm` is rejected by the ValidateSet.

- [ ] **Step 3: Add state tables and extend the ValidateSet**

Append to the `$script:` block at the top of `src/Slop.Face.ps1`:

```powershell
$script:FacePatternStartTime = 0.0
$script:FaceDrawSeconds = 1.2
$script:FaceSpiro = @{
    'spiro-calm'     = @{ R = 7;  r = 3; d = 5; Turns = 3; Palette = 'focus' }
    'spiro-orbit'    = @{ R = 5;  r = 2; d = 4; Turns = 3; Palette = 'focus' }
    'spiro-tight'    = @{ R = 9;  r = 4; d = 6; Turns = 3; Palette = 'thinking' }
    'spiro-draw'     = @{ R = 8;  r = 3; d = 6; Turns = 3; Palette = 'focus' }
    'spiro-helix'    = @{ R = 11; r = 5; d = 3; Turns = 3; Palette = 'focus' }
    'spiro-rose'     = @{ R = 8;  r = 3; d = 7; Turns = 3; Palette = 'accent' }
    'spiro-fade'     = @{ R = 6;  r = 3; d = 4; Turns = 3; Palette = 'primary' }
    'spiro-shard'    = @{ R = 6;  r = 4; d = 6; Turns = 3; Palette = 'thinking' }
    'spiro-bloom'    = @{ R = 10; r = 4; d = 8; Turns = 3; Palette = 'success' }
    'spiro-heavy'    = @{ R = 4;  r = 3; d = 6; Turns = 2; Palette = 'thinking' }
    'spiro-fever'    = @{ R = 10; r = 3; d = 5; Turns = 4; Palette = 'error' }
    'spiro-contract' = @{ R = 6;  r = 5; d = 2; Turns = 3; Palette = 'thinking' }
    'spiro-scan'     = @{ R = 12; r = 1; d = 6; Turns = 2; Palette = 'focus' }
}
$script:FacePalette = @{
    focus    = @('text.focus', 'text.accent', 'text.primary')
    thinking = @('text.thinking', 'text.focus', 'text.primary')
    success  = @('text.success', 'text.focus', 'text.primary')
    error    = @('text.error', 'text.accent', 'text.primary')
    accent   = @('text.accent', 'text.focus', 'text.primary')
    primary  = @('text.primary', 'text.focus', 'text.accent')
}
```

Add the new names to the `ValidateSet` on `-Pattern`: `smile` and the thirteen `spiro-*` names.

- [ ] **Step 4: Implement draw-on, palette and the new cases in `Update-SlopFaceLayer`**

After the transition block (`$tEase`/`$opacity`), add:

```powershell
if ($patternChanged) { $script:FacePatternStartTime = $Time }
$drawProgress = if ($Frozen) { 1.0 } else { [Math]::Min(1.0, [Math]::Max(0.0, ($Time - $script:FacePatternStartTime) / $script:FaceDrawSeconds)) }
$drawOn = $script:FaceSpiro.ContainsKey($Pattern)
if ($patternChanged -and $drawOn) {
    $role = $script:FaceSpiro[$Pattern].Palette
    $cols = @($script:FacePalette[$role] | ForEach-Object { Get-SlopDesignToken -Name $_ })
    for ($k = 0; $k -lt $Target.Children.Count; $k++) {
        $Target.Children[$k].Fill = [System.Windows.Media.BrushConverter]::new().ConvertFromString($cols[$k % $cols.Count])
    }
}
```

Inside the per-dot loop, before the `switch ($Pattern)`:

```powershell
if ($drawOn) {
    $sp = $script:FaceSpiro[$Pattern]
    $maxR = [double](($sp.R - $sp.r) + $sp.d)
    $scale = 0.40 / $maxR
    $t = 6.2831853 * $sp.Turns * ($i / $count) + $phaseTime * 0.35 * $Speed
    $nx = 0.5 + $scale * ((($sp.R - $sp.r) * [Math]::Cos($t)) + $sp.d * [Math]::Cos((($sp.R - $sp.r) / $sp.r) * $t))
    $ny = 0.5 + 0.85 * $scale * ((($sp.R - $sp.r) * [Math]::Sin($t)) - $sp.d * [Math]::Sin((($sp.R - $sp.r) / $sp.r) * $t))
}
```

Add one `switch` case for the smile (θ from π to 2π, mouth below centre):

```powershell
'smile' { $a = [Math]::PI + [Math]::PI * ($i / [Math]::Max(1.0, $count - 1)); $nx = 0.5 + 0.34 * [Math]::Cos($a); $ny = 0.55 + 0.14 * [Math]::Sin($a) }
```

At the opacity step, hide dots the pen has not reached yet:

```powershell
$visible = (-not $drawOn) -or ((( $i + 0.5) / $count) -le $drawProgress)
if (-not $visible) { $dotOpacity = 0.0 }
```

- [ ] **Step 5: Run tests to verify they pass**

Run: `pwsh -NoProfile -Command "Invoke-Pester -Path ./tests/slop-face-check.ps1 -Output Normal"`
Expected: PASS, including the pre-existing frozen-opacity and clamp checks.

- [ ] **Step 6: Commit**

`git add tests/slop-face-check.ps1 src/Slop.Face.ps1` then commit `feat: spirograph face patterns with draw-on pen and palette`.

---

### Task 3: Sense alert → face pattern map

**Files:**
- Modify: `src/Slop.Sense.ps1` (after `Get-SlopSenseAlerts`)
- Test: `tests/slop-sense-check.ps1`

**Interfaces:**
- Produces: `Get-SlopSenseFacePattern -Kind <string>` → `'spiro-heavy' | 'spiro-contract' | 'spiro-fever' | 'spiro-scan' | 'spiro-orbit' | 'cross' | $null`.
- Produces: `$script:SlopSenseLastKind` set to the kind of the most recent fresh alert.

- [ ] **Step 1: Write the failing test** (append to `tests/slop-sense-check.ps1`, before its Describe)

```powershell
$senseFaceCases = @{ ram = 'spiro-heavy'; disk = 'spiro-contract'; cpu = 'spiro-fever'; listener = 'spiro-scan'; connections = 'spiro-scan'; processes = 'spiro-orbit'; logins = 'cross' }
foreach ($kind in $senseFaceCases.Keys) {
    Assert-True ((Get-SlopSenseFacePattern -Kind $kind) -eq $senseFaceCases[$kind]) "sense kind $kind maps to $($senseFaceCases[$kind])"
}
Assert-True ($null -eq (Get-SlopSenseFacePattern -Kind 'unknown')) 'unknown sense kind maps to no pattern'
```

- [ ] **Step 2: Run to verify it fails**

Run: `pwsh -NoProfile -Command "Invoke-Pester -Path ./tests/slop-sense-check.ps1 -Output Normal"`
Expected: FAIL with "Get-SlopSenseFacePattern is not recognized".

- [ ] **Step 3: Implement in `src/Slop.Sense.ps1`**

```powershell
function Get-SlopSenseFacePattern {
    param([string]$Kind)
    switch -Exact ($Kind) {
        'ram'         { return 'spiro-heavy' }
        'disk'        { return 'spiro-contract' }
        'cpu'         { return 'spiro-fever' }
        'listener'    { return 'spiro-scan' }
        'connections' { return 'spiro-scan' }
        'processes'   { return 'spiro-orbit' }
        'logins'      { return 'cross' }
        default       { return $null }
    }
}
```

In the fresh-alert loop of `Get-SlopSenseAlerts`, record the kind next to the existing `$fresh += $a.Text`:

```powershell
$script:SlopSenseLastKind = $a.Kind
```

- [ ] **Step 4: Run to verify it passes**

Run: `pwsh -NoProfile -Command "Invoke-Pester -Path ./tests/slop-sense-check.ps1 -Output Normal"`
Expected: PASS.

- [ ] **Step 5: Commit**

`git add tests/slop-sense-check.ps1 src/Slop.Sense.ps1` then commit `feat: map sense alerts to face patterns`.

---

### Task 4: Shell wiring — idle timer, signal map, transient override, speeds

**Files:**
- Modify: `src/Slop.ps1` (motion state block near `$script:LastMotionTick`; the motion tick's pattern/speed switch; the Sense loop around `Add-SlopThoughtBubble`)
- Test: `tests/slop-shell-check.ps1`

**Interfaces:**
- Consumes: `Get-SlopIdleFacePattern`, `Get-SlopSenseFacePattern`, the `spiro-*` patterns.
- Produces: `$script:IdleSeconds`, `$script:FaceOverridePattern`, `$script:FaceOverrideUntil`, `$script:FaceOverrideSpeed`.

- [ ] **Step 1: Write the failing static checks** (append in `tests/slop-shell-check.ps1` beside the other `$src -match` assertions, before the `Describe`)

```powershell
Assert-True ($src -match '\$script:IdleSeconds\s*=\s*0\.0') 'idle sequence clock is initialised'
Assert-True ($src -match 'Get-SlopIdleFacePattern -Seconds \$script:IdleSeconds') 'idle face follows the idle sequence'
Assert-True ($src -match "'working'\s*\{\s*'spiro-draw'") 'working draws a rosette'
Assert-True ($src -match "'thinking'\s*\{\s*'spiro-tight'") 'thinking tightens the rosette'
Assert-True ($src -match "'approval'\s*\{\s*'spiro-rose'") 'approval pulses a rose'
Assert-True ($src -match 'Get-SlopSenseFacePattern -Kind') 'sense alerts drive the face'
Assert-True ($src -match 'spiro-bloom') 'success blooms'
Assert-True ($src -match "-notin @\('error','critical','approval'\)") 'transient override never masks an urgent state'
```

- [ ] **Step 2: Run to verify they fail**

Run: `pwsh -NoProfile -Command "Invoke-Pester -Path ./tests/slop-shell-check.ps1 -Output Normal"`
Expected: FAIL for the eight new assertions.

- [ ] **Step 3: Add state next to the motion-timer block (`$script:LastMotionTick`)**

```powershell
$script:IdleSeconds = 0.0
$script:FaceOverridePattern = $null
$script:FaceOverrideUntil = [DateTime]::MinValue
$script:FaceOverrideSpeed = 1.0
```

- [ ] **Step 4: Replace the pattern/speed block in the motion tick**

```powershell
$nowTs = [DateTime]::UtcNow
$idleNow = ($sig.Kind -eq 'idle') -and ($script:Motion.FaceExpression -eq 'scattered') -and ($nowTs -ge $script:FaceOverrideUntil)
if ($idleNow) { $script:IdleSeconds += $dt } else { $script:IdleSeconds = 0.0 }
$pattern = if ($nowTs -lt $script:FaceOverrideUntil -and $sig.Kind -notin @('error','critical','approval')) {
    $script:FaceOverridePattern
} else {
    switch -Exact ($sig.Kind) {
        'working'   { 'spiro-draw' }
        'tool'      { 'spiro-helix' }
        'success'   { if ($script:Motion.MoodPulse.Value -lt 0.6) { 'spiro-bloom' } else { 'burst' } }
        'error'     { 'cross' }
        'critical'  { 'cross' }
        'approval'  { 'spiro-rose' }
        'stalled'   { 'spiro-fade' }
        'warning'   { 'spiro-shard' }
        'thinking'  { 'spiro-tight' }
        'chat-open' { 'spiro-orbit' }
        'idle'      { if ($script:Motion.FaceExpression -ne 'scattered') { $script:Motion.FaceExpression } else { Get-SlopIdleFacePattern -Seconds $script:IdleSeconds } }
        default     { $script:Motion.FaceExpression }
    }
}
$speed = switch -Exact ($pattern) {
    'spiro-calm' { 0.25 } 'smile' { 0.2 } 'heart' { 0.25 } 'wave' { 0.5 }
    'spiro-tight' { 0.8 } 'spiro-draw' { 1.5 } 'spiro-helix' { 1.5 } 'spiro-bloom' { 1.2 }
    'spiro-rose' { 0.5 } 'spiro-fade' { 0.15 } 'spiro-shard' { 0.6 } 'spiro-scan' { 0.6 }
    'spiro-heavy' { 0.2 } 'spiro-fever' { 1.0 } 'spiro-contract' { 0.4 } 'cross' { 0.8 }
    'burst' { 0.3 + 1.7 * $script:Motion.MoodPulse.Value }
    'ring' { 1.0 } 'line' { 1.0 } 'spiral' { 0.5 }
    default { 0.3 }
}
$frozen = $sig.Kind -in @('approval','stalled','warning','thinking','error','critical')
if ($script:ReducedMotion) { $frozen = $true; $speed = 0.0 }
```

- [ ] **Step 5: Wire Sense alerts to the override** (inside the alert loop, after `Add-SlopThoughtBubble -Text $alert`)

```powershell
$senseFace = Get-SlopSenseFacePattern -Kind $script:SlopSenseLastKind
if ($senseFace) {
    $script:FaceOverridePattern = $senseFace
    $script:FaceOverrideUntil = [DateTime]::UtcNow.AddSeconds(6.0)
    $script:FaceOverrideSpeed = 0.6
}
$script:IdleSeconds = 0.0
```

- [ ] **Step 6: Run to verify they pass**

Run: `pwsh -NoProfile -Command "Invoke-Pester -Path ./tests/slop-shell-check.ps1 -Output Normal"`
Expected: PASS.

- [ ] **Step 7: Commit**

`git add tests/slop-shell-check.ps1 src/Slop.ps1` then commit `feat: wire spirograph face to signals, sense alerts and idle sequence`.

---

### Task 5: Documentation and full verification

**Files:**
- Modify: `docs/plans/2026-12-11-spirograph-face-design.md` (mark approved + record the two answered questions)
- Modify: `docs/architecture.md` (face-layer paragraph, if it describes patterns)

- [ ] **Step 1: Update the design doc** status to `approved` and note: wave 15 s, 45 s cycle; smile is a simple arc.

- [ ] **Step 2: Run the whole suite**

Run: `pwsh -NoProfile -Command "Invoke-Pester -Path ./tests -Output Normal"`
Expected: `Failed: 0` (suite was 1338 passing before this work).

- [ ] **Step 3: Run geometry and the global gate**

Run: `pwsh -NoProfile -File tools/verify-geometry.ps1` → `scenarios=18 failures=0`.
Run: `pwsh ~/.agents/scripts/verify.ps1 -ProjectPath E:\ABIR\Sloppy\public\Sloppy` → only the pre-existing `compaction-markers` failure may remain; report it, do not fix it here.

- [ ] **Step 4: Commit**

`git add docs/plans/2026-12-11-spirograph-face-design.md docs/architecture.md` then commit `docs: record spirograph face design decisions`.
