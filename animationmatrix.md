# Animation matrix

Every emotion, feeling and state in Sloppy, mapped to the body motion, face animation and duration that carry it.

Source of truth: `src/Slop.Motion.ps1` (moods, feels, idle actions, tricks, springs), `src/Slop.Face.ps1` (orb patterns and transitions), `src/Slop.ps1` (signals, triggers, startup greeting). Detailed per-trick code is in `animationmotion.md`; every tuning knob is in `animationtuning.md`.

## Body amplitude gain

Every body motion is authored as a deviation from its rest pose (1.0 for the scale-like springs, 0 for lean and wobble). The draw call in `Apply-SlopMotion` scales that deviation by `$script:SlopBodyAmplitudeGain` (currently **1.4**), so the whole body reads 40% bolder than the numbers below.

| Property | Behaviour |
|---|---|
| Applies to | Squash, Puff, Wobble, Lean, ShadowScale, ShadowAlpha, idle lateral sway |
| Rest poses | Fixed points: `1.0` stays `1.0`, `0` stays `0` |
| Untouched | Spring stiffness/damping, hold times, durations, hop velocities, orb speeds |
| Scope | Compact Sloppy body. The expanded membrane keeps its own C# physics |

So a `Squash 0.85` target on screen is `0.79`, and a `Lean 20` is `28` degrees. Change the one constant to retune the whole body.

## Duration ladder

| Range | Layer |
|---|---|
| 0.75-1.60 s | Face transitions (1.00 fast / 1.00 normal / 1.60 elaborate) and rosette draw-on (0.75 s) |
| 3.0 s | Ambient idle actions (each) |
| 3.0-5.0 s | Command tricks (3.0 minimum) |
| 3.0-4.0 s | Feel states |
| Continuous | Moods and micro-motion |

## Layer model (state catalog)

| Layer | Count | What it is | Duration |
|---|---:|---|---|
| Semantic state | 12 | One signature per situation, from `src/Slop.States.ps1` | Until the signal or ambient source changes |
| Performance state | 27 | A trick registered for precedence and orb vocabulary; its timeline stays in `Slop.Motion.ps1` | 3.0-5.0 s |
| Feel (play row) | 31 | A playful orb sequence + body behaviour; only plays when the resolved state is `ready` | 3.0-4.0 s |
| Idle action | 9 | Random ambient behaviour inside the `ready` state | 3.0 s |
| Face pattern | 39 | Orb expression (formations, dynamic particles, rosettes) | Until the next pattern |

Two lanes: **attention** (`needs-you`, `problem`, `careful`, `done`) always wins the ball; **ambient** (`listening`, `watching`, `pressure`, `offline`, `stuck`, `busy`, `background`, `ready`) resumes after it. Exactly one signature owns the ball and orbs at a time. A performance outranks ambient life but not an attention signal. `/wave` resolves to the trick, not the orb pattern; the orb is `/orb wave`.

## When and why: trigger flow

Every frame resolves in this order. The first match wins.

1. **Signal arbitration.** Status events compete by priority; the lowest number wins, ties go to the newest event. Non-sticky events expire after their hold. The winner's colour sets the mood (colour `working` maps to mood `thinking`).
2. **Automatic trick.** If the winning colour is `success` and no trick is running, fire `/celebrate` (2.4 s). If it is `error`, fire `/no` (1.2 s). Reduced motion skips this.
3. **Explicit command.** `/trick` starts a trick immediately, `/orb` pins a pattern for 8 s, `/feel` is refused while a trick runs.
4. **State resolution.** `Resolve-SlopState` picks one catalog entry: attention signal, then performance, then ambient hint (Sense, reminders, connectivity, privacy), then ambient signal, then `ready`.
5. **Face pattern.** The state's orb sequence (`Get-SlopStateOrbPattern`), falling back to the idle repertoire for `ready`, then overridden by an active trick's orb phase, then by an `/orb` pin. Error, critical and approval keep their face over trick and pin.
6. **Idle scheduler.** Inside `ready`, when the hop timer expires: roll one ambient action by weight.
7. **Motion tick.** 33 ms while animating (30 fps), 66 ms when settled, 100 ms while the window is large.

