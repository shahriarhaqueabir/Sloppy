# Morning review - 2026-12-11

**Status:** three independent model reviews of the animation/trick work are complete. No code has been changed since commit `7f3bf3d`; this document is the aggregate.

**Test state at handoff:** 1452 passed, 0 failed (CI-style Pester run, `slop-opencode-check` excluded). App was running.

**Release state:** `v0.4.0` is published from `b31dc21`. Four commits landed after it (`e20ae06`, `015ac5c`, `94e92a8`, `7f3bf3d`) - the published release does **not** include them. Decision needed: cut `v0.4.1` (recommended) or move the tag.

## Review setup

| Model | Focus |
|---|---|
| glm-5.3-flash | Correctness, edge cases, test quality |
| nemotron-3.5-super-vl | Physics, phase timing, distinctness |
| deepseek-v4.1-flash | Product quality, uniqueness, pacing |

All three read the source and `animationmotion.md`; all were read-only.

## Consolidated findings

Grades are mine after re-checking the evidence, not the reviewers' labels.

| # | Finding | Reported by | My grade | Verdict |
|---|---|---|---|---|
| 1 | `smile` pattern renders as a frown (arc bows up) | deepseek | **Important** | Confirmed by math: middle `ny=0.41` vs ends `0.55`; larger y is lower, so it is an arch. Pre-existing bug, 10 s of every idle cycle. |
| 2 | Orb-phase `Speed` is dead data: `FaceSpeed` written, never read | all three | **Important** | Confirmed: 4 writes, 0 reads. The table implies control the renderer doesn't have. |
| 3 | Trick orb choreography is masked by the signal pattern during streaming | deepseek, glm | **Important** | Confirmed in `Slop.ps1` pattern switch: only `idle`/`default` use `FaceExpression`. A trick mid-stream shows pea motion, no orb story. |
| 4 | The 10 new tricks have no `Invoke-SlopTrick` start state, so a hop can be skipped (invoked mid-`sit`/`wander`) and supernova can end mid-air | nemotron, glm, deepseek | **Important** | Confirmed by reading the start switch. Hop gates require `Phase -eq 'idle'`; ambient actions last up to 3 s. |
| 5 | `fireworks` and `meteor-shower` are the same motion (`hopAt = @(0.10, 1.20)`) | deepseek, nemotron | **Important** | Confirmed - I set both while fixing hop timing. |
| 6 | `animationmotion.md`: alias line garbled; `pattern@N` reads like a timestamp but is the unused Speed, and the real `Until` cuts are absent | deepseek, glm | **Important** (doc trust) | Confirmed. Fix the generator: show `pattern 0.00-0.45s`, fix alias pairs. |
| 7 | 12 of 26 opening orb phases are shorter than the 0.7 s crossfade | deepseek | Minor | Plausible; cheap to raise opening `Until` values to >= 0.75. |
| 8 | Dead tails: 5 s tricks finish their motion in 1.5-2.7 s and coast | nemotron, deepseek | Design | Confirmed by phase table. You asked for 5 s, so the fix is more beats, not shorter duration - or accept. |
| 9 | `tornado` chirp reaches ~7.6 Hz against a ~1.5 Hz spring; visible lean dies to 0.6 deg | deepseek | Minor | Plausible; cap the chirp at ~18 rad/s. |
| 10 | `saturn` vs `constellation` (pea) and `orbit` vs `double-ring` (orbs) are near-duplicates | deepseek | Design | Needs a re-choreography call. |
| 11 | `heartbeat`: `heart` is static while squash pulses; `pulse` (the breathing one) comes after; sine is not a lub-dub; 2 deg lean is sub-readable | deepseek, nemotron | Minor | Confirmed. Make `heart` beat, or swap order. |
| 12 | `/no` ends on `line` (reads neutral), `/constellation` ends on `spiro-scan` (reads radar) | deepseek | Minor | Subjective but reasonable. |
| 13 | `/orb` list is a 38-name comma dump in one bubble | deepseek | Minor | Confirmed. Group by family and note the `/wave` shadow. |
| 14 | `triangle` has a dead assignment (`$nx=0.5` immediately overwritten) | deepseek | Minor | Confirmed one-line bug. |
| 15 | Reduced motion: the reduced branch returns before `PhaseTime += $Dt`, so an ambient phase can persist; trick cancel leaves hop counters stale; `/dance` still announces then cancels | glm | Minor | Confirmed; snap `Phase='idle'` and reset counters, guard the announce. |
| 16 | `/orb` override and tricks mask each other | glm | Minor | Confirmed. Clear the override when a trick starts. |
| 17 | `/ORB nope` bypasses the unknown-orb bubble (case-sensitive guard) | glm | Minor | Confirmed; add `-match ... 'IgnoreCase'`. |
| 18 | Test gaps: orb patterns not pinned to the face catalog; hop count not pinned; no mid-ambient invocation; no `FaceSpeed` read | glm | **Important** (test quality) | Confirmed. The catalog-membership pin is cheap and catches a live-tick crash. |
| 19 | `star` is a 16-point sunburst, not a star | deepseek | Minor | Pre-existing; rename or redraw later. |
| 20 | Authored lean amplitudes exceed what the spring delivers (wave 24 -> 15.9 deg) | deepseek | Minor | Pre-existing tuning issue. |

