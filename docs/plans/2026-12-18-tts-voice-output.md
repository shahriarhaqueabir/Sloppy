# TTS Voice Output Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Sloppy speaks each finished assistant reply aloud through Windows SAPI, with a persistent "Speak replies" toggle (default off) and stop-on-send / stop-on-exit.

**Architecture:** A headless module `src/Slop.Speech.ps1` owns text sanitising and a lazy `System.Speech.Synthesis.SpeechSynthesizer`. `Slop.ps1` speaks from the stream `'done'` branch and stops speech on new send and exit. The toggle rides the existing Settings panel + config pipeline (`speakReplies`).

**Tech Stack:** PowerShell 7.6+, WPF, `System.Speech` (in-box on Windows).

**Spec:** Approved short design in session 2026-12-18 (branch `experiment/tts-voice-output`): SAPI engine, default off, mute toggle in Settings, stops on new message.

## Global Constraints

- Work on branch `experiment/tts-voice-output`. The working tree contains an UNRELATED uncommitted whisper-runtime fix (`runtime/whisper/*`) - never `git add -A`; stage only the paths named in each task.
- Default off: `speakReplies = $false`; no auto-enable ever.
- Local only: no network, no new dependencies beyond in-box `System.Speech`.
- All UI text/controls follow existing Settings patterns (VoiceEnabledCheck style: `Foreground="#B8B8C0" FontSize="11"`).
- Run a single suite with: `pwsh -NoProfile -Command "Import-Module Pester -MinimumVersion 6.0; Invoke-Pester -Path tests/<file>.ps1"`.

## Review Focus

- Long replies: speech must not freeze the WPF dispatcher (async playback, never `Speak()` blocking).
- Markdown/emoji/code in replies: spoken text must be clean, not read out as "asterisk asterisk".
- Rapid sends: new message must cut the previous utterance (no queued backlog).
- App exit while speaking: synthesizer disposed, no zombie audio.
- Config drift: old config.json without `speakReplies` must load as `$false`, malformed value must not lock the app.

---

### Task 1: Config key `speakReplies`

**Files:**
- Modify: `src/Slop.Config.ps1` (defaults ~line 176; validation ~line 312; read-normalisation ~line 419)
- Test: `tests/slop-config-check.ps1`

**Interfaces:**
- Produces: `speakReplies` boolean config key, default `$false`, validated.

- [ ] **Step 1: Write the failing tests** (append inside the existing config Describe blocks, matching file style)

```powershell
It 'defaults speakReplies to false' {
    $cfg = New-SlopDefaultConfig
    $cfg.speakReplies | Should -Be $false
}
It 'rejects a non-boolean speakReplies' {
    $cfg = New-SlopDefaultConfig
    $cfg.speakReplies = 'yes'
    (Test-SlopConfig -Config $cfg).Ok | Should -Be $false
}
```

- [ ] **Step 2: Run to verify they fail**

Run: single-suite command for `tests/slop-config-check.ps1`
Expected: FAIL - key missing / no validation error.

- [ ] **Step 3: Implement**
  - `New-SlopDefaultConfig`: `speakReplies = $false` next to `voiceEnabled`.
  - `Test-SlopConfig` near the `autostart` check: `if ($Config.speakReplies -isnot [bool]) { $errors.Add('speakReplies must be a boolean') }`.
  - `Read-SlopConfig` next to the `voiceEnabled` normalisation: `if ($cfg.speakReplies -isnot [bool]) { $cfg.speakReplies = $defaults.speakReplies }`.

- [ ] **Step 4: Run to verify pass**

- [ ] **Step 5: Commit**

```bash
git add src/Slop.Config.ps1 tests/slop-config-check.ps1
git commit -m "feat(config): speakReplies voice-output toggle key"
```

---

### Task 2: Headless speech module

**Files:**
- Create: `src/Slop.Speech.ps1`
- Create: `tests/slop-speech-check.ps1` (auto-discovered by `Slop.Tests.ps1`)
- Modify: `src/Slop.ps1` (dot-source next to `Slop.Audio.ps1`, line 27)

