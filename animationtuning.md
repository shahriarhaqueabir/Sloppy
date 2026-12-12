# Animation tuning reference

Generated from `src/Slop.Motion.ps1` and `src/Slop.Face.ps1` on 2026-12-12 11:29. Regenerate with `pwsh -File tools/gen-animation-tuning.ps1` after editing the source.

Every value below is the value that ships. Line numbers point at the source line to edit.

## Global knobs

| Knob | Value | Where |
|---|---|---|
| Spring stiffness (default) | `160.0` | `Slop.Motion.ps1:12` (`SlopSpring`) |
| Spring damping (default) | `20.0` | `Slop.Motion.ps1:13` |
| Gravity | `620.0` px/s^2 | `Slop.Motion.ps1` airborne branch |
| Launch VY (jump class) | `-460.0` | `Slop.Motion.ps1` anticipate branch |
| Launch VY (hop class) | `-300.0` | `Slop.Motion.ps1` anticipate branch |
| Physics substep | `1/120 s` | `Slop.ps1` motion timer |
| Orb blend time | profile: fast `0.20 s` / normal `0.35 s` / elaborate `0.55 s` | `Get-SlopFaceTransitionSeconds` in `Slop.Face.ps1` |
| Rosette draw-on time | `0.75 s` | `$script:FaceDrawSeconds` in `Slop.Face.ps1` |
| Rosette scale | `0.40 / maxR` | shared rosette placement in `Slop.Face.ps1` |
| Rosette Y factor | `0.85` | shared rosette placement |
| Rosette phase speed | `0.35 * Speed` | shared rosette placement |

### Face motion tables

Transition profiles: `$script:SlopFaceTransitionProfiles = @{ fast = 0.20; normal = 0.35; elaborate = 0.55 }`

Dynamic (particle) patterns: `$script:SlopFaceDynamicPatterns = @('burst', 'vortex', 'random-walk')`

```powershell
$script:SlopFaceAngular = @{
    ring   = 0.55
    spiral = 0.35
    orbit  = 0.45
    star   = 0.30
    helix  = 0.45
}
```

## Tricks

| Command | Duration | Hop class | Orb phases |
|---|---:|---|---|
| `/jump` | s | jump (-460) | ring 0.00-0.75s @0.8 -> burst 0.75-end @1.6 |
| `/dance` | s | hop (-300) | ring 0.00-0.75s @1.2 -> burst 0.75-1.40s @1.8 -> spiro-bloom 1.40-end @0.9 |
| `/spin` | s | hop (-300) | spiral 0.00-0.75s @1.4 -> vortex 0.75-end @1.8 |
| `/wave` | s | none | spiral 0.00-0.75s @0.8 -> wave 0.75-2.80s @0.8 -> orbit 2.80-end @0.7 |
| `/nod` | s | none | ring 0.00-0.90s @1.0 -> double-ring 0.90-end @0.7 |
| `/no` | s | none | x 0.00-end @0.9 |
| `/wiggle` | s | none | zigzag 0.00-1.20s @1.2 -> wave 1.20-3.00s @1.0 -> zigzag 3.00-end @1.3 |
| `/bow` | s | none | crescent 0.00-0.75s @0.6 -> cluster 0.75-end @0.5 |
| `/startle` | s | hop (-300) | burst 0.00-0.75s @2.0 -> cross 0.75-end @1.0 |
| `/sleepy` | s | none | breath 0.00-1.00s @0.4 -> crescent 1.00-end @0.3 |
| `/peekaboo` | s | hop (-300) | cluster 0.00-0.75s @0.6 -> scattered 0.75-1.00s @0.8 -> burst 1.00-end @1.4 |
| `/celebrate` | s | hop (-300) | burst 0.00-0.75s @1.6 -> star 0.75-1.50s @1.2 -> spiro-bloom 1.50-end @0.9 |
| `/flip` | s | jump (-460) | line 0.00-0.75s @1.2 -> helix 0.75-end @1.0 |
| `/stretch` | s | none | helix 0.00-0.75s @0.8 -> pulse 0.75-end @0.8 |
| `/squish` | s | none | pulse 0.00-0.75s @1.0 -> cluster 0.75-end @0.6 |
| `/beckon` | s | none | heart 0.00-0.75s @0.8 -> orbit 0.75-end @0.9 |
| `/pop` | s | none | cluster 0.00-0.75s @0.6 -> pulse 0.75-0.87s @1.2 -> burst 0.87-2.20s @2.4 -> spiro-bloom 2.20-end @1.0 |
| `/heartbeat` | s | none | heart 0.00-0.80s @1.0 -> pulse 0.80-end @0.9 |
| `/saturn` | s | none | orbit 0.00-1.20s @1.2 -> double-ring 1.20-end @0.8 |
| `/tornado` | s | hop (-300) | spiral 0.00-0.80s @1.6 -> vortex 0.80-end @2.2 |

