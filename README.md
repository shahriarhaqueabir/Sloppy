<p align="center">
  <img src="assets/sloppy.png" alt="Sloppy desktop companion" width="400">
  <br>
  <img src="assets/Sloppy.gif" alt="Sloppy demo - animated desktop companion reacting to agent state" width="400">
</p>

[![CI](https://github.com/shahriarhaqueabir/Sloppy/actions/workflows/ci.yml/badge.svg)](https://github.com/shahriarhaqueabir/Sloppy/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](https://github.com/shahriarhaqueabir/Sloppy/blob/main/LICENSE)
[![Release](https://img.shields.io/github/v/release/shahriarhaqueabir/Sloppy)](https://github.com/shahriarhaqueabir/Sloppy/releases)
[![PowerShell](https://img.shields.io/badge/PowerShell-7.6+-0078D4?logo=powershell&logoColor=white)](#)
[![Platform](https://img.shields.io/badge/Platform-Windows-0078D6?logo=windows&logoColor=white)](#)
[![Stars](https://img.shields.io/github/stars/shahriarhaqueabir/Sloppy?logo=github)](https://github.com/shahriarhaqueabir/Sloppy/stargazers)
[![Issues](https://img.shields.io/github/issues/shahriarhaqueabir/Sloppy)](https://github.com/shahriarhaqueabir/Sloppy/issues)
[![Last commit](https://img.shields.io/github/last-commit/shahriarhaqueabir/Sloppy)](https://github.com/shahriarhaqueabir/Sloppy/commits/main)
[![PRs welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](CONTRIBUTING.md)
[![UI: WPF](https://img.shields.io/badge/UI-WPF-512BD4?logo=dotnet&logoColor=white)](#)
[![Site](https://img.shields.io/badge/Site-live-4F46E5)](https://shahriarhaqueabir.github.io/Sloppy/)

[Portfolio](https://shahriarhaqueabirportfolio.vercel.app/) · [Blog](https://shahriarhaque.hashnode.dev/) · [GitHub](https://github.com/shahriarhaqueabir) · [LinkedIn](https://www.linkedin.com/in/shahriarhaqueabir) · [DEV](https://dev.to/shahriarhaqueabir)

## Meet Sloppy

Sloppy is a little creature on your desktop. It blinks, stretches, wanders a few inches to the left, thinks better of its choices, and comes back. It's not a chat window you open once and forget about - it hangs out with you, the way a pet shares a room without needing anything from you most of the time.

If you're old enough to have feelings about Clippy, you already have the idea of it:


Sloppy is the face, not the whole machine: a WPF / PowerShell front end draws Sloppy, the chat surface and the state signals, and the LLM brain does the thinking behind it.

- **Three views.** Ball (just Sloppy), Chat (Extended pane beside it), and Full (chat fills the work area of the display it's on, still draggable).
- **One signal, one face.** Incoming agent events are stored with an identity, priority and lifetime, then resolved into a single effective signal - lower priority wins, newest breaks ties. Colour, shape and motion all follow that one signal, so Sloppy can't disagree with the agent it represents.
- **A control deck, not a config file hunt.** One toolbar - Overview, Settings, Customize, Privacy, Tools & Skills, Exit - hidden until you open it from the header. Brain and Under the hood live inside Settings; Data lives inside Privacy.
- **Yours to shape.** Rename it, recolour it, build your own voice personas (four built-ins to start from), dial the chat surface's transparency, and decide exactly what it can touch.
- **A clean exit.** Say or type `Sloppy, shutdown`, then confirm with `yes`, `y` or `confirm`. Teardown stops timers, cancels the stream, rejects pending approvals, deletes the OpenCode session, closes chat, stops any local model it started, and shuts the app down. It never kills the process.

## Who it's for

- People who like a bit of company while they work.
- People who want something small and friendly, not another giant chat window.
- People who secretly miss Clippy and are finally ready to admit it.

## How to install

You need Windows, an internet connection, and PowerShell 7.6 or newer. The app declares the 7.6 requirement itself (`#requires -Version 7.6` in `src/Slop.ps1`); the packaged setup will try to install it with `winget` if it's missing. If `winget` is unavailable, or an older PowerShell 7 is already installed, install 7.6+ manually (`winget install Microsoft.PowerShell`, or the MSI from the PowerShell releases page) and re-run setup. The git bootstrap never installs PowerShell for you.

```powershell
$installer = irm https://raw.githubusercontent.com/shahriarhaqueabir/Sloppy/main/install.ps1
& ([scriptblock]::Create($installer))
```

You can also grab [SloppySetup.exe](https://github.com/shahriarhaqueabir/Sloppy/releases/tag/v0.5.3) directly from the release and double-click it.

1. The bootstrap downloads `SloppySetup.exe` from the `v0.5.3` release and verifies it against the release's `SHA256SUMS.txt`. If the asset is missing, unverified, or the download fails, it falls back to the git bootstrap.
2. The fallback is a git bootstrap: clone, `git lfs pull` for the runtime binaries, download the models (bundled voice from the Sloppy release, Gemma from Google's official repo), Start Menu shortcut. That path needs `git`, `git-lfs` and PowerShell 7.6+.
3. Pick one folder. Everything lives there: app, runtime, models, and Sloppy's `data\` folder (`config.json`, `persona.md`, `personas.json`).
4. Setup downloads and SHA-256-verifies the brains: `gemma-4-E2B_q4_0-it.gguf` and `ggml-small.bin` for voice input. Budget about 4 GB.
5. Launch from the Start Menu. No console window; you get SLOPPY and a tray icon.

To skip the folder picker and add a desktop shortcut, pass parameters to the same one-liner: `-InstallDir 'D:\Sloppy' -DesktopShortcut`.

No GPU required. The app prefers the bundled CUDA runtime when an NVIDIA GPU is present and falls back to the CPU build otherwise.

Uninstall later from Apps & Features. `data\config.json`, `data\persona.md` and `data\personas.json` are left behind on purpose, so a reinstall keeps your buddy's name and personality.

## Stack

| Layer | Technology | Notes |
|---|---|---|
| UI | PowerShell 7.6 + WPF/XAML | Native Windows companion |
| Tier 1 | llama.cpp b12676 + Gemma-4-E2B Q4_0 GGUF | Local default brain |
| Tier 2 | OpenCode service + SSE | Agentic tools, permissions, audit |
| Voice | whisper.cpp + ggml-small | Local speech-to-text only |
| Tests | Pester 6 | Headless contracts + shell checks |

## Frontend

The front end is PowerShell 7.6 running a WPF application (`src/Slop.ps1` is the entry point). It is one process drawing two surfaces:

- **The body** - a compact, always-on-top window with an organic membrane body (`Slop.Frame.ps1`), a particle "face" (`Slop.Face.ps1`), idle life and tricks (`Slop.Motion.ps1`), and a tray icon.
- **The chat surface** (`Slop.ChatWindow.ps1`) - three views: Ball (Sloppy only), Chat (Extended pane beside Sloppy) and Full (chat fills the work area of the current display). It holds the transcript, the composer, approval cards, and the control deck.
- **One deck.** Overview, Settings, Customize, Privacy, Tools & Skills and Exit all render inside the same deck body - there is no separate overlay page. Brain and Under the hood are folded into Settings, and Data into Privacy.

Everything is wired in `Slop.ps1`: window placement and dragging (`Slop.PaneMovement.ps1`), the deck (`Slop.ControlDeck.ps1`), design tokens (`Slop.Design.ps1`), and the signal-to-colour/shape/motion mapping. There is no web view, no Electron, and no browser engine - plain WPF controls.

## Backend

"Backend" here means local processes and modules, not a server you log into:

- **Tier 1 brain** - `runtime\llama-b12676-bin-win-*\llama-server.exe` serving `gemma-4-E2B_q4_0-it.gguf` on `127.0.0.1:18080`. `src/Slop.LocalModel.ps1` starts it, verifies it owns the process on that port (exe path, model argument, loopback listener, health probe), and stops only what it started or adopted.
- **Tier 2 harness** - the OpenCode service (loopback HTTP + SSE, default `127.0.0.1:28894`), reached through `src/Slop.OpenCode.ps1` and `src/Slop.Adapter.OpenCode.ps1`.
- **Voice** - `runtime\whisper\whisper-cli.exe` plus `ggml-small.bin`, invoked per utterance by `src/Slop.Audio.ps1`. Audio is written to a temp WAV, transcribed locally, and the WAV is deleted.
- **State** - `data\config.json` (settings), `data\persona.md` (your voice overlay) and `data\personas.json` (your custom personas), written atomically with a `.bak` copy, plus `data\runtime-identity.md` (generated: the runtime identity layer the OpenCode agent loads).

Voice input: opt-in push-to-talk audio is transcribed locally by the bundled Whisper small setup before it goes through the same text path. No spoken replies.

## Tier 1

The built-in brain. `llama.cpp` b12676 serves Gemma-4-E2B Q4_0 on loopback, so nothing you type, and nothing it reads, leaves this PC.

It can call a read-only tool catalog, but only the parts your switches in **Tools & Skills** allow:

`search_files`, `read_file`, `list_dir`, `grep_text`, `read_file_range`, `list_tree`, `memory_list`, `memory_read`, `get_time`, `system_info`, `battery_status`, `port_listeners`, `process_list`.

**How a tool call happens:** you ask something → the model replies with a tool call (a tool name plus JSON arguments) → Sloppy checks that the tool was offered this turn, checks the path against its policy, runs it locally and sends the result back to the model → the model writes its answer. The system prompt states the live tool list, so the model is never told it has a tool that was switched off. A turn allows at most six tool calls or sixty seconds; after that the tools are withdrawn and the model must answer with what it has. File reads are capped (4,000 characters, 2 MB per file, 50 search hits, 30 grep hits across 20 files, 100 tree entries).

There is no web, shell, write, delete or subagent tool by construction - the read-only promise is structural, not prompt-based.

## Tier 2

The OpenCode harness. Sloppy becomes a thin front for the local OpenCode service (loopback HTTP plus SSE, default `http://127.0.0.1:28894`) and defines no tools or switches of its own:

- **Settings come from OpenCode.** The agent (`sloppy`), model, provider and their capabilities are read from the running service, and permissions come from OpenCode's own configuration (`~/.config/opencode/opencode.jsonc` plus the project's `.opencode/opencode.jsonc`). The deck hides the capability switches on this tier because OpenCode owns the harness.
- **The credential stays OpenCode's.** Sloppy reads the service password from `~/.config/opencode/service.json` (or `OPENCODE_PASSWORD`) at request time, requires a loopback URL, and never writes the password to its config, a URL or a log.
- **Approvals stay yours.** When OpenCode asks for permission, Sloppy shows an in-chat card with Allow once / Reject - never "always allow" - and a generation guard stops a late click from approving a newer turn.

## Permissions and safety

The deck's switches belong to **Tier 1**, the built-in brain, and are hidden on Tier 2, where OpenCode owns the harness and its permission model. Every Tier 1 tool is read-only; there are no web, shell, write, delete or subagent tools:

| Switch | Effect on Tier 1 |
|---|---|
| `workspaceFiles` | Lets the built-in brain call the file tools inside the Sloppy folder, plus `memory_list` / `memory_read` for its own memory folder |
| `externalFolders` | Also lets the file tools read outside it, except protected credential stores |
| `systemTools` | Lets it read local machine status: time, CPU/memory/disk, battery, listening ports, running processes |

All three start off, so the built-in brain begins with no tools. The other four stored switches (`webAccess`, `shellCommands`, `skillsPlugins`, `subagentsTasks`) only shape the generated OpenCode profile preview; they are not shown because they cannot grant anything Tier 1 does not have.

On Tier 2, every agent action passes through OpenCode's permission request, which Sloppy renders as an Allow once / Reject card. The bundled `sloppy` agent ships under `.opencode\` with hard denies for credential stores and private fetch targets; the Start action of `tools/slop-control.ps1` installs it as the fallback when your service has no config of its own.

## Onboarding

First launch opens a four-step wizard (`src/Slop.Onboarding.ps1`):

1. **Name** - what to call your companion, and (optionally) what to call you.
2. **Colour** - one of six identity swatches, with a live Sloppy preview.
3. **Voice** - a persona (four built-ins, or one you made in Customize) shown with its tagline and sample line, plus free-text instructions to keep.
4. **Brain** - Built-in (offline, recommended), Custom (local OpenAI-compatible endpoint), or OpenCode with a local or remote provider (remote shows a disclosure first), with an Advanced setup expander.

The result is written to `data\config.json` and `data\persona.md`. You can re-run it any time from the tray (**Restart onboarding**, **Edit personality**, **Change brain**), and it reopens automatically if the config becomes invalid.

## Commands and control

**Tray menu:** Restore · System Sense (on/off) · Companion (on/off) · Edit personality · Change brain · Restart onboarding · Autostart (on/off) · Sleep model · Exit.

**Control deck** (header toggle, hidden until opened): Overview, Settings, Customize, Privacy, Tools & Skills, Exit. Brain and Under the hood are folded into Settings, Data into Privacy. On Tier 2 the Tools & Skills switches are replaced by a read-only summary of OpenCode's agent, MCP servers, skill roots and permission rules.

**Chat commands:**

- Slash tricks - `/jump`, `/dance`, `/spin`, `/wave`, `/nod`, `/no`, `/wiggle`, `/bow`, `/startle`, `/sleepy`, `/peekaboo`, `/celebrate`, `/flip`, `/stretch`, `/squish`, `/beckon`, `/pop`, `/heartbeat`, `/saturn`, `/tornado`, `/rosette`, `/lotus`, `/weave`, `/bloom`, `/comet`, `/strobe`, `/cascade`, or `/trick <name>`. Each one choreographs Sloppy and the orb field together; the app intercepts them before they reach the model.
- Orb previews - every dot pattern is its own command (`/heart`, `/vortex`, `/spiro-rose`, ...), with `/orbs` to list them and `/orb <pattern>` as the explicit form. `/wave` stays a trick, so use `/orb wave` for the orb.
- Feel states - `/feel <state>` plays one emotional, cognitive or system identity as an orb sequence plus a bounded body behaviour (`/feel happy`, `/feel thinking`, `/feel error`, ...); `/feels` lists them all.
- `Sloppy, shutdown` - then `yes`, `y` or `confirm` to exit cleanly.
- The mic button - push-to-talk voice note, transcribed locally, then sent as text.

**Developer control:** `pwsh -File tools/slop-control.ps1 -Action Start|Stop|Status` starts/stops the app and reports the OpenCode service URL.

## Architecture

Sloppy is deliberately thin: it owns the face and the request lifecycle, not a second tool or permission engine.

```text
WPF shell (Slop.ps1)
  Sloppy + chat + deck + signals
        |
        |  route decision (Slop.Route.ps1)
        +--> Tier 1: llama-server 127.0.0.1:18080
        |      read-only tools, bounded loop
        |
        +--> Tier 2: OpenCode service 127.0.0.1:28894 (HTTP + SSE)
               sessions - agents - tools - permissions - MCP
        |
  Slop.Lifecycle.ps1  phases, generation guard, SSE parsing, cancellation
```

The request lifecycle has a generation guard at both enqueue and dequeue, token-aware reads (a stalled server cannot freeze the UI), and unconditional disposal. The Tier 2 bridge subscribes to SSE before prompting, filters to a nine-type event allowlist, matches the session id exactly, and never logs raw event payloads. The full design record is in [docs/architecture.md](docs/architecture.md).

## Scaffolding

```text
Sloppy/
  src/         PowerShell + WPF app (Slop.ps1 entry point, one module per concern)
  agent/       Sloppy's identity pack: SLOPPY.md, BRAND.md, abilities/
  runtime/     bundled llama.cpp builds (Git LFS), downloaded model weights
  installer/   Inno Setup script (Sloppy.iss)
  tools/       install, asset fetch, preflight, process control, verifiers
  tests/       Pester 6 suites (*-check.ps1)
  docs/        architecture, product direction, security notes, plans
  data/        local user data: config.json, persona.md, personas.json, runtime-identity.md (created at runtime)
  assets/      hero art and sloppy.ico
install.ps1, install.cmd, run.cmd, run.vbs   bootstrap and launchers at the root
```

## Verify it yourself

```powershell
pwsh -NoProfile -Command "Import-Module Pester -MinimumVersion 6.0; Invoke-Pester -Path 'tests/Slop.Tests.ps1' -CI -Output Detailed"
pwsh -NoProfile -File tools/verify-geometry.ps1
pwsh -NoProfile -File tools/verify-motion.ps1   # live UI: expand, send, stream, drag, collapse
```

## CTA

Install it, name Sloppy, and tell it what to do. If something feels off or a tool misbehaves, open an issue on the repo with the exact command and the output you saw - that is what gets fixed.

## Links

- [Releases](https://github.com/shahriarhaqueabir/Sloppy/releases)
- [Architecture](docs/architecture.md)
- [Technical showcase](docs/SHOWCASE.md)
- [Product direction](docs/product-direction.md)
- [Security notes](docs/security/)
- [Third-party notices](docs/third-party-notices.md)
- [OpenCode](https://opencode.ai/) · [llama.cpp](https://github.com/ggml-org/llama.cpp) · [whisper.cpp](https://github.com/ggml-org/whisper.cpp)
- License: MIT - see [LICENSE](LICENSE).
