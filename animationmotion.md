# Animation and motion - every trick and orb pattern

Generated from `src/Slop.Motion.ps1` and `src/Slop.Face.ps1` on 2026-12-13 01:10. Regenerate with `pwsh -File tools/gen-animation-motion.ps1`.

Resolution order in `$script:SlopSendAction` (`src/Slop.ps1`): tricks first (`Resolve-SlopTrickCommand`), then orb patterns (`Resolve-SlopOrbCommand`: one command per pattern plus `/orb <pattern>`), then feel states (`Resolve-SlopFeelCommand`). Because tricks win, `/wave` is the trick; the orb is `/orb wave`.

## Tricks

| Command | Duration | Orb phases (pattern: time range, speed) |
|---|---:|---|
| `/jump` | 3.0s | `ring` 0.00-0.75s (speed 0.8) -> `burst` 0.75-end (speed 1.6) |
| `/dance` | 3.0s | `ring` 0.00-0.75s (speed 1.2) -> `burst` 0.75-1.40s (speed 1.8) -> `spiro-bloom` 1.40-end (speed 0.9) |
| `/spin` | 3.0s | `spiral` 0.00-0.75s (speed 1.4) -> `vortex` 0.75-end (speed 1.8) |
| `/wave` | 4.0s | `spiral` 0.00-0.75s (speed 0.8) -> `wave` 0.75-2.80s (speed 0.8) -> `orbit` 2.80-end (speed 0.7) |
| `/nod` | 3.0s | `ring` 0.00-0.90s (speed 1.0) -> `double-ring` 0.90-end (speed 0.7) |
| `/no` | 3.0s | `x` 0.00-end (speed 0.9) |
| `/wiggle` | 5.0s | `zigzag` 0.00-1.20s (speed 1.2) -> `wave` 1.20-3.00s (speed 1.0) -> `zigzag` 3.00-end (speed 1.3) |
| `/bow` | 3.0s | `crescent` 0.00-0.75s (speed 0.6) -> `cluster` 0.75-end (speed 0.5) |
| `/startle` | 3.0s | `burst` 0.00-0.75s (speed 2.0) -> `cross` 0.75-end (speed 1.0) |
| `/sleepy` | 3.0s | `breath` 0.00-1.00s (speed 0.4) -> `crescent` 1.00-end (speed 0.3) |
| `/peekaboo` | 3.0s | `cluster` 0.00-0.75s (speed 0.6) -> `scattered` 0.75-1.00s (speed 0.8) -> `burst` 1.00-end (speed 1.4) |
| `/celebrate` | 3.0s | `burst` 0.00-0.75s (speed 1.6) -> `star` 0.75-1.50s (speed 1.2) -> `spiro-bloom` 1.50-end (speed 0.9) |
| `/flip` | 3.0s | `line` 0.00-0.75s (speed 1.2) -> `helix` 0.75-end (speed 1.0) |
| `/stretch` | 3.0s | `helix` 0.00-0.75s (speed 0.8) -> `pulse` 0.75-end (speed 0.8) |
| `/squish` | 3.0s | `pulse` 0.00-0.75s (speed 1.0) -> `cluster` 0.75-end (speed 0.6) |
| `/beckon` | 3.0s | `heart` 0.00-0.75s (speed 0.8) -> `orbit` 0.75-end (speed 0.9) |
| `/pop` | 3.0s | `cluster` 0.00-0.75s (speed 0.6) -> `pulse` 0.75-0.87s (speed 1.2) -> `burst` 0.87-2.20s (speed 2.4) -> `spiro-bloom` 2.20-end (speed 1.0) |
| `/heartbeat` | 5.0s | `heart` 0.00-0.80s (speed 1.0) -> `pulse` 0.80-end (speed 0.9) |
| `/saturn` | 5.0s | `orbit` 0.00-1.20s (speed 1.2) -> `double-ring` 1.20-end (speed 0.8) |
| `/tornado` | 5.0s | `spiral` 0.00-0.80s (speed 1.6) -> `vortex` 0.80-end (speed 2.2) |
| `/rosette` | 5.0s | `spiro-calm` 0.00-0.90s (speed 0.9) -> `spiro-rose` 0.90-end (speed 0.7) |
| `/lotus` | 5.0s | `spiro-contract` 0.00-0.90s (speed 0.9) -> `spiro-bloom` 0.90-end (speed 0.7) |
| `/weave` | 5.0s | `spiro-draw` 0.00-1.10s (speed 1.3) -> `spiro-helix` 1.10-end (speed 1.0) |
| `/bloom` | 5.0s | `spiro-bloom` 0.00-1.30s (speed 0.7) -> `flower` 1.30-end (speed 0.8) |
| `/comet` | 5.0s | `spiro-shard` 0.00-1.20s (speed 1.8) -> `spiro-scan` 1.20-end (speed 1.2) |
| `/strobe` | 5.0s | `burst` 0.00-0.80s (speed 2.4) -> `star` 0.80-1.60s (speed 1.6) -> `pulse` 1.60-end (speed 1.8) |
| `/cascade` | 5.0s | `vortex` 0.00-1.00s (speed 1.6) -> `double-ring` 1.00-2.60s (speed 1.0) -> `zigzag` 2.60-end (speed 1.4) |