### Signals

| Kind | Priority | Hold | Resolves to |
|---|---:|---:|---|
| `approval` | 0 | Sticky | `needs-you` |
| `critical` | 1 | Sticky | `problem` (alarm re-arms every 2.5 s) |
| `success` | 1 | 3.0 s | `done` |
| `error` | 1 | Sticky until acknowledged | `problem` |
| `stalled` | 2 | Sticky | `stuck` |
| `warning` | 3 | 4.0 s | `careful` |
| `thinking` | 4 | Until cleared | `busy` |
| `working` | 4 | Until cleared | `busy` |
| `tool` | 4 | Until cleared | `busy` |
| `cancelled` | 6 | 2.5 s | transition back to `ready` |
| `idle` | 7 | Baseline | `ready` |
| `chat-open` | 7 | Baseline | `ready` (idle repertoire) |

### Held-state cadence

| State | Cadence |
|---|---|
| `approval` | Slow 2.0 rad/s rock; soft pulse every 4 s (squash +0.06, puff +0.08, shadow +0.10) |
| `critical` | Shake pulse re-armed every 2.5 s; face alternates `cross` / `spiro-fever` every 2 s |
| `stalled` | 1.5 rad/s sway; lazy 0.3 s blink every 3 s |
| `warning` | One -8 degree glance in the first 0.5 s, then settle |

### What you see, by scenario

| Scenario | Sequence | Timing |
|---|---|---|
| Normal reply | Send -> `working` signal, thinking sway, `spiro-draw` -> success signal -> success mood pulse + `/celebrate` -> idle sits | Working for the request; success holds 3.0 s; celebrate runs 3.0 s; idle action follows 1-3 s later |
| Failure | Error signal -> error shake, `cross` face, `/no` | Error holds 3.0 s; `/no` runs 3.0 s |
| Warning | Warning signal -> thinking sway, `spiro-shard` | 4.0 s |
| Approval needed | Approval signal -> thinking sway, `spiro-rose` | Until resolved |
| Explicit `/jump` etc. | Trick starts, idle timer parked at 1000 s, face follows orb phases | 1.2-5.0 s by trick |
| `/feel sad` | Orb sequence + body behaviour | 2.0-4.0 s |
| `/orb heart` | Pinned face pattern | 8.0 s, cancelled by a trick |
| Boredom | Weighted idle action | 0.35-3.0 s, next in 1-3 s |
| Startup | Greeting `/wave` | 1.8 s |

## 1. The 12 semantic states

Every entry below is a unique signature: hue family (domain), fill behaviour (urgency/time), orb formation (identity) and body motion. No two states share more than one of those axes, enforced by `Test-SlopStateUniqueness`.

| State | Lane | Says | Hue | Fill | Orbs | Body |
|---|---|---|---|---|---|---|
| `ready` | ambient | "I'm fine." | self | steady | idle repertoire | breath + sway |
| `busy` | ambient | "I'm on it." | work | rising | `spiro-draw` -> `spiro-helix` | sway |
| `background` | ambient | "I'm doing something without you." | work (dim) | sweep | `helix` | calm |
| `stuck` | ambient | "No answer yet." | work (desaturated) | draining | `spiro-fade` | blink |
| `offline` | ambient | "I can't reach anything." | net (drained) | draining | `crescent` | settle |
| `pressure` | ambient | "This machine is straining." | machine | rising (severity floor) | `grid` | wobble |
| `listening` | ambient | "Mic or camera is live." | private | pulse | `ring` | still |
| `watching` | ambient | "I can see screen or clipboard." | private (magenta) | sweep | `diamond` | lean |
| `needs-you` | attention | "Decide for me." | work | pulse (hard) | `spiro-rose` | rock |
| `careful` | attention | "Degraded, still running." | alert (edge) | steady half | `spiro-shard` | glance |
| `problem` | attention | "Something failed." | alert | flicker | `cross` | shake |
| `done` | attention | "It worked." | ok | rising to full | `spiro-bloom` -> `burst` | hop |

