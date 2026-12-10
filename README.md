<p align="center">
  <img src="assets/sloppy.png" alt="Sloppy desktop companion" width="400">
  <br>
  <img src="assets/Sloppy.gif" alt="Sloppy demo - animated desktop companion reacting to agent state" width="400">
</p>

# Sloppy

[![CI](https://github.com/shahriarhaqueabir/Sloppy/actions/workflows/ci.yml/badge.svg)](https://github.com/shahriarhaqueabir/Sloppy/actions/workflows/ci.yml)

A tiny desktop companion for Windows. Sloppy sits on your desktop as an animated pea, chats with you, and can act as a thin, safety-first front end for a local coding agent. It ships with its own small language model, so it works out of the box, and can route to [OpenCode](https://opencode.ai/) when you want agentic tools and permissions.

Local-first by construction: the built-in brain is a `llama.cpp` server bound to loopback, and the OpenCode service, when connected, is reached over loopback HTTP too.

## Meet Sloppy

There's a little creature on your desktop. It blinks, stretches, wanders a few inches to the left, thinks better of it, and comes back. It's not a chat window you open once and forget about - it hangs out with you, the way a cat shares a room without needing anything from you.

If you're old enough to have feelings about Clippy, you already have the shape of it:

| The ancestor | What Sloppy kept from it |
|---|---|
| **Clippy** | The nerve to live on your desktop and offer to help |
| **Tamagotchi** | A little life you keep - looks, moods, a personality you shape |
| **Pokémon** | It's *yours*. You name it. You decide what it becomes |

Sloppy is the face, not the whole machine. A WPF / PowerShell front end (PowerShell 7.6+) draws the pea, the chat surface and the state signals; the brain does the thinking behind it.

- **Three views.** Ball (just the pea), Chat (Extended pane beside it), and Full (chat fills the work area of the display it's on, still draggable).
- **One signal, one face.** Incoming agent events are stored with an identity, priority and lifetime, then resolved into a single effective signal - lower priority wins, newest breaks ties. Colour, shape and motion all follow that one signal, so the pea can't disagree with the agent it represents.
- **A control deck, not a config file hunt.** Six sections: Overview, Settings, Data, Tools & Skills, Under the hood, Exit.
- **Yours to shape.** Rename it, recolour it, pick a personality preset (calm, playful, curious, professional), and decide exactly what it can touch.
- **A clean exit.** Say or type `Sloppy, shutdown`, then confirm with `yes`, `y` or `confirm`. Teardown stops timers, cancels the stream, rejects pending approvals, deletes the OpenCode session, closes chat, stops any local model it started, and shuts the app down. It never kills the process.

## First 10 minutes

You need Windows, an internet connection, and PowerShell 7.6 or newer. The app declares the 7.6 requirement itself (`#requires -Version 7.6` in `src/Slop.ps1`); the packaged setup will try to install it with `winget` if it's missing. If `winget` is unavailable, or an older PowerShell 7 is already installed, install 7.6+ manually (`winget install Microsoft.PowerShell`, or the MSI from the PowerShell releases page) and re-run setup. The git bootstrap never installs PowerShell for you.

```powershell
$installer = irm https://raw.githubusercontent.com/shahriarhaqueabir/Sloppy/main/install.ps1
& ([scriptblock]::Create($installer))
```

You can also grab [SloppySetup.exe](https://github.com/shahriarhaqueabir/Sloppy/releases/tag/v0.3.0) directly from the release and double-click it.

1. The bootstrap downloads `SloppySetup.exe` from the `v0.3.0` release. If the asset is missing or the download fails, it falls back to the git bootstrap.
2. The fallback is a git bootstrap: clone, `git lfs pull`, Start Menu shortcut. That path needs `git` and `git-lfs` on PATH.
3. Pick one folder. Everything lives there: app, runtime, models, and Sloppy's `data\` folder (`config.json`, `persona.md`).
4. Setup downloads and SHA-256-verifies the brains: `Qwen3.5-2B-Q4_K_M.gguf` (1,312,164,352 bytes) and `ggml-small.bin` for voice input (487,601,967 bytes). Budget about 2 GB.
5. Launch from the Start Menu. No console window; you get the pea and a tray icon.

No GPU required. The app prefers the bundled CUDA runtime when an NVIDIA GPU is present and falls back to the CPU build otherwise. First run uses the built-in brain with three read-only file tools. To connect OpenCode instead, do it in the control deck when you want Tier 2.

To skip the folder picker and add a desktop shortcut:

```powershell
$installer = irm https://raw.githubusercontent.com/shahriarhaqueabir/Sloppy/main/install.ps1
& ([scriptblock]::Create($installer)) -InstallDir 'D:\Sloppy' -DesktopShortcut
```

Uninstall later from Apps & Features. `data\config.json` and `data\persona.md` are left behind on purpose, so a reinstall keeps your buddy's name and personality.

## How it works

Two brains behind one face:

- **Tier 1 (default, `brain: "builtin"`).** `llama.cpp` b12676 serving Qwen3.5-2B Q4_K_M on loopback. It has exactly three read-only file tools - `search_files`, `read_file`, `list_dir` - and there are no write, delete or exec tools by construction.
- **Tier 2 (opt-in).** A local OpenCode service over loopback HTTP plus SSE (default `http://127.0.0.1:28894`). Sessions, tools, providers and permissions belong to OpenCode. Sloppy forwards your message and renders the result.

Voice input: opt-in push-to-talk audio is transcribed locally by the bundled Whisper small setup before it goes through the same text path. No spoken replies.

When OpenCode asks for permission, the request becomes an in-chat card with **Allow once** or **Reject**. Those two are the only decisions reachable from the UI - there is no "always allow". Each card carries a generation number, so a late click on an old card cannot approve a newer turn.

## Permissions and safety

All six capability toggles are `false` by default:

| Toggle | Maps to OpenCode permission |
|---|---|
| `workspaceFiles` | `read` |
| `webAccess` | `webfetch` |
| `shellCommands` | `shell` |
| `skillsPlugins` | `tool.use` |
| `subagentsTasks` | `subagent` |
| `externalFolders` | `external_directory` |

The generated OpenCode profile starts from deny rules, including credential stores such as `**/.config/gcloud/*`. Capabilities are opted into one at a time, and every agent action still passes through OpenCode's permission request.

## Verify it yourself

```powershell
# Pester aggregate (Pester 6+)
pwsh -NoProfile -Command "Import-Module Pester -MinimumVersion 6.0; Invoke-Pester -Path 'tests/Slop.Tests.ps1' -CI -Output Detailed"

# Geometry verifier
pwsh -NoProfile -File tools/verify-geometry.ps1

# Live UI verifier: expand, maximize, send, stream, drag, collapse
pwsh -NoProfile -File tools/verify-motion.ps1
```

## Stack

| Layer | Technology | Notes |
|---|---|---|
| UI | PowerShell 7.6 + WPF/XAML | Native Windows companion |
| Tier 1 | llama.cpp b12676 + Qwen3.5-2B Q4_K_M GGUF | Local default brain |
| Tier 2 | OpenCode service + SSE | Agentic tools, permissions, audit |
| Tests | Pester 6 | Headless contracts + shell checks |

## Who it's for

- People who like a bit of company while they work.
- People who want something small and friendly, not another giant chat window.
- People who enjoy poking at settings until a thing feels like theirs.
- People who secretly miss Clippy and are finally ready to admit it.

## Docs

- [Architecture](docs/architecture.md)
- [Technical showcase](docs/SHOWCASE.md)
- [Product direction](docs/product-direction.md)
- [Security notes](docs/security/)

## What it is not

Not a model, not a standalone chatbot, not a hosted service. Sloppy is a desktop front end; capability and safety policy live in the brain it talks to. The companion is still early - shipped behaviour is documented in the architecture notes, not in marketing copy.

## License

MIT - see [LICENSE](LICENSE). The desktop icon ships as `assets/sloppy.ico`.
