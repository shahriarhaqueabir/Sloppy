# Animation and motion - every trick and orb pattern

Generated from `src/Slop.Motion.ps1` and `src/Slop.Face.ps1` on 2026-12-11 04:24.

Resolution order in `$script:SlopSendAction` (`src/Slop.ps1`): tricks first (`Resolve-SlopTrickCommand`), then orb patterns (`Resolve-SlopOrbCommand`: one command per pattern plus `/orb <pattern>`). Because tricks win, `/wave` is the trick; the orb is `/orb wave`.

## Tricks

| Command | Duration | Orb phases (pattern: time range, speed) |
|---|---:|---|
| `/jump` | 1.8s | `ring` 0.00-0.45s (speed 0.8) -> `burst` 0.45-end (speed 1.6) |
| `/dance` | 2.4s | `ring` 0.00-0.60s (speed 1.2) -> `burst` 0.60-1.40s (speed 1.8) -> `spiro-bloom` 1.40-end (speed 0.9) |
| `/spin` | 1.8s | `spiral` 0.00-0.70s (speed 1.4) -> `vortex` 0.70-end (speed 1.8) |
| `/wave` | 1.8s | `spiral` 0.00-0.80s (speed 0.8) -> `wave` 0.80-end (speed 1.1) |
| `/nod` | 1.4s | `ring` 0.00-0.60s (speed 1.0) -> `smile` 0.60-end (speed 0.4) |
| `/no` | 1.2s | `cross` 0.00-0.50s (speed 1.0) -> `line` 0.50-end (speed 0.8) |
| `/wiggle` | 1.4s | `zigzag` 0.00-0.50s (speed 1.2) -> `wave` 0.50-end (speed 1.0) |
| `/bow` | 1.8s | `crescent` 0.00-0.70s (speed 0.6) -> `cluster` 0.70-end (speed 0.5) |
| `/startle` | 1.6s | `burst` 0.00-0.40s (speed 2.0) -> `cross` 0.40-end (speed 1.0) |
| `/sleepy` | 2.2s | `breath` 0.00-1.00s (speed 0.4) -> `crescent` 1.00-end (speed 0.3) |
| `/peekaboo` | 1.8s | `cluster` 0.00-0.50s (speed 0.6) -> `scattered` 0.50-1.00s (speed 0.8) -> `burst` 1.00-end (speed 1.4) |
| `/celebrate` | 2.4s | `burst` 0.00-0.60s (speed 1.6) -> `star` 0.60-1.50s (speed 1.2) -> `spiro-bloom` 1.50-end (speed 0.9) |
| `/flip` | 1.8s | `line` 0.00-0.60s (speed 1.2) -> `helix` 0.60-end (speed 1.0) |
| `/stretch` | 1.8s | `helix` 0.00-0.70s (speed 0.8) -> `pulse` 0.70-end (speed 0.8) |
| `/squish` | 1.6s | `pulse` 0.00-0.50s (speed 1.0) -> `cluster` 0.50-end (speed 0.6) |
| `/beckon` | 1.6s | `heart` 0.00-0.60s (speed 0.8) -> `orbit` 0.60-end (speed 0.9) |
| `/supernova` | 5.0s | `cluster` 0.00-0.55s (speed 0.8) -> `burst` 0.55-1.30s (speed 2.6) -> `spiro-bloom` 1.30-end (speed 0.8) |
| `/black-hole` | 5.0s | `vortex` 0.00-1.20s (speed 1.8) -> `burst` 1.20-end (speed 2.2) |
| `/heartbeat` | 5.0s | `heart` 0.00-0.80s (speed 1.0) -> `pulse` 0.80-end (speed 0.9) |
| `/saturn` | 5.0s | `orbit` 0.00-1.20s (speed 1.2) -> `double-ring` 1.20-end (speed 0.8) |
| `/fireworks` | 5.0s | `burst` 0.00-0.70s (speed 2.2) -> `star` 0.70-1.40s (speed 1.6) -> `burst` 1.40-end (speed 2.0) |
| `/jellyfish` | 5.0s | `helix` 0.00-1.20s (speed 1.0) -> `breath` 1.20-end (speed 0.5) |
| `/constellation` | 5.0s | `star` 0.00-0.80s (speed 0.8) -> `figure8` 0.80-1.80s (speed 1.0) -> `spiro-scan` 1.80-end (speed 0.6) |
| `/tornado` | 5.0s | `spiral` 0.00-0.80s (speed 1.6) -> `vortex` 0.80-end (speed 2.2) |
| `/peekaboo-storm` | 5.0s | `random-walk` 0.00-1.00s (speed 1.6) -> `burst` 1.00-end (speed 1.8) |
| `/meteor-shower` | 5.0s | `zigzag` 0.00-0.60s (speed 1.4) -> `wave` 0.60-1.60s (speed 1.6) -> `star` 1.60-end (speed 1.0) |

