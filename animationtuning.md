# Animation tuning reference

Generated from `src/Slop.Motion.ps1` and `src/Slop.Face.ps1` on 2026-12-11 12:44. Regenerate with `pwsh -File tools/gen-animation-tuning.ps1` after editing the source.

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
| Orb blend time | `0.7 s` | `Slop.Face.ps1` transition (`$dt / 0.7`) |
| Rosette draw-on time | `1.2 s` | `$script:FaceDrawSeconds` in `Slop.Face.ps1` |
| Rosette scale | `0.40 / maxR` | shared rosette placement in `Slop.Face.ps1` |
| Rosette Y factor | `0.85` | shared rosette placement |
| Rosette phase speed | `0.35 * Speed` | shared rosette placement |

## Tricks

| Command | Duration | Hop class | Orb phases |
|---|---:|---|---|
| `/jump` | 1.8s | jump (-460) | ring 0.00-0.75s @0.8 -> burst 0.75-end @1.6 |
| `/dance` | 2.4s | hop (-300) | ring 0.00-0.75s @1.2 -> burst 0.75-1.40s @1.8 -> spiro-bloom 1.40-end @0.9 |
| `/spin` | 1.8s | hop (-300) | spiral 0.00-0.75s @1.4 -> vortex 0.75-end @1.8 |
| `/wave` | 1.8s | none | spiral 0.00-0.80s @0.8 -> wave 0.80-end @1.1 |
| `/nod` | 1.4s | none | ring 0.00-0.75s @1.0 -> smile 0.75-end @0.4 |
| `/no` | 1.2s | none | cross 0.00-0.75s @1.0 -> line 0.75-end @0.8 |
| `/wiggle` | 1.4s | none | zigzag 0.00-0.75s @1.2 -> wave 0.75-end @1.0 |
| `/bow` | 1.8s | none | crescent 0.00-0.75s @0.6 -> cluster 0.75-end @0.5 |
| `/startle` | 1.6s | hop (-300) | burst 0.00-0.75s @2.0 -> cross 0.75-end @1.0 |
| `/sleepy` | 2.2s | none | breath 0.00-1.00s @0.4 -> crescent 1.00-end @0.3 |
| `/peekaboo` | 1.8s | hop (-300) | cluster 0.00-0.75s @0.6 -> scattered 0.75-1.00s @0.8 -> burst 1.00-end @1.4 |
| `/celebrate` | 2.4s | hop (-300) | burst 0.00-0.75s @1.6 -> star 0.75-1.50s @1.2 -> spiro-bloom 1.50-end @0.9 |
| `/flip` | 1.8s | jump (-460) | line 0.00-0.75s @1.2 -> helix 0.75-end @1.0 |
| `/stretch` | 1.8s | none | helix 0.00-0.75s @0.8 -> pulse 0.75-end @0.8 |
| `/squish` | 1.6s | none | pulse 0.00-0.75s @1.0 -> cluster 0.75-end @0.6 |
| `/beckon` | 1.6s | none | heart 0.00-0.75s @0.8 -> orbit 0.75-end @0.9 |
| `/supernova` | 5.0s | jump (-460) | cluster 0.00-0.75s @0.8 -> burst 0.75-1.30s @2.6 -> spiro-bloom 1.30-end @0.8 |
| `/black-hole` | 5.0s | hop (-300) | vortex 0.00-1.20s @1.8 -> burst 1.20-end @2.2 |
| `/heartbeat` | 5.0s | none | heart 0.00-0.80s @1.0 -> pulse 0.80-end @0.9 |
| `/saturn` | 5.0s | none | orbit 0.00-1.20s @1.2 -> double-ring 1.20-end @0.8 |
| `/fireworks` | 5.0s | hop (-300) | burst 0.00-0.75s @2.2 -> star 0.75-1.40s @1.6 -> burst 1.40-end @2.0 |
| `/jellyfish` | 5.0s | hop (-300) | helix 0.00-1.20s @1.0 -> breath 1.20-end @0.5 |
| `/constellation` | 5.0s | none | star 0.00-0.80s @0.8 -> figure8 0.80-1.80s @1.0 -> spiro-scan 1.80-end @0.6 |
| `/tornado` | 5.0s | hop (-300) | spiral 0.00-0.80s @1.6 -> vortex 0.80-end @2.2 |
| `/peekaboo-storm` | 5.0s | hop (-300) | random-walk 0.00-1.00s @1.6 -> burst 1.00-end @1.8 |
| `/meteor-shower` | 5.0s | hop (-300) | zigzag 0.00-0.75s @1.4 -> wave 0.75-1.60s @1.6 -> star 1.60-end @1.0 |

