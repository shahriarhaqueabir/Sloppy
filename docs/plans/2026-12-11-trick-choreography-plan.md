# Trick Choreography Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ten new multi-phase tricks that choreograph the pea *and* the 32-dot orb field, so tricks stop feeling like one bounce with variations.

**Architecture:** Keep the existing trick machine (`Invoke-SlopTrick` starts it, the switch in `Update-SlopMotionState` animates it, `$trickDuration` ends it, `$State.FaceExpression` drives the orbs). Add a pure, table-driven `Get-SlopTrickFacePattern -Trick -T` so orb choreography is unit-testable, and implement each pea timeline as a new case in the trick switch. No new face patterns: the existing ~25 (burst, star, heart, orbit, helix, breath, figure8, wave, vortex, spiral, random-walk, spiro-*) are enough.

**Tech Stack:** PowerShell 7.6, WPF, Pester 6.

**Spec:** This plan implements the ten tricks approved in conversation (`/supernova`, `/black-hole`, `/heartbeat`, `/saturn`, `/fireworks`, `/jellyfish`, `/constellation`, `/tornado`, `/peekaboo-storm`, `/meteor-shower`). `docs/architecture.md` describes the signal-to-face mapping.

## Global Constraints

- `$State.FaceExpression` must only ever hold a pattern listed in `Update-SlopFaceLayer`'s `ValidateSet` (`src/Slop.Face.ps1`), or the UI tick throws.
- Every trick restores the pre-trick mood and the resting face (`scattered`); the existing mood-restoration contract in `slop-motion-check.ps1` must stay green.
- Reduced motion (`Frozen`) cancels a trick instead of freezing it.
- Trick durations stay between 1.0 s and 3.0 s.
- No new face patterns and no changes to `Slop.Face.ps1` geometry.
- Identity-pack prompt budget: `agent/SLOPPY.md` must keep the resolved pack under 8 000 characters (the overlay is truncated otherwise; `slop-agent-pack-check` catches it).
- Read-only: tricks animate the UI only; they never touch files, config or processes.

## Review Focus

1. Invoking a trick while another is running - the old trick must be replaced cleanly and the mood restored exactly once.
2. A trick while the mood is externally `error`/`thinking` (agent state) - the external mood must survive completion.
3. Reduced motion - a trick must cancel, leaving `Y=0`, idle phase, no frozen pose.
4. Every pattern the choreography returns must be in the face `ValidateSet`; an unknown pattern must fail a test, not the UI.
5. Slash parsing - unknown `/commands` still reach the model as chat text; only the known tricks are intercepted.
6. Prompt cap - adding the new commands to `agent/SLOPPY.md` must not truncate the persona overlay.

---

### Task 1: Slash catalog and parsing

**Files:**
- Modify: `src/Slop.Motion.ps1` - `Resolve-SlopTrickCommand`
- Test: `tests/slop-motion-check.ps1`

**Interfaces:**
- Consumes: nothing.
- Produces: `Resolve-SlopTrickCommand -Text [string] -> [string]` (canonical trick name or `$null`).

- [ ] **Step 1: Write the failing test**

```powershell
$newTricks = @('supernova','black-hole','heartbeat','saturn','fireworks','jellyfish','constellation','tornado','peekaboo-storm','meteor-shower')
foreach ($name in $newTricks) {
    Assert-True ((Resolve-SlopTrickCommand -Text "/$name") -eq $name) "slash /$name resolves to $name"
    Assert-True ((Resolve-SlopTrickCommand -Text "/trick $name") -eq $name) "slash /trick $name resolves to $name"
}
Assert-True ($null -eq (Resolve-SlopTrickCommand -Text '/supernova extra words')) 'a trailing argument is not a trick'
Assert-True ($null -eq (Resolve-SlopTrickCommand -Text 'supernova')) 'plain prose is not a trick'
```

- [ ] **Step 2: Run it to verify it fails**

Run: `pwsh -NoProfile -Command "Import-Module Pester -MinimumVersion 6.0; Invoke-Pester -Path 'tests/slop-motion-check.ps1' -CI -Output Normal"`
Expected: FAIL for the ten new names.

- [ ] **Step 3: Extend the regex**

Add the ten names to the alternation in `Resolve-SlopTrickCommand` (alongside the existing tricks, before the closing `)\s*$`). Keep the existing alias switch untouched.

- [ ] **Step 4: Run it to verify it passes**

Same command. Expected: PASS, including the two negative cases.

- [ ] **Step 5: Commit**

```powershell
git add src/Slop.Motion.ps1 tests/slop-motion-check.ps1
git commit -m "feat(tricks): recognize ten new slash commands"
```

### Task 2: Pure orb choreography helper

**Files:**
- Modify: `src/Slop.Motion.ps1` - add `Get-SlopTrickFacePattern` next to `Resolve-SlopTrickCommand`
- Test: `tests/slop-motion-check.ps1`