Lane ranks: attention `needs-you` 0, `problem` 1, `careful` 2, `done` 3; ambient `listening` 0, `watching` 1, `pressure` 2, `offline` 3, `stuck` 4, `busy` 5, `background` 6, `ready` 7.

The body micro-motion that used to belong to moods still runs underneath: `busy` sways with `Lean 3.5*sin(6.2t)` and `Wobble 0.045*sin(9.1t)`; `problem` shakes with `Lean 7.0*MoodPulse*sin(42t)`; `done` adds `Puff +0.10*MoodPulse`; `ready` breathes `Puff 1.0 + 0.018*sin(2.1t)` and sways `Lean 1.2*sin(0.5t)`.

## 2. Feel states

Demoted to play rows: a feel no longer owns the face when any semantic state is active. `/feel <state>` plays its orb sequence plus one bounded body behaviour only while the resolved state is `ready`. Each orb gets an equal slice: `slice = Duration / orb count`.

### Body behaviours

| Body | Motion |
|---|---|
| `bounce` | Squash `1.0 + 0.06*sin(9t)`; Lean `3.0*sin(4.5t)` |
| `lean` | Lean 8 degrees; Squash 1.04 |
| `still` | Squash 1.0; Lean `1.5*sin(1.5t)` |
| `startle` | Squash 0.60 for 0.15 s, 1.20 until 0.30 s, then 1.00 |
| `tilt` | Lean `8.0*sin(3t)`; Wobble 0.10 |
| `deflate` | Squash 0.92; Lean -3 degrees |
| `tense` | Lean `6.0*sin(12t)`; Squash 0.96 |
| `calm` | Squash `1.0 + 0.03*sin(2t)` |
| `hop` | Fires one hop: anticipate -> airborne -> land |

### Emotional

| State | Orb sequence | Body | Duration |
|---|---|---|---:|
| `happy` | heart, flower, orbit | bounce | 3.0 s |
| `curious` | figure8, orbit, flower | lean | 3.0 s |
| `thinking` | spiral, spiro-tight, orbit | still | 3.0 s |
| `surprised` | burst, cross, ring | startle | 3.0 s |
| `confused` | zigzag, random-walk, cluster | tilt | 3.0 s |
| `sad` | crescent, breath, cluster | deflate | 4.0 s |
| `frustrated` | vortex, zigzag, cross | tense | 3.0 s |
| `sleepy` | breath, crescent, cluster | calm | 4.0 s |
| `excited` | burst, star, spiro-bloom | hop | 3.0 s |

### Cognitive

| State | Orb sequence | Body | Duration |
|---|---|---|---:|
| `listening` | ring, breath | lean | 3.0 s |
| `deep-reasoning` | spiro-tight, pulse | still | 3.0 s |
| `searching` | orbit, figure8 | lean | 3.0 s |
| `processing` | helix, pulse | bounce | 3.0 s |
| `generating` | wave, spiro-scan | lean | 3.0 s |
| `waiting` | breath, cluster | calm | 3.0 s |
| `paused` | cluster | still | 3.0 s |
| `interrupted` | burst, ring | startle | 3.0 s |
| `learning` | flower, spiro-bloom | bounce | 3.0 s |

### System