**Aliases:** /come -> /beckon - /come here -> /beckon - /party -> /celebrate - /scared -> /startle - /shake -> /no - /sleep -> /sleepy - /yay -> /celebrate - /yes -> /nod

**Retired:** `/dizzy`, `/excited`

### `/jump` - 1.8s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `ring` | 0.8 |
| 0.75-end | 99 | `burst` | 1.6 |

Pea knobs (`Update-SlopMotionState`):


Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1053` $State.Phase = 'anticipate'
`Slop.Motion.ps1:1054` $State.PhaseTime = 0.0
`Slop.Motion.ps1:1055` $State.Squash.Target = 0.52
`Slop.Motion.ps1:1056` $State.Squash.Value = 0.78
`Slop.Motion.ps1:1057` $State.ShadowScale.Target = 0.72
`Slop.Motion.ps1:1058` $State.ShadowAlpha.Target = 0.60
`Slop.Motion.ps1:1059` $State.FaceExpression = 'ring'
`Slop.Motion.ps1:1060` $State.Wobble.Target = 0.10

### `/dance` - 2.4s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `ring` | 1.2 |
| 0.75-1.40 | 1.4 | `burst` | 1.8 |
| 1.40-end | 99 | `spiro-bloom` | 0.9 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:598` $State.FaceExpression = if ([Math]::Sin($beat * 0.5) -gt 0) { 'ring' } else { 'burst' }
`Slop.Motion.ps1:602` $State.Lean.Target = 22.0 * [Math]::Sin($beat)
`Slop.Motion.ps1:605` $State.Wobble.Target = 0.18
`Slop.Motion.ps1:606` $State.Puff.Target = 1.0 + 0.10 * [Math]::Sin($beat * 1.7)
`Slop.Motion.ps1:611` $State.Phase = 'anticipate'
`Slop.Motion.ps1:613` $State.Squash.Target = 0.60
`Slop.Motion.ps1:614` $State.ShadowScale.Target = 0.72

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1064` $State.FaceExpression = 'ring'
`Slop.Motion.ps1:1065` $State.Squash.Target = 0.62
`Slop.Motion.ps1:1066` $State.Wobble.Target = 0.22
`Slop.Motion.ps1:1067` $State.Lean.Target = 18.0

### `/spin` - 1.8s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `spiral` | 1.4 |
| 0.75-end | 99 | `vortex` | 1.8 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:619` $State.FaceExpression = 'spiral'
`Slop.Motion.ps1:620` $State.Lean.Target = 28.0 * [Math]::Sin($spin)
`Slop.Motion.ps1:621` $State.Wobble.Target = 0.24 * [Math]::Abs([Math]::Cos($spin * 0.5))
`Slop.Motion.ps1:623` $State.Squash.Target = 1.0 + 0.12 * [Math]::Sin($spin * 2.0)
`Slop.Motion.ps1:624` $State.Puff.Target = 1.0 + 0.08 * [Math]::Sin($spin)
`Slop.Motion.ps1:631` $State.Phase = 'anticipate'
`Slop.Motion.ps1:633` $State.Squash.Target = 0.62
`Slop.Motion.ps1:634` $State.ShadowScale.Target = 0.72

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1070` $State.FaceExpression = 'spiral'
`Slop.Motion.ps1:1071` $State.Lean.Target = 28.0
`Slop.Motion.ps1:1072` $State.Wobble.Target = 0.24
`Slop.Motion.ps1:1073` $State.Squash.Target = 1.12
`Slop.Motion.ps1:1074` $State.Puff.Target = 1.10

### `/wave` - 1.8s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.80 | 0.8 | `spiral` | 0.8 |
| 0.80-end | 99 | `wave` | 1.1 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:639` $State.FaceExpression = 'spiral'
`Slop.Motion.ps1:641` $State.Lean.Target = 24.0 * [Math]::Sin($wave)
`Slop.Motion.ps1:642` $State.Wobble.Target = 0.12
`Slop.Motion.ps1:643` $State.Squash.Target = 1.0 + 0.06 * [Math]::Sin($wave * 2.0)
`Slop.Motion.ps1:644` $State.Puff.Target = 1.0 + 0.05 * [Math]::Sin($wave)

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1077` $State.FaceExpression = 'line'
`Slop.Motion.ps1:1078` $State.Lean.Target = -24.0
`Slop.Motion.ps1:1079` $State.Wobble.Target = 0.12
`Slop.Motion.ps1:1080` $State.Squash.Target = 1.06

### `/nod` - 1.4s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `ring` | 1.0 |
| 0.75-end | 99 | `smile` | 0.4 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:648` $State.FaceExpression = 'ring'
`Slop.Motion.ps1:649` $State.Squash.Target = 1.0 - 0.18 * [Math]::Abs([Math]::Sin($nod))
`Slop.Motion.ps1:650` $State.Puff.Target = 1.0 + 0.10 * [Math]::Sin($nod)
`Slop.Motion.ps1:651` $State.Lean.Target = 4.0 * [Math]::Sin($nod * 0.5)

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1083` $State.FaceExpression = 'ring'
`Slop.Motion.ps1:1084` $State.Squash.Target = 0.82
`Slop.Motion.ps1:1085` $State.Puff.Target = 1.08

### `/no` - 1.2s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `cross` | 1.0 |
| 0.75-end | 99 | `line` | 0.8 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:655` $State.FaceExpression = 'line'
`Slop.Motion.ps1:656` $State.Lean.Target = 22.0 * [Math]::Sin($shake)
`Slop.Motion.ps1:657` $State.Wobble.Target = 0.18
`Slop.Motion.ps1:658` $State.Squash.Target = 1.0 + 0.04 * [Math]::Sin($shake * 2.0)

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1088` $State.FaceExpression = 'line'
`Slop.Motion.ps1:1089` $State.Lean.Target = -18.0
`Slop.Motion.ps1:1090` $State.Wobble.Target = 0.16

### `/wiggle` - 1.4s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `zigzag` | 1.2 |
| 0.75-end | 99 | `wave` | 1.0 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:662` $State.FaceExpression = 'ring'
`Slop.Motion.ps1:663` $State.Lean.Target = 16.0 * [Math]::Sin($wig)
`Slop.Motion.ps1:664` $State.Wobble.Target = 0.28
`Slop.Motion.ps1:665` $State.Squash.Target = 1.0 + 0.10 * [Math]::Sin($wig * 2.0)
`Slop.Motion.ps1:666` $State.Puff.Target = 1.0 + 0.06 * [Math]::Sin($wig)

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1093` $State.FaceExpression = 'ring'
`Slop.Motion.ps1:1094` $State.Wobble.Target = 0.28
`Slop.Motion.ps1:1095` $State.Squash.Target = 0.92

### `/bow` - 1.8s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `crescent` | 0.6 |
| 0.75-end | 99 | `cluster` | 0.5 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:670` $State.FaceExpression = 'cluster'
`Slop.Motion.ps1:672` $State.Squash.Target = 0.68
`Slop.Motion.ps1:673` $State.Lean.Target = 14.0
`Slop.Motion.ps1:674` $State.ShadowScale.Target = 1.18
`Slop.Motion.ps1:676` $State.Squash.Target = 0.74
`Slop.Motion.ps1:677` $State.Lean.Target = 16.0
`Slop.Motion.ps1:678` $State.Puff.Target = 0.98
`Slop.Motion.ps1:680` $State.Squash.Target = 1.0
`Slop.Motion.ps1:681` $State.Lean.Target = 0.0
`Slop.Motion.ps1:682` $State.ShadowScale.Target = 1.0

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1098` $State.FaceExpression = 'cluster'
`Slop.Motion.ps1:1099` $State.Squash.Target = 0.72
`Slop.Motion.ps1:1100` $State.Lean.Target = 10.0
`Slop.Motion.ps1:1101` $State.ShadowScale.Target = 1.10

### `/startle` - 1.6s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `burst` | 2.0 |
| 0.75-end | 99 | `cross` | 1.0 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:687` $State.FaceExpression = 'ring'
`Slop.Motion.ps1:689` $State.Squash.Target = 0.50
`Slop.Motion.ps1:690` $State.Wobble.Target = 0.34
`Slop.Motion.ps1:691` $State.Puff.Target = 1.22
`Slop.Motion.ps1:692` $State.ShadowScale.Target = 1.20
`Slop.Motion.ps1:694` $State.FaceExpression = 'burst'
`Slop.Motion.ps1:695` $State.Wobble.Target = 0.18
`Slop.Motion.ps1:698` $State.Phase = 'anticipate'
`Slop.Motion.ps1:700` $State.Squash.Target = 0.60
`Slop.Motion.ps1:701` $State.ShadowScale.Target = 0.72

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1104` $State.FaceExpression = 'ring'
`Slop.Motion.ps1:1105` $State.Squash.Target = 0.55
`Slop.Motion.ps1:1106` $State.Squash.Value = 0.85
`Slop.Motion.ps1:1107` $State.Wobble.Target = 0.30
`Slop.Motion.ps1:1108` $State.Puff.Target = 1.18

### `/sleepy` - 2.2s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-1.00 | 1 | `breath` | 0.4 |
| 1.00-end | 99 | `crescent` | 0.3 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:707` $State.FaceExpression = 'line'
`Slop.Motion.ps1:708` $State.Lean.Target = 8.0 + 2.0 * [Math]::Sin($t * 1.5)
`Slop.Motion.ps1:709` $State.Squash.Target = 0.84
`Slop.Motion.ps1:710` $State.Puff.Target = 0.95
`Slop.Motion.ps1:711` $State.Wobble.Target = 0.02

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1111` $State.FaceExpression = 'line'
`Slop.Motion.ps1:1112` $State.Squash.Target = 0.86
`Slop.Motion.ps1:1113` $State.Puff.Target = 0.96
`Slop.Motion.ps1:1114` $State.Lean.Target = 6.0

### `/peekaboo` - 1.8s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `cluster` | 0.6 |
| 0.75-1.00 | 1 | `scattered` | 0.8 |
| 1.00-end | 99 | `burst` | 1.4 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:716` $State.FaceExpression = 'cluster'
`Slop.Motion.ps1:717` $State.Lean.Target = -24.0
`Slop.Motion.ps1:718` $State.Squash.Target = 0.86
`Slop.Motion.ps1:719` $State.Puff.Target = 0.96
`Slop.Motion.ps1:721` $State.FaceExpression = 'scattered'
`Slop.Motion.ps1:722` $State.Lean.Target = 0.0
`Slop.Motion.ps1:723` $State.Squash.Target = 0.70
`Slop.Motion.ps1:725` $State.FaceExpression = 'burst'
`Slop.Motion.ps1:726` $State.Lean.Target = 10.0
`Slop.Motion.ps1:727` $State.Squash.Target = 1.12
`Slop.Motion.ps1:728` $State.Puff.Target = 1.14
`Slop.Motion.ps1:729` $State.Wobble.Target = 0.14
`Slop.Motion.ps1:732` $State.Phase = 'anticipate'
`Slop.Motion.ps1:734` $State.Squash.Target = 0.64

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1117` $State.FaceExpression = 'cluster'
`Slop.Motion.ps1:1118` $State.Lean.Target = -20.0
`Slop.Motion.ps1:1119` $State.Squash.Target = 0.88

### `/celebrate` - 2.4s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `burst` | 1.6 |
| 0.75-1.50 | 1.5 | `star` | 1.2 |
| 1.50-end | 99 | `spiro-bloom` | 0.9 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:740` $State.FaceExpression = 'burst'
`Slop.Motion.ps1:741` $State.Lean.Target = 18.0 * [Math]::Sin($beat)
`Slop.Motion.ps1:742` $State.Wobble.Target = 0.24
`Slop.Motion.ps1:743` if ($State.Phase -eq 'idle') { $State.Puff.Target = 1.0 + 0.14 * [Math]::Sin($beat) }
`Slop.Motion.ps1:745` $State.Phase = 'anticipate'
`Slop.Motion.ps1:747` $State.Squash.Target = 0.56
`Slop.Motion.ps1:748` $State.ShadowScale.Target = 0.72

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1123` $State.FaceExpression = 'burst'
`Slop.Motion.ps1:1124` $State.Squash.Target = 0.58
`Slop.Motion.ps1:1125` $State.Puff.Target = 1.20
`Slop.Motion.ps1:1126` $State.Wobble.Target = 0.24

### `/flip` - 1.8s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `line` | 1.2 |
| 0.75-end | 99 | `helix` | 1.0 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:752` $State.FaceExpression = 'spiral'
`Slop.Motion.ps1:753` $State.Lean.Target = 28.0 * [Math]::Sin($State.TrickTime * 18.0)
`Slop.Motion.ps1:754` $State.Wobble.Target = 0.20
`Slop.Motion.ps1:757` $State.Phase = 'anticipate'
`Slop.Motion.ps1:759` $State.Squash.Target = 0.52
`Slop.Motion.ps1:760` $State.ShadowScale.Target = 0.72

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1129` $State.FaceExpression = 'ring'
`Slop.Motion.ps1:1130` $State.Phase = 'anticipate'
`Slop.Motion.ps1:1131` $State.PhaseTime = 0.0
`Slop.Motion.ps1:1132` $State.Squash.Target = 0.55
`Slop.Motion.ps1:1133` $State.ShadowScale.Target = 0.72

### `/stretch` - 1.8s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `helix` | 0.8 |
| 0.75-end | 99 | `pulse` | 0.8 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:765` $State.FaceExpression = 'line'
`Slop.Motion.ps1:766` $State.Squash.Target = if ($t -lt 1.0) { 1.32 } else { 1.0 }
`Slop.Motion.ps1:767` $State.Puff.Target = if ($t -lt 1.0) { 1.14 } else { 1.0 }
`Slop.Motion.ps1:768` $State.Lean.Target = -5.0 * [Math]::Sin($t * 2.0)
`Slop.Motion.ps1:769` $State.ShadowScale.Target = if ($t -lt 1.0) { 0.90 } else { 1.0 }

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1136` $State.FaceExpression = 'line'
`Slop.Motion.ps1:1137` $State.Squash.Target = 1.28
`Slop.Motion.ps1:1138` $State.Puff.Target = 1.10
`Slop.Motion.ps1:1139` $State.Lean.Target = -4.0

### `/squish` - 1.6s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `pulse` | 1.0 |
| 0.75-end | 99 | `cluster` | 0.6 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:773` $State.FaceExpression = 'ring'
`Slop.Motion.ps1:774` $State.Squash.Target = if ($t -lt 1.0) { 0.56 } else { 1.0 }
`Slop.Motion.ps1:775` $State.Wobble.Target = if ($t -lt 0.3) { 0.28 } else { 0.10 }
`Slop.Motion.ps1:776` $State.ShadowScale.Target = if ($t -lt 1.0) { 1.28 } else { 1.0 }
`Slop.Motion.ps1:777` $State.Puff.Target = 0.96

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1142` $State.FaceExpression = 'ring'
`Slop.Motion.ps1:1143` $State.Squash.Target = 0.58
`Slop.Motion.ps1:1144` $State.Wobble.Target = 0.18
`Slop.Motion.ps1:1145` $State.ShadowScale.Target = 1.18

### `/beckon` - 1.6s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `heart` | 0.8 |
| 0.75-end | 99 | `orbit` | 0.9 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:781` $State.FaceExpression = 'ring'
`Slop.Motion.ps1:782` $State.Lean.Target = -18.0 * [Math]::Sin($t * 6.0)
`Slop.Motion.ps1:783` $State.Squash.Target = 1.0 + 0.08 * [Math]::Sin($t * 10.0)
`Slop.Motion.ps1:784` $State.Puff.Target = 1.04

