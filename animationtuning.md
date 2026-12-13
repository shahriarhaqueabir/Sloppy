# Animation tuning reference

Generated from `src/Slop.Motion.ps1` and `src/Slop.Face.ps1` on 2026-12-13 01:10. Regenerate with `pwsh -File tools/gen-animation-tuning.ps1` after editing the source.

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

Transition profiles: `$script:SlopFaceTransitionProfiles = @{ fast = 1.00; normal = 1.00; elaborate = 1.60 }`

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
| `/jump` | 3.0s | jump (-460) | ring 0.00-0.75s @0.8 -> burst 0.75-end @1.6 |
| `/dance` | 3.0s | hop (-300) | ring 0.00-0.75s @1.2 -> burst 0.75-1.40s @1.8 -> spiro-bloom 1.40-end @0.9 |
| `/spin` | 3.0s | hop (-300) | spiral 0.00-0.75s @1.4 -> vortex 0.75-end @1.8 |
| `/wave` | 4.0s | none | spiral 0.00-0.75s @0.8 -> wave 0.75-2.80s @0.8 -> orbit 2.80-end @0.7 |
| `/nod` | 3.0s | none | ring 0.00-0.90s @1.0 -> double-ring 0.90-end @0.7 |
| `/no` | 3.0s | none | x 0.00-end @0.9 |
| `/wiggle` | 5.0s | none | zigzag 0.00-1.20s @1.2 -> wave 1.20-3.00s @1.0 -> zigzag 3.00-end @1.3 |
| `/bow` | 3.0s | none | crescent 0.00-0.75s @0.6 -> cluster 0.75-end @0.5 |
| `/startle` | 3.0s | hop (-300) | burst 0.00-0.75s @2.0 -> cross 0.75-end @1.0 |
| `/sleepy` | 3.0s | none | breath 0.00-1.00s @0.4 -> crescent 1.00-end @0.3 |
| `/peekaboo` | 3.0s | hop (-300) | cluster 0.00-0.75s @0.6 -> scattered 0.75-1.00s @0.8 -> burst 1.00-end @1.4 |
| `/celebrate` | 3.0s | hop (-300) | burst 0.00-0.75s @1.6 -> star 0.75-1.50s @1.2 -> spiro-bloom 1.50-end @0.9 |
| `/flip` | 3.0s | jump (-460) | line 0.00-0.75s @1.2 -> helix 0.75-end @1.0 |
| `/stretch` | 3.0s | none | helix 0.00-0.75s @0.8 -> pulse 0.75-end @0.8 |
| `/squish` | 3.0s | none | pulse 0.00-0.75s @1.0 -> cluster 0.75-end @0.6 |
| `/beckon` | 3.0s | none | heart 0.00-0.75s @0.8 -> orbit 0.75-end @0.9 |
| `/pop` | 3.0s | none | cluster 0.00-0.75s @0.6 -> pulse 0.75-0.87s @1.2 -> burst 0.87-2.20s @2.4 -> spiro-bloom 2.20-end @1.0 |
| `/heartbeat` | 5.0s | none | heart 0.00-0.80s @1.0 -> pulse 0.80-end @0.9 |
| `/saturn` | 5.0s | none | orbit 0.00-1.20s @1.2 -> double-ring 1.20-end @0.8 |
| `/tornado` | 5.0s | hop (-300) | spiral 0.00-0.80s @1.6 -> vortex 0.80-end @2.2 |
| `/rosette` | 5.0s | none | spiro-calm 0.00-0.90s @0.9 -> spiro-rose 0.90-end @0.7 |
| `/lotus` | 5.0s | none | spiro-contract 0.00-0.90s @0.9 -> spiro-bloom 0.90-end @0.7 |
| `/weave` | 5.0s | none | spiro-draw 0.00-1.10s @1.3 -> spiro-helix 1.10-end @1.0 |
| `/bloom` | 5.0s | none | spiro-bloom 0.00-1.30s @0.7 -> flower 1.30-end @0.8 |
| `/comet` | 5.0s | hop (-300) | spiro-shard 0.00-1.20s @1.8 -> spiro-scan 1.20-end @1.2 |
| `/strobe` | 5.0s | none | burst 0.00-0.80s @2.4 -> star 0.80-1.60s @1.6 -> pulse 1.60-end @1.8 |
| `/cascade` | 5.0s | none | vortex 0.00-1.00s @1.6 -> double-ring 1.00-2.60s @1.0 -> zigzag 2.60-end @1.4 |