| State | Orb sequence | Body | Duration |
|---|---|---|---:|
| `ready` | ring, orbit | bounce | 3.0 s |
| `working` | orbit, helix | bounce | 3.0 s |
| `tool-executing` | helix, spiro-draw | lean | 3.0 s |
| `tool-completed` | star, spiro-bloom | bounce | 3.0 s |
| `success` | spiro-bloom, star | hop | 3.0 s |
| `error` | cross, cluster | deflate | 2.5 s |
| `retry` | vortex, ring | tense | 3.0 s |
| `disconnected` | cluster, crescent | deflate | 3.0 s |
| `reconnecting` | spiral, orbit | bounce | 3.0 s |
| `permission-required` | diamond, ring | still | 3.0 s |
| `cancelled` | cluster, breath | deflate | 3.0 s |
| `privacy-mode` | crescent, cluster | calm | 3.0 s |
| `sleeping` | breath, crescent | calm | 4.0 s |

## 3. Ambient idle actions

Rolled when mood is `idle` and the hop timer expires. After any action, the next hop is scheduled 1.0-3.0 s later.

| Action | Chance | Body | Face | Duration |
|---|---:|---|---|---:|
| `anticipate` | 22% | Hop: squash, launch at -165 px/s, gravity 620 | `ring` in flight | 0.12 s anticipate + flight + 0.10 s land |
| `sit` | 14% | Squash 0.85 | `cluster` | 3.0 s |
| `stretch` | 12% | Squash 1.15; Puff 1.08 | `line` | 3.0 s |
| `wander` | 12% | Drifts 30 px left or right | unchanged | 3.0 s |
| `blink` | 14% | Lean 4 degrees | `line` | 3.0 s |
| `tilt` | 10% | Lean `7.0*sin(5t)` | `cluster` | 3.0 s |
| `bounce` | 8% | Squash `1.0 + 0.12*sin(14t)` | `ring` | 3.0 s |
| `peek` | 5% | Lean -5 degrees | `spiral` | 3.0 s |
| `yawn` | 3% | Squash 1.12; Lean -6 degrees | `ring` | 3.0 s |

## 4. Tricks

Performance rows: every trick registers in the performance table for precedence and orb vocabulary, while its timeline stays in `Slop.Motion.ps1`. Pruning the command list is deferred to a later pass. Command performances. Aliases: `/yes` -> `/nod`, `/shake` -> `/no`, `/sleep` -> `/sleepy`, `/scared` -> `/startle`, `/yay`, `/party` -> `/celebrate`, `/come`, `/come here` -> `/beckon`. Retired: `/dizzy`, `/excited` (now chat). Automatic triggers: startup `/wave`, success -> `/celebrate`, error -> `/no`.

### Expressive (3.0 s unless noted)