Start state (`Invoke-SlopTrick`):

`Slop.Motion.ps1:1148` $State.FaceExpression = 'ring'
`Slop.Motion.ps1:1149` $State.Lean.Target = -16.0
`Slop.Motion.ps1:1150` $State.Squash.Target = 0.90
`Slop.Motion.ps1:1151` $State.Puff.Target = 1.06

### `/supernova` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `cluster` | 0.8 |
| 0.75-1.30 | 1.3 | `burst` | 2.6 |
| 1.30-end | 99 | `spiro-bloom` | 0.8 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:789` $State.Squash.Target = 0.55
`Slop.Motion.ps1:790` $State.ShadowScale.Target = 0.70
`Slop.Motion.ps1:791` $State.Lean.Target = 0.0
`Slop.Motion.ps1:794` $State.Phase = 'anticipate'
`Slop.Motion.ps1:796` $State.Squash.Target = 1.35
`Slop.Motion.ps1:797` $State.Puff.Target = 1.25
`Slop.Motion.ps1:799` $State.Squash.Target = if ($State.Phase -eq 'airborne') { 1.10 } else { 0.90 }

No start-state branch - it begins from the current pose.

### `/black-hole` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-1.20 | 1.2 | `vortex` | 1.8 |
| 1.20-end | 99 | `burst` | 2.2 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:805` $State.Lean.Target = 14.0
`Slop.Motion.ps1:806` $State.Squash.Target = 0.72
`Slop.Motion.ps1:807` $State.Puff.Target = 0.85
`Slop.Motion.ps1:810` $State.Phase = 'anticipate'
`Slop.Motion.ps1:812` $State.Squash.Target = 1.30
`Slop.Motion.ps1:813` $State.Puff.Target = 1.20
`Slop.Motion.ps1:814` } else { $State.Lean.Target = 0.0 }