**Interfaces:**
- Consumes: nothing.
- Produces: `Get-SlopTrickFacePattern -Trick [string] -T [double] -> [hashtable]` `@{ Pattern=[string]; Speed=[double] }`, or `$null` for a trick with no orb choreography (all pre-existing tricks).

- [ ] **Step 1: Write the failing test**

```powershell
$choreo = @{
    'supernova'      = 2.6; 'black-hole'     = 2.8; 'heartbeat' = 2.2; 'saturn'      = 2.6; 'fireworks' = 3.0
    'jellyfish'      = 2.8; 'constellation'  = 3.0; 'tornado'   = 2.6; 'peekaboo-storm' = 2.6; 'meteor-shower' = 2.8
}
foreach ($name in $choreo.Keys) {
    $patterns = @()
    for ($t = 0.0; $t -le $choreo[$name]; $t += 0.1) {
        $step = Get-SlopTrickFacePattern -Trick $name -T $t
        Assert-True ($null -ne $step) "$name has an orb phase at $t"
        Assert-True ($step.Pattern -in (Get-SlopFacePatternNames)) "$name pattern '$($step.Pattern)' is a known face pattern"
        $patterns += $step.Pattern
    }
    Assert-True (@($patterns | Sort-Object -Unique).Count -ge 2) "$name moves through at least two orb patterns"
}
Assert-True ($null -eq (Get-SlopTrickFacePattern -Trick 'jump' -T 0.5)) 'existing tricks keep their own face code'
```

- [ ] **Step 2: Run it to verify it fails**

Expected: FAIL - `Get-SlopTrickFacePattern` and `Get-SlopFacePatternNames` do not exist.

- [ ] **Step 3: Implement**

In `src/Slop.Face.ps1`, export the pattern list once:

```powershell
function Get-SlopFacePatternNames { return @($script:SlopFacePatterns) }
```

with `$script:SlopFacePatterns` holding the same names as the `ValidateSet` (the `ValidateSet` may keep its literal list; a test asserts the two match).

In `src/Slop.Motion.ps1`, implement a table of phases per trick, for example:

```powershell
$script:SlopTrickOrbPhases = @{
    'supernova' = @(@{ Until=0.5; Pattern='cluster'; Speed=1.4 }, @{ Until=1.1; Pattern='burst'; Speed=3.0 }, @{ Until=99; Pattern='spiro-bloom'; Speed=0.8 })
    # ...one entry per new trick
}
function Get-SlopTrickFacePattern {
    param([string]$Trick, [double]$T)
    if (-not $script:SlopTrickOrbPhases.ContainsKey($Trick)) { return $null }
    foreach ($phase in $script:SlopTrickOrbPhases[$Trick]) {
        if ($T -lt $phase.Until) { return @{ Pattern = $phase.Pattern; Speed = $phase.Speed } }
    }
    return $null
}
```

- [ ] **Step 4: Run it to verify it passes**

Expected: PASS for all ten tricks and the negative case.

- [ ] **Step 5: Commit**

```powershell
git add src/Slop.Motion.ps1 src/Slop.Face.ps1 tests/slop-motion-check.ps1
git commit -m "feat(tricks): add a pure orb-choreography helper"
```

### Task 3: Burst tricks (supernova, black-hole, fireworks, tornado)

**Files:**
- Modify: `src/Slop.Motion.ps1` - `Invoke-SlopTrick` `ValidateSet` + start case, the trick switch, `$trickDuration`
- Test: `tests/slop-motion-check.ps1`

**Interfaces:**
- Consumes: `Get-SlopTrickFacePattern -Trick -T`.
- Produces: four trick cases usable via `Invoke-SlopTrick -Trick`.

- [ ] **Step 1: Write the failing test, one trick at a time**

For each trick, extend `Invoke-TrickWindow` output assertions:

```powershell
foreach ($name in @('supernova','black-hole','fireworks','tornado')) {
    $run = Invoke-TrickWindow -Trick $name
    Assert-True (-not $run.State.Trick) "$name clears itself"
    Assert-True ($run.State.Mood -eq 'idle') "$name restores the mood"
    Assert-True (@($run.Samples | ForEach-Object { $_.Face } | Sort-Object -Unique).Count -ge 2) "$name uses at least two orb patterns"
    Assert-True (($run.Samples | Where-Object { $_.Active }).Count -gt 0) "$name keeps the motion timer hot"
}
```

`Invoke-TrickWindow` already samples `Face`, `Active`, `Phase`, `Mood`; no test-harness change needed.

- [ ] **Step 2: Run it to verify it fails**

Expected: FAIL - `Invoke-SlopTrick` rejects the names via `ValidateSet`.

- [ ] **Step 3: Implement each trick**

For each name: add it to `Invoke-SlopTrick`'s `ValidateSet` and start case (set initial `FaceExpression`, squash/lean targets), add a case in the trick switch that sets pea targets from `$State.TrickTime` and calls:

```powershell
$step = Get-SlopTrickFacePattern -Trick 'supernova' -T $State.TrickTime
if ($step) { $State.FaceExpression = [string]$step.Pattern }
```