| Command | Read as | Duration | Hop | Orb phases | Signature motion |
|---|---|---:|---|---|---|
| `/jump` | Joy | 3.0 s | jump (-460) | ring 0.8 -> burst 1.6 | Crouch with a 120 ms hold, launch, 120 ms apex hang, land 0.38 with shadow pop |
| `/dance` | Celebration | 3.0 s | hop (-300) | ring 1.2 -> burst 1.8 -> spiro-bloom 0.9 | Lean `22*sin(12t)`, repeated joyful hops; success mood |
| `/spin` | Dizzy | 3.0 s | hop (-300) | spiral 1.4 -> vortex 1.8 | A real eased 360-degree turn (wind-up, blur, slow stop) with one lift-off hop |
| `/wave` | Greeting | 4.0 s | none | spiral 0.8 -> wave 0.8 (to 2.8 s) -> orbit 0.7 | Lean `24*sin(11t)`, squash bob |
| `/nod` | Agreement | 3.0 s | none | ring 1.0 -> double-ring 0.7 | Exaggerated bob: squash `1 - 0.34*abs(sin(8t))`, puff 0.16 |
| `/no` | Refusal | 3.0 s | none | x 0.9 (whole trick) | Lean `22*sin(14t)` head shake; orbs form an X |
| `/wiggle` | Playful | 5.0 s | none | zigzag 1.2 -> wave 1.0 -> zigzag 1.3 | Lean `16*sin(16t)`, wobble 0.28 |
| `/bow` | Respect | 3.0 s | none | crescent 0.6 -> cluster 0.5 | Squash 0.68, lean 14 degrees, hold, recover |
| `/startle` | Fear | 3.0 s | hop (-300) | burst 2.0 -> cross 1.0 | Squash 0.50, wobble 0.34, puff 1.22, then a hop |
| `/sleepy` | Sleepiness | 3.0 s | none | breath 0.4 -> crescent 0.3 | Lean `8 + 2*sin(1.5t)`, squash 0.84 |
| `/peekaboo` | Surprise | 3.0 s | hop (-300) | cluster 0.6 -> scattered 0.8 -> burst 1.4 | Hide at lean -24, scattered face, reveal squash 1.12 + hop |
| `/celebrate` | Triumph | 3.0 s | hop (-300) | burst 1.6 -> star 1.2 -> spiro-bloom 0.9 | Lean `18*sin(13t)`, repeated hops; success mood |
| `/flip` | Excitement | 3.0 s | jump (-460) | line 1.2 -> helix 1.0 | Lean `28*sin(18t)` plus a full jump |
| `/stretch` | Relief | 3.0 s | none | helix 0.8 -> pulse 0.8 | Squash 1.45 held 2.0 s, puff 1.18, shadow 0.85 |
| `/squish` | Compression | 3.0 s | none | pulse 1.0 -> cluster 0.6 | Squash 0.40 (widening floor) held 2.0 s, shadow 1.50 |
| `/beckon` | Invitation | 3.0 s | none | heart 0.8 -> orbit 0.9 | Lean `-18*sin(6t)`, squash `1 + 0.08*sin(10t)` |
| `/pop` | Inflate and burst | 3.0 s | none | cluster 0.6 -> pulse 1.2 -> burst 2.4 -> spiro-bloom 1.0 | Inflates fast to Puff 2.5 by 0.75 s, holds tight 120 ms, vanishes (snap to 0) with shadow 1.90 and wobble 0.70, then refills from a dot to base |

### Spectacle (5.0 s)

| Command | Read as | Hop | Orb phases | Signature motion |
|---|---|---|---|---|
| `/heartbeat` | Affection | none | heart 1.0 -> pulse 0.9 | `beat = max(0, sin(9t))`; squash `-0.18*beat`, puff `+0.10*beat`, lean `8*beat` |
| `/saturn` | Orbit | none | orbit 1.2 -> double-ring 0.8 | Lean `20*sin(2.2t)`, squash 1.06 |
| `/tornado` | Chaos | hop (-300) | spiral 1.6 -> vortex 2.2 | Chirped lean `24*sin(8t + 0.5t^2)`, wobble 0.30 |
| `/rosette` | Grace | none | spiro-calm 0.9 -> spiro-rose 0.7 | Sway `18*sin(1.9t)`, squash `1.03 + 0.03*sin(3.8t)`, wobble 0.08 |
| `/lotus` | Calm unfolding | none | spiro-contract 0.9 -> spiro-bloom 0.7 | Petal breath `1 + 0.12*sin(1.6t)` on Puff, lean `6*sin(0.9t)` |
| `/weave` | Craft | none | spiro-draw 1.3 -> spiro-helix 1.0 | Sway `16*sin(2.4t)`, shadow 1.06, squash 1.05 |
| `/bloom` | Warmth | none | spiro-bloom 0.7 -> flower 0.8 | Swell `1 + 0.18*sin(1.2t)` on Puff with counter-squash, shadow 1.12 |
| `/comet` | Flight | hop (-300), fired once at 1.2 s | spiro-shard 1.8 -> spiro-scan 1.2 | Sway `22*sin(2.0t)`, wobble 0.12, one late launch |
| `/strobe` | Electricity | none | burst 2.4 -> star 1.6 -> pulse 1.8 | Puff flicker `1 + 0.16*(0.5 + 0.5*sin(11t))`, lean `4*sin(7t)`, wobble 0.20 |
| `/cascade` | Descent | none | vortex 1.6 -> double-ring 1.0 -> zigzag 1.4 | Sway `20*sin(1.7t)`, wobble 0.24, squash `1.06 - 0.10*sin(3.1t)` |