No start-state branch - it begins from the current pose.

### `/heartbeat` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.80 | 0.8 | `heart` | 1.0 |
| 0.80-end | 99 | `pulse` | 0.9 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:818` $State.Squash.Target = 1.0 - 0.18 * $beat
`Slop.Motion.ps1:819` $State.Puff.Target = 1.0 + 0.10 * $beat
`Slop.Motion.ps1:820` $State.Lean.Target = 8.0 * $beat

No start-state branch - it begins from the current pose.

### `/saturn` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-1.20 | 1.2 | `orbit` | 1.2 |
| 1.20-end | 99 | `double-ring` | 0.8 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:823` $State.Lean.Target = 20.0 * [Math]::Sin($State.TrickTime * 2.2)
`Slop.Motion.ps1:824` $State.Squash.Target = 1.06
`Slop.Motion.ps1:825` $State.Wobble.Target = 0.10

No start-state branch - it begins from the current pose.

### `/fireworks` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `burst` | 2.2 |
| 0.75-1.40 | 1.4 | `star` | 1.6 |
| 1.40-end | 99 | `burst` | 2.0 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:831` $State.Phase = 'anticipate'
`Slop.Motion.ps1:834` $State.Squash.Target = 1.25
`Slop.Motion.ps1:835` $State.Puff.Target = 1.15
`Slop.Motion.ps1:837` $State.Squash.Target = 1.0
`Slop.Motion.ps1:838` $State.Puff.Target = 1.0

No start-state branch - it begins from the current pose.

### `/jellyfish` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-1.20 | 1.2 | `helix` | 1.0 |
| 1.20-end | 99 | `breath` | 0.5 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:853` if (-not $State.TrickHopFired -and $State.Phase -eq 'idle') { $State.TrickHopFired = $true; $State.Phase = 'anticipate'; $State.PhaseTime = 0.0 }
`Slop.Motion.ps1:854` $State.Puff.Target = 1.05 + 0.15 * [Math]::Sin($t * 4.0)
`Slop.Motion.ps1:855` $State.Squash.Target = 0.95
`Slop.Motion.ps1:856` $State.Lean.Target = 4.0 * [Math]::Sin($t * 3.0)

