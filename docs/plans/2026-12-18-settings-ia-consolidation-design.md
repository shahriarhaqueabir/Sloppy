# Settings IA consolidation - design (2026-12-18)

**Status:** proposed. **Approach chosen:** B - consolidate to three panels + Privacy.

## Intent
Configuring Sloppy is hard because the same concepts appear in two or three places. Each topic gets exactly one home.

## Current problems (from the code)
- `SettingsPanel` mixes route/brain config, voice, appearance, startup and about in one scroll.
- The Brain card lives inside Settings and carries TWO Advanced expanders ("Advanced" with read-only model/base URL/agent id, "Advanced (brain)" with editable provider/endpoint/model/agent/profile) plus a Save - while the deck's Brain destination shows the same card.
- "Model (deck)" (tier/model picker) sits in Settings, away from Brain.
- "Chat appearance" sits in Settings although Customize owns identity and appearance.
- The "Companion" card is only a pointer ("set in Customize") - pure noise.

## Target IA
| Destination | Owns |
|---|---|
| Settings | Voice (input + output + speed + language + max seconds + repair), Startup behaviour, Data location, About and version (updates), Advanced / developer (shortcuts + under the hood) |
| Brain | Effective route, Brain tier, Model (deck), Provider, Endpoint, Model, Agent id, Capability profile, Effective model, one Advanced (raw read-only values), Save + status |
| Customize | Who you are, Personality, Your additions, Chat appearance |
| Privacy | Unchanged: active data route, provider terms, deletion scopes, deletion actions |

## Moves
1. Settings: remove "Model (deck)" card -> Brain.
2. Settings: remove "Advanced (brain)" expander; merge its editable fields into Brain's single Advanced expander next to the read-only raw values.
3. Settings: remove "Companion" pointer card.
4. Settings: move "Chat appearance" card -> Customize.
5. Settings keeps exactly one Advanced / developer expander.
6. `Get-SlopDestinationMap` updated to match; `Slop.Surfaces.ps1` Settings/Brain/Customize contracts updated (Editable/Actions lists).

## Non-goals
- No new controls, no restyling, no behaviour change to saving/loading.
- Privacy untouched.
- No filter box (that was option C).

## Constraints
- Control x:Names do not change, so FindName wiring and handlers stay valid.
- Every moved control must still resolve in the chat window XAML (shell guard covers literal FindName targets).
- Design-check (contrast/tokens), brand baseline and tour anchors re-run after the move.

## Risks
- XAML moves can orphan a binding: covered by the shell guard and IA suites.
- Panel-order assumptions in tests: expected lists updated deliberately, not loosened.