**Aliases:** /come, /come here -> /beckon · /party, /yay -> /celebrate · /shake -> /no · /yes -> /nod · /sleep -> /sleepy · /scared -> /startle

**Retired:** `/dizzy`, `/excited` (go to the model as chat).

### `/jump` - 3.0s
Orbs: `ring` 0.00-0.75s (speed 0.8) -> `burst` 0.75-end (speed 1.6)

_No Sloppy-timeline branch: the hop phase machine owns this trick._
Start state (`Invoke-SlopTrick`):
```powershell
        'jump' {
            $State.TrickPhase = 'anticipate'
            $State.TrickPhaseTime = 0.0
            $State.Squash.Target = 0.52
            $State.Squash.Value = 0.78
            $State.ShadowScale.Target = 0.72
            $State.ShadowAlpha.Target = 0.60
            $State.Wobble.Target = 0.10
        }
```

### `/dance` - 3.0s
Orbs: `ring` 0.00-0.75s (speed 1.2) -> `burst` 0.75-1.40s (speed 1.8) -> `spiro-bloom` 1.40-end (speed 0.9)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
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
```
Start state (`Invoke-SlopTrick`):
```powershell
        'dance' {
            Set-SlopMotionMood -State $State -Mood 'success'
            $State.Squash.Target = 0.62
            $State.Wobble.Target = 0.22
            $State.Lean.Target = 18.0
        }
```

### `/spin` - 3.0s
Orbs: `spiral` 0.00-0.75s (speed 1.4) -> `vortex` 0.75-end (speed 1.8)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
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
```
Start state (`Invoke-SlopTrick`):
```powershell
        'spin' {
            $State.Lean.Target = 28.0
            $State.Wobble.Target = 0.24
            $State.Squash.Target = 1.12
            $State.Puff.Target = 1.10
        }
```