and add its duration to `$trickDuration`. Pea timelines (all bounded, all settle):

- **supernova:** anticipate (squash 0.6) → explosive hop (`VY=-380`) with puff 1.25 → float down.
- **black-hole:** lean inward 14°, squash 0.8, slow sink → pop out (`VY=-260`, puff 1.2).
- **fireworks:** three timed hops of increasing `VY` (-180, -260, -340) via `TrickHopFired`-style phase checks.
- **tornado:** fast spin lean ±24° with increasing frequency, slight lift, then a hard landing squash.

- [ ] **Step 4: Run it to verify it passes**

Expected: PASS for all four.

- [ ] **Step 5: Commit**

```powershell
git add src/Slop.Motion.ps1 tests/slop-motion-check.ps1
git commit -m "feat(tricks): add burst and spin choreography"
```

### Task 4: Shape tricks (heartbeat, saturn, constellation)

**Files:** same as Task 3.

- [ ] **Step 1: Write the failing test** - same loop as Task 3 for `heartbeat`, `saturn`, `constellation`.
- [ ] **Step 2: Verify it fails.**
- [ ] **Step 3: Implement** - heartbeat: two squash beats (0.18 s apart) then a lift; saturn: slow tilt-rotate with a high lean; constellation: alternating small leans with tiny nods.
- [ ] **Step 4: Verify it passes.**
- [ ] **Step 5: Commit** `feat(tricks): add shape choreography`

### Task 5: Travel tricks (jellyfish, peekaboo-storm, meteor-shower)

**Files:** same as Task 3.

- [ ] **Step 1: Write the failing test** - same loop for the last three.
- [ ] **Step 2: Verify it fails.**
- [ ] **Step 3: Implement** - jellyfish: slow float (negative gravity pulse), wobble, gentle descent; peekaboo-storm: duck to squash 0.45 and lean away, then a pop-up hop; meteor-shower: two duck-and-hop pairs timed to the orb wave.
- [ ] **Step 4: Verify it passes.**
- [ ] **Step 5: Commit** `feat(tricks): add travel choreography`

### Task 6: Persona, docs and final verification

**Files:**
- Modify: `agent/SLOPPY.md` (slash list), `README.md` (commands list), `docs/architecture.md` if it enumerates tricks
- Verify: `tests/slop-agent-pack-check.ps1`, full suite

- [ ] **Step 1:** Add the ten commands to the SLOPPY.md slash list. Keep it compact (`/supernova`, ... or a single `/trick <name>` line) so the resolved pack stays under 8 000 chars.
- [ ] **Step 2:** Run `slop-agent-pack-check` - Expected: PASS with no "exceeded 8000" warning.
- [ ] **Step 3:** Add the ten to the README chat-command list.
- [ ] **Step 4:** Run the full suite:
```powershell
$paths = Get-ChildItem tests -Filter '*-check.ps1' | Where-Object { $_.Name -ne 'slop-opencode-check.ps1' } | Select-Object -ExpandProperty FullName
pwsh -NoProfile -Command "Import-Module Pester -MinimumVersion 6.0; Invoke-Pester -Path @($paths) -CI -Output Normal"
```
Expected: 0 failed. If the brand baseline or tour anchors shifted, regenerate them (line-keyed).
- [ ] **Step 5:** Relaunch the app and try all ten commands manually.
- [ ] **Step 6:** Commit `docs(tricks): document the new commands`

### Task 7: Retire redundant tricks and retrofit the rest

**Decision (user):** remove `/dizzy` and `/excited` (behavioural duplicates of `/spin` and `/celebrate`); every surviving trick gets orb phases through `Get-SlopTrickFacePattern`.

**Files:**
- Modify: `src/Slop.Motion.ps1`, `src/Slop.ps1` (verb map), `agent/SLOPPY.md`, `README.md`
- Test: `tests/slop-motion-check.ps1`

- [x] **RED:** `/dizzy` and `/excited` resolve to `$null`; each surviving trick yields at least two distinct orb patterns over its duration; unknown tricks return `$null`.
- [x] **GREEN:** remove both names from the regex, `ValidateSet`, start case, trick case, duration map and mood/hop lists; add the ten approved tricks; add one orb-phase row per surviving trick.
- [x] Compact the SLOPPY.md slash list so the resolved identity pack stays under 8 000 characters.
- [x] Motion suite green (258 tests).

## Self-Review

- Spec coverage: all ten approved tricks appear in Tasks 3-5; parsing in Task 1; orb choreography in Task 2; persona/docs in Task 6.
- Type consistency: `Get-SlopTrickFacePattern` returns one hashtable shape used identically in Tasks 2-5; `Invoke-SlopTrick` and `Resolve-SlopTrickCommand` keep their existing signatures.
- Review Focus: each of the six lines has a test (1-3 reuse the existing mood/reduced-motion tests, 4 is the pattern-name assertion, 5 the negative slash test, 6 the agent-pack cap test).
- Proportion: no trick's full pea timeline is transcribed; only the structure and the shared orb hook.
