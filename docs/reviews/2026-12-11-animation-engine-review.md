# Animation engine review + diversity task list

**Date:** 2026-12-11. **Test state:** 1777 passed, 0 failed (CI-style suite, `slop-opencode-check` excluded). Nothing here is implemented yet.

---

# Part 1 - Diversity task list

The point is not to add more animations, it is to make the existing ones stop reading as the same animation. Ordered by visible payoff per effort.

## Tricks

| # | Pair | Why it reads the same | Concrete fix | Effort |
|---|---|---|---|---|
| D1 | `/saturn` / `/constellation` | Both are a no-hop sinusoidal lean over 5 s; only orbs differ | Saturn: one tilt, then a slow 180° drift. Constellation: 4-5 discrete holds (snap lean to a star position, hold, snap to the next) | S |
| D2 | `/spin` / `/tornado` | Both run `spiral -> vortex` with a spinning lean | Tornado: asymmetric chirp + radial pull (orb vortex is now particle-driven); spin keeps a symmetric spin and ends on `ring` | S |
| D3 | `/dance` / `/celebrate` | Same hop class, same `burst -> spiro-bloom` ending | Dance ends `orbit`; celebrate ends `star`. Give celebrate one extra staggered hop | S |
| D4 | `/supernova` | Ends on `spiro-bloom`, shared with dance/celebrate | End on a slow `scattered` drift-down after the burst; reserve `spiro-bloom` for success-ish tricks | S |
| D5 | `/jump` / `/flip` | Same jump class, flip only adds wobble | Flip: full lean sweep -180 -> +180 during the hop (readable as a flip) | M |
| D6 | `/heartbeat` | Squash sine, static `heart` orb, then `pulse` | Sync the heart orb's radius to the beat and make the beat a lub-dub (two thumps) | S |

## Orb patterns

| # | Pair | Why it reads the same | Concrete fix | Effort |
|---|---|---|---|---|
| D7 | `pulse` / `breath` | Same `r = base + amp*sin(wt)` formula | Pulse: per-dot phase offsets (`+ i*0.4`) so dots ripple; breath stays uniform and slow | S |
| D8 | `ring` / `double-ring` / `orbit` | All dots on concentric ellipses | Ring: travelling gap (one dot slot empty, gap advances). Double-ring: counter-rotate the two rings. Orbit already counter-rotates - leave it | S |
| D9 | `wave` / `zigzag` / `helix` | Line with a vertical modulation | Give each a different envelope: wave sine, zigzag triangle (square-ish), helix circular | S |

## Rosettes

| # | Issue | Fix |
|---|---|---|
| D10 | `spiro-draw` and `spiro-rose` share a petal ratio (5/3) | Change rose to `Ring=7; Inner=3` (ratio 4/3) and re-check closure |
| D11 | `spiro-orbit` and `spiro-bloom` share a petal ratio (3/2) | Change bloom to `Ring=12; Inner=3` (ratio 3) |
| D12 | Several palettes repeat (`thinking` used by 4) | Assign distinct palette roles, keeping `success` for bloom and `error` for fever |

**Acceptance for every entry:** a test that pins the distinguishing property (e.g. saturn and constellation must differ in lean-shape sample count, pulse must have per-dot phase variance, rosette petal ratios must be unique).

---

# Part 2 - Animation engine review

## How it is put together today

```text
DispatcherTimer 33/66/100 ms
  -> accumulator, fixed 1/120 s substep
     -> Update-SlopMotionState  (one function, ~700 lines)
          idle scheduler (random) | phase machine (ambient + hop) |
          trick block | feel block | face hook | springs Step
     -> Apply-SlopMotion       (WPF transforms, shadows, membrane)
     -> face tick             (signal -> pattern -> Update-SlopFaceLayer)
```

Three clocks coexist: the render timer, the fixed physics substep, and wall-clock time used by the face formulas. They are not synchronized, which is mostly fine but is the source of several issues below.

## Findings