**Aliases:** /come -> /beckon - /come here -> /beckon - /party -> /celebrate - /scared -> /startle - /shake -> /no - /sleep -> /sleepy - /yay -> /celebrate - /yes -> /nod

**Retired:** `/dizzy`, `/excited`

### `/jump` - s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `ring` | 0.8 |
| 0.75-end | 99 | `burst` | 1.6 |

Pea knobs (`Update-SlopMotionState`):


Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1231` $State.TrickPhase = 'anticipate'
`Slop.Motion.ps1:1232` $State.TrickPhaseTime = 0.0
`Slop.Motion.ps1:1233` $State.Squash.Target = 0.52
`Slop.Motion.ps1:1234` $State.Squash.Value = 0.78
`Slop.Motion.ps1:1235` $State.ShadowScale.Target = 0.72
`Slop.Motion.ps1:1236` $State.ShadowAlpha.Target = 0.60
`Slop.Motion.ps1:1237` $State.Wobble.Target = 0.10

### `/dance` - s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `ring` | 1.2 |
| 0.75-1.40 | 1.4 | `burst` | 1.8 |
| 1.40-end | 99 | `spiro-bloom` | 0.9 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:510` $State.Lean.Target = 22.0 * [Math]::Sin($beat)
`Slop.Motion.ps1:513` $State.Wobble.Target = 0.18
`Slop.Motion.ps1:514` $State.Puff.Target = 1.0 + 0.10 * [Math]::Sin($beat * 1.7)
`Slop.Motion.ps1:521` $State.Squash.Target = 0.60
`Slop.Motion.ps1:522` $State.ShadowScale.Target = 0.72

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1241` $State.Squash.Target = 0.62
`Slop.Motion.ps1:1242` $State.Wobble.Target = 0.22
`Slop.Motion.ps1:1243` $State.Lean.Target = 18.0

### `/spin` - s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `spiral` | 1.4 |
| 0.75-end | 99 | `vortex` | 1.8 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:534` $State.Lean.Target = $State.Lean.Value
`Slop.Motion.ps1:535` $State.Wobble.Target = 0.24 * (1.0 - $p)
`Slop.Motion.ps1:537` $State.Squash.Target = 1.0 + 0.12 * [Math]::Sin($State.TrickTime * 28.0)
`Slop.Motion.ps1:538` $State.Puff.Target = 1.0 + 0.08 * [Math]::Sin($State.TrickTime * 14.0)
`Slop.Motion.ps1:547` $State.Squash.Target = 0.62
`Slop.Motion.ps1:548` $State.ShadowScale.Target = 0.72

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1246` $State.Lean.Target = 28.0
`Slop.Motion.ps1:1247` $State.Wobble.Target = 0.24
`Slop.Motion.ps1:1248` $State.Squash.Target = 1.12
`Slop.Motion.ps1:1249` $State.Puff.Target = 1.10

### `/wave` - s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `spiral` | 0.8 |
| 0.75-2.80 | 2.8 | `wave` | 0.8 |
| 2.80-end | 99 | `orbit` | 0.7 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:554` $State.Lean.Target = 24.0 * [Math]::Sin($wave)
`Slop.Motion.ps1:555` $State.Wobble.Target = 0.12
`Slop.Motion.ps1:556` $State.Squash.Target = 1.0 + 0.06 * [Math]::Sin($wave * 2.0)
`Slop.Motion.ps1:557` $State.Puff.Target = 1.0 + 0.05 * [Math]::Sin($wave)

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1252` $State.Lean.Target = -24.0
`Slop.Motion.ps1:1253` $State.Wobble.Target = 0.12
`Slop.Motion.ps1:1254` $State.Squash.Target = 1.06

### `/nod` - s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.90 | 0.9 | `ring` | 1.0 |
| 0.90-end | 99 | `double-ring` | 0.7 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:562` $State.Squash.Target = 1.0 - 0.34 * [Math]::Abs([Math]::Sin($nod))
`Slop.Motion.ps1:563` $State.Puff.Target = 1.0 + 0.16 * [Math]::Sin($nod)
`Slop.Motion.ps1:564` $State.Lean.Target = 6.0 * [Math]::Sin($nod * 0.5)

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1257` $State.Squash.Target = 0.82
`Slop.Motion.ps1:1258` $State.Puff.Target = 1.08

### `/no` - s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-end | 99 | `x` | 0.9 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:568` $State.Lean.Target = 22.0 * [Math]::Sin($shake)
`Slop.Motion.ps1:569` $State.Wobble.Target = 0.18
`Slop.Motion.ps1:570` $State.Squash.Target = 1.0 + 0.04 * [Math]::Sin($shake * 2.0)

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1261` $State.Lean.Target = -18.0
`Slop.Motion.ps1:1262` $State.Wobble.Target = 0.16

### `/wiggle` - s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-1.20 | 1.2 | `zigzag` | 1.2 |
| 1.20-3.00 | 3 | `wave` | 1.0 |
| 3.00-end | 99 | `zigzag` | 1.3 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:574` $State.Lean.Target = 16.0 * [Math]::Sin($wig)
`Slop.Motion.ps1:575` $State.Wobble.Target = 0.28
`Slop.Motion.ps1:576` $State.Squash.Target = 1.0 + 0.10 * [Math]::Sin($wig * 2.0)
`Slop.Motion.ps1:577` $State.Puff.Target = 1.0 + 0.06 * [Math]::Sin($wig)

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1265` $State.Wobble.Target = 0.28
`Slop.Motion.ps1:1266` $State.Squash.Target = 0.92

### `/bow` - s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `crescent` | 0.6 |
| 0.75-end | 99 | `cluster` | 0.5 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:582` $State.Squash.Target = 0.68
`Slop.Motion.ps1:583` $State.Lean.Target = 14.0
`Slop.Motion.ps1:584` $State.ShadowScale.Target = 1.18
`Slop.Motion.ps1:586` $State.Squash.Target = 0.74
`Slop.Motion.ps1:587` $State.Lean.Target = 16.0
`Slop.Motion.ps1:588` $State.Puff.Target = 0.98
`Slop.Motion.ps1:590` $State.Squash.Target = 1.0
`Slop.Motion.ps1:591` $State.Lean.Target = 0.0
`Slop.Motion.ps1:592` $State.ShadowScale.Target = 1.0

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1269` $State.Squash.Target = 0.72
`Slop.Motion.ps1:1270` $State.Lean.Target = 10.0
`Slop.Motion.ps1:1271` $State.ShadowScale.Target = 1.10

### `/startle` - s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `burst` | 2.0 |
| 0.75-end | 99 | `cross` | 1.0 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:598` $State.Squash.Target = 0.50
`Slop.Motion.ps1:599` $State.Wobble.Target = 0.34
`Slop.Motion.ps1:600` $State.Puff.Target = 1.22
`Slop.Motion.ps1:601` $State.ShadowScale.Target = 1.20
`Slop.Motion.ps1:603` $State.Wobble.Target = 0.18
`Slop.Motion.ps1:608` $State.Squash.Target = 0.60
`Slop.Motion.ps1:609` $State.ShadowScale.Target = 0.72

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1274` $State.Squash.Target = 0.55
`Slop.Motion.ps1:1275` $State.Squash.Value = 0.85
`Slop.Motion.ps1:1276` $State.Wobble.Target = 0.30
`Slop.Motion.ps1:1277` $State.Puff.Target = 1.18

### `/sleepy` - s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-1.00 | 1 | `breath` | 0.4 |
| 1.00-end | 99 | `crescent` | 0.3 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:615` $State.Lean.Target = 8.0 + 2.0 * [Math]::Sin($t * 1.5)
`Slop.Motion.ps1:616` $State.Squash.Target = 0.84
`Slop.Motion.ps1:617` $State.Puff.Target = 0.95
`Slop.Motion.ps1:618` $State.Wobble.Target = 0.02

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1280` $State.Squash.Target = 0.86
`Slop.Motion.ps1:1281` $State.Puff.Target = 0.96
`Slop.Motion.ps1:1282` $State.Lean.Target = 6.0

### `/peekaboo` - s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `cluster` | 0.6 |
| 0.75-1.00 | 1 | `scattered` | 0.8 |
| 1.00-end | 99 | `burst` | 1.4 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:623` $State.Lean.Target = -24.0
`Slop.Motion.ps1:624` $State.Squash.Target = 0.86
`Slop.Motion.ps1:625` $State.Puff.Target = 0.96
`Slop.Motion.ps1:627` $State.FaceExpression = 'scattered'
`Slop.Motion.ps1:628` $State.Lean.Target = 0.0
`Slop.Motion.ps1:629` $State.Squash.Target = 0.70
`Slop.Motion.ps1:631` $State.Lean.Target = 10.0
`Slop.Motion.ps1:632` $State.Squash.Target = 1.12
`Slop.Motion.ps1:633` $State.Puff.Target = 1.14
`Slop.Motion.ps1:634` $State.Wobble.Target = 0.14
`Slop.Motion.ps1:639` $State.Squash.Target = 0.64

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1285` $State.Lean.Target = -20.0
`Slop.Motion.ps1:1286` $State.Squash.Target = 0.88

### `/celebrate` - s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `burst` | 1.6 |
| 0.75-1.50 | 1.5 | `star` | 1.2 |
| 1.50-end | 99 | `spiro-bloom` | 0.9 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:645` $State.Lean.Target = 18.0 * [Math]::Sin($beat)
`Slop.Motion.ps1:646` $State.Wobble.Target = 0.24
`Slop.Motion.ps1:647` if ($State.TrickPhase -eq 'idle') { $State.Puff.Target = 1.0 + 0.14 * [Math]::Sin($beat) }
`Slop.Motion.ps1:651` $State.Squash.Target = 0.56
`Slop.Motion.ps1:652` $State.ShadowScale.Target = 0.72

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1290` $State.Squash.Target = 0.58
`Slop.Motion.ps1:1291` $State.Puff.Target = 1.20
`Slop.Motion.ps1:1292` $State.Wobble.Target = 0.24

### `/flip` - s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `line` | 1.2 |
| 0.75-end | 99 | `helix` | 1.0 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:656` $State.Lean.Target = 28.0 * [Math]::Sin($State.TrickTime * 18.0)
`Slop.Motion.ps1:657` $State.Wobble.Target = 0.20
`Slop.Motion.ps1:662` $State.Squash.Target = 0.52
`Slop.Motion.ps1:663` $State.ShadowScale.Target = 0.72

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1295` $State.TrickPhase = 'anticipate'
`Slop.Motion.ps1:1296` $State.TrickPhaseTime = 0.0
`Slop.Motion.ps1:1297` $State.Squash.Target = 0.55
`Slop.Motion.ps1:1298` $State.ShadowScale.Target = 0.72

### `/stretch` - s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `helix` | 0.8 |
| 0.75-end | 99 | `pulse` | 0.8 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:669` $State.Squash.Target = if ($t -lt 2.0) { 1.45 } else { 1.0 }
`Slop.Motion.ps1:670` $State.Puff.Target = if ($t -lt 2.0) { 1.18 } else { 1.0 }
`Slop.Motion.ps1:671` $State.Lean.Target = -6.0 * [Math]::Sin($t * 1.5)
`Slop.Motion.ps1:672` $State.ShadowScale.Target = if ($t -lt 2.0) { 0.85 } else { 1.0 }

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1301` $State.Squash.Target = 1.28
`Slop.Motion.ps1:1302` $State.Puff.Target = 1.10
`Slop.Motion.ps1:1303` $State.Lean.Target = -4.0

### `/squish` - s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `pulse` | 1.0 |
| 0.75-end | 99 | `cluster` | 0.6 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:677` $State.Squash.Target = if ($t -lt 2.0) { 0.40 } else { 1.0 }
`Slop.Motion.ps1:678` $State.Wobble.Target = if ($t -lt 0.4) { 0.30 } else { 0.08 }
`Slop.Motion.ps1:679` $State.ShadowScale.Target = if ($t -lt 2.0) { 1.50 } else { 1.0 }
`Slop.Motion.ps1:680` $State.Puff.Target = 0.96

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1306` $State.Squash.Target = 0.58
`Slop.Motion.ps1:1307` $State.Wobble.Target = 0.18
`Slop.Motion.ps1:1308` $State.ShadowScale.Target = 1.18

### `/beckon` - s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `heart` | 0.8 |
| 0.75-end | 99 | `orbit` | 0.9 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:684` $State.Lean.Target = -18.0 * [Math]::Sin($t * 6.0)
`Slop.Motion.ps1:685` $State.Squash.Target = 1.0 + 0.08 * [Math]::Sin($t * 10.0)
`Slop.Motion.ps1:686` $State.Puff.Target = 1.04

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1311` $State.Lean.Target = -16.0
`Slop.Motion.ps1:1312` $State.Squash.Target = 0.90
`Slop.Motion.ps1:1313` $State.Puff.Target = 1.06

### `/pop` - s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `cluster` | 0.6 |
| 0.75-0.87 | 0.87 | `pulse` | 1.2 |
| 0.87-2.20 | 2.2 | `burst` | 2.4 |
| 2.20-end | 99 | `spiro-bloom` | 1.0 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:693` $State.Puff.Target = 1.0 + 1.5 * $g
`Slop.Motion.ps1:694` $State.Squash.Target = 1.0 + 0.08 * $g
`Slop.Motion.ps1:695` $State.ShadowScale.Target = 1.0 + 0.5 * $g
`Slop.Motion.ps1:696` $State.Wobble.Target = 0.03 + 0.05 * $g * [Math]::Abs([Math]::Sin($t * 18.0))
`Slop.Motion.ps1:699` $State.Puff.Target = 2.5
`Slop.Motion.ps1:700` $State.Squash.Target = 1.08
`Slop.Motion.ps1:701` $State.ShadowScale.Target = 1.5
`Slop.Motion.ps1:702` $State.Wobble.Target = 0.02
`Slop.Motion.ps1:707` $State.Squash.Target = 0.35
`Slop.Motion.ps1:708` $State.Wobble.Target = 0.70
`Slop.Motion.ps1:709` $State.ShadowScale.Target = 1.90
`Slop.Motion.ps1:713` $State.Puff.Target = 1.0
`Slop.Motion.ps1:714` $State.Squash.Target = 1.0
`Slop.Motion.ps1:715` $State.ShadowScale.Target = 1.0
`Slop.Motion.ps1:716` $State.Wobble.Target = 0.0

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1316` $State.Puff.Target = 1.12
`Slop.Motion.ps1:1317` $State.Squash.Target = 1.02
`Slop.Motion.ps1:1318` $State.ShadowScale.Target = 1.06

### `/heartbeat` - s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.80 | 0.8 | `heart` | 1.0 |
| 0.80-end | 99 | `pulse` | 0.9 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:721` $State.Squash.Target = 1.0 - 0.18 * $beat
`Slop.Motion.ps1:722` $State.Puff.Target = 1.0 + 0.10 * $beat
`Slop.Motion.ps1:723` $State.Lean.Target = 8.0 * $beat

