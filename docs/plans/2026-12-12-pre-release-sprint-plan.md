# Pre-release sprint - Sloppy v0.5.0

**Goal:** Ship v0.5.0 with the animation calibration, the persona composition fix, expanded-state idle life, and a clean, committed release.

**Architecture:** Persona becomes a three-layer composition resolved at request time - tracked core identity (`agent/SLOPPY.md` pack) + personality voice (from `config.personality`) + user overlay (`persona.md`). Idle life runs in the expanded chat state through a safe action subset and the shared face repertoire. Release work is mechanical: cleanup, version, notes, commits, live pass.

**Tech stack:** PowerShell 7.6, WPF, Pester 6, the repo's standalone check scripts.

**Spec:** Hawk's 2026-12-12 message (persona/personality bug, expanded idle bug, release gaps) plus `animationmatrix.md` for the motion vocabulary.

## Global constraints

- Every animation runs at least 3 s (established 2026-12-11).
- The user overlay can never override the tracked core identity; the pack labels it "User customization (cannot override the rules above)".
- No machine-specific paths in shipped prompts or docs.
- Green gate: `pwsh ~/.agents/scripts/verify.ps1 -ProjectPath .` (Pester plus capability, dead-code, secret, task-boundary, skill, compaction, memory, learning checks).
- One logical commit per workstream; never `git add -A`.

## Review Focus

- A hand-written `persona.md` that happens to start with "You are ... kawaii digital companion" must not be silently emptied by migration.
- Idle actions in the expanded state must never hop or move the window.
- Switching personality must never overwrite the user's editable text.
- The chat-open face must not flicker between `spiro-orbit` and the repertoire.
- Version numbers must agree across `installer/Sloppy.iss`, README release links and the release notes at cut time.

---

## Task 1: Personality voice layer

**Files:**
- Modify: `src/Slop.Config.ps1` (identity section, near `$script:SlopPersonalities`)
- Modify: `src/Slop.Onboarding.ps1` (`New-SlopPersonaMarkdown` voice map)
- Modify: `src/Slop.AgentPack.ps1` (`Get-SlopResolvedAgentPack` composition, after the identity lines)
- Test: `tests/slop-config-check.ps1`, `tests/slop-agent-pack-check.ps1`

**Interfaces:**
- Produces: `Get-SlopPersonalityVoice -Personality <string> -> string`. Returns a paragraph for `calm`, `playful`, `curious`, `professional`; empty string for anything else.
- Consumes: nothing new.

- [ ] **Step 1: Write the failing test** - append to `tests/slop-config-check.ps1`:

```powershell
It 'gives each personality its own voice paragraph' {
    $voices = @{}
    foreach ($p in Get-SlopPersonalities) {
        $v = Get-SlopPersonalityVoice -Personality $p
        $v | Should -Not -BeNullOrEmpty
        $voices[$p] = $v
    }
    @($voices.Values | Sort-Object -Unique).Count | Should -Be $voices.Count
    Get-SlopPersonalityVoice -Personality 'nope' | Should -Be ''
}
```

- [ ] **Step 2: Run it to verify it fails** - `pwsh -NoProfile -File tests/slop-config-check.ps1` → FAIL with `Get-SlopPersonalityVoice` not recognised.

- [ ] **Step 3: Implement in `src/Slop.Config.ps1`**

```powershell
$script:SlopPersonalityVoices = @{
    calm         = 'Stay calm and unhurried. Let the user set the pace; keep replies short and steady.'
    playful      = 'Be warm, light and playful. A small flourish now and then - never overdone.'
    curious      = 'Lead with genuine curiosity and ask one good follow-up question.'
    professional = 'Be concise and precise. Name trade-offs plainly.'
}
function Get-SlopPersonalityVoice {
    param([AllowEmptyString()][string]$Personality)
    $key = ([string]$Personality).Trim().ToLowerInvariant()
    if ($script:SlopPersonalityVoices.ContainsKey($key)) { return [string]$script:SlopPersonalityVoices[$key] }
    return ''
}
```