**E1 - Important - `Update-SlopMotionState` is a god-function.**
`src/Slop.Motion.ps1` (roughly lines 406-990) owns idle scheduling, the ambient/hop phase machine, 26 trick timelines, 31 feel states, orb-phase selection and spring integration. The layering proposed in the review (Body / Orbs / Face / Secondary / Shadow / Effects) does not exist; every channel sets targets in the same function. Consequence: each new feature increases the chance of cross-talk (the trick-vs-idle phase conflict already bit us). Fix: extract the trick block and the feel block into `Update-SlopTrickState` / `Update-SlopFeelState` called from the same function, then split channels.

**E2 - Important - the phase machine is shared by idle life and trick hops.**
Ambient actions (`sit` 1.8 s, `wander` 3.0 s) and hop phases are the same state. A trick invoked mid-ambient action could lose its hop; we patched it by completing the ambient action in `Invoke-SlopTrick`, but the coupling remains. Fix: give tricks their own hop timeline (a `TrickPhase` field) instead of borrowing `Phase`.

**E3 - Important - `FaceExpression` ownership is ambiguous and has dead writers.**
The audit found 12 tricks whose `FaceExpression` writes are immediately overwritten by the orb hook. Idle, tricks, feel and the shell's signal switch all write the same field. Fix: one owner per context - the orb table owns it during tricks, the feel table during feels, the idle sequence when idle - and delete the other writers.

**E4 - Important - nondeterminism from `Get-Random` in idle scheduling.**
`NextHopIn` uses `Get-Random`, which made `slop-motion-cadence-check` flaky (fixed by parking the scheduler in the test, root cause untouched). Fix: a seeded RNG per motion state (deterministic in tests, random in the app).

**E5 - Medium - `SlopSpring` lacks mass, velocity limits and dt guards.**
`SlopSpring.Step` (`src/Slop.Motion.ps1:18-23`) is semi-implicit Euler with no mass parameter, no velocity clamp and no `dt <= 0` guard. It is stable at the fixed 1/120 substep for the stiffness values in use (160 default, 220-240 for bubbles), but a large target jump can overshoot far and the "stiffness" conflates mass and spring constant. Fix: add a mass field (default 1) and clamp `dt` inside `Step`.

**E6 - Medium - no frame-budget measurement.**
32 dot positions + ~10 springs + WPF property writes every 33 ms is probably fine, but nothing measures it. Fix: a debug counter of tick duration in the Under the hood panel.

**E7 - Medium - face formulas are inline magic numbers.**
`Update-SlopFaceLayer` (`src/Slop.Face.ps1`) is a single switch of one-line formulas with no per-pattern parameter object. The generated tuning doc helps, but tweaking still means editing code. Fix: a `$script:SlopFaceParams` table per pattern (amplitude, frequency, phase) consumed by the formulas.

**E8 - Minor - mood provenance is inferred from the value.**
`$trickOwnMood = if ($State.Trick -in @('dance','celebrate')) { 'success' }` infers ownership from `Mood -eq 'success'`; an external success during a trick is indistinguishable. Fix: record `TrickOwnMood` when the trick sets it.

**E9 - Minor - reduced-motion path duplicates the cancel logic.**
The reduced branch re-implements trick cancellation (mood restore, snap, face reset). Fix: one `Stop-SlopTrick -State -Reason reduced` helper used by completion, replacement and reduced motion.

**E10 - Minor - the face blend and particle step run on the render tick, not the fixed substep.**
The body is framerate-independent; orbs are not (their `dt` is the render delta). At 66 ms idle the particles integrate in bigger steps than during a trick. Fix: drive `Update-SlopFaceParticles` from the accumulator too, or document the difference.

## What is solid

- The fixed 1/120 substep for body physics, the accumulator cap (0.25 s) and the token-aware reads are good foundations.
- Spring-based channels give free easing/overshoot and are cheap to tune.
- The generation guard, trick replacement mood restore and settle assertions are well tested.
- The orb layer is deterministic per seed and now has real particle behaviour with boundedness tests.

## Recommended order

1. E4 (seeded RNG) - unblocks reliable tests for everything else.
2. D1-D3 + D7-D9 (cheap diversity wins) with their pinning tests.
3. E1/E2/E3 (extract trick/feel blocks, single face owner) - the refactor that makes Phases 4-6 possible.
4. E5-E10 as the engine settles.
