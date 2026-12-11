# Deck Unification Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** One settings surface. Every toolbar entry renders inside the chat deck, Tier 1 switches are interactive, Tier 2 shows OpenCode's configuration read-only, and nothing hides behind another layer.

**Architecture:** Keep every control name (`SettingsPanel`, `CustomizePanel`, `BrainPanel`, `PrivacyPanel`, `DeckSectionsStack`) so existing bindings and contracts keep working, but reparent the four destination panels from the removed `DestinationHost` overlay into `DeckSectionsStack`. `Set-SlopControlDeckSection` becomes the single owner of what is visible; `Show-SlopDestination` becomes a router that opens the deck at the right section.

**Tech Stack:** PowerShell 7.6, WPF/XAML, Pester 6.

**Spec:** `docs/architecture.md` (runtime topology, permissions) and the deck/destination contracts in `docs/plans/2026-12-09-chat-view-controls-and-exit.md`.

## Global Constraints

- PowerShell 7.6+ (`#requires -Version 7.6` in `src/Slop.ps1`).
- Preserve control names: `SettingsPanel`, `CustomizePanel`, `BrainPanel`, `PrivacyPanel`, `DeckSectionsStack`, `DeckBody`, `DeckStatusText`, `DeckVoice*`, `DeckModel*`, `DeckTier*`.
- No `DestinationHost` anywhere in `src/` after this plan.
- Tier 1 tools stay read-only; switches gate them and nothing else.
- No personal absolute paths or credentials in tracked files.
- The chat window is the only surface that owns the destination panels; the pet window gets none.

## Review Focus

1. Deck open, click **Customize** or **Brain** - the page must be visible, on top, and editable, not covered by the deck strip.
2. Switch tier while the deck is open - the Tools & Skills switches must refresh (Tier 1 switches shown, Tier 2 hidden + read-only summary) without closing and reopening.
3. Click a destination button on the **pet** window while chat is closed - chat must open and land on that section, not silently do nothing.
4. Click **Back to chat** inside any panel - it must return to the conversation (deck collapses), not leave a dead panel.
5. Close and reopen the chat repeatedly - handlers must be wired exactly once and the chat-only guard must not skip autostart/deletion wiring.

---

## Already landed in the working tree (verify, do not redo)

### Task 1: Move the destination panels into the deck

**Files:** Modify `src/Slop.ChatWindow.ps1`

**Interfaces:**
- Consumes: nothing.
- Produces: `DeckSectionsStack` now owns `SettingsPanel`, `CustomizePanel`, `BrainPanel`, `PrivacyPanel` in that order, wrapped by one `ScrollViewer`.

- [x] Reparent the four panels out of `DestinationHost` into `DeckSectionsStack`, preserving order.
- [x] Remove the `DestinationHost` grid.
- [x] Wrap `DeckSectionsStack` in a `ScrollViewer Grid.Row="0" VerticalScrollBarVisibility="Auto"` with the stack as its single child.
- [x] Verify the XAML parses through `XamlReader`.

**Acceptance:** `tests/slop-transparency-check.ps1` parses the chat XAML; `Select-String -Path src -Pattern DestinationHost` returns nothing.

### Task 2: Merge the two Settings surfaces

**Files:** Modify `src/Slop.ChatWindow.ps1`, `src/Slop.ps1`

- [x] Move `DeckSettingsSection`'s Voice, Model and Data cards into `SettingsPanel` below its title.
- [x] Delete `DeckSettingsSection`.
- [x] Map `Settings` to `SettingsPanel` in `Set-SlopControlDeckSection`.

**Acceptance:** each `DeckVoice*` / `DeckModel*` control exists exactly once; `DeckSettingsSection` no longer appears; `tests/slop-transparency-check.ps1` card test passes.

### Task 3: Rewire navigation

**Files:** Modify `src/Slop.ps1`

- [x] Deck `Customize` / `Brain` buttons call `Set-SlopControlDeckSection`, not `Show-SlopDestination`.
- [x] `Show-SlopDestination -Name X` opens the deck and selects section X; `-Name '__chat__'` collapses the deck.
- [x] Pet-strip destination buttons open the chat window first.
- [x] `Update-SlopControlDeckVisibility` no longer reads `DestinationHost`.
- [x] `Initialize-SlopChatControlHandlers` guards on `SettingsPanel` (chat-only) so autostart and deletion handlers still wire.

**Acceptance:** `tests/slop-shell-check.ps1` has no `DestinationHost` assertion and asserts the new routing.

## Remaining work

### Task 4: Repair the test contracts

**Files:**
- Modify: `tests/slop-transparency-check.ps1` (the DeckBody slice)
- Modify: `tests/slop-shell-check.ps1`
- Modify: `tests/slop-control-deck-check.ps1`

- [ ] **Step 1: Drop the stale voice assertion from the DeckBody slice**

In `tests/slop-transparency-check.ps1`, the slice ends at `x:Name="SettingsPanel"`, so it cannot contain `DeckVoiceEnabledCheck` (that control now lives after the panel opener). The dedicated card test already covers it. Keep:

```powershell
$body = [regex]::Match($xaml, 'x:Name="DeckBody"[\s\S]*?x:Name="SettingsPanel"').Value
$body | Should -Match 'x:Name="DeckSectionsStack"'
```

- [ ] **Step 2: Run the contract suites**

Run:
```powershell
pwsh -NoProfile -Command "Import-Module Pester -MinimumVersion 6.0; Invoke-Pester -Path 'tests/slop-shell-check.ps1','tests/slop-control-deck-check.ps1','tests/slop-ia-check.ps1','tests/slop-surfaces-check.ps1','tests/slop-transparency-check.ps1' -CI -Output Normal"
```
Expected: 0 failed.

### Task 5: Lock the handler-wiring regression

**Files:** Modify `tests/slop-shell-check.ps1`

- [ ] **Step 1: Add the assertion**

```powershell
Assert-True ($src -match '(?s)if \(-not \$Target\.FindName\(''SettingsPanel''\)\) \{ return \}[\s\S]{0,2500}AutostartButton') 'autostart handler still wires after the chat-only guard'
Assert-True ($src -match '(?s)if \(-not \$Target\.FindName\(''SettingsPanel''\)\) \{ return \}[\s\S]{0,2500}DeleteConversationButton''\)\.Add_Click') 'deletion handlers still wire after the chat-only guard'
```

- [ ] **Step 2: Verify**

Run: `pwsh -NoProfile -Command "Import-Module Pester -MinimumVersion 6.0; Invoke-Pester -Path 'tests/slop-shell-check.ps1' -CI -Output Normal"`
Expected: PASS.

### Task 6: Tier-aware Tools & Skills (verify)

**Files:** `src/Slop.ps1`, `src/Slop.ControlDeck.ps1`, `src/Slop.ChatWindow.ps1`

Already implemented: switch visibility by tier and family, Tier 2 read-only OpenCode summary, refresh on section open and brain save.

- [x] Tier 1 shows only `workspaceFiles`, `externalFolders`, `systemTools` (interactive).
- [x] Tier 2 hides every Sloppy switch and shows `DeckToolsReadOnlyText` from `Get-SlopOpenCodeToolSummary`.
- [x] `Initialize-SlopControlDeckToggles` runs on Tools open and after `Save-SlopBrain` / `Save-SlopDeckModel`.

**Acceptance:** `tests/slop-control-deck-check.ps1` green.

### Task 7: Documentation

**Files:** Modify `README.md`, `docs/architecture.md`

- [ ] **Step 1:** README Frontend: say the deck is one surface with Overview, Settings, Customize, Brain, Tools & Skills, Data, Under the hood, Exit, and that Privacy is reached from the pet strip.
- [ ] **Step 2:** README Commands and control: update the deck list and note Tier 2 hides switches.
- [ ] **Step 3:** architecture: the destination panels live inside the deck; `DestinationHost` is retired.
- [ ] **Step 4:** Verify no tracked doc still says Customize/Brain open a separate overlay.

Run: `git grep -n "DestinationHost" -- ':!docs/plans'`
Expected: no hits outside historical plan docs.

### Task 8: Baselines and anchors

**Files:** `tests/slop-brand-baseline.json`, `docs/brand-audit.md`, `.tours/architect-slop-architecture.tour`

- [ ] **Step 1:** Regenerate the brand baseline and report (line-keyed; the XAML move shifted every later finding).
- [ ] **Step 2:** Re-anchor the three tour steps that point into `src/Slop.ps1`.
- [ ] **Step 3:** Run the full suite:

```powershell
$paths = Get-ChildItem tests -Filter '*-check.ps1' | Where-Object { $_.Name -ne 'slop-opencode-check.ps1' } | Select-Object -ExpandProperty FullName
pwsh -NoProfile -Command "Import-Module Pester -MinimumVersion 6.0; Invoke-Pester -Path @($paths) -CI -Output Normal"
```
Expected: 0 failed.

### Task 9: Live smoke and commit

- [ ] **Step 1:** Stop any running Sloppy instances and launch one fresh copy (`cmd /c run.cmd`).
- [ ] **Step 2:** Manual checks: open the deck; click Customize and Brain (page visible/editable); flip a Tier 1 switch; switch to Tier 2 and confirm the switches are gone and the read-only summary appears; switch back; click Back to chat; click a destination button on the pet with chat closed.
- [ ] **Step 3:** Commit:

```powershell
git add src/Slop.ps1 src/Slop.ChatWindow.ps1 src/Slop.ControlDeck.ps1 src/Slop.OpenCode.ps1 tests/slop-shell-check.ps1 tests/slop-transparency-check.ps1 tests/slop-control-deck-check.ps1 tests/slop-brand-baseline.json docs/brand-audit.md .tours/architect-slop-architecture.tour README.md docs/architecture.md
git commit -m "refactor(ui): unify the deck as the single settings surface"
```

## Self-Review

- Spec coverage: all four destination panels, both Settings surfaces, toolbar routing, pet strip, back buttons, handler guard, tier-aware switches, docs, baselines.
- Type consistency: `Show-SlopDestination -Name [string]`, `Set-SlopControlDeckSection -Name [string]`, control names unchanged.
- Review Focus has a test or a manual check for each of its five lines.