**Interfaces:**
- Produces:
  - `Get-SlopSpeakableText([AllowEmptyString()][string]$Text) -> string` - strips emoji, markdown emphasis/headings/fences, collapses whitespace, truncates to 400 chars at a word boundary.
  - `Start-SlopSpeech([AllowEmptyString()][string]$Text, [object]$Synthesizer) -> bool` - returns `$false` for blank/sanitised-empty text; calls `$Synthesizer.SpeakAsync($clean)` and returns `$true`.
  - `Stop-SlopSpeech([object]$Synthesizer)` - calls `$Synthesizer.Stop()` when it has one; safe on `$null`.
  - Script state: `$script:SlopSpeechSynthesizer` (lazy real synthesizer), `Get-SlopSpeechSynthesizer()` factory.

- [ ] **Step 1: Write the failing tests**

```powershell
#Requires -Version 7.4
BeforeAll {
    $script:Root = Split-Path $PSScriptRoot -Parent
    . (Join-Path $script:Root 'src/Slop.Speech.ps1')
    class FakeSynth {
        [System.Collections.Generic.List[string]]$Spoken = @()
        [bool]$Stopped = $false
        [void] SpeakAsync([string]$t) { $this.Spoken.Add($t) }
        [void] Stop() { $this.Stopped = $true }
    }
}
Describe 'speakable text' {
    It 'strips markdown and emoji' {
        Get-SlopSpeakableText '**Hi** there 🎤 `code`' | Should -Be 'Hi there code'
    }
    It 'returns empty for blank input' {
        Get-SlopSpeakableText '   ' | Should -Be ''
    }
    It 'caps long text at a word boundary' {
        (Get-SlopSpeakableText ('word ' * 200)).Length | Should -BeLessOrEqual 400
    }
}
Describe 'speech playback' {
    It 'does not speak blank text' {
        $f = [FakeSynth]::new()
        Start-SlopSpeech -Text '  ' -Synthesizer $f | Should -BeFalse
        $f.Spoken.Count | Should -Be 0
    }
    It 'speaks cleaned text asynchronously' {
        $f = [FakeSynth]::new()
        Start-SlopSpeech -Text 'Hello **world**' -Synthesizer $f | Should -BeTrue
        $f.Spoken[0] | Should -Be 'Hello world'
    }
    It 'stops a running utterance' {
        $f = [FakeSynth]::new()
        Stop-SlopSpeech -Synthesizer $f
        $f.Stopped | Should -BeTrue
    }
}
```

- [ ] **Step 2: Run to verify fail** (module missing)

- [ ] **Step 3: Implement `src/Slop.Speech.ps1`** (headless, no WPF)

```powershell
# Local text-to-speech output. Headless: no WPF, no network.
function Get-SlopSpeakableText { ... }
function Get-SlopSpeechSynthesizer { lazy [System.Speech.Synthesis.SpeechSynthesizer]::new() with Rate 1 }
function Start-SlopSpeech { param([AllowEmptyString()][string]$Text, [object]$Synthesizer = (Get-SlopSpeechSynthesizer)) ... }
function Stop-SlopSpeech { param([object]$Synthesizer = $script:SlopSpeechSynthesizer) ... }
```

`Get-SlopSpeakableText` rules: remove code fences and inline backticks (keep inner text), strip `#`, `*`, `_`, `>`, link syntax `[t](u)` -> `t`, drop non-ASCII symbols except letters/digits/punctuation, collapse whitespace, trim; if longer than 400, cut at the last space before 400 and append no ellipsis.

- [ ] **Step 4: Run to verify pass**

- [ ] **Step 5: Commit**

```bash
git add src/Slop.Speech.ps1 tests/slop-speech-check.ps1 src/Slop.ps1
git commit -m "feat(speech): headless SAPI speech module with speakable-text sanitiser"
```

---

### Task 3: Settings toggle wiring