No start-state branch - it begins from the current pose.

### `/saturn` - s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-1.20 | 1.2 | `orbit` | 1.2 |
| 1.20-end | 99 | `double-ring` | 0.8 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:726` $State.Lean.Target = 20.0 * [Math]::Sin($State.TrickTime * 2.2)
`Slop.Motion.ps1:727` $State.Squash.Target = 1.06
`Slop.Motion.ps1:728` $State.Wobble.Target = 0.10

No start-state branch - it begins from the current pose.

### `/tornado` - s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.80 | 0.8 | `spiral` | 1.6 |
| 0.80-end | 99 | `vortex` | 2.2 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:735` $State.Lean.Target = 24.0 * [Math]::Sin(8.0 * $t + 0.5 * $t * $t)
`Slop.Motion.ps1:736` $State.Wobble.Target = 0.30
`Slop.Motion.ps1:737` $State.Squash.Target = 1.04
`Slop.Motion.ps1:752` $State.Squash.Target = if ($trickJump) { 0.40 } else { 0.50 }
`Slop.Motion.ps1:753` $State.ShadowScale.Target = 0.66
`Slop.Motion.ps1:754` $State.ShadowAlpha.Target = 0.55
`Slop.Motion.ps1:755` if ($trickJump) { $State.Lean.Target = 0.0 }
`Slop.Motion.ps1:763` $State.Squash.Target = if ($trickJump) { 1.50 } else { 1.30 }
`Slop.Motion.ps1:764` $State.Wobble.Target = 0.26
`Slop.Motion.ps1:765` $State.Puff.Target = if ($trickJump) { 1.30 } else { 1.16 }
`Slop.Motion.ps1:780` $State.Squash.Target = if ($State.TrickVY -lt 0) { $(if ($trickJump) { 1.42 } else { 1.26 }) } else { 0.88 }
`Slop.Motion.ps1:781` $State.ShadowScale.Target = 0.72
`Slop.Motion.ps1:782` $State.ShadowAlpha.Target = 0.18
`Slop.Motion.ps1:788` $State.Squash.Target = if ($trickHop) { $(if ($trickJump) { 0.38 } else { 0.48 }) } else { 0.72 }
`Slop.Motion.ps1:789` $State.Wobble.Target = if ($trickHop) { $(if ($trickJump) { 0.42 } else { 0.30 }) } else { 0.18 }
`Slop.Motion.ps1:790` $State.ShadowScale.Target = if ($trickHop) { 1.42 } else { 1.22 }
`Slop.Motion.ps1:791` $State.ShadowAlpha.Target = if ($trickHop) { 0.70 } else { 0.60 }
`Slop.Motion.ps1:792` if ($State.Mood -ne 'thinking' -and $State.Trick -ne 'spin') { $State.Lean.Target = 0.0 }
`Slop.Motion.ps1:793` if ($trickHop) { $State.Puff.Target = 1.0 }
`Slop.Motion.ps1:803` $State.Squash.Target = 1.0
`Slop.Motion.ps1:804` $State.Puff.Target = 1.0
`Slop.Motion.ps1:805` $State.Wobble.Target = 0.0
`Slop.Motion.ps1:806` $State.ShadowScale.Target = 1.0
`Slop.Motion.ps1:807` $State.ShadowAlpha.Target = 0.4