## 5. Face and orb vocabulary

39 patterns: 26 non-rosette patterns (formations plus dynamic particles) and 13 rosettes.

| Kind | Patterns | Motion character | Transition |
|---|---|---|---|
| Formation | ring, cluster, line, spiral, wave, orbit, pulse, double-ring, grid, cross, x, star, heart, figure8, breath, zigzag, flower, helix (double), diamond, triangle, crescent, smile, scattered | Closed-form placement; the whole shape sways like a pendulum (`0.12*sin(0.7t)` rad) and each dot orbits its slot (`0.020` jitter) | 0.35 s |
| Dynamic | burst, vortex, random-walk | Per-dot particle physics driven by seeded phase/frequency | 0.20 s |
| Rosette | spiro-calm, spiro-orbit, spiro-tight, spiro-draw, spiro-helix, spiro-rose, spiro-fade, spiro-shard, spiro-bloom, spiro-heavy, spiro-fever, spiro-contract, spiro-scan | Hypotrochoid drawn on in curve order over 0.75 s; palette per rosette role | 1.60 s |

Default pattern speeds: slow `spiro-fade 0.15`, `smile 0.2`, `spiro-heavy 0.2`, `spiro-calm 0.25`, `heart 0.25`; baseline `0.3` for everything else; `spiro-contract 0.4`, `spiral 0.5`, `wave 0.5`, `spiro-rose 0.5`, `spiro-shard 0.6`, `spiro-scan 0.6`, `spiro-tight 0.8`, `cross 0.8`, `ring 1.0`, `line 1.0`, `spiro-fever 1.0`, `spiro-bloom 1.2`, `spiro-draw 1.5`, `spiro-helix 1.5`.

Angular multipliers (calmer rotation): `ring 0.55`, `spiral 0.35`, `orbit 0.45`, `star 0.30`, `helix 0.45`; all other patterns 1.0.

Idle face repertoire, looping every 60 s with each pattern held for 10 s: `spiro-calm` 0-10 s, `flower` 10-20 s, `spiro-rose` 20-30 s, `spiro-bloom` 30-40 s, `double-ring` 40-50 s, `spiro-scan` 50-60 s.

## 6. Physics constants

Body springs are deliberately underdamped so motion carries inertia (overshoot, then settle).

| Channel | Spring (stiffness / damping) |
|---|---|
| Squash | 150 / 12 |
| Lean | 90 / 9.5 |
| Puff | 120 / 11 |
| Wobble | 210 / 12 |
| ShadowScale | 160 / 12.5 |
| ShadowAlpha | 140 / 12 |
| FrameScale | 190 / 19 |
| FrameAlpha | 260 / 28 |
| Open | 150 / 19 |
| OpenPulse | 200 / 16 |
| MoodPulse | 170 / 13 |
| Shape weights | 110 / 17 |

Safety rail: Puff targets are clamped to 0.0-2.5 and ShadowScale targets to 0.0-4.0 before spring integration, so a runaway animation can never blow up the renderer.

Hop physics: gravity 620 px/s^2; launch velocity -460 (jump class), -300 (hop class), -165 (ambient); anticipate 0.12 s (0.14 s for hop tricks, plus a 120 ms crouch hold on `/jump`); a `/jump` also hangs 120 ms at the apex; land 0.10 s (0.18 s for hop tricks); physics substep 1/120 s.

Reduced motion: springs snap to target, any trick, feel or ambient action is ended, and the face is frozen.