No start-state branch - it begins from the current pose.

### `/constellation` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.80 | 0.8 | `star` | 0.8 |
| 0.80-1.80 | 1.8 | `figure8` | 1.0 |
| 1.80-end | 99 | `spiro-scan` | 0.6 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:860` $State.Lean.Target = 10.0 * [Math]::Sin($t * 2.4)
`Slop.Motion.ps1:861` $State.Squash.Target = 1.0 + 0.05 * [Math]::Sin($t * 6.0)
`Slop.Motion.ps1:862` $State.Wobble.Target = 0.06

No start-state branch - it begins from the current pose.

### `/tornado` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.80 | 0.8 | `spiral` | 1.6 |
| 0.80-end | 99 | `vortex` | 2.2 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:846` $State.Lean.Target = 24.0 * [Math]::Sin(8.0 * $t + 0.5 * $t * $t)
`Slop.Motion.ps1:847` $State.Wobble.Target = 0.30
`Slop.Motion.ps1:848` $State.Squash.Target = 1.04
`Slop.Motion.ps1:849` if (-not $State.TrickHopFired -and $t -gt 0.15 -and $State.Phase -eq 'idle') { $State.TrickHopFired = $true; $State.Phase = 'anticipate'; $State.PhaseTime = 0.0 }

No start-state branch - it begins from the current pose.