**Aliases:** /come -> /beckon - /come here -> /beckon - /party -> /celebrate - /scared -> /startle - /shake -> /no - /sleep -> /sleepy - /yay -> /celebrate - /yes -> /nod

**Retired:** `/dizzy`, `/excited`

### `/jump` - 3.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `ring` | 0.8 |
| 0.75-end | 99 | `burst` | 1.6 |

Sloppy knobs (`Update-SlopMotionState`):


Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1298` $State.TrickPhase = 'anticipate'
`Slop.Motion.ps1:1299` $State.TrickPhaseTime = 0.0
`Slop.Motion.ps1:1300` $State.Squash.Target = 0.52
`Slop.Motion.ps1:1301` $State.Squash.Value = 0.78
`Slop.Motion.ps1:1302` $State.ShadowScale.Target = 0.72
`Slop.Motion.ps1:1303` $State.ShadowAlpha.Target = 0.60
`Slop.Motion.ps1:1304` $State.Wobble.Target = 0.10

### `/dance` - 3.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `ring` | 1.2 |
| 0.75-1.40 | 1.4 | `burst` | 1.8 |
| 1.40-end | 99 | `spiro-bloom` | 0.9 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:528` $State.Lean.Target = 22.0 * [Math]::Sin($beat)
`Slop.Motion.ps1:531` $State.Wobble.Target = 0.18
`Slop.Motion.ps1:532` $State.Puff.Target = 1.0 + 0.10 * [Math]::Sin($beat * 1.7)
`Slop.Motion.ps1:539` $State.Squash.Target = 0.60
`Slop.Motion.ps1:540` $State.ShadowScale.Target = 0.72

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1308` $State.Squash.Target = 0.62
`Slop.Motion.ps1:1309` $State.Wobble.Target = 0.22
`Slop.Motion.ps1:1310` $State.Lean.Target = 18.0

### `/spin` - 3.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `spiral` | 1.4 |
| 0.75-end | 99 | `vortex` | 1.8 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:552` $State.Lean.Target = $State.Lean.Value
`Slop.Motion.ps1:553` $State.Wobble.Target = 0.24 * (1.0 - $p)
`Slop.Motion.ps1:555` $State.Squash.Target = 1.0 + 0.12 * [Math]::Sin($State.TrickTime * 28.0)
`Slop.Motion.ps1:556` $State.Puff.Target = 1.0 + 0.08 * [Math]::Sin($State.TrickTime * 14.0)
`Slop.Motion.ps1:565` $State.Squash.Target = 0.62
`Slop.Motion.ps1:566` $State.ShadowScale.Target = 0.72

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1313` $State.Lean.Target = 28.0
`Slop.Motion.ps1:1314` $State.Wobble.Target = 0.24
`Slop.Motion.ps1:1315` $State.Squash.Target = 1.12
`Slop.Motion.ps1:1316` $State.Puff.Target = 1.10

### `/wave` - 4.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `spiral` | 0.8 |
| 0.75-2.80 | 2.8 | `wave` | 0.8 |
| 2.80-end | 99 | `orbit` | 0.7 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:572` $State.Lean.Target = 24.0 * [Math]::Sin($wave)
`Slop.Motion.ps1:573` $State.Wobble.Target = 0.12
`Slop.Motion.ps1:574` $State.Squash.Target = 1.0 + 0.06 * [Math]::Sin($wave * 2.0)
`Slop.Motion.ps1:575` $State.Puff.Target = 1.0 + 0.05 * [Math]::Sin($wave)

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1319` $State.Lean.Target = -24.0
`Slop.Motion.ps1:1320` $State.Wobble.Target = 0.12
`Slop.Motion.ps1:1321` $State.Squash.Target = 1.06

### `/nod` - 3.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.90 | 0.9 | `ring` | 1.0 |
| 0.90-end | 99 | `double-ring` | 0.7 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:580` $State.Squash.Target = 1.0 - 0.34 * [Math]::Abs([Math]::Sin($nod))
`Slop.Motion.ps1:581` $State.Puff.Target = 1.0 + 0.16 * [Math]::Sin($nod)
`Slop.Motion.ps1:582` $State.Lean.Target = 6.0 * [Math]::Sin($nod * 0.5)

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1324` $State.Squash.Target = 0.82
`Slop.Motion.ps1:1325` $State.Puff.Target = 1.08

### `/no` - 3.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-end | 99 | `x` | 0.9 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:586` $State.Lean.Target = 22.0 * [Math]::Sin($shake)
`Slop.Motion.ps1:587` $State.Wobble.Target = 0.18
`Slop.Motion.ps1:588` $State.Squash.Target = 1.0 + 0.04 * [Math]::Sin($shake * 2.0)

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1328` $State.Lean.Target = -18.0
`Slop.Motion.ps1:1329` $State.Wobble.Target = 0.16

### `/wiggle` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-1.20 | 1.2 | `zigzag` | 1.2 |
| 1.20-3.00 | 3 | `wave` | 1.0 |
| 3.00-end | 99 | `zigzag` | 1.3 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:592` $State.Lean.Target = 16.0 * [Math]::Sin($wig)
`Slop.Motion.ps1:593` $State.Wobble.Target = 0.28
`Slop.Motion.ps1:594` $State.Squash.Target = 1.0 + 0.10 * [Math]::Sin($wig * 2.0)
`Slop.Motion.ps1:595` $State.Puff.Target = 1.0 + 0.06 * [Math]::Sin($wig)

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1332` $State.Wobble.Target = 0.28
`Slop.Motion.ps1:1333` $State.Squash.Target = 0.92

### `/bow` - 3.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `crescent` | 0.6 |
| 0.75-end | 99 | `cluster` | 0.5 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:600` $State.Squash.Target = 0.68
`Slop.Motion.ps1:601` $State.Lean.Target = 14.0
`Slop.Motion.ps1:602` $State.ShadowScale.Target = 1.18
`Slop.Motion.ps1:604` $State.Squash.Target = 0.74
`Slop.Motion.ps1:605` $State.Lean.Target = 16.0
`Slop.Motion.ps1:606` $State.Puff.Target = 0.98
`Slop.Motion.ps1:608` $State.Squash.Target = 1.0
`Slop.Motion.ps1:609` $State.Lean.Target = 0.0
`Slop.Motion.ps1:610` $State.ShadowScale.Target = 1.0

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1336` $State.Squash.Target = 0.72
`Slop.Motion.ps1:1337` $State.Lean.Target = 10.0
`Slop.Motion.ps1:1338` $State.ShadowScale.Target = 1.10

### `/startle` - 3.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `burst` | 2.0 |
| 0.75-end | 99 | `cross` | 1.0 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:616` $State.Squash.Target = 0.50
`Slop.Motion.ps1:617` $State.Wobble.Target = 0.34
`Slop.Motion.ps1:618` $State.Puff.Target = 1.22
`Slop.Motion.ps1:619` $State.ShadowScale.Target = 1.20
`Slop.Motion.ps1:621` $State.Wobble.Target = 0.18
`Slop.Motion.ps1:626` $State.Squash.Target = 0.60
`Slop.Motion.ps1:627` $State.ShadowScale.Target = 0.72

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1341` $State.Squash.Target = 0.55
`Slop.Motion.ps1:1342` $State.Squash.Value = 0.85
`Slop.Motion.ps1:1343` $State.Wobble.Target = 0.30
`Slop.Motion.ps1:1344` $State.Puff.Target = 1.18

### `/sleepy` - 3.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-1.00 | 1 | `breath` | 0.4 |
| 1.00-end | 99 | `crescent` | 0.3 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:633` $State.Lean.Target = 8.0 + 2.0 * [Math]::Sin($t * 1.5)
`Slop.Motion.ps1:634` $State.Squash.Target = 0.84
`Slop.Motion.ps1:635` $State.Puff.Target = 0.95
`Slop.Motion.ps1:636` $State.Wobble.Target = 0.02

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1347` $State.Squash.Target = 0.86
`Slop.Motion.ps1:1348` $State.Puff.Target = 0.96
`Slop.Motion.ps1:1349` $State.Lean.Target = 6.0

### `/peekaboo` - 3.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `cluster` | 0.6 |
| 0.75-1.00 | 1 | `scattered` | 0.8 |
| 1.00-end | 99 | `burst` | 1.4 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:641` $State.Lean.Target = -24.0
`Slop.Motion.ps1:642` $State.Squash.Target = 0.86
`Slop.Motion.ps1:643` $State.Puff.Target = 0.96
`Slop.Motion.ps1:645` $State.FaceExpression = 'scattered'
`Slop.Motion.ps1:646` $State.Lean.Target = 0.0
`Slop.Motion.ps1:647` $State.Squash.Target = 0.70
`Slop.Motion.ps1:649` $State.Lean.Target = 10.0
`Slop.Motion.ps1:650` $State.Squash.Target = 1.12
`Slop.Motion.ps1:651` $State.Puff.Target = 1.14
`Slop.Motion.ps1:652` $State.Wobble.Target = 0.14
`Slop.Motion.ps1:657` $State.Squash.Target = 0.64

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1352` $State.Lean.Target = -20.0
`Slop.Motion.ps1:1353` $State.Squash.Target = 0.88

### `/celebrate` - 3.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `burst` | 1.6 |
| 0.75-1.50 | 1.5 | `star` | 1.2 |
| 1.50-end | 99 | `spiro-bloom` | 0.9 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:663` $State.Lean.Target = 18.0 * [Math]::Sin($beat)
`Slop.Motion.ps1:664` $State.Wobble.Target = 0.24
`Slop.Motion.ps1:665` if ($State.TrickPhase -eq 'idle') { $State.Puff.Target = 1.0 + 0.14 * [Math]::Sin($beat) }
`Slop.Motion.ps1:669` $State.Squash.Target = 0.56
`Slop.Motion.ps1:670` $State.ShadowScale.Target = 0.72

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1357` $State.Squash.Target = 0.58
`Slop.Motion.ps1:1358` $State.Puff.Target = 1.20
`Slop.Motion.ps1:1359` $State.Wobble.Target = 0.24

### `/flip` - 3.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `line` | 1.2 |
| 0.75-end | 99 | `helix` | 1.0 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:674` $State.Lean.Target = 28.0 * [Math]::Sin($State.TrickTime * 18.0)
`Slop.Motion.ps1:675` $State.Wobble.Target = 0.20
`Slop.Motion.ps1:680` $State.Squash.Target = 0.52
`Slop.Motion.ps1:681` $State.ShadowScale.Target = 0.72

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1362` $State.TrickPhase = 'anticipate'
`Slop.Motion.ps1:1363` $State.TrickPhaseTime = 0.0
`Slop.Motion.ps1:1364` $State.Squash.Target = 0.55
`Slop.Motion.ps1:1365` $State.ShadowScale.Target = 0.72

### `/stretch` - 3.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `helix` | 0.8 |
| 0.75-end | 99 | `pulse` | 0.8 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:687` $State.Squash.Target = if ($t -lt 2.0) { 1.45 } else { 1.0 }
`Slop.Motion.ps1:688` $State.Puff.Target = if ($t -lt 2.0) { 1.18 } else { 1.0 }
`Slop.Motion.ps1:689` $State.Lean.Target = -6.0 * [Math]::Sin($t * 1.5)
`Slop.Motion.ps1:690` $State.ShadowScale.Target = if ($t -lt 2.0) { 0.85 } else { 1.0 }

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1368` $State.Squash.Target = 1.28
`Slop.Motion.ps1:1369` $State.Puff.Target = 1.10
`Slop.Motion.ps1:1370` $State.Lean.Target = -4.0

### `/squish` - 3.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `pulse` | 1.0 |
| 0.75-end | 99 | `cluster` | 0.6 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:695` $State.Squash.Target = if ($t -lt 2.0) { 0.40 } else { 1.0 }
`Slop.Motion.ps1:696` $State.Wobble.Target = if ($t -lt 0.4) { 0.30 } else { 0.08 }
`Slop.Motion.ps1:697` $State.ShadowScale.Target = if ($t -lt 2.0) { 1.50 } else { 1.0 }
`Slop.Motion.ps1:698` $State.Puff.Target = 0.96

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1373` $State.Squash.Target = 0.58
`Slop.Motion.ps1:1374` $State.Wobble.Target = 0.18
`Slop.Motion.ps1:1375` $State.ShadowScale.Target = 1.18

### `/beckon` - 3.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `heart` | 0.8 |
| 0.75-end | 99 | `orbit` | 0.9 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:702` $State.Lean.Target = -18.0 * [Math]::Sin($t * 6.0)
`Slop.Motion.ps1:703` $State.Squash.Target = 1.0 + 0.08 * [Math]::Sin($t * 10.0)
`Slop.Motion.ps1:704` $State.Puff.Target = 1.04

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1378` $State.Lean.Target = -16.0
`Slop.Motion.ps1:1379` $State.Squash.Target = 0.90
`Slop.Motion.ps1:1380` $State.Puff.Target = 1.06

### `/pop` - 3.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `cluster` | 0.6 |
| 0.75-0.87 | 0.87 | `pulse` | 1.2 |
| 0.87-2.20 | 2.2 | `burst` | 2.4 |
| 2.20-end | 99 | `spiro-bloom` | 1.0 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:711` $State.Puff.Target = 1.0 + 1.5 * $g
`Slop.Motion.ps1:712` $State.Squash.Target = 1.0 + 0.08 * $g
`Slop.Motion.ps1:713` $State.ShadowScale.Target = 1.0 + 0.5 * $g
`Slop.Motion.ps1:714` $State.Wobble.Target = 0.03 + 0.05 * $g * [Math]::Abs([Math]::Sin($t * 18.0))
`Slop.Motion.ps1:717` $State.Puff.Target = 2.5
`Slop.Motion.ps1:718` $State.Squash.Target = 1.08
`Slop.Motion.ps1:719` $State.ShadowScale.Target = 1.5
`Slop.Motion.ps1:720` $State.Wobble.Target = 0.02
`Slop.Motion.ps1:725` $State.Squash.Target = 0.35
`Slop.Motion.ps1:726` $State.Wobble.Target = 0.70
`Slop.Motion.ps1:727` $State.ShadowScale.Target = 1.90
`Slop.Motion.ps1:731` $State.Puff.Target = 1.0
`Slop.Motion.ps1:732` $State.Squash.Target = 1.0
`Slop.Motion.ps1:733` $State.ShadowScale.Target = 1.0
`Slop.Motion.ps1:734` $State.Wobble.Target = 0.0

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1383` $State.Puff.Target = 1.12
`Slop.Motion.ps1:1384` $State.Squash.Target = 1.02
`Slop.Motion.ps1:1385` $State.ShadowScale.Target = 1.06

### `/heartbeat` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.80 | 0.8 | `heart` | 1.0 |
| 0.80-end | 99 | `pulse` | 0.9 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:739` $State.Squash.Target = 1.0 - 0.18 * $beat
`Slop.Motion.ps1:740` $State.Puff.Target = 1.0 + 0.10 * $beat
`Slop.Motion.ps1:741` $State.Lean.Target = 8.0 * $beat

