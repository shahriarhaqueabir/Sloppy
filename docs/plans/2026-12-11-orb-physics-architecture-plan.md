# Orb Physics Architecture Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give the orb field real motion - particle dynamics where they matter, mathematical formations where they don't - so patterns read as physical movement instead of rotating geometry.

**Architecture:** Hybrid, as recommended in review. Formation patterns (`ring`, `heart`, `star`, `grid`, rosettes) keep their closed-form math. Dynamic patterns (`burst`, `vortex`, `random-walk`, `meteor`, `pulse`-adjacent) become per-dot particle simulations integrated at the existing fixed substep, with attraction/repulsion, momentum and settling. Switching between formations uses a configurable spring interpolation instead of one fixed 0.7 s blend. The body, orbs and shadow stay independent channels driven by the same state object.

**Tech Stack:** PowerShell 7.6, WPF, Pester 6.

**Spec:** The animation review of 2026-12-11 (this document records its decisions and numbers).

## Global Constraints

- Keep the 38-name pattern vocabulary; add behaviours, not names.
- Deterministic: same seed + same time sequence = same positions (tests replay).
- No NaN/Infinity ever reaches `Canvas.SetLeft/SetTop` (hard clamp already exists; keep it).
- Dots stay inside the face region for every pattern at 48x48 and 484x330.
- Fixed physics substep (1/120 s) is preserved; no animation may depend on the 33/66/100 ms render cadence.
- Slower character is preserved for `/sleepy`, `/heartbeat`, `/constellation`.
- Spring defaults stay 160/20 until the integrator, mass and damping are examined.
- Rosette closure rule stays: `Turns*(Ring-Inner)/Inner` integer.

## Review Focus

1. A dynamic pattern interrupted mid-flight by another pattern: positions must blend from the live particle state, never snap.
2. Rapid `/orb` changes in the live app: no dot escapes the region, no NaN, no runaway velocity.
3. Trick ending while orbs are still dispersing: body lands while orbs finish independently (separate clocks).
4. Slow-character tricks (`/sleepy`, `/heartbeat`, `/constellation`) must not inherit the new fast multipliers.
5. Determinism across runs: a replay with the same seed produces identical frames.

---

## Phase 0: Ownership audit (done)

The audit compared every trick's `FaceExpression` writes in `Invoke-SlopTrick` and the trick switch against the orb table's first pattern. The orb hook runs last every frame, so **the orb table is the single owner of the face during a trick**; the case/start writes are dead after one frame.

12 mismatches (all dead writes, not bugs): `/wave`, `/no`, `/wiggle`, `/bow`, `/startle`, `/sleepy`, `/peekaboo`, `/flip`, `/stretch`, `/squish`, `/beckon` (case and/or start disagree with the orb table).

- [ ] Delete the dead `FaceExpression` writes from the two switches (keep the orb table authoritative).

## Phase 1: Face foundation

**Files:** `src/Slop.Face.ps1`, `tests/slop-face-check.ps1`

**Interfaces:**
- `Get-SlopFacePatternKind -Pattern [string] -> 'formation'|'dynamic'|'rosette'`
- `Get-SlopFaceTransitionSeconds -Style [string] -> [double]` (`fast` 0.20, `normal` 0.35, `elaborate` 0.55)
- Each `$script:FaceDots[i]` gains `VX`, `VY` (normalized units per second).

- [ ] **Step 1: RED** - tests: every catalog name has a kind; `burst`/`vortex`/`random-walk` are dynamic; `heart`/`ring`/`grid` formation; `spiro-*` rosette; transition profiles return 0.20/0.35/0.55.
- [ ] **Step 2: Implement** the kind table and the profile helper; replace the fixed `0.7` blend with the active profile.
- [ ] **Step 3: GREEN** - face suite passes; existing blend tests updated.

## Phase 2: Particle behaviours

**Files:** `src/Slop.Face.ps1`, `tests/slop-face-check.ps1`

**Interfaces:**
- `Update-SlopFaceParticles -Dots -Mode -Time -Dt -Speed` mutates dot X/Y/VX/VY.
- Modes: `burst` (radial impulse, drag, settle), `vortex` (inward pull + angular acceleration), `random-walk` (per-dot smooth bounded noise).

- [ ] **Step 1: RED** - tests: burst dots start near the centre and end farther out than they started; vortex mean radius decreases over 2 s while mean angular speed increases; random-walk is deterministic per seed and each dot's path differs from its neighbour; every mode stays bounded and finite after 10 s.
- [ ] **Step 2: Implement** one integrator with per-mode force terms; clamp speed; settle with a spring toward the formation target.
- [ ] **Step 3: GREEN** - face suite passes.

## Phase 3: Tuning

**Files:** `src/Slop.Face.ps1`, `src/Slop.Motion.ps1`

Starting points from the review (experimental, per-pattern overrides allowed):

| Parameter | Current | Experiment |
|---|---:|---:|
| Orb blend | 0.70 s | 0.30-0.40 s (profiles) |
| Rosette draw-on | 1.20 s | 0.65-0.85 s |
| Ring angular | 0.15 | 0.55 |
| Spiral angular | 0.12 | 0.35 |
| Orbit angular | 0.20 | 0.45 |
| Vortex angular | 0.40 | 0.70 |
| Star angular | 0.10 | 0.30 |
| Burst angular | 0.05 | 0.25 |
| Helix angular | 0.20 | 0.45 |
| Rosette phase | 0.35 | 0.55 |

- [ ] **Step 1:** Move each multiplier into a per-pattern table with a test that pins the table and asserts `/sleepy`, `/heartbeat`, `/constellation` keep a lower speed.
- [ ] **Step 2:** Shorten draw-on so `/dance` and `/celebrate` rosettes finish before the trick ends (test: final phase duration >= draw-on).

## Phase 4: Signature tricks

**Files:** `src/Slop.Motion.ps1`, `src/Slop.Face.ps1`

- [ ] `/supernova`: compress -> launch -> radial explosion -> expanding rosette -> idle.
- [ ] `/black-hole`: orbit -> radius shrinks -> rotation accelerates -> collapse -> release.
- [ ] `/jellyfish`: contract -> delayed expand -> independent trailing tentacles -> upward drift.
- [ ] `/constellation`: independent travel -> progressive connection -> final rosette draws -> hold -> dissolve.
- [ ] `/tornado`: keep the capped chirp, add radial pull.
- [ ] Each has a motion test: clears, settles, >=2 patterns, and a mode-specific assertion.

## Phase 5: Interruption and recovery

- [ ] Test: start a trick, interrupt at 40% with another, then with `/orb`, then cancel; assert mood/pose/face/phase restore exactly once and no velocity bleeds into idle.
- [ ] Test: consecutive tricks over 60 s leave the spring values bounded.

## Phase 6 (later): Animation Director

Only after Phases 1-5: split the state object into Body / Orbs / Face / Secondary / Shadow / Effects channels with independent clocks. The current single state object is enough for the hybrid; the split is a follow-up, not a prerequisite.

## Self-Review

- Spec coverage: every review section maps to a phase (audit 0, physics 1-2, tuning 3, signatures 4, interruption 5, layered architecture 6).
- Interfaces are consistent between phases (`Get-SlopFacePatternKind`, `Update-SlopFaceParticles`, transition profiles).
- Review Focus lines have tests in Phases 1-5.
- Proportion: numbers are decisions; no full implementation is transcribed.
