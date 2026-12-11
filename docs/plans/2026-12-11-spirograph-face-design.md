# Spirograph face + idle repertoire

**Date:** 2026-12-11
**Status:** approved

Decisions since the draft: the idle cycle is 45 s (breathe 5 s, smile 10 s,
heart 15 s, wave 15 s, then repeat), and the smile is a simple arc of dots.
The `spiro-*` metadata keys are `Ring`, `Inner`, `Offset`, `Turns`, `Palette`
because PowerShell hashtables are case-insensitive and `R`/`r` collide.

## Intent

The orb field around the pea currently shows six patterns for a dozen states, and
nothing at all for system-sense alerts. Make it a small spirograph instrument:
each state gets its own rosette, its own palette and its own rotation speed, and
idle grows a timed repertoire instead of one drifting scatter.

## Goals

- Spirograph geometry for activity states: parametric hypotrochoid rosettes.
- Draw-on pen: dots appear in curve order so the rosette is drawn, not popped.
- Per-state palette and speed (emotion-driven, not just shape-driven).
- Idle sequence: breathe -> smile -> heart -> wave, repeating, reset by any
  non-idle signal.
- Sense alerts (RAM, CPU, disk, logins, listeners) get a face.
- All pattern math stays pure and headlessly testable.

## Non-goals

- No change to the dot count (32) or the 96 px face region in this pass.
  A denser field is a separate decision because `face.count`,
  `face.region.compact` and `tests/slop-face-check.ps1` are a shared contract.
- No WPF changes; the existing Canvas of Ellipses stays.
- Reduced motion keeps freezing the field.

## Approaches considered

| | Approach | Trade | Verdict |
|---|---|---|---|
| A | Remap the existing 24 patterns only | Cheapest, but the shapes are rings/stars/hearts, not spirographs | rejected |
| B | Spirograph family + mapping + draw-on pen | Real rosette geometry, bounded scope, reuses the 0.7 s morph | **chosen** |
| C | Layered multi-curve system, 64 dots | Most art, but touches the token and test contract | deferred |

The user picked B, with "settle nearly still and only breathe" for idle.

## Spirograph geometry

Hypotrochoid in normalised face space, centred at (0.5, 0.5):

```
x = 0.5 + s * ((R - r) * cos(t) + d * cos(((R - r) / r) * t))
y = 0.5 + s * ((R - r) * sin(t) - d * sin(((R - r) / r) * t))
```

- `s` scales the curve into the region (uses the `face.scatter` token).
- `t` for dot `i` = `i / count * 2*pi * turns + phaseTime * speed`,
  `turns = r / gcd(R, r)` capped so the curve does not alias at 32 dots.
- `(R, r, d)` are per-pattern constants, listed below.
- Draw-on: dot `i` is visible only when `i / count <= drawProgress`, where
  `drawProgress` eases from 0 to 1 over ~1.2 s after a pattern starts.

## Pattern table

| Pattern | R | r | d | Notes |
|---|---|---|---|---|
| `spiro-calm` | 7 | 3 | 5 | idle breathe, slow, low amplitude |
| `spiro-orbit` | 5 | 2 | 4 | chat open, attentive |
| `spiro-tight` | 9 | 4 | 6 | thinking, faster rotation |
| `spiro-draw` | 8 | 3 | 6 | working, draw-on pen |
| `spiro-helix` | 11 | 5 | 3 | tool call, mechanical |
| `spiro-rose` | 8 | 3 | 7 | approval, radius pulses |
| `spiro-fade` | 6 | 3 | 4 | stalled, dim and slow |
| `spiro-shard` | 6 | 4 | 6 | warning, amber |
| `spiro-bloom` | 10 | 4 | 8 | success, one-shot then burst |
| `spiro-heavy` | 4 | 3 | 6 | RAM high, slow and dim |
| `spiro-fever` | 10 | 3 | 5 | CPU high, fast and warm |
| `spiro-contract` | 6 | 5 | 2 | disk low, shrinking |
| `spiro-scan` | 12 | 1 | 6 | new listener / connections |
| `smile` | - | - | - | literal arc of dots, idle stage 2 |
| `heart` | - | - | - | existing parametric heart, idle stage 3 |
| `wave` | - | - | - | existing sinusoidal wave, idle stage 4 |

## Trigger mapping

| Signal / event | Pattern | Speed | Palette |
|---|---|---|---|
| idle, stage 1 (breathe) | `spiro-calm` | 0.25 | focus |
| idle, stage 2 | `smile` | 0.2 | focus |
| idle, stage 3 | `heart` | 0.25 | accent |
| idle, stage 4 | `wave` | 0.5 | thinking |
| chat open | `spiro-orbit` | 0.3 | focus |
| thinking | `spiro-tight` | 0.8 | thinking |
| working | `spiro-draw` | 1.0 | focus |
| tool | `spiro-helix` | 1.2 | focus |
| approval | `spiro-rose` | 0.5 | accent |
| stalled | `spiro-fade` | 0.15 | muted |
| warning | `spiro-shard` | 0.6 | warning |
| success | `spiro-bloom` then `burst` | 1.2 | success |
| error / critical | `cross` | 0.8 | error |
| RAM alert | `spiro-heavy` | 0.2 | warning |
| CPU alert | `spiro-fever` | 1.0 | error |
| disk alert | `spiro-contract` | 0.4 | warning |
| failed logins | `cross` | 1.0 | error |
| new listener / connections | `spiro-scan` | 0.6 | focus |
| trick bounce / peek / yawn | `pulse` / `spiro-orbit` / `ring` | as today | as today |

`FaceExpression` keeps owning the trick-driven expressions; the signal switch
only falls back to it for idle, as today.

## Idle sequence

State: `SecondsSinceIdle`, reset to 0 whenever `$sig.Kind -ne 'idle'`, when a
trick fires, or when a bubble/approval appears. Pure helper:

```
Get-SlopIdleFacePattern -Seconds <double> ->
  < 5      'spiro-calm'
  < 15     'smile'
  < 30     'heart'
  < 45     'wave'
  else     restart the cycle at 45 s (breathe again)
```

Cycle: breathe 5 s, smile 10 s, heart 15 s, wave 15 s, repeat (45 s period).

## Palette

Each pattern carries a palette role, mapped through the existing text tokens:
focus (blue), thinking (violet), success (green), warning (amber),
error (red), accent (pink). Dot colours are reassigned on pattern change and
blended by the existing transition fade.

## Where the code goes

- `src/Slop.Face.ps1`: spirograph patterns in the `switch`, the `smile` pattern,
  `Get-SlopIdleFacePattern`, per-pattern palette/speed metadata.
- `src/Slop.ps1` (~line 3145): idle timer, signal-to-pattern mapping, Sense
  alert mapping.
- `src/Slop.Design.ps1`: only if a new palette token is genuinely needed.

## Tests

- `tests/slop-face-check.ps1`: every new pattern places all dots inside the
  region; frozen output is deterministic; draw-on never places a dot past its
  progress; `Get-SlopIdleFacePattern` boundaries at 4.99 / 5 / 14.99 / 15 / 30 / 45.
- `tests/slop-shell-check.ps1`: the signal switch references the new patterns;
  idle timer resets on non-idle.
- Full Pester suite plus `tools/verify-geometry.ps1` stay green.

## Open questions

1. Wave stage duration and the repeat point: I assumed wave 15 s, then the
   cycle restarts at breathe (45 s period). Confirm or correct.
2. `smile` as a simple arc of dots (mouth curve) or a spirograph-like smile
   (two counter-rotating arcs)? I would start with the simple arc.