- [ ] **Step 4: Use it in `New-SlopPersonaMarkdown`** - replace the local `$voice = @{...}[$Preset]` with `$voice = Get-SlopPersonalityVoice -Personality $Preset`. Keep the same strings so the onboarding tests keep their meaning.

- [ ] **Step 5: Compose it in the agent pack** - in `Get-SlopResolvedAgentPack`, after the runtime identity section and before the environment anchors:

```powershell
$personalityVoice = ''
if ($Identity.ContainsKey('personality')) { $personalityVoice = Get-SlopPersonalityVoice -Personality ([string]$Identity['personality']) }
if (-not [string]::IsNullOrWhiteSpace($personalityVoice)) {
    $sections.Add("Personality preset ($([string]$Identity['personality']))`n$personalityVoice")
    $sources.Add('identity:personality')
}
```

- [ ] **Step 6: Write the pack test** - append to `tests/slop-agent-pack-check.ps1`:

```powershell
Describe 'Personality voice' {
    It 'carries the selected personality and still ends with the user overlay' {
        $r = Get-SlopResolvedAgentPack -AppRoot $script:root `
            -Identity @{ name='Mochi'; ownerName='Hawk'; color='plum'; personality='curious' } `
            -PersonaText 'Keep it short.'
        $r.Ok | Should -BeTrue
        $r.Text | Should -Match 'Personality preset \(curious\)'
        $r.Text | Should -Match [regex]::Escape((Get-SlopPersonalityVoice -Personality 'curious'))
        $r.Text | Should -Match 'User customization'
        @($r.Sources)[-1] | Should -Be 'user:persona.md'
    }
    It 'omits the section when no personality is given' {
        $r = Get-SlopResolvedAgentPack -AppRoot $script:root -Identity @{ name='Mochi' } -PersonaText ''
        $r.Text | Should -Not -Match 'Personality preset'
    }
}
```

- [ ] **Step 7: Run both suites** - `pwsh -NoProfile -File tests/slop-config-check.ps1` and `pwsh -NoProfile -File tests/slop-agent-pack-check.ps1` → PASS.

- [ ] **Step 8: Commit** - `git add src/Slop.Config.ps1 src/Slop.Onboarding.ps1 src/Slop.AgentPack.ps1 tests/slop-config-check.ps1 tests/slop-agent-pack-check.ps1; git commit -m "feat(persona): personality voice layer in the identity pack"`.

## Task 2: Persona overlay split and legacy migration

**Files:**
- Modify: `src/Slop.Config.ps1` (next to `Read-SlopPersona`)
- Modify: `src/Slop.ps1:1911` (save), `:2445` (pack call), `:2037-2039` (Customize load)
- Modify: `src/Slop.ChatWindow.ps1:411` (label only)
- Test: `tests/slop-config-check.ps1`, `tests/slop-shell-check.ps1:361`

**Interfaces:**
- Produces: `Get-SlopUserPersonaText -Text <string> -> string`; `Read-SlopUserPersona -> string`. `persona.md` now stores only the user overlay.
- Consumes: `Read-SlopPersona` (raw file read).

- [ ] **Step 1: Write the failing test** - append to `tests/slop-config-check.ps1`:

```powershell
It 'splits legacy persona files into the user overlay' {
    $legacy = "You are Pip, a small kawaii digital companion who lives on this desktop.`n" +
              "You live on the user's computer - no accounts, no cloud.`n" +
              "Be honest about what you can and cannot do.`n`nAdditional instructions from the user:`n  Keep it short.  `n"
    Get-SlopUserPersonaText -Text $legacy | Should -Be 'Keep it short.'
    $generated = "You are Pip, a small kawaii digital companion who lives on this desktop.`nYou live on the user's computer - no accounts, no cloud.`nBe honest about what you can and cannot do.`n"
    Get-SlopUserPersonaText -Text $generated | Should -Be ''
    Get-SlopUserPersonaText -Text 'Always answer in metric units.' | Should -Be 'Always answer in metric units.'
    Get-SlopUserPersonaText -Text '' | Should -Be ''
}
```

- [ ] **Step 2: Run to verify it fails** - `pwsh -NoProfile -File tests/slop-config-check.ps1` → FAIL, command not found.

- [ ] **Step 3: Implement in `src/Slop.Config.ps1`**

```powershell
function Get-SlopUserPersonaText {
    # persona.md used to hold the whole generated persona. Keep only the part
    # the user actually wrote; the preset voice is applied at runtime now.
    param([AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return '' }
    $marker = 'Additional instructions from the user:'
    $idx = $Text.IndexOf($marker, [StringComparison]::OrdinalIgnoreCase)
    if ($idx -ge 0) { return $Text.Substring($idx + $marker.Length).Trim() }
    $looksGenerated = ($Text -match '(?m)^\s*You are .+small kawaii digital companion') -and
                      ($Text -match 'You live on the user''s computer') -and
                      ($Text -match 'Be honest about what you can and cannot do')
    if ($looksGenerated) { return '' }
    return $Text.Trim()
}
function Read-SlopUserPersona {
    param([string]$PersonaPath = (Get-SlopPersonaPath))
    return Get-SlopUserPersonaText -Text (Read-SlopPersona -PersonaPath $PersonaPath)
}
```

- [ ] **Step 4: Rewire the call sites**
  - `src/Slop.ps1:2445`: `-PersonaText (Read-SlopUserPersona)`.
  - Customize load `:2037-2039`: `$CustomizePersonaBox.Text = Read-SlopUserPersona`.
  - Save `:1904-1911` keeps writing `$CustomizePersonaBox.Text` (now overlay-only) through `Write-SlopPersona`.
  - Onboarding `:3081` and fallback `:56`: persist the user's instructions only - `Write-SlopPersona -Text ([string]$Result.instructions)` and set `$result.personaText = [string]$result.instructions`. Keep `New-SlopPersonaMarkdown` for the sample display and legacy tests.

- [ ] **Step 5: Update the label** - `src/Slop.ChatWindow.ps1:411` "Persona text" → "Your additions (applied on top of the personality)".

- [ ] **Step 6: Update the shell test** - `tests/slop-shell-check.ps1:361` becomes:

```powershell
Assert-True ($src -match '-Identity \$config -PersonaText \(Read-SlopUserPersona\)') 'resolver receives config identity and the user overlay'
```

- [ ] **Step 7: Run** - config, shell and onboarding suites → PASS. Then `pwsh -NoProfile -Command "Import-Module Pester -MinimumVersion 6.0; Invoke-Pester -Path 'tests/Slop.Tests.ps1' -CI"`.

- [ ] **Step 8: Commit** - `git commit -m "fix(persona): compose personality separately, migrate persona.md to the user overlay"`.

## Task 3: Customize personality preview

**Files:**
- Modify: `src/Slop.ChatWindow.ps1` (Customize panel, under `CustomizePersonalityCombo`)
- Modify: `src/Slop.ps1` (`Use-SlopChatControls` wiring near `:2863`, load near `:2035`)
- Test: `tests/slop-ia-check.ps1`, `tests/slop-shell-check.ps1`

**Interfaces:**
- Consumes: `Get-SlopPersonalityVoice` (Task 1).

- [ ] **Step 1: Write the failing static test** - in `tests/slop-shell-check.ps1`:

```powershell
Assert-True ($src -match 'CustomizePersonalityCombo\.Add_SelectionChanged') 'personality selection updates the preview'
Assert-True ($src -match 'Get-SlopPersonalityVoice') 'preview uses the shared personality voice'
```

- [ ] **Step 2: Run to verify it fails** - `pwsh -NoProfile -File tests/slop-shell-check.ps1`.

- [ ] **Step 3: Add the XAML preview** - in `src/Slop.ChatWindow.ps1` under the combo:

```xml
<TextBlock x:Name="CustomizePersonalityPreview" Foreground="#93A4BD" FontSize="10"
           TextWrapping="Wrap" Margin="6,0,6,8" Text=""/>
```

- [ ] **Step 4: Wire it** - in `Use-SlopChatControls` (near the save handler):

```powershell
$script:CustomizePersonalityCombo.Add_SelectionChanged({
    param($s, $e)
    $voice = Get-SlopPersonalityVoice -Personality ([string]$script:CustomizePersonalityCombo.Text)
    $script:CustomizePersonalityPreview.Text = $voice
})
```

and on load (`Initialize-SlopDestinationPanels`):

```powershell
$script:CustomizePersonalityPreview = $Target.FindName('CustomizePersonalityPreview')
...
$script:CustomizePersonalityPreview.Text = Get-SlopPersonalityVoice -Personality ([string]$cfg.personality)
```

Add `CustomizePersonalityPreview` to the null-out list in `Restore-SlopMainChatControls`.

- [ ] **Step 5: Run** - shell and IA suites → PASS.

- [ ] **Step 6: Commit** - `git commit -m "feat(customize): live personality voice preview"`.

## Task 4: Idle actions in the expanded chat state

**Files:**
- Modify: `src/Slop.Motion.ps1` (`Get-SlopIdleAction`, the idle scheduler around `:927`)
- Test: `tests/slop-motion-check.ps1`

**Interfaces:**
- Produces: `Get-SlopIdleAction -NextHopIn <double> -Random <Random> [-Expanded] -> string`. Expanded never returns `anticipate` or `wander`.

- [ ] **Step 1: Write the failing test** - append to `tests/slop-motion-check.ps1`:

```powershell
# Expanded chat state keeps a safe subset of ambient life: no hop, no window move.
$rngExpanded = [System.Random]::new(11)
$expandedActions = @(1..300 | ForEach-Object { Get-SlopIdleAction -NextHopIn 1.0 -Random $rngExpanded -Expanded })
Assert-True (($expandedActions | Where-Object { $_ -in @('anticipate','wander') }).Count -eq 0) 'expanded idle never hops or wanders'
Assert-True (@($expandedActions | Sort-Object -Unique).Count -ge 4) "expanded idle still varies ($(@($expandedActions | Sort-Object -Unique).Count) kinds)"
$expandedState = New-SlopMotionState -Seed 7
$expandedState.Open.Snap(1.0)
$expandedState.NextHopIn = -1.0
Update-SlopMotionState -State $expandedState -Dt (1.0 / 30.0)
Assert-True ($expandedState.Phase -ne 'idle') "an idle action starts while expanded (phase=$($expandedState.Phase))"
Assert-True ($expandedState.Phase -notin @('anticipate','wander')) "expanded action is safe (phase=$($expandedState.Phase))"
```

- [ ] **Step 2: Run to verify it fails** - `pwsh -NoProfile -File tests/slop-motion-check.ps1` → FAIL on the `-Expanded` parameter.

- [ ] **Step 3: Implement** - in `Get-SlopIdleAction` add `[switch]$Expanded`, and after the forced-hop branch:

```powershell
if ($Expanded) {
    $roll = if ($null -ne $Random) { $Random.Next(0, 100) } else { Get-Random -Minimum 0 -Maximum 100 }
    if     ($roll -lt 20) { return 'sit' }
    elseif ($roll -lt 35) { return 'stretch' }
    elseif ($roll -lt 55) { return 'blink' }
    elseif ($roll -lt 70) { return 'tilt' }
    elseif ($roll -lt 82) { return 'bounce' }
    elseif ($roll -lt 90) { return 'peek' }
    else                 { return 'yawn' }
}
```

In the scheduler, replace the `Open.Value -lt 0.1` gate:

```powershell
$expandedBody = ($State.Open.Value -ge 0.1)
if ($State.Mood -eq 'idle' -and $State.NextHopIn -le 0 -and -not $State.Trick) {
    $action = Get-SlopIdleAction -NextHopIn $State.NextHopIn -Random $State.Random -Expanded:$expandedBody
    ...
    # after the per-action target switch: keep expanded motion subtle
    if ($expandedBody) {
        $State.Squash.Target = 1.0 + ($State.Squash.Target - 1.0) * 0.6
        $State.Lean.Target = $State.Lean.Target * 0.6
        $State.Puff.Target = 1.0 + ($State.Puff.Target - 1.0) * 0.6
    }
}
```

- [ ] **Step 4: Run** - motion suite → PASS, including every pre-existing idle test.

- [ ] **Step 5: Commit** - `git commit -m "feat(motion): keep a safe subset of idle life while chat is expanded"`.

## Task 5: Idle face repertoire in the chat-open state

**Files:**
- Modify: `src/Slop.Face.ps1` (`Get-SlopChatFacePattern`)
- Modify: `src/Slop.ps1` (face block: idle clock and `chat-open` case)
- Test: `tests/slop-face-check.ps1`

**Interfaces:**
- Produces: `Get-SlopChatFacePattern -Seconds <double> -> string`. First 3 s `spiro-orbit`, then the idle repertoire.

- [ ] **Step 1: Write the failing test** - in `tests/slop-face-check.ps1`:

```powershell
Assert-True ((Get-SlopChatFacePattern -Seconds 0.0) -eq 'spiro-orbit') 'chat-open opens with its orbit accent'
Assert-True ((Get-SlopChatFacePattern -Seconds 2.99) -eq 'spiro-orbit') 'chat-open accent holds for 3 s'
Assert-True ((Get-SlopChatFacePattern -Seconds 5.0) -eq (Get-SlopIdleFacePattern -Seconds 5.0)) 'chat-open then shares the idle repertoire'
```

- [ ] **Step 2: Run to verify it fails** - `pwsh -NoProfile -File tests/slop-face-check.ps1`.

- [ ] **Step 3: Implement in `src/Slop.Face.ps1`**

```powershell
function Get-SlopChatFacePattern {
    # The expanded chat keeps its opening orbit accent, then joins the idle
    # repertoire so the face keeps changing character.
    param([double]$Seconds = 0.0)
    if ($Seconds -lt 3.0) { return 'spiro-orbit' }
    return Get-SlopIdleFacePattern -Seconds $Seconds
}
```

- [ ] **Step 4: Use it in `src/Slop.ps1`** - allow chat-open to advance the idle clock:

```powershell
$idleNow = ($sig.Kind -in @('idle','chat-open')) -and ($script:Motion.FaceExpression -eq 'scattered') -and ($nowTs -ge $script:FaceOverrideUntil)
```

and in the pattern switch:

```powershell
'chat-open' { Get-SlopChatFacePattern -Seconds $script:IdleSeconds }
```

- [ ] **Step 5: Run** - face and shell suites → PASS.

- [ ] **Step 6: Commit** - `git commit -m "feat(face): let the idle repertoire play while chat is expanded"`.

## Task 6: Dev force-signal command for live verification

**Files:**
- Modify: `src/Slop.ps1` (`$script:SlopSendAction`, after the shutdown check near `:2739`)
- Test: `tests/slop-shell-check.ps1` (static)

**Interfaces:**
- `/signal <kind>` fires `Set-SlopSignalEvent -Id "debug:<kind>" -Kind <kind>` only when `$env:SLOP_DEBUG_SIGNALS -eq '1'`.

- [ ] **Step 1: Write the failing static test** - in `tests/slop-shell-check.ps1`:

```powershell
Assert-True ($src -match 'SLOP_DEBUG_SIGNALS') 'the dev signal command is behind an env guard'
```

- [ ] **Step 2: Implement** - in the send action:

```powershell
if ($env:SLOP_DEBUG_SIGNALS -eq '1' -and $text -match '^/signal\s+([a-z-]+)$') {
    $debugKind = $Matches[1]
    try {
        Set-SlopSignalEvent -State $script:Motion -Id "debug:$debugKind" -Kind $debugKind
        Add-Bubble -Text "*debug signal: $debugKind*" -IsUser $false
    } catch {
        Add-Bubble -Text "Unknown signal '$debugKind'." -IsUser $false
    }
    return
}
```

- [ ] **Step 3: Run** - shell suite → PASS.

- [ ] **Step 4: Commit** - `git commit -m "chore(debug): force signal kinds for live verification"`.

## Task 7: Live verification pass

**Files:** `.memory/state.md` (evidence only)

- [ ] **Step 1:** Set `$env:SLOP_DEBUG_SIGNALS='1'`, restart Sloppy (`tools/slop-control.ps1 -Action Stop` then `-Action Start`), open the chat.
- [ ] **Step 2:** Send one at a time and eyeball: `/signal approval` (4 s pulse), `/signal critical` (2 s face alternation, shake bursts), `/signal stalled` (slow sway + blink), `/signal warning` (-8° glance, 4 s), `/signal error`, `/signal success`. Wait for each to expire before the next.
- [ ] **Step 3:** With the chat open, watch 60 s: at least one idle action and two face patterns beyond `spiro-orbit`.
- [ ] **Step 4:** `/pop`, `/feel happy`, `/feel sad`, `/orb helix` one at a time.
- [ ] **Step 5:** Record the pass/fail per item in `.memory/state.md`.

## Task 8: Release mechanics

**Files:** `installer/Sloppy.iss`, `README.md`, `docs/releases/v0.5.0.md` (new), `.gitignore`, repo root

- [ ] **Step 1: Clean the tree** - delete `docs.lnk` (local shortcut; or add `*.lnk` to `.gitignore`). Decide the untracked docs: commit `animationmatrix.md`, `tools/gen-animation-motion.ps1`, the orb-physics plan and the two reviews to `docs/`.
- [ ] **Step 2: Bump the version** - `installer/Sloppy.iss:6` → `#define MyAppVersion "0.5.0"`.
- [ ] **Step 3: Write release notes** - `docs/releases/v0.5.0.md`: animation calibration, `/pop`, spectacle trim, 3 s minimum, double helix, 150 s idle repertoire, persona layers, expanded idle, dev signal command.
- [ ] **Step 4: Update README release links** - v0.4.1 → v0.5.0 at cut time (three references).
- [ ] **Step 5: Commit in chunks** - (1) animation calibration + generated docs + matrix; (2) persona layers; (3) expanded idle; (4) release prep (`installer`, notes, README).
- [ ] **Step 6: Final gate** - `pwsh ~/.agents/scripts/verify.ps1 -ProjectPath .` → all gates pass; `git status` clean.
- [ ] **Step 7: Tag** - `git tag -a v0.5.0 -m "Sloppy v0.5.0"` and push when Hawk approves.

## Acceptance criteria

| Area | Check |
|---|---|
| Persona | Changing personality changes the prompt text without touching `persona.md`; user additions survive; legacy files migrate in tests |
| Idle | Chat-open state runs safe idle actions and cycles the repertoire |
| Motion | Face, motion and shell suites green; full Pester green |
| Release | `git status` clean, version 0.5.0 consistent, notes written, tag created on approval |

## Dependencies

Task 1 → Task 2 → Task 3 (preview needs the voice). Task 4 and 5 are independent of the persona work. Task 6 must land before Task 7. Task 8 last.

## Risks

- **Legacy persona heuristic** - require all three generated markers before treating a file as generated-only; the marker path wins first. Covered by tests.
- **Expanded idle distraction** - damped to 60%, no hop or window move.
- **Face flicker at chat open** - the 3 s orbit accent plus the 0.35 s formation transition smooths the hand-off.
- **Version drift** - one source (`Sloppy.iss`) plus README links updated in the same commit at cut time.

## Out of scope

- New colour hues or a redesign of the signal palette.
- Further orb-driven communication beyond the idle repertoire (a follow-up plan).
- Pre-existing UI debt (inline hex colours, duplicated settings writers).