No start-state branch - it begins from the current pose.

## Orb patterns

Shared math (`Update-SlopFaceLayer`): dot count from the `face.count` token, `scatter` from `face.scatter`, blend over 0.7 s, radial opacity falloff `1 - 0.55 * distance`.

### `scattered`


Equation:

```powershell
            default { if (-not $drawOn) { $nx=$d.X+$driftX; $ny=$d.Y+$driftY } }
```
### `ring`


Equation:

```powershell
            'ring' { $a=(6.2831853*$i/$count)+$phaseTime*$ang*$Speed; $nx=0.5+$scatter*[Math]::Cos($a); $ny=0.5+$scatter*0.72*[Math]::Sin($a) }
```
### `cluster`


Equation:

```powershell
            'cluster' { $nx=0.5+($d.X-0.5)*0.28+$driftX*0.3; $ny=0.5+($d.Y-0.5)*0.28+$driftY*0.3 }
```
### `line`


Equation:

```powershell
            'line' { $nx=if($count -gt 1){0.16+0.68*($i/($count-1))}else{0.5}; $ny=0.46+$driftY*0.4 }
```
### `spiral`


Equation:

```powershell
            'spiral' { $a=$i*2.39996323+$phaseTime*$ang*$Speed; $r=$scatter*[Math]::Sqrt(($i+0.5)/$count); $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*[Math]::Sin($a) }
```
### `wave`