**Files:**
- Modify: `src/Slop.ChatWindow.ps1` (~line 505, after `VoiceEnabledCheck`)
- Modify: `src/Slop.Surfaces.ps1` (Settings `Editable` list, line 19)
- Modify: `src/Slop.ps1` (`Use-SlopChatControls` ~line 593, `Restore-SlopMainChatControls` ~line 662, `Update-SlopVoiceReadinessUi` ~line 1898, `Save-SlopSettings` ~line 1928)
- Test: `tests/slop-surfaces-check.ps1` (or `tests/slop-config-check.ps1` if the surfaces suite has no XAML access)

**Interfaces:**
- Consumes: `speakReplies` key (Task 1).
- Produces: `$script:SpeakRepliesCheck` UI control; Settings contract `Editable` includes `SpeakRepliesCheck`.

- [ ] **Step 1: Write the failing wiring test** - assert the Settings destination contract lists `SpeakRepliesCheck` among `Editable`.

```powershell
It 'Settings contract exposes the speak-replies toggle' {
    (Get-SlopDestinationContract -Name Settings).Editable | Should -Contain 'SpeakRepliesCheck'
}
```

- [ ] **Step 2: Run to verify fail**

- [ ] **Step 3: Implement**
  - XAML after `VoiceEnabledCheck`: `<CheckBox x:Name="SpeakRepliesCheck" Content="Speak replies aloud (local voice, off by default)" Foreground="#B8B8C0" FontSize="11" Margin="6,0,6,6"/>`
  - `Slop.Surfaces.ps1`: add `'SpeakRepliesCheck'` to Settings `Editable`.
  - `Slop.ps1`: reference/null `$script:SpeakRepliesCheck` beside `$script:VoiceEnabledCheck` (lines 593/662); `Update-SlopVoiceReadinessUi`: `$SpeakRepliesCheck.IsChecked = [bool]$cfg.speakReplies`; `Save-SlopSettings`: `$cfg.speakReplies = [bool]$SpeakRepliesCheck.IsChecked` next to `voiceEnabled`.

- [ ] **Step 4: Run to verify pass**

- [ ] **Step 5: Commit**

```bash
git add src/Slop.ChatWindow.ps1 src/Slop.Surfaces.ps1 src/Slop.ps1 tests/slop-surfaces-check.ps1
git commit -m "feat(settings): speak-replies toggle wired to config"
```

---

### Task 4: Stream + exit hooks and live verification

**Files:**
- Modify: `src/Slop.ps1` (`Start-Stream` ~line 2493, stream `'done'` branch ~line 2727, `Invoke-SlopExit` ~line 2778)
- Test: `tests/slop-shell-check.ps1` (source-level guard, matching how the shell suite asserts wiring)

**Interfaces:**
- Consumes: `Start-SlopSpeech`, `Stop-SlopSpeech` (Task 2); `speakReplies` (Task 1).

- [ ] **Step 1: Write the failing guard test** - assert `Slop.ps1` calls `Stop-SlopSpeech` inside `Start-Stream` and `Invoke-SlopExit`, and `Start-SlopSpeech` in the `'done'` branch only when `$script:SlopConfigResult.Config.speakReplies`.

- [ ] **Step 2: Run to verify fail**

- [ ] **Step 3: Implement**
  - Top of `Start-Stream` (after the `IsStreaming` guard): `Stop-SlopSpeech`.
  - `'done'` branch, in the success `else` after `Add-SlopConversationTurn`: `if ($script:SlopConfigResult.Config.speakReplies) { Start-SlopSpeech -Text $script:CurrentAssistantText | Out-Null }`.
  - `Invoke-SlopExit` first line: `Stop-SlopSpeech`.

- [ ] **Step 4: Run to verify pass** - full suite: `pwsh -NoProfile -File ~/.agents/scripts/verify.ps1 -ProjectPath E:\ABIR\Sloppy\public\Sloppy`

- [ ] **Step 5: Live check** - launch `run.cmd`, enable the toggle in Settings, send a message, hear the reply; send another mid-speech, confirm the first stops. Record what you heard in the task notes.

- [ ] **Step 6: Commit**

```bash
git add src/Slop.ps1 tests/slop-shell-check.ps1
git commit -m "feat(voice): speak completed replies, stop on send and exit"
```
