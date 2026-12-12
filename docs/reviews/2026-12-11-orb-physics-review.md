# Review handoff - orb physics Phases 1-3 and `/feel`

**Status:** uncommitted work in the working tree, left for review. Nothing pushed.

**Test evidence:** full Pester suite 1777 passed, 0 failed (CI-style run, `slop-opencode-check` excluded).

## What to review

| File | Change |
|---|---|
| `src/Slop.Face.ps1` | Pattern kinds (`formation`/`dynamic`/`rosette`), transition profiles (fast 0.20 s / normal 0.35 s / elaborate 0.55 s), per-dot particle state, `Update-SlopFaceParticles` (burst, vortex, random-walk), angular multiplier table, draw-on 1.2 s -> 0.75 s, `smile` geometry fix, `triangle` dead assignment |
| `src/Slop.Motion.ps1` | `$script:SlopFeelCatalog` (31 states) + `Resolve-SlopFeelCommand` + the feel tick block, slow-character orb scale for sleepy/heartbeat/constellation |
| `src/Slop.ps1` | `/feel <state>` and `/feels` in the send action; orb command earlier |
| `tests/slop-face-check.ps1` | Particle physics, transition profiles, angular table, draw-on budget, feel catalog validity |
| `tests/slop-motion-check.ps1` | Feel playback, slow-character scale, hop episodes, mid-ambient invocation |
| `tests/slop-motion-cadence-check.ps1` | Determinism fix (parked idle scheduler) |
| `.tours/architect-slop-architecture.tour` | Anchor refresh only |
| `docs/plans/2026-12-11-orb-physics-architecture-plan.md` | The plan these phases implement (untracked) |

## How to test

The app is running with this code (relaunch `run.cmd` if it has been closed).

- `/orbs` then `/burst`, `/vortex`, `/random-walk` - the three particle behaviours.
- `/feels` then `/feel happy`, `/feel thinking`, `/feel error` - orb sequence plus body behaviour, then it clears.
- A short pattern switch (e.g. `/ring` then `/heart`) blends visibly faster/slower per the profiles.

## Known limitations

- `animationmotion.md` and `animationtuning.md` are stale relative to this batch; regenerate before committing (`pwsh -File tools/gen-animation-tuning.ps1` covers the tuning doc).
- Plan Phases 4-6 are not done: signature trick redesigns, interruption/recovery tests, Animation Director split.
- The 31-state feel catalog is validated mechanically, but whether each state *reads* as its name is a human judgment - that is the main thing to review by eye.
- `docs.lnk` in the repo root is a stray untracked shortcut, not mine.
