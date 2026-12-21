<p align="center">
  <img src="assets/sloppy.png" alt="Sloppy desktop companion" width="400">
  <br>
  <img src="assets/Sloppy.gif" alt="Sloppy demo - animated desktop companion reacting to agent state" width="400">
</p>

# Sloppy

**A tiny desktop companion that makes your local coding agent visible - and easier to trust.**

Sloppy sits on your desktop as a small animated creature. It changes colour, shape and motion with what your agent is actually doing (thinking, working, waiting for permission, stalled, done), and asks for your approval in plain sight instead of hiding it in a log. Its own brain can run entirely on your PC.

## Download

- **Installer (easiest):** [SloppySetup.exe](https://github.com/shahriarhaqueabir/Sloppy/releases/latest) - pick a folder, done. No admin rights needed.
- **One-liner:**

  ```powershell
  $installer = irm https://raw.githubusercontent.com/shahriarhaqueabir/Sloppy/main/install.ps1
  & ([scriptblock]::Create($installer))
  ```

- **From source:** [clone and run](#from-source) - everything is in this repo.

[![Release](https://img.shields.io/github/v/release/shahriarhaqueabir/Sloppy)](https://github.com/shahriarhaqueabir/Sloppy/releases)
[![CI](https://github.com/shahriarhaqueabir/Sloppy/actions/workflows/ci.yml/badge.svg)](https://github.com/shahriarhaqueabir/Sloppy/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

## What it is

- **A face for your agent.** One signal drives everything: colour, shape and motion always agree with what the agent is really doing.
- **A chat surface you can trust.** Ask questions, approve or reject tool use (Allow once / Reject - never "always allow"), and see what happened.
- **Yours to shape.** Rename it, recolour it, make your own voice personas, pick how it listens and speaks.
- **Private by default.** No account, no telemetry. Tier 1 runs locally; nothing leaves your PC unless you choose a remote provider.

## Install and first run

1. Download `SloppySetup.exe` (or use the one-liner) and pick an install folder.
2. Setup installs the app, the local runtime and the two models (~4 GB), and verifies their checksums.
3. Launch from the Start Menu. The first run is a short conversation with Sloppy:
   **welcome → about you → about me (name, personality, colour) → brain → voice → abilities → a quick tour.**
4. Everything you choose is saved in `data\` - reopen onboarding any time from the tray.

Uninstall from Apps & Features; your `data\` folder (name, personality, personas) is deliberately kept so a reinstall remembers you.

## Requirements

| | Minimum | Recommended |
|---|---|---|
| OS | Windows 10 22H2 / Windows 11, x64 | Windows 11 |
| PowerShell | 7.6+ (`pwsh`) with the matching .NET Desktop Runtime | latest 7.x |
| RAM / disk | 8 GB / ~8 GB free | 16 GB / SSD |
| GPU | not required | NVIDIA (CUDA build used automatically) |
| OpenCode | optional - only for Tier 2 | latest |

Full inventory with failsafes: [docs/setup-requirements.md](docs/setup-requirements.md).

## Two tiers, one app

| | Tier 1 - built-in brain | Tier 2 - OpenCode |
|---|---|---|
| Runs | Bundled llama.cpp + **Gemma-4-E2B Q4_0** on loopback (`127.0.0.1:18080`) | Your existing OpenCode service on loopback (`127.0.0.1:28894` by default) |
| Needs | Nothing - works offline | OpenCode CLI + a configured provider |
| Touches | Read-only local tools, switchable | Whatever OpenCode offers, each gated by a permission card |
| Data | Stays on this PC | Follows your OpenCode provider (a disclosure is shown first) |

The deck's capability switches belong to **Tier 1** and are hidden on Tier 2, where OpenCode owns the harness and its permission model. Every Tier 2 action still passes through OpenCode's Allow once / Reject card.

Voice input: opt-in push-to-talk audio is transcribed locally with Whisper before any text is sent. Spoken replies are optional (off by default).

## Using it

- **Tray:** System Sense, Companion, Edit personality, Change brain, Autostart, Exit.
- **Control deck** (menu button in the chat): Settings · Customize · Privacy · Tools · Control · Exit.
- **In chat:** `/control` lists every command; `/remember <thing>` keeps something in long-term memory; `Sloppy, shutdown` leaves cleanly.

## From source

```powershell
git clone https://github.com/shahriarhaqueabir/Sloppy.git C:\Sloppy
cd C:\Sloppy
git lfs pull
pwsh -NoProfile -File tools\slop-fetch-assets.ps1 -InstallRoot C:\Sloppy -ManifestPath tools\slop-assets.json
pwsh -STA -NoProfile -File src\Slop.ps1
```

Tests: `tests/Slop.Tests.ps1` (Pester 6). Details in [CONTRIBUTING.md](CONTRIBUTING.md) and [docs/architecture.md](docs/architecture.md).

## Status

Working and in active development. Tier 1 is the ready default; Tier 2 is an opt-in upgrade (OpenCode 2.3.2+). The installer is not code-signed yet, so SmartScreen will warn. ARM64 and Windows Server are not supported.

## Links

[Releases](https://github.com/shahriarhaqueabir/Sloppy/releases) · [Architecture](docs/architecture.md) · [Setup requirements](docs/setup-requirements.md) · [Security notes](docs/security/) · [Third-party notices](docs/third-party-notices.md) · [Site](https://shahriarhaqueabir.github.io/Sloppy/)

MIT - see [LICENSE](LICENSE).