Equation:

```powershell
            'wave' { $nx=if($count -gt 1){0.10+0.80*($i/($count-1))}else{0.5}; $ny=0.5+0.22*[Math]::Sin($nx*6.283+$phaseTime*1.2*$Speed)+$driftY*0.3 }
```
### `orbit`


Equation:

```powershell
            'orbit' { $ring=if($i%2-eq 0){0}else{1}; $r=if($ring-eq 0){0.22}else{$scatter}; $dir=if($ring-eq 0){1.0}else{-1.0}; $a=(6.2831853*[Math]::Floor($i/2)/([Math]::Ceiling($count/2.0)))+$phaseTime*$ang*$dir*$Speed; $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
```
### `pulse`


Equation:

```powershell
            'pulse' { $a=6.2831853*$i/$count; $r=0.18+0.22*(0.5+0.5*[Math]::Sin($phaseTime*2.0*$Speed)); $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
```
### `double-ring`


Equation:

```powershell
            'double-ring' { $ring=if($i%2-eq 0){0}else{1}; $r=if($ring-eq 0){0.20}else{0.38}; $a=(6.2831853*[Math]::Floor($i/2)/([Math]::Ceiling($count/2.0)))+$phaseTime*0.15*$Speed; $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
```
### `grid`


Equation:

```powershell
            'grid' { $cols=[Math]::Ceiling([Math]::Sqrt($count)); $row=[Math]::Floor($i/$cols); $col=$i%$cols; $nx=0.15+0.70*($col/[Math]::Max(1.0,$cols-1)); $ny=0.15+0.70*($row/[Math]::Max(1.0,$cols-1)) }
```
### `cross`


Equation:

```powershell
            'cross' { if($i%2-eq 0){ $nx=0.5; $ny=0.12+0.76*($i/[Math]::Max(1.0,$count-1)) } else { $nx=0.12+0.76*($i/[Math]::Max(1.0,$count-1)); $ny=0.5 } }
```
### `star`


Equation:

```powershell
            'star' { $a=6.2831853*$i/$count; $r=if($i%2-eq 0){0.40}else{0.20}; $nx=0.5+$r*[Math]::Cos($a+$phaseTime*$ang*$Speed); $ny=0.5+$r*0.85*[Math]::Sin($a+$phaseTime*$ang*$Speed) }
```
### `heart`


Equation:

```powershell
            'heart' { $a=6.2831853*$i/$count; $hx=16*[Math]::Pow([Math]::Sin($a),3); $hy=13*[Math]::Cos($a)-5*[Math]::Cos(2*$a)-2*[Math]::Cos(3*$a)-[Math]::Cos(4*$a); $nx=0.5+$hx/40.0; $ny=0.5-$hy/40.0 }
```
### `figure8`


Equation:

```powershell
            'figure8' { $a=6.2831853*$i/$count+$phaseTime*0.15*$Speed; $nx=0.5+0.36*[Math]::Sin($a); $ny=0.5+0.18*[Math]::Sin(2*$a) }
```
### `vortex`


Equation:

```powershell
            'vortex' { $a=6.2831853*$i/$count+$phaseTime*0.4*$Speed; $r=0.12+0.30*($i/$count); $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
```
### `random-walk`


Equation:

```powershell
            'random-walk' { $a=($i*137.508)%360; $r=0.15+0.25*(($i*7919)%100/100.0); $nx=0.5+$r*[Math]::Cos($a*0.01745+$phaseTime*0.3*$Speed); $ny=0.5+$r*0.85*[Math]::Sin($a*0.01745+$phaseTime*0.3*$Speed) }
```
### `breath`


Equation:

```powershell
            'breath' { $a=6.2831853*$i/$count; $r=0.28+0.12*(0.5+0.5*[Math]::Sin($phaseTime*1.2*$Speed)); $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
```
### `zigzag`


Equation:

```powershell
            'zigzag' { if($count -gt 1){ $nx=0.10+0.80*($i/($count-1)); $ny=0.30+0.40*($i%2) } else { $nx=0.5;$ny=0.5 }; $ny += $driftY*0.3 }
```
### `flower`


Equation:

```powershell
            'flower' { $a=6.2831853*$i/$count; $r=0.32*(0.6+0.4*[Math]::Cos(6*$a+$phaseTime*0.5*$Speed)); $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
```
### `helix`


Equation:

```powershell
            'helix' { $pairs=[Math]::Max(1.0,[Math]::Ceiling($count/2.0)); $pair=[Math]::Floor($i/2); $strand=if($i%2-eq 0){0.0}else{[Math]::PI}; $a=6.2831853*$pair/$pairs+$phaseTime*$ang*$Speed+$strand; $r=0.24; $nx=0.5+$r*[Math]::Cos($a); $ny=0.15+0.70*($pair/[Math]::Max(1.0,$pairs-1)) }
```
### `diamond`


Equation:

```powershell
            'diamond' { $t=($i/$count); $side=[Math]::Floor($t*4); $st=($t*4)-$side; switch($side){ 0{$nx=0.5+0.35*$st;$ny=0.15+0.35*$st} 1{$nx=0.85-0.35*$st;$ny=0.5+0.35*$st} 2{$nx=0.5-0.35*$st;$ny=0.85-0.35*$st} default{$nx=0.15+0.35*$st;$ny=0.5-0.35*$st} } }
```
### `triangle`


Equation:

```powershell
            'triangle' { $t=($i/$count); $side=[Math]::Floor($t*3); $st=($t*3)-$side; switch($side){ 0{$nx=0.5-0.30*$st;$ny=0.15+0.60*$st} 1{$nx=0.20+0.60*$st;$ny=0.75} default{$nx=0.80-0.30*$st;$ny=0.75-0.60*$st} } }
```
### `crescent`


Equation:

```powershell
            'crescent' { $a=6.2831853*$i/$count; $r=0.35; $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a); if($nx -gt 0.55){ $nx=0.55-($nx-0.55)*0.6 } }
```
### `burst`


Equation:

```powershell
            'burst' { $a=6.2831853*$i/$count+$phaseTime*0.05*$Speed; $r=0.10+0.34*(($i%3)/2.0); $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
```
### `smile`


Equation:

```powershell
            'smile' { $a = [Math]::PI + [Math]::PI * ($i / [Math]::Max(1.0, $count - 1)); $nx = 0.5 + 0.34 * [Math]::Cos($a); $ny = 0.55 - 0.14 * [Math]::Sin($a) }
```
### `spiro-calm`

Spiro parameters (`Slop.Face.ps1:23`): `@{ Ring = 7;  Inner = 3; Offset = 5; Turns = 3; Palette = 'focus' }`

Tweak: `Ring`, `Inner`, `Offset`, `Turns` (must satisfy `Turns*(Ring-Inner)/Inner` integer to close), `Palette`.
### `spiro-orbit`

Spiro parameters (`Slop.Face.ps1:24`): `@{ Ring = 5;  Inner = 2; Offset = 4; Turns = 2; Palette = 'focus' }`

Tweak: `Ring`, `Inner`, `Offset`, `Turns` (must satisfy `Turns*(Ring-Inner)/Inner` integer to close), `Palette`.
### `spiro-tight`

Spiro parameters (`Slop.Face.ps1:25`): `@{ Ring = 9;  Inner = 4; Offset = 6; Turns = 4; Palette = 'thinking' }`

Tweak: `Ring`, `Inner`, `Offset`, `Turns` (must satisfy `Turns*(Ring-Inner)/Inner` integer to close), `Palette`.
### `spiro-draw`

Spiro parameters (`Slop.Face.ps1:26`): `@{ Ring = 8;  Inner = 3; Offset = 6; Turns = 3; Palette = 'focus' }`

Tweak: `Ring`, `Inner`, `Offset`, `Turns` (must satisfy `Turns*(Ring-Inner)/Inner` integer to close), `Palette`.
### `spiro-helix`

Spiro parameters (`Slop.Face.ps1:27`): `@{ Ring = 11; Inner = 5; Offset = 3; Turns = 5; Palette = 'focus' }`