**Aliases:** /come, /come here -> /beckon · /party, /yay -> /celebrate · /shake -> /no · /yes -> /nod · /sleep -> /sleepy · /scared -> /startle

**Retired:** `/dizzy`, `/excited` (go to the model as chat).

### `/jump` - 1.8s
Orbs: `ring` 0.00-0.45s (speed 0.8) -> `burst` 0.45-end (speed 1.6)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'jump' {
                # The phase machine owns the hop physics; keep the face expressive.
                $State.FaceExpression = if ($State.Phase -eq 'land') { 'burst' } else { 'ring' }
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'jump' {
            $State.Phase = 'anticipate'
            $State.PhaseTime = 0.0
            $State.Squash.Target = 0.52
            $State.Squash.Value = 0.78
            $State.ShadowScale.Target = 0.72
            $State.ShadowAlpha.Target = 0.60
            $State.FaceExpression = 'ring'
            $State.Wobble.Target = 0.10
        }
```

### `/dance` - 2.4s
Orbs: `ring` 0.00-0.60s (speed 1.2) -> `burst` 0.60-1.40s (speed 1.8) -> `spiro-bloom` 1.40-end (speed 0.9)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'dance' {
                $beat = $State.TrickTime * 12.0
                $State.FaceExpression = if ([Math]::Sin($beat * 0.5) -gt 0) { 'ring' } else { 'burst' }
                # Let the hop phase machine own squash/wobble during the actual
                # jump/land so impacts read clearly; own lean/rhythm between hops.
                if ($State.Phase -in @('idle', 'anticipate')) {
                    $State.Lean.Target = 22.0 * [Math]::Sin($beat)
                }
                if ($State.Phase -eq 'idle') {
                    $State.Wobble.Target = 0.18
                    $State.Puff.Target = 1.0 + 0.10 * [Math]::Sin($beat * 1.7)
                }
                # Re-launch a hop when we land so the dance reads as a series of
                # joyful bounces, not a single ambient hop.
                if ($State.TrickTime -gt 0.18 -and $State.Phase -eq 'idle') {
                    $State.Phase = 'anticipate'
                    $State.PhaseTime = 0.0
                    $State.Squash.Target = 0.60
                    $State.ShadowScale.Target = 0.72
                }
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'dance' {
            Set-SlopMotionMood -State $State -Mood 'success'
            $State.FaceExpression = 'ring'
            $State.Squash.Target = 0.62
            $State.Wobble.Target = 0.22
            $State.Lean.Target = 18.0
        }
```

### `/spin` - 1.8s
Orbs: `spiral` 0.00-0.70s (speed 1.4) -> `vortex` 0.70-end (speed 1.8)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'spin' {
                $spin = $State.TrickTime * 14.0
                $State.FaceExpression = 'spiral'
                $State.Lean.Target = 28.0 * [Math]::Sin($spin)
                $State.Wobble.Target = 0.24 * [Math]::Abs([Math]::Cos($spin * 0.5))
                if ($State.Phase -eq 'idle') {
                    $State.Squash.Target = 1.0 + 0.12 * [Math]::Sin($spin * 2.0)
                    $State.Puff.Target = 1.0 + 0.08 * [Math]::Sin($spin)
                }
                # One dramatic pop gives the spin a lift-off moment. If the pet is
                # mid-ambient action when the command arrives, launch once it returns
                # to idle instead of missing a narrow time window.
                if (-not $State.TrickHopFired -and $State.Phase -eq 'idle' -and $State.TrickTime -gt 0.12) {
                    $State.TrickHopFired = $true
                    $State.Phase = 'anticipate'
                    $State.PhaseTime = 0.0
                    $State.Squash.Target = 0.62
                    $State.ShadowScale.Target = 0.72
                }
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'spin' {
            $State.FaceExpression = 'spiral'
            $State.Lean.Target = 28.0
            $State.Wobble.Target = 0.24
            $State.Squash.Target = 1.12
            $State.Puff.Target = 1.10
        }
```

### `/wave` - 1.8s
Orbs: `spiral` 0.00-0.80s (speed 0.8) -> `wave` 0.80-end (speed 1.1)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'wave' {
                $wave = $State.TrickTime * 11.0
                $State.FaceExpression = 'spiral'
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
            $State.FaceExpression = 'line'
            $State.Lean.Target = -24.0
            $State.Wobble.Target = 0.12
            $State.Squash.Target = 1.06
        }
```

### `/nod` - 1.4s
Orbs: `ring` 0.00-0.60s (speed 1.0) -> `smile` 0.60-end (speed 0.4)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'nod' {
                $nod = $State.TrickTime * 10.0
                $State.FaceExpression = 'ring'
                $State.Squash.Target = 1.0 - 0.18 * [Math]::Abs([Math]::Sin($nod))
                $State.Puff.Target = 1.0 + 0.10 * [Math]::Sin($nod)
                $State.Lean.Target = 4.0 * [Math]::Sin($nod * 0.5)
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'nod' {
            $State.FaceExpression = 'ring'
            $State.Squash.Target = 0.82
            $State.Puff.Target = 1.08
        }
```

### `/no` - 1.2s
Orbs: `cross` 0.00-0.50s (speed 1.0) -> `line` 0.50-end (speed 0.8)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'no' {
                $shake = $State.TrickTime * 14.0
                $State.FaceExpression = 'line'
                $State.Lean.Target = 22.0 * [Math]::Sin($shake)
                $State.Wobble.Target = 0.18
                $State.Squash.Target = 1.0 + 0.04 * [Math]::Sin($shake * 2.0)
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'no' {
            $State.FaceExpression = 'line'
            $State.Lean.Target = -18.0
            $State.Wobble.Target = 0.16
        }
```

### `/wiggle` - 1.4s
Orbs: `zigzag` 0.00-0.50s (speed 1.2) -> `wave` 0.50-end (speed 1.0)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'wiggle' {
                $wig = $State.TrickTime * 16.0
                $State.FaceExpression = 'ring'
                $State.Lean.Target = 16.0 * [Math]::Sin($wig)
                $State.Wobble.Target = 0.28
                $State.Squash.Target = 1.0 + 0.10 * [Math]::Sin($wig * 2.0)
                $State.Puff.Target = 1.0 + 0.06 * [Math]::Sin($wig)
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'wiggle' {
            $State.FaceExpression = 'ring'
            $State.Wobble.Target = 0.28
            $State.Squash.Target = 0.92
        }
```

### `/bow` - 1.8s
Orbs: `crescent` 0.00-0.70s (speed 0.6) -> `cluster` 0.70-end (speed 0.5)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'bow' {
                $t = $State.TrickTime
                $State.FaceExpression = 'cluster'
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
            $State.FaceExpression = 'cluster'
            $State.Squash.Target = 0.72
            $State.Lean.Target = 10.0
            $State.ShadowScale.Target = 1.10
        }
```

### `/startle` - 1.6s
Orbs: `burst` 0.00-0.40s (speed 2.0) -> `cross` 0.40-end (speed 1.0)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'startle' {
                $t = $State.TrickTime
                $State.FaceExpression = 'ring'
                if ($t -lt 0.18) {
                    $State.Squash.Target = 0.50
                    $State.Wobble.Target = 0.34
                    $State.Puff.Target = 1.22
                    $State.ShadowScale.Target = 1.20
                } else {
                    $State.FaceExpression = 'burst'
                    $State.Wobble.Target = 0.18
                    if (-not $State.TrickHopFired -and $State.Phase -eq 'idle') {
                        $State.TrickHopFired = $true
                        $State.Phase = 'anticipate'
                        $State.PhaseTime = 0.0
                        $State.Squash.Target = 0.60
                        $State.ShadowScale.Target = 0.72
                    }
                }
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'startle' {
            $State.FaceExpression = 'ring'
            $State.Squash.Target = 0.55
            $State.Squash.Value = 0.85
            $State.Wobble.Target = 0.30
            $State.Puff.Target = 1.18
        }
```

### `/sleepy` - 2.2s
Orbs: `breath` 0.00-1.00s (speed 0.4) -> `crescent` 1.00-end (speed 0.3)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'sleepy' {
                $t = $State.TrickTime
                $State.FaceExpression = 'line'
                $State.Lean.Target = 8.0 + 2.0 * [Math]::Sin($t * 1.5)
                $State.Squash.Target = 0.84
                $State.Puff.Target = 0.95
                $State.Wobble.Target = 0.02
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'sleepy' {
            $State.FaceExpression = 'line'
            $State.Squash.Target = 0.86
            $State.Puff.Target = 0.96
            $State.Lean.Target = 6.0
        }
```

### `/peekaboo` - 1.8s
Orbs: `cluster` 0.00-0.50s (speed 0.6) -> `scattered` 0.50-1.00s (speed 0.8) -> `burst` 1.00-end (speed 1.4)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'peekaboo' {
                $t = $State.TrickTime
                if ($t -lt 0.5) {
                    $State.FaceExpression = 'cluster'
                    $State.Lean.Target = -24.0
                    $State.Squash.Target = 0.86
                    $State.Puff.Target = 0.96
                } elseif ($t -lt 0.8) {
                    $State.FaceExpression = 'scattered'
                    $State.Lean.Target = 0.0
                    $State.Squash.Target = 0.70
                } else {
                    $State.FaceExpression = 'burst'
                    $State.Lean.Target = 10.0
                    $State.Squash.Target = 1.12
                    $State.Puff.Target = 1.14
                    $State.Wobble.Target = 0.14
                    if (-not $State.TrickHopFired -and $State.Phase -eq 'idle') {
                        $State.TrickHopFired = $true
                        $State.Phase = 'anticipate'
                        $State.PhaseTime = 0.0
                        $State.Squash.Target = 0.64
                    }
                }
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'peekaboo' {
            $State.FaceExpression = 'cluster'
            $State.Lean.Target = -20.0
            $State.Squash.Target = 0.88
        }
```

### `/celebrate` - 2.4s
Orbs: `burst` 0.00-0.60s (speed 1.6) -> `star` 0.60-1.50s (speed 1.2) -> `spiro-bloom` 1.50-end (speed 0.9)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'celebrate' {
                $beat = $State.TrickTime * 13.0
                $State.FaceExpression = 'burst'
                $State.Lean.Target = 18.0 * [Math]::Sin($beat)
                $State.Wobble.Target = 0.24
                if ($State.Phase -eq 'idle') { $State.Puff.Target = 1.0 + 0.14 * [Math]::Sin($beat) }
                if ($State.TrickTime -gt 0.15 -and $State.Phase -eq 'idle') {
                    $State.Phase = 'anticipate'
                    $State.PhaseTime = 0.0
                    $State.Squash.Target = 0.56
                    $State.ShadowScale.Target = 0.72
                }
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'celebrate' {
            Set-SlopMotionMood -State $State -Mood 'success'
            $State.FaceExpression = 'burst'
            $State.Squash.Target = 0.58
            $State.Puff.Target = 1.20
            $State.Wobble.Target = 0.24
        }
```

### `/flip` - 1.8s
Orbs: `line` 0.00-0.60s (speed 1.2) -> `helix` 0.60-end (speed 1.0)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'flip' {
                $State.FaceExpression = 'spiral'
                $State.Lean.Target = 28.0 * [Math]::Sin($State.TrickTime * 18.0)
                $State.Wobble.Target = 0.20
                if (-not $State.TrickHopFired -and $State.Phase -eq 'idle' -and $State.TrickTime -gt 0.12) {
                    $State.TrickHopFired = $true
                    $State.Phase = 'anticipate'
                    $State.PhaseTime = 0.0
                    $State.Squash.Target = 0.52
                    $State.ShadowScale.Target = 0.72
                }
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'flip' {
            $State.FaceExpression = 'ring'
            $State.Phase = 'anticipate'
            $State.PhaseTime = 0.0
            $State.Squash.Target = 0.55
            $State.ShadowScale.Target = 0.72
        }
```

### `/stretch` - 1.8s
Orbs: `helix` 0.00-0.70s (speed 0.8) -> `pulse` 0.70-end (speed 0.8)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'stretch' {
                $t = $State.TrickTime
                $State.FaceExpression = 'line'
                $State.Squash.Target = if ($t -lt 1.0) { 1.32 } else { 1.0 }
                $State.Puff.Target = if ($t -lt 1.0) { 1.14 } else { 1.0 }
                $State.Lean.Target = -5.0 * [Math]::Sin($t * 2.0)
                $State.ShadowScale.Target = if ($t -lt 1.0) { 0.90 } else { 1.0 }
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'stretch' {
            $State.FaceExpression = 'line'
            $State.Squash.Target = 1.28
            $State.Puff.Target = 1.10
            $State.Lean.Target = -4.0
        }
```

### `/squish` - 1.6s
Orbs: `pulse` 0.00-0.50s (speed 1.0) -> `cluster` 0.50-end (speed 0.6)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'squish' {
                $t = $State.TrickTime
                $State.FaceExpression = 'ring'
                $State.Squash.Target = if ($t -lt 1.0) { 0.56 } else { 1.0 }
                $State.Wobble.Target = if ($t -lt 0.3) { 0.28 } else { 0.10 }
                $State.ShadowScale.Target = if ($t -lt 1.0) { 1.28 } else { 1.0 }
                $State.Puff.Target = 0.96
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'squish' {
            $State.FaceExpression = 'ring'
            $State.Squash.Target = 0.58
            $State.Wobble.Target = 0.18
            $State.ShadowScale.Target = 1.18
        }
```

### `/beckon` - 1.6s
Orbs: `heart` 0.00-0.60s (speed 0.8) -> `orbit` 0.60-end (speed 0.9)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'beckon' {
                $t = $State.TrickTime
                $State.FaceExpression = 'ring'
                $State.Lean.Target = -18.0 * [Math]::Sin($t * 6.0)
                $State.Squash.Target = 1.0 + 0.08 * [Math]::Sin($t * 10.0)
                $State.Puff.Target = 1.04
            }
```
Start state (`Invoke-SlopTrick`):
```powershell
        'beckon' {
            $State.FaceExpression = 'ring'
            $State.Lean.Target = -16.0
            $State.Squash.Target = 0.90
            $State.Puff.Target = 1.06
        }
```

### `/supernova` - 5.0s
Orbs: `cluster` 0.00-0.55s (speed 0.8) -> `burst` 0.55-1.30s (speed 2.6) -> `spiro-bloom` 1.30-end (speed 0.8)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'supernova' {
                $t = $State.TrickTime
                if ($t -lt 0.55) {
                    $State.Squash.Target = 0.55
                    $State.ShadowScale.Target = 0.70
                    $State.Lean.Target = 0.0
                } elseif (-not $State.TrickHopFired -and $State.Phase -eq 'idle') {
                    $State.TrickHopFired = $true
                    $State.Phase = 'anticipate'
                    $State.PhaseTime = 0.0
                    $State.Squash.Target = 1.35
                    $State.Puff.Target = 1.25
                } else {
                    $State.Squash.Target = if ($State.Phase -eq 'airborne') { 1.10 } else { 0.90 }
                }
            }
```
_No start-state branch: begins from the current pose._

### `/black-hole` - 5.0s
Orbs: `vortex` 0.00-1.20s (speed 1.8) -> `burst` 1.20-end (speed 2.2)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'black-hole' {
                $t = $State.TrickTime
                if ($t -lt 1.2) {
                    $State.Lean.Target = 14.0
                    $State.Squash.Target = 0.72
                    $State.Puff.Target = 0.85
                } elseif (-not $State.TrickHopFired -and $State.Phase -eq 'idle') {
                    $State.TrickHopFired = $true
                    $State.Phase = 'anticipate'
                    $State.PhaseTime = 0.0
                    $State.Squash.Target = 1.30
                    $State.Puff.Target = 1.20
                } else { $State.Lean.Target = 0.0 }
            }
```
_No start-state branch: begins from the current pose._

### `/heartbeat` - 5.0s
Orbs: `heart` 0.00-0.80s (speed 1.0) -> `pulse` 0.80-end (speed 0.9)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'heartbeat' {
                $beat = [Math]::Max(0.0, [Math]::Sin($State.TrickTime * 9.0))
                $State.Squash.Target = 1.0 - 0.18 * $beat
                $State.Puff.Target = 1.0 + 0.10 * $beat
                $State.Lean.Target = 2.0 * $beat
            }
```
_No start-state branch: begins from the current pose._

### `/saturn` - 5.0s
Orbs: `orbit` 0.00-1.20s (speed 1.2) -> `double-ring` 1.20-end (speed 0.8)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'saturn' {
                $State.Lean.Target = 20.0 * [Math]::Sin($State.TrickTime * 2.2)
                $State.Squash.Target = 1.06
                $State.Wobble.Target = 0.10
            }
```
_No start-state branch: begins from the current pose._

### `/fireworks` - 5.0s
Orbs: `burst` 0.00-0.70s (speed 2.2) -> `star` 0.70-1.40s (speed 1.6) -> `burst` 1.40-end (speed 2.0)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'fireworks' {
                $t = $State.TrickTime
                $hopAt = @(0.10, 1.20)
                if ($State.TrickHopCount -lt $hopAt.Count -and $t -ge $hopAt[$State.TrickHopCount] -and $State.Phase -eq 'idle') {
                    $State.Phase = 'anticipate'
                    $State.PhaseTime = 0.0
                    $State.TrickHopCount++
                    $State.Squash.Target = 1.25
                    $State.Puff.Target = 1.15
                }
            }
```
_No start-state branch: begins from the current pose._

### `/jellyfish` - 5.0s
Orbs: `helix` 0.00-1.20s (speed 1.0) -> `breath` 1.20-end (speed 0.5)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'jellyfish' {
                $t = $State.TrickTime
                if (-not $State.TrickHopFired -and $State.Phase -eq 'idle') { $State.TrickHopFired = $true; $State.Phase = 'anticipate'; $State.PhaseTime = 0.0 }
                $State.Puff.Target = 1.05 + 0.15 * [Math]::Sin($t * 4.0)
                $State.Squash.Target = 0.95
                $State.Lean.Target = 4.0 * [Math]::Sin($t * 3.0)
            }
```
_No start-state branch: begins from the current pose._

### `/constellation` - 5.0s
Orbs: `star` 0.00-0.80s (speed 0.8) -> `figure8` 0.80-1.80s (speed 1.0) -> `spiro-scan` 1.80-end (speed 0.6)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'constellation' {
                $t = $State.TrickTime
                $State.Lean.Target = 10.0 * [Math]::Sin($t * 2.4)
                $State.Squash.Target = 1.0 + 0.05 * [Math]::Sin($t * 6.0)
                $State.Wobble.Target = 0.06
            }
```
_No start-state branch: begins from the current pose._

### `/tornado` - 5.0s
Orbs: `spiral` 0.00-0.80s (speed 1.6) -> `vortex` 0.80-end (speed 2.2)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'tornado' {
                $t = $State.TrickTime
                # Keep the chirp under ~2 Hz (13 rad/s): the lean spring
                # (~1.5 Hz) cannot track anything faster, so a higher drive
                # just collapses to a near-static pose.
                $State.Lean.Target = 24.0 * [Math]::Sin(8.0 * $t + 0.5 * $t * $t)
                $State.Wobble.Target = 0.30
                $State.Squash.Target = 1.04
                if (-not $State.TrickHopFired -and $t -gt 0.15 -and $State.Phase -eq 'idle') { $State.TrickHopFired = $true; $State.Phase = 'anticipate'; $State.PhaseTime = 0.0 }
            }
```
_No start-state branch: begins from the current pose._

### `/peekaboo-storm` - 5.0s
Orbs: `random-walk` 0.00-1.00s (speed 1.6) -> `burst` 1.00-end (speed 1.8)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'peekaboo-storm' {
                $t = $State.TrickTime
                if ($t -lt 1.0) {
                    $State.Squash.Target = 0.45
                    $State.Lean.Target = -12.0
                    $State.ShadowScale.Target = 0.55
                } elseif (-not $State.TrickHopFired -and $State.Phase -eq 'idle') {
                    $State.TrickHopFired = $true
                    $State.Phase = 'anticipate'
                    $State.PhaseTime = 0.0
                    $State.Squash.Target = 1.32
                    $State.Puff.Target = 1.2
                }
            }
```
_No start-state branch: begins from the current pose._

### `/meteor-shower` - 5.0s
Orbs: `zigzag` 0.00-0.60s (speed 1.4) -> `wave` 0.60-1.60s (speed 1.6) -> `star` 1.60-end (speed 1.0)

Pea timeline (`Update-SlopMotionState`):
```powershell
            'meteor-shower' {
                $t = $State.TrickTime
                foreach ($d in @(0.25, 1.35)) { if ($t -ge $d -and $t -lt ($d + 0.2)) { $State.Squash.Target = 0.62; $State.Lean.Target = -8.0 } }
                $hopAt = @(0.10, 1.20)
                if ($State.TrickHopCount -lt $hopAt.Count -and $t -ge $hopAt[$State.TrickHopCount] -and $State.Phase -eq 'idle') {
                    $State.Phase = 'anticipate'
                    $State.PhaseTime = 0.0
                    $State.TrickHopCount++
                }
            }
```
_No start-state branch: begins from the current pose._

## Orb patterns

Renderer: `Update-SlopFaceLayer` in `src/Slop.Face.ps1` (32 dots, positions normalized to the face region, blended over ~0.7 s between patterns). `scattered` is the `default` branch.


### `scattered`
```powershell
            default { if (-not $drawOn) { $nx=$d.X+$driftX; $ny=$d.Y+$driftY } }
```

### `ring`
```powershell
            'ring' { $a=(6.2831853*$i/$count)+$phaseTime*0.15*$Speed; $nx=0.5+$scatter*[Math]::Cos($a); $ny=0.5+$scatter*0.72*[Math]::Sin($a) }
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
            'spiral' { $a=$i*2.39996323+$phaseTime*0.12*$Speed; $r=$scatter*[Math]::Sqrt(($i+0.5)/$count); $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*[Math]::Sin($a) }
```

### `wave`
```powershell
            'wave' { $nx=if($count -gt 1){0.10+0.80*($i/($count-1))}else{0.5}; $ny=0.5+0.22*[Math]::Sin($nx*6.283+$phaseTime*1.2*$Speed)+$driftY*0.3 }
```

### `orbit`
```powershell
            'orbit' { $ring=if($i%2-eq 0){0}else{1}; $r=if($ring-eq 0){0.22}else{$scatter}; $dir=if($ring-eq 0){1.0}else{-1.0}; $a=(6.2831853*[Math]::Floor($i/2)/([Math]::Ceiling($count/2.0)))+$phaseTime*0.2*$dir*$Speed; $nx=0.5+$r*[Math]::Cos($a); $ny=0.5+$r*0.85*[Math]::Sin($a) }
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
            'star' { $a=6.2831853*$i/$count; $r=if($i%2-eq 0){0.40}else{0.20}; $nx=0.5+$r*[Math]::Cos($a+$phaseTime*0.1*$Speed); $ny=0.5+$r*0.85*[Math]::Sin($a+$phaseTime*0.1*$Speed) }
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
            'helix' { $a=6.2831853*$i/$count+$phaseTime*0.2*$Speed; $r=0.30; $nx=0.5+$r*[Math]::Cos($a); $ny=0.15+0.70*($i/[Math]::Max(1.0,$count-1)) }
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
Rosette parameters: `spiro-orbit = @{ Ring = 5;  Inner = 2; Offset = 4; Turns = 3; Palette = 'focus' }`

Placement comes from the shared rosette renderer (below).

### `spiro-tight`
Rosette parameters: `spiro-tight = @{ Ring = 9;  Inner = 4; Offset = 6; Turns = 3; Palette = 'thinking' }`

Placement comes from the shared rosette renderer (below).

### `spiro-draw`
Rosette parameters: `spiro-draw = @{ Ring = 8;  Inner = 3; Offset = 6; Turns = 3; Palette = 'focus' }`

Placement comes from the shared rosette renderer (below).

### `spiro-helix`
Rosette parameters: `spiro-helix = @{ Ring = 11; Inner = 5; Offset = 3; Turns = 3; Palette = 'focus' }`

Placement comes from the shared rosette renderer (below).

### `spiro-rose`
Rosette parameters: `spiro-rose = @{ Ring = 8;  Inner = 3; Offset = 7; Turns = 3; Palette = 'accent' }`

Placement comes from the shared rosette renderer (below).

### `spiro-fade`
Rosette parameters: `spiro-fade = @{ Ring = 6;  Inner = 3; Offset = 4; Turns = 3; Palette = 'primary' }`

Placement comes from the shared rosette renderer (below).

### `spiro-shard`
Rosette parameters: `spiro-shard = @{ Ring = 6;  Inner = 4; Offset = 6; Turns = 3; Palette = 'thinking' }`

Placement comes from the shared rosette renderer (below).

### `spiro-bloom`
Rosette parameters: `spiro-bloom = @{ Ring = 10; Inner = 4; Offset = 8; Turns = 3; Palette = 'success' }`

Placement comes from the shared rosette renderer (below).

### `spiro-heavy`
Rosette parameters: `spiro-heavy = @{ Ring = 4;  Inner = 3; Offset = 6; Turns = 2; Palette = 'thinking' }`

Placement comes from the shared rosette renderer (below).

### `spiro-fever`
Rosette parameters: `spiro-fever = @{ Ring = 10; Inner = 3; Offset = 5; Turns = 4; Palette = 'error' }`

Placement comes from the shared rosette renderer (below).

### `spiro-contract`
Rosette parameters: `spiro-contract = @{ Ring = 6;  Inner = 5; Offset = 2; Turns = 3; Palette = 'thinking' }`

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