### `/peekaboo-storm` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-1.00 | 1 | `random-walk` | 1.6 |
| 1.00-end | 99 | `burst` | 1.8 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:867` $State.Squash.Target = 0.45
`Slop.Motion.ps1:868` $State.Lean.Target = -12.0
`Slop.Motion.ps1:869` $State.ShadowScale.Target = 0.55
`Slop.Motion.ps1:872` $State.Phase = 'anticipate'
`Slop.Motion.ps1:874` $State.Squash.Target = 1.32
`Slop.Motion.ps1:875` $State.Puff.Target = 1.2
`Slop.Motion.ps1:877` $State.Squash.Target = 1.0
`Slop.Motion.ps1:878` $State.Lean.Target = 0.0
`Slop.Motion.ps1:879` $State.ShadowScale.Target = 1.0

No start-state branch - it begins from the current pose.

### `/meteor-shower` - 5.0s

| Orb phase | Until | Pattern | Speed |
|---|---:|---|---:|
| 0.00-0.75 | 0.75 | `zigzag` | 1.4 |
| 0.75-1.60 | 1.6 | `wave` | 1.6 |
| 1.60-end | 99 | `star` | 1.0 |

Pea knobs (`Update-SlopMotionState`):

`Slop.Motion.ps1:886` if ($State.Phase -eq 'idle') { $State.Squash.Target = 1.0 }
`Slop.Motion.ps1:887` $State.Lean.Target = 12.0 * [Math]::Sin($t * 5.0)
`Slop.Motion.ps1:889` if ($t -ge $d -and $t -lt ($d + 0.18)) { $State.Squash.Target = 0.62 }
`Slop.Motion.ps1:893` $State.Phase = 'anticipate'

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
            'ring' { $a=(6.2831853*$i/$count)+$phaseTime*0.15*$Speed; $nx=0.5+$scatter*[Math]::Cos($a); $ny=0.5+$scatter*0.72*[Math]::Sin($a) }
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
            'spiral' { $a=$i*2.39996323+$phaseTime*0.12*$Speed; $r=$scatter*[Math]::Sqrt(($i+0.5)/$count); $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*[Math]::Sin($a) }
```
### `wave`


Equation:

```powershell
            'wave' { $nx=if($count -gt 1){0.10+0.80*($i/($count-1))}else{0.5}; $ny=0.5+0.22*[Math]::Sin($nx*6.283+$phaseTime*1.2*$Speed)+$driftY*0.3 }
```
### `orbit`


Equation:

```powershell
            'orbit' { $ring=if($i%2-eq 0){0}else{1}; $r=if($ring-eq 0){0.22}else{$scatter}; $dir=if($ring-eq 0){1.0}else{-1.0}; $a=(6.2831853*[Math]::Floor($i/2)/([Math]::Ceiling($count/2.0)))+$phaseTime*0.2*$dir*$Speed; $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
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
            'star' { $a=6.2831853*$i/$count; $r=if($i%2-eq 0){0.40}else{0.20}; $nx=0.5+$r*[Math]::Cos($a+$phaseTime*0.1*$Speed); $ny=0.5+$r*0.85*[Math]::Sin($a+$phaseTime*0.1*$Speed) }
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
            'helix' { $a=6.2831853*$i/$count+$phaseTime*0.2*$Speed; $r=0.30; $nx=0.5+$r*[Math]::Cos($a); $ny=0.15+0.70*($i/[Math]::Max(1.0,$count-1)) }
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