Tweak: `Ring`, `Inner`, `Offset`, `Turns` (must satisfy `Turns*(Ring-Inner)/Inner` integer to close), `Palette`.
### `spiro-rose`

Spiro parameters (`Slop.Face.ps1:28`): `@{ Ring = 8;  Inner = 3; Offset = 7; Turns = 3; Palette = 'accent' }`

Tweak: `Ring`, `Inner`, `Offset`, `Turns` (must satisfy `Turns*(Ring-Inner)/Inner` integer to close), `Palette`.
### `spiro-fade`

Spiro parameters (`Slop.Face.ps1:29`): `@{ Ring = 6;  Inner = 3; Offset = 4; Turns = 3; Palette = 'primary' }`

Tweak: `Ring`, `Inner`, `Offset`, `Turns` (must satisfy `Turns*(Ring-Inner)/Inner` integer to close), `Palette`.
### `spiro-shard`

Spiro parameters (`Slop.Face.ps1:30`): `@{ Ring = 6;  Inner = 4; Offset = 6; Turns = 2; Palette = 'thinking' }`

Tweak: `Ring`, `Inner`, `Offset`, `Turns` (must satisfy `Turns*(Ring-Inner)/Inner` integer to close), `Palette`.
### `spiro-bloom`

Spiro parameters (`Slop.Face.ps1:31`): `@{ Ring = 10; Inner = 4; Offset = 8; Turns = 2; Palette = 'success' }`

Tweak: `Ring`, `Inner`, `Offset`, `Turns` (must satisfy `Turns*(Ring-Inner)/Inner` integer to close), `Palette`.
### `spiro-heavy`

Spiro parameters (`Slop.Face.ps1:32`): `@{ Ring = 4;  Inner = 3; Offset = 6; Turns = 3; Palette = 'thinking' }`

Tweak: `Ring`, `Inner`, `Offset`, `Turns` (must satisfy `Turns*(Ring-Inner)/Inner` integer to close), `Palette`.
### `spiro-fever`

Spiro parameters (`Slop.Face.ps1:33`): `@{ Ring = 10; Inner = 3; Offset = 5; Turns = 3; Palette = 'error' }`

Tweak: `Ring`, `Inner`, `Offset`, `Turns` (must satisfy `Turns*(Ring-Inner)/Inner` integer to close), `Palette`.
### `spiro-contract`

Spiro parameters (`Slop.Face.ps1:34`): `@{ Ring = 6;  Inner = 5; Offset = 2; Turns = 5; Palette = 'thinking' }`

Tweak: `Ring`, `Inner`, `Offset`, `Turns` (must satisfy `Turns*(Ring-Inner)/Inner` integer to close), `Palette`.
### `spiro-scan`

Spiro parameters (`Slop.Face.ps1:35`): `@{ Ring = 12; Inner = 1; Offset = 6; Turns = 2; Palette = 'focus' }`

Tweak: `Ring`, `Inner`, `Offset`, `Turns` (must satisfy `Turns*(Ring-Inner)/Inner` integer to close), `Palette`.

## Shared rosette placement

All `spiro-*` patterns use this branch. Tweak `$scale` (`0.40 / maxR`), the `0.85` Y factor and the `0.35` phase multiplier here:

```powershell
        if ($drawOn) {
            $sp = $script:FaceSpiro[$Pattern]
            $maxR = [double](($sp.Ring - $sp.Inner) + $sp.Offset)
            $scale = 0.40 / $maxR
            $t = 6.2831853 * $sp.Turns * ($i / $count) + $phaseTime * 0.35 * $Speed
            $nx = 0.5 + $scale * ((($sp.Ring - $sp.Inner) * [Math]::Cos($t)) + $sp.Offset * [Math]::Cos((($sp.Ring - $sp.Inner) / [double]$sp.Inner) * $t))
            $ny = 0.5 + 0.85 * $scale * ((($sp.Ring - $sp.Inner) * [Math]::Sin($t)) - $sp.Offset * [Math]::Sin((($sp.Ring - $sp.Inner) / [double]$sp.Inner) * $t))
        }
```

## Rosette palettes

Edit in `$script:FacePalette` (`Slop.Face.ps1`). Each entry is a list of design-token names resolved by `Get-SlopDesignToken`.

```powershell
    focus    = @('text.focus', 'text.accent', 'text.primary')
    thinking = @('text.thinking', 'text.focus', 'text.primary')
    success  = @('text.success', 'text.focus', 'text.primary')
    error    = @('text.error', 'text.accent', 'text.primary')
    accent   = @('text.accent', 'text.focus', 'text.primary')
    primary  = @('text.primary', 'text.focus', 'text.accent')
```