## Recommended fix order

**P0 - before the next release (mechanical, test-first):**
1. #2 wire `FaceSpeed` into the tick when a trick is active (or delete the field).
2. #3 let a user-invoked trick's pattern outrank non-error/non-approval signals.
3. #4 add start states for the 10 new tricks (`Phase='anticipate'`, seed squash/shadow) and settle the trick-end cleanup.
4. #1 fix `smile` (`$ny = 0.55 - 0.14*sin($a)`) and add a midpoint test.
5. #5 differentiate `fireworks` (staggered hops) from `meteor-shower` (lateral dodge).
6. #6 regenerate `animationmotion.md` with `Until` ranges and correct aliases.
7. #18 pin every `Pattern = '...'` in the orb table to `Get-SlopFacePatternNames`.

**P1 - polish:** #7, #9, #11, #12, #13, #14, #15, #16, #17.

**P2 - design pass needed:** #8 (dead tails), #10 (saturn/constellation, orbit/double-ring), #19, #20.

## What the reviewers could not verify

- Visual legibility - nothing was rendered; judgments about crossfade mush and shape identity are inferred from geometry.
- Live timing races - derived from the fixed 1/120 s step and timer intervals, not measured in the GUI.
- Whether the 0.3 vs 1.8 orb speeds "look right" - a rendering judgment.
- `$script:SlopSendAction` is not headlessly testable and was only statically reviewed.

## Update - user review of `animationmotion.md` (acted on)

**Fixed and verified:**
- `smile` was a frown - fixed to `$ny = 0.55 - 0.14*sin($a)`; regression test added and proven RED against the old formula (mid `80.2` < end `107.4`), GREEN after.
- `triangle` side 0 had a dead `$nx = 0.5` assignment - removed.
- `tornado` chirp capped to about 2 Hz (`8t + 0.5t^2`), so the lean spring can actually track it.
- `animationmotion.md` regenerated: alias pairs fixed, the dead `Speed` column replaced by real `Until` ranges, the switch close and orb hook no longer sit inside `/meteor-shower`, the shared rosette section now shows the real hypotrochoid placement branch, and the ten tricks with no start-state branch say so explicitly.

**Confirmed, still open (in the P0/P1 lists above):** `FaceSpeed` is never read; trick orbs are masked while a signal is active; the ten new tricks have no start states; `fireworks` and `meteor-shower` share a hop schedule; one-shot squash/lean targets are held until the trick ends; `/flip` may hop twice; `/wave` is shadowed by the trick.

**New, unverified-by-me detail - rosette closure:** a hypotrochoid closes only when `Turns * (Ring - Inner) / Inner` is an integer. With the current table, 8 of 13 rosettes do not close (`spiro-orbit` 4.5, `spiro-tight` 3.75, `spiro-helix` 3.6, `spiro-shard` 1.5, `spiro-bloom` 4.5, `spiro-heavy` 0.67, `spiro-fever` 9.33, `spiro-contract` 0.6). This is aesthetic (a gap in the dot ring), not a crash - worth a design look.

## Open decisions for you

1. **Release:** cut `v0.4.1` from current `main` (recommended), or move `v0.4.0`?
2. **P0 pass:** want me to fix P0 items tonight/now, or wait for your review?
3. **Dead tails (#8):** add beats to fill the 5 s, or accept the coast?