No start-state branch - it begins from the current pose.

### `/saturn` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-1.20 | 1.2 | `orbit` | 1.2 |
| 1.20-end | 99 | `double-ring` | 0.8 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:744` $State.Lean.Target = 20.0 * [Math]::Sin($State.TrickTime * 2.2)
`Slop.Motion.ps1:745` $State.Squash.Target = 1.06
`Slop.Motion.ps1:746` $State.Wobble.Target = 0.10

No start-state branch - it begins from the current pose.

### `/tornado` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.80 | 0.8 | `spiral` | 1.6 |
| 0.80-end | 99 | `vortex` | 2.2 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:753` $State.Lean.Target = 24.0 * [Math]::Sin(8.0 * $t + 0.5 * $t * $t)
`Slop.Motion.ps1:754` $State.Wobble.Target = 0.30
`Slop.Motion.ps1:755` $State.Squash.Target = 1.04

No start-state branch - it begins from the current pose.

### `/rosette` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.90 | 0.9 | `spiro-calm` | 0.9 |
| 0.90-end | 99 | `spiro-rose` | 0.7 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:763` $State.Lean.Target = 18.0 * [Math]::Sin(1.9 * $t)
`Slop.Motion.ps1:764` $State.Squash.Target = 1.03 + 0.03 * [Math]::Sin(3.8 * $t)
`Slop.Motion.ps1:765` $State.Wobble.Target = 0.08

No start-state branch - it begins from the current pose.

### `/lotus` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.90 | 0.9 | `spiro-contract` | 0.9 |
| 0.90-end | 99 | `spiro-bloom` | 0.7 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:769` $State.Puff.Target = 1.0 + 0.12 * [Math]::Sin(1.6 * $t)
`Slop.Motion.ps1:770` $State.Squash.Target = 1.02
`Slop.Motion.ps1:771` $State.Lean.Target = 6.0 * [Math]::Sin(0.9 * $t)