### `/wave` - 4.0s
Orbs: `spiral` 0.00-0.75s (speed 0.8) -> `wave` 0.75-2.80s (speed 0.8) -> `orbit` 2.80-end (speed 0.7)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
            'wave' {
                $wave = $State.TrickTime * 11.0
                # Big side-to-side wave with a little bob.
                $State.Lean.Target = 24.0 * [Math]::Sin($wave)
                $State.Wobble.Target = 0.12
                $State.Squash.Target = 1.0 + 0.06 * [Math]::Sin($wave * 2.0)
                $State.Puff.Target = 1.0 + 0.05 * [Math]::Sin($wave)
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'wave' {
            $State.Lean.Target = -24.0
            $State.Wobble.Target = 0.12
            $State.Squash.Target = 1.06
        }
```

### `/nod` - 3.0s
Orbs: `ring` 0.00-0.90s (speed 1.0) -> `double-ring` 0.90-end (speed 0.7)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
            'nod' {
                # Exaggerated agreement bob: deeper squash, bigger puff.
                $nod = $State.TrickTime * 8.0
                $State.Squash.Target = 1.0 - 0.34 * [Math]::Abs([Math]::Sin($nod))
                $State.Puff.Target = 1.0 + 0.16 * [Math]::Sin($nod)
                $State.Lean.Target = 6.0 * [Math]::Sin($nod * 0.5)
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'nod' {
            $State.Squash.Target = 0.82
            $State.Puff.Target = 1.08
        }
```

### `/no` - 3.0s
Orbs: `x` 0.00-end (speed 0.9)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
            'no' {
                $shake = $State.TrickTime * 14.0
                $State.Lean.Target = 22.0 * [Math]::Sin($shake)
                $State.Wobble.Target = 0.18
                $State.Squash.Target = 1.0 + 0.04 * [Math]::Sin($shake * 2.0)
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'no' {
            $State.Lean.Target = -18.0
            $State.Wobble.Target = 0.16
        }
```

### `/wiggle` - 5.0s
Orbs: `zigzag` 0.00-1.20s (speed 1.2) -> `wave` 1.20-3.00s (speed 1.0) -> `zigzag` 3.00-end (speed 1.3)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
            'wiggle' {
                $wig = $State.TrickTime * 16.0
                $State.Lean.Target = 16.0 * [Math]::Sin($wig)
                $State.Wobble.Target = 0.28
                $State.Squash.Target = 1.0 + 0.10 * [Math]::Sin($wig * 2.0)
                $State.Puff.Target = 1.0 + 0.06 * [Math]::Sin($wig)
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'wiggle' {
            $State.Wobble.Target = 0.28
            $State.Squash.Target = 0.92
        }
```

### `/bow` - 3.0s
Orbs: `crescent` 0.00-0.75s (speed 0.6) -> `cluster` 0.75-end (speed 0.5)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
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
```
Start state (`Invoke-SlopTrick`):
```powershell
        'bow' {
            $State.Squash.Target = 0.72
            $State.Lean.Target = 10.0
            $State.ShadowScale.Target = 1.10
        }
```

### `/startle` - 3.0s
Orbs: `burst` 0.00-0.75s (speed 2.0) -> `cross` 0.75-end (speed 1.0)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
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
```
Start state (`Invoke-SlopTrick`):
```powershell
        'startle' {
            $State.Squash.Target = 0.55
            $State.Squash.Value = 0.85
            $State.Wobble.Target = 0.30
            $State.Puff.Target = 1.18
        }
```

### `/sleepy` - 3.0s
Orbs: `breath` 0.00-1.00s (speed 0.4) -> `crescent` 1.00-end (speed 0.3)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
            'sleepy' {
                $t = $State.TrickTime
                $State.Lean.Target = 8.0 + 2.0 * [Math]::Sin($t * 1.5)
                $State.Squash.Target = 0.84
                $State.Puff.Target = 0.95
                $State.Wobble.Target = 0.02
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'sleepy' {
            $State.Squash.Target = 0.86
            $State.Puff.Target = 0.96
            $State.Lean.Target = 6.0
        }
```

### `/peekaboo` - 3.0s
Orbs: `cluster` 0.00-0.75s (speed 0.6) -> `scattered` 0.75-1.00s (speed 0.8) -> `burst` 1.00-end (speed 1.4)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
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
```
Start state (`Invoke-SlopTrick`):
```powershell
        'peekaboo' {
            $State.Lean.Target = -20.0
            $State.Squash.Target = 0.88
        }
```

### `/celebrate` - 3.0s
Orbs: `burst` 0.00-0.75s (speed 1.6) -> `star` 0.75-1.50s (speed 1.2) -> `spiro-bloom` 1.50-end (speed 0.9)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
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
```
Start state (`Invoke-SlopTrick`):
```powershell
        'celebrate' {
            Set-SlopMotionMood -State $State -Mood 'success'
            $State.Squash.Target = 0.58
            $State.Puff.Target = 1.20
            $State.Wobble.Target = 0.24
        }
```

### `/flip` - 3.0s
Orbs: `line` 0.00-0.75s (speed 1.2) -> `helix` 0.75-end (speed 1.0)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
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
```
Start state (`Invoke-SlopTrick`):
```powershell
        'flip' {
            $State.TrickPhase = 'anticipate'
            $State.TrickPhaseTime = 0.0
            $State.Squash.Target = 0.55
            $State.ShadowScale.Target = 0.72
        }
```

### `/stretch` - 3.0s
Orbs: `helix` 0.00-0.75s (speed 0.8) -> `pulse` 0.75-end (speed 0.8)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
            'stretch' {
                $t = $State.TrickTime
                # A long, visible stretch: tall for two thirds of the trick.
                $State.Squash.Target = if ($t -lt 2.0) { 1.45 } else { 1.0 }
                $State.Puff.Target = if ($t -lt 2.0) { 1.18 } else { 1.0 }
                $State.Lean.Target = -6.0 * [Math]::Sin($t * 1.5)
                $State.ShadowScale.Target = if ($t -lt 2.0) { 0.85 } else { 1.0 }
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'stretch' {
            $State.Squash.Target = 1.28
            $State.Puff.Target = 1.10
            $State.Lean.Target = -4.0
        }
```

### `/squish` - 3.0s
Orbs: `pulse` 0.00-0.75s (speed 1.0) -> `cluster` 0.75-end (speed 0.6)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
            'squish' {
                $t = $State.TrickTime
                # Flatter and wider: 0.40 is the widening floor (ScaleX = 1/Squash).
                $State.Squash.Target = if ($t -lt 2.0) { 0.40 } else { 1.0 }
                $State.Wobble.Target = if ($t -lt 0.4) { 0.30 } else { 0.08 }
                $State.ShadowScale.Target = if ($t -lt 2.0) { 1.50 } else { 1.0 }
                $State.Puff.Target = 0.96
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'squish' {
            $State.Squash.Target = 0.58
            $State.Wobble.Target = 0.18
            $State.ShadowScale.Target = 1.18
        }
```

### `/beckon` - 3.0s
Orbs: `heart` 0.00-0.75s (speed 0.8) -> `orbit` 0.75-end (speed 0.9)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
            'beckon' {
                $t = $State.TrickTime
                $State.Lean.Target = -18.0 * [Math]::Sin($t * 6.0)
                $State.Squash.Target = 1.0 + 0.08 * [Math]::Sin($t * 10.0)
                $State.Puff.Target = 1.04
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'beckon' {
            $State.Lean.Target = -16.0
            $State.Squash.Target = 0.90
            $State.Puff.Target = 1.06
        }
```

### `/pop` - 3.0s
Orbs: `cluster` 0.00-0.75s (speed 0.6) -> `pulse` 0.75-0.87s (speed 1.2) -> `burst` 0.87-2.20s (speed 2.4) -> `spiro-bloom` 2.20-end (speed 1.0)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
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
```
Start state (`Invoke-SlopTrick`):
```powershell
        'pop' {
            $State.Puff.Target = 1.12
            $State.Squash.Target = 1.02
            $State.ShadowScale.Target = 1.06
        }
```

### `/heartbeat` - 5.0s
Orbs: `heart` 0.00-0.80s (speed 1.0) -> `pulse` 0.80-end (speed 0.9)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
            'heartbeat' {
                $beat = [Math]::Max(0.0, [Math]::Sin($State.TrickTime * 9.0))
                $State.Squash.Target = 1.0 - 0.18 * $beat
                $State.Puff.Target = 1.0 + 0.10 * $beat
                $State.Lean.Target = 8.0 * $beat
            }
```
_No start-state branch: begins from the current pose._

### `/saturn` - 5.0s
Orbs: `orbit` 0.00-1.20s (speed 1.2) -> `double-ring` 1.20-end (speed 0.8)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
            'saturn' {
                $State.Lean.Target = 20.0 * [Math]::Sin($State.TrickTime * 2.2)
                $State.Squash.Target = 1.06
                $State.Wobble.Target = 0.10
            }
```
_No start-state branch: begins from the current pose._

### `/tornado` - 5.0s
Orbs: `spiral` 0.00-0.80s (speed 1.6) -> `vortex` 0.80-end (speed 2.2)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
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
```
_No start-state branch: begins from the current pose._

### `/rosette` - 5.0s
Orbs: `spiro-calm` 0.00-0.90s (speed 0.9) -> `spiro-rose` 0.90-end (speed 0.7)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
            'rosette' {
                $t = $State.TrickTime
                $State.Lean.Target = 18.0 * [Math]::Sin(1.9 * $t)
                $State.Squash.Target = 1.03 + 0.03 * [Math]::Sin(3.8 * $t)
                $State.Wobble.Target = 0.08
            }
```
_No start-state branch: begins from the current pose._

### `/lotus` - 5.0s
Orbs: `spiro-contract` 0.00-0.90s (speed 0.9) -> `spiro-bloom` 0.90-end (speed 0.7)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
            'lotus' {
                $t = $State.TrickTime
                $State.Puff.Target = 1.0 + 0.12 * [Math]::Sin(1.6 * $t)
                $State.Squash.Target = 1.02
                $State.Lean.Target = 6.0 * [Math]::Sin(0.9 * $t)
            }
```
_No start-state branch: begins from the current pose._

### `/weave` - 5.0s
Orbs: `spiro-draw` 0.00-1.10s (speed 1.3) -> `spiro-helix` 1.10-end (speed 1.0)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
            'weave' {
                $t = $State.TrickTime
                $State.Lean.Target = 16.0 * [Math]::Sin(2.4 * $t)
                $State.ShadowScale.Target = 1.06
                $State.Squash.Target = 1.05
            }
```
_No start-state branch: begins from the current pose._

### `/bloom` - 5.0s
Orbs: `spiro-bloom` 0.00-1.30s (speed 0.7) -> `flower` 1.30-end (speed 0.8)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
            'bloom' {
                $t = $State.TrickTime
                $State.Puff.Target = 1.0 + 0.18 * [Math]::Sin(1.2 * $t)
                $State.Squash.Target = 1.0 - 0.06 * [Math]::Sin(1.2 * $t)
                $State.ShadowScale.Target = 1.12
            }
```
_No start-state branch: begins from the current pose._

### `/comet` - 5.0s
Orbs: `spiro-shard` 0.00-1.20s (speed 1.8) -> `spiro-scan` 1.20-end (speed 1.2)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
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
```
_No start-state branch: begins from the current pose._

### `/strobe` - 5.0s
Orbs: `burst` 0.00-0.80s (speed 2.4) -> `star` 0.80-1.60s (speed 1.6) -> `pulse` 1.60-end (speed 1.8)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
            'strobe' {
                $t = $State.TrickTime
                $State.Puff.Target = 1.0 + 0.16 * (0.5 + 0.5 * [Math]::Sin(11.0 * $t))
                $State.Lean.Target = 4.0 * [Math]::Sin(7.0 * $t)
                $State.Wobble.Target = 0.20
            }
```
_No start-state branch: begins from the current pose._

### `/cascade` - 5.0s
Orbs: `vortex` 0.00-1.00s (speed 1.6) -> `double-ring` 1.00-2.60s (speed 1.0) -> `zigzag` 2.60-end (speed 1.4)

Sloppy timeline (`Update-SlopTrickState`):
```powershell
            'cascade' {
                $t = $State.TrickTime
                $State.Lean.Target = 20.0 * [Math]::Sin(1.7 * $t)
                $State.Wobble.Target = 0.24
                $State.Squash.Target = 1.06 - 0.10 * [Math]::Sin(3.1 * $t)
            }
```
_No start-state branch: begins from the current pose._

## Orb patterns

Renderer: `Update-SlopFaceLayer` in `src/Slop.Face.ps1` (32 dots, positions normalized to the face region, blended over the active transition profile). `scattered` is the `default` branch.


### `scattered`
```powershell
            default { if (-not $drawOn) { $nx=$d.X+$driftX; $ny=$d.Y+$driftY } }
```

### `ring`
```powershell
            'ring' { $a=(6.2831853*$i/$count)+$phaseTime*$ang*$Speed; $nx=0.5+$scatter*[Math]::Cos($a); $ny=0.5+$scatter*0.72*[Math]::Sin($a) }
```

### `cluster`
```powershell
            'cluster' { $nx=0.5+($d.X-0.5)*0.28+$driftX*0.3; $ny=0.5+($d.Y-0.5)*0.28+$driftY*0.3 }
```

### `line`
```powershell
            'line' { $nx=if($count -gt 1){0.16+0.68*($i/($count-1))}else{0.5}; $ny=0.46+$driftY*0.4 }
```

### `spiral`
```powershell
            'spiral' { $a=$i*2.39996323+$phaseTime*$ang*$Speed; $r=$scatter*[Math]::Sqrt(($i+0.5)/$count); $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*[Math]::Sin($a) }
```

### `wave`
```powershell
            'wave' { $nx=if($count -gt 1){0.10+0.80*($i/($count-1))}else{0.5}; $ny=0.5+0.22*[Math]::Sin($nx*6.283+$phaseTime*1.2*$Speed)+$driftY*0.3 }
```

### `orbit`
```powershell
            'orbit' { $ring=if($i%2-eq 0){0}else{1}; $r=if($ring-eq 0){0.22}else{$scatter}; $dir=if($ring-eq 0){1.0}else{-1.0}; $a=(6.2831853*[Math]::Floor($i/2)/([Math]::Ceiling($count/2.0)))+$phaseTime*$ang*$dir*$Speed; $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
```

### `pulse`
```powershell
            'pulse' { $a=6.2831853*$i/$count; $r=0.18+0.22*(0.5+0.5*[Math]::Sin($phaseTime*2.0*$Speed)); $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
```

### `double-ring`
```powershell
            'double-ring' { $ring=if($i%2-eq 0){0}else{1}; $r=if($ring-eq 0){0.20}else{0.38}; $a=(6.2831853*[Math]::Floor($i/2)/([Math]::Ceiling($count/2.0)))+$phaseTime*0.15*$Speed; $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
```

### `grid`
```powershell
            'grid' { $cols=[Math]::Ceiling([Math]::Sqrt($count)); $row=[Math]::Floor($i/$cols); $col=$i%$cols; $nx=0.15+0.70*($col/[Math]::Max(1.0,$cols-1)); $ny=0.15+0.70*($row/[Math]::Max(1.0,$cols-1)) }
```

### `cross`
```powershell
            'cross' { if($i%2-eq 0){ $nx=0.5; $ny=0.12+0.76*($i/[Math]::Max(1.0,$count-1)) } else { $nx=0.12+0.76*($i/[Math]::Max(1.0,$count-1)); $ny=0.5 } }
```

### `star`
```powershell
            'star' { $a=6.2831853*$i/$count; $r=if($i%2-eq 0){0.40}else{0.20}; $nx=0.5+$r*[Math]::Cos($a+$phaseTime*$ang*$Speed); $ny=0.5+$r*0.85*[Math]::Sin($a+$phaseTime*$ang*$Speed) }
```

### `heart`
```powershell
            'heart' { $a=6.2831853*$i/$count; $hx=16*[Math]::Pow([Math]::Sin($a),3); $hy=13*[Math]::Cos($a)-5*[Math]::Cos(2*$a)-2*[Math]::Cos(3*$a)-[Math]::Cos(4*$a); $nx=0.5+$hx/40.0; $ny=0.5-$hy/40.0 }
```

### `figure8`
```powershell
            'figure8' { $a=6.2831853*$i/$count+$phaseTime*0.15*$Speed; $nx=0.5+0.36*[Math]::Sin($a); $ny=0.5+0.18*[Math]::Sin(2*$a) }
```

### `vortex`
```powershell
            'vortex' { $a=6.2831853*$i/$count+$phaseTime*0.4*$Speed; $r=0.12+0.30*($i/$count); $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
```

### `random-walk`
```powershell
            'random-walk' { $a=($i*137.508)%360; $r=0.15+0.25*(($i*7919)%100/100.0); $nx=0.5+$r*[Math]::Cos($a*0.01745+$phaseTime*0.3*$Speed); $ny=0.5+$r*0.85*[Math]::Sin($a*0.01745+$phaseTime*0.3*$Speed) }
```

### `breath`
```powershell
            'breath' { $a=6.2831853*$i/$count; $r=0.28+0.12*(0.5+0.5*[Math]::Sin($phaseTime*1.2*$Speed)); $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
```

### `zigzag`
```powershell
            'zigzag' { if($count -gt 1){ $nx=0.10+0.80*($i/($count-1)); $ny=0.30+0.40*($i%2) } else { $nx=0.5;$ny=0.5 }; $ny += $driftY*0.3 }
```

### `flower`
```powershell
            'flower' { $a=6.2831853*$i/$count; $r=0.32*(0.6+0.4*[Math]::Cos(6*$a+$phaseTime*0.5*$Speed)); $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
```

### `helix`
```powershell
            'helix' { $pairs=[Math]::Max(1.0,[Math]::Ceiling($count/2.0)); $pair=[Math]::Floor($i/2); $strand=if($i%2-eq 0){0.0}else{[Math]::PI}; $a=6.2831853*$pair/$pairs+$phaseTime*$ang*$Speed+$strand; $r=0.24; $nx=0.5+$r*[Math]::Cos($a); $ny=0.15+0.70*($pair/[Math]::Max(1.0,$pairs-1)) }
```

### `diamond`
```powershell
            'diamond' { $t=($i/$count); $side=[Math]::Floor($t*4); $st=($t*4)-$side; switch($side){ 0{$nx=0.5+0.35*$st;$ny=0.15+0.35*$st} 1{$nx=0.85-0.35*$st;$ny=0.5+0.35*$st} 2{$nx=0.5-0.35*$st;$ny=0.85-0.35*$st} default{$nx=0.15+0.35*$st;$ny=0.5-0.35*$st} } }
```

### `triangle`
```powershell
            'triangle' { $t=($i/$count); $side=[Math]::Floor($t*3); $st=($t*3)-$side; switch($side){ 0{$nx=0.5-0.30*$st;$ny=0.15+0.60*$st} 1{$nx=0.20+0.60*$st;$ny=0.75} default{$nx=0.80-0.30*$st;$ny=0.75-0.60*$st} } }
```

### `crescent`
```powershell
            'crescent' { $a=6.2831853*$i/$count; $r=0.35; $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a); if($nx -gt 0.55){ $nx=0.55-($nx-0.55)*0.6 } }
```

### `burst`
```powershell
            'burst' { $a=6.2831853*$i/$count+$phaseTime*0.05*$Speed; $r=0.10+0.34*(($i%3)/2.0); $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
```

### `smile`
```powershell
            'smile' { $a = [Math]::PI + [Math]::PI * ($i / [Math]::Max(1.0, $count - 1)); $nx = 0.5 + 0.34 * [Math]::Cos($a); $ny = 0.55 - 0.14 * [Math]::Sin($a) }
```

### `spiro-calm`
Rosette parameters: `spiro-calm = @{ Ring = 7;  Inner = 3; Offset = 5; Turns = 3; Palette = 'focus' }`

Placement comes from the shared rosette renderer (below).

### `spiro-orbit`
Rosette parameters: `spiro-orbit = @{ Ring = 5;  Inner = 2; Offset = 4; Turns = 2; Palette = 'focus' }`

Placement comes from the shared rosette renderer (below).

### `spiro-tight`
Rosette parameters: `spiro-tight = @{ Ring = 9;  Inner = 4; Offset = 6; Turns = 4; Palette = 'thinking' }`

Placement comes from the shared rosette renderer (below).

### `spiro-draw`
Rosette parameters: `spiro-draw = @{ Ring = 8;  Inner = 3; Offset = 6; Turns = 3; Palette = 'focus' }`

Placement comes from the shared rosette renderer (below).

### `spiro-helix`
Rosette parameters: `spiro-helix = @{ Ring = 11; Inner = 5; Offset = 3; Turns = 5; Palette = 'focus' }`

Placement comes from the shared rosette renderer (below).

### `spiro-rose`
Rosette parameters: `spiro-rose = @{ Ring = 8;  Inner = 3; Offset = 7; Turns = 3; Palette = 'accent' }`

Placement comes from the shared rosette renderer (below).

### `spiro-fade`
Rosette parameters: `spiro-fade = @{ Ring = 6;  Inner = 3; Offset = 4; Turns = 3; Palette = 'primary' }`

Placement comes from the shared rosette renderer (below).

### `spiro-shard`
Rosette parameters: `spiro-shard = @{ Ring = 6;  Inner = 4; Offset = 6; Turns = 2; Palette = 'thinking' }`

Placement comes from the shared rosette renderer (below).

### `spiro-bloom`
Rosette parameters: `spiro-bloom = @{ Ring = 10; Inner = 4; Offset = 8; Turns = 2; Palette = 'success' }`

Placement comes from the shared rosette renderer (below).

### `spiro-heavy`
Rosette parameters: `spiro-heavy = @{ Ring = 4;  Inner = 3; Offset = 6; Turns = 3; Palette = 'thinking' }`

Placement comes from the shared rosette renderer (below).

### `spiro-fever`
Rosette parameters: `spiro-fever = @{ Ring = 10; Inner = 3; Offset = 5; Turns = 3; Palette = 'error' }`

Placement comes from the shared rosette renderer (below).

### `spiro-contract`
Rosette parameters: `spiro-contract = @{ Ring = 6;  Inner = 5; Offset = 2; Turns = 5; Palette = 'thinking' }`

Placement comes from the shared rosette renderer (below).

### `spiro-scan`
Rosette parameters: `spiro-scan = @{ Ring = 12; Inner = 1; Offset = 6; Turns = 2; Palette = 'focus' }`

Placement comes from the shared rosette renderer (below).

## Shared rosette renderer

Every `spiro-*` pattern uses this placement branch; parameters come from the table above.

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

```powershell
    focus    = @('text.focus', 'text.accent', 'text.primary')
    thinking = @('text.thinking', 'text.focus', 'text.primary')
    success  = @('text.success', 'text.focus', 'text.primary')
    error    = @('text.error', 'text.accent', 'text.primary')
    accent   = @('text.accent', 'text.focus', 'text.primary')
    primary  = @('text.primary', 'text.focus', 'text.accent')
```

Palette tokens resolve through `Get-SlopDesignToken` in `src/Slop.Design.ps1`.