No start-state branch - it begins from the current pose.

### `/weave` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-1.10 | 1.1 | `spiro-draw` | 1.3 |
| 1.10-end | 99 | `spiro-helix` | 1.0 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:775` $State.Lean.Target = 16.0 * [Math]::Sin(2.4 * $t)
`Slop.Motion.ps1:776` $State.ShadowScale.Target = 1.06
`Slop.Motion.ps1:777` $State.Squash.Target = 1.05

No start-state branch - it begins from the current pose.

### `/bloom` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-1.30 | 1.3 | `spiro-bloom` | 0.7 |
| 1.30-end | 99 | `flower` | 0.8 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:781` $State.Puff.Target = 1.0 + 0.18 * [Math]::Sin(1.2 * $t)
`Slop.Motion.ps1:782` $State.Squash.Target = 1.0 - 0.06 * [Math]::Sin(1.2 * $t)
`Slop.Motion.ps1:783` $State.ShadowScale.Target = 1.12

No start-state branch - it begins from the current pose.

### `/comet` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-1.20 | 1.2 | `spiro-shard` | 1.8 |
| 1.20-end | 99 | `spiro-scan` | 1.2 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:787` $State.Lean.Target = 22.0 * [Math]::Sin(2.0 * $t)
`Slop.Motion.ps1:788` $State.Squash.Target = 1.04
`Slop.Motion.ps1:789` $State.Wobble.Target = 0.12

No start-state branch - it begins from the current pose.

### `/strobe` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.80 | 0.8 | `burst` | 2.4 |
| 0.80-1.60 | 1.6 | `star` | 1.6 |
| 1.60-end | 99 | `pulse` | 1.8 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:797` $State.Puff.Target = 1.0 + 0.16 * (0.5 + 0.5 * [Math]::Sin(11.0 * $t))
`Slop.Motion.ps1:798` $State.Lean.Target = 4.0 * [Math]::Sin(7.0 * $t)
`Slop.Motion.ps1:799` $State.Wobble.Target = 0.20

No start-state branch - it begins from the current pose.

### `/cascade` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-1.00 | 1 | `vortex` | 1.6 |
| 1.00-2.60 | 2.6 | `double-ring` | 1.0 |
| 2.60-end | 99 | `zigzag` | 1.4 |

Sloppy knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:803` $State.Lean.Target = 20.0 * [Math]::Sin(1.7 * $t)
`Slop.Motion.ps1:804` $State.Wobble.Target = 0.24
`Slop.Motion.ps1:805` $State.Squash.Target = 1.06 - 0.10 * [Math]::Sin(3.1 * $t)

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
