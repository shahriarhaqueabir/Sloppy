<p align="center">
  <img src="assets/sloppy.png" alt="Sloppy desktop companion" width="400">
</p>
</p>

# Sloppy

**A tiny desktop companion with an LLM brain of its own - and it can connect to and run your OpenCode sessions too.**

Sloppy sits on your desktop as a small animated creature that thinks locally: it chats, searches and reads the files you point it at, checks your machine, remembers things, and speaks and listens. When you run OpenCode, it connects to your local service and drives real sessions - with every tool call shown as a card you answer Allow once or Reject.

[![Release](https://img.shields.io/github/v/release/shahriarhaqueabir/Sloppy)](https://github.com/shahriarhaqueabir/Sloppy/releases)
[![CI](https://github.com/shahriarhaqueabir/Sloppy/actions/workflows/ci.yml/badge.svg)](https://github.com/shahriarhaqueabir/Sloppy/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

**[Download](#download)** · **[Features](#features)** · **[Two brains](#two-brains-one-sloppy)** · **[Security & privacy](#security--privacy)** · **[Run from source](#run-from-source)** · **[About](#about--contact)**

## Download

| | |
|---|---|
| **Installer (easiest)** | [SloppySetup.exe](https://github.com/shahriarhaqueabir/Sloppy/releases/latest) - pick a folder, done. No admin rights needed. |
| **One-liner** | see below |
| **From source** | [run from source](#run-from-source) |

```powershell
$installer = irm https://raw.githubusercontent.com/shahriarhaqueabir/Sloppy/main/install.ps1
& ([scriptblock]::Create($installer))
```

The installers download the runtime and the two models (~4 GB) from official sources and verify their checksums.

## Features

- **A companion first.** A nine-action idle life, System Sense alerts (CPU, RAM, disk, battery, thermal, network, firewall) and gentle Companion nudges - both opt-in.
- **Voice, locally.** Opt-in push-to-talk audio is transcribed locally with Whisper before any text is sent; spoken replies are optional.
- **Memory that carries.** `/remember <thing>` keeps something long-term, and a compact memory digest rides into both tiers.
- **Yours to shape.** Rename it, recolour it, make your own voice personas, share a little profile, pick how it listens and speaks.
- **Private by default.** No account, no telemetry. Tier 1 runs locally; nothing leaves your PC unless you choose a remote provider.
- **A face for your agent.** When OpenCode is connected, one signal drives everything: colour, shape and motion always agree with what the agent is really doing.
- **You approve tool use.** OpenCode tool calls become cards: Allow once or Reject - never "always allow".

## What it can do

- **Look around your PC** - find files by name, search inside them, list folders, read a file (or a slice of a long one), and check the machine: time, battery, ports, processes.
- **Read, summarise, or read it out** - ask for a summary, or have it go through a file from start to end; spoken replies are opt-in.
- **Remember** - `/remember` keeps a fact across chats, and its memory digest follows it into both tiers.
- **Do bigger jobs through OpenCode** - edit files, run commands, search the web and hand you links. Each of those arrives as a card you answer **Allow once** or **Reject**.

The built-in brain can only look and read - it has no write, delete or shell tool at all. Changing anything on your PC happens only through OpenCode, with your permission each time.

## Two brains, one Sloppy

| | Tier 1 - built-in brain | Tier 2 - OpenCode |
|---|---|---|
| Runs | Bundled llama.cpp + **Gemma-4-E2B Q4_0** on loopback (`127.0.0.1:18080`) | Your existing OpenCode service on loopback (`127.0.0.1:28894` by default) |
| Needs | Nothing - works offline | OpenCode CLI + a configured provider |
| Touches | Read-only local tools, switchable | Whatever OpenCode offers, each gated by a permission card |
| Data | Stays on this PC | Follows your OpenCode provider (a disclosure is shown first) |

Tier 1 is the ready default with a 16k context and a CPU fallback if the GPU build cannot start. Tier 2 is the opt-in upgrade, pinned to the app workspace. The deck's capability switches belong to **Tier 1** and are hidden on Tier 2, where OpenCode owns the harness and its permission model.

## Demos

<p align="center">
  <img src="assets/sloppy-demo-1.gif" alt="Sloppy demo 1" width="320">
  <img src="assets/sloppy-demo-2.gif" alt="Sloppy demo 2" width="320">
</p>

## Looks

<p align="center">
  <img src="assets/sloppy-green.png" alt="Sloppy in green" width="200">
  <img src="assets/sloppy-plum.png" alt="Sloppy in plum" width="200">
  <img src="assets/sloppy-jump.png" alt="Sloppy mid-jump" width="200">
</p>

## Security & privacy

- **No account, no telemetry.** Sloppy never phones home; update checks happen only when you click.
- **Loopback only.** The local brain and the OpenCode service are `127.0.0.1` services. Sloppy never stores your OpenCode password - it reads OpenCode's own service config.
- **Remote only on request.** A remote provider gets a disclosure first, and you can decline.
- **You approve tool use.** OpenCode enforces its permission model; Sloppy only ever replies `once` or `reject`.
- **Tier 1 is structurally read-only.** There is no write, delete or exec tool; credential stores and network paths are refused.
- **Verified assets.** Model weights come from official sources and are SHA-256 checked.

Details: [architecture](docs/architecture.md) · [setup requirements](docs/setup-requirements.md) · [third-party notices](docs/third-party-notices.md)

## Requirements

| | Minimum | Recommended |
|---|---|---|
| OS | Windows 10 22H2 / Windows 11, x64 | Windows 11 |
| PowerShell | 7.6+ (`pwsh`) with the matching .NET Desktop Runtime | latest 7.x |
| RAM / disk | 8 GB / ~8 GB free | 16 GB / SSD |
| GPU | not required | NVIDIA (CUDA build used automatically) |
| OpenCode | optional - only for Tier 2 | latest |

## Run from source

```powershell
git clone https://github.com/shahriarhaqueabir/Sloppy.git C:\Sloppy
cd C:\Sloppy
git lfs pull
pwsh -NoProfile -File tools\slop-fetch-assets.ps1 -InstallRoot C:\Sloppy -ManifestPath tools\slop-assets.json
pwsh -STA -NoProfile -File src\Slop.ps1
```

Useful commands:

```powershell
pwsh -File tools\slop-control.ps1 -Action Start    # launch through the control script
pwsh -File tools\slop-control.ps1 -Action Status   # is it running?
pwsh -File tools\slop-preflight.ps1                # Tier 1 readiness report
Invoke-Pester -Path tests                         # the full test suite
```

First run is a short conversation: welcome, about you, about me (name, personality, colour), brain, voice, abilities, a quick tour. Everything is saved in `data\`; reopen onboarding any time from the tray. `Sloppy, shutdown` (then yes) leaves cleanly.

## Status

Working and in active development. Latest release: **v0.6.0 - the identity update** (persona library, profile and memory in both tiers, a 12-state presence model, Tier 2 workspace pinning, 16k context). Multi-language TTS/STT and automatic session memory are next. The installer is not code-signed yet, so SmartScreen will warn. ARM64 and Windows Server are not supported.

## About & contact

Built by [shahriarhaqueabir](https://github.com/shahriarhaqueabir). Landing page: [shahriarhaqueabir.github.io/Sloppy](https://shahriarhaqueabir.github.io/Sloppy/).

Bugs and questions: [GitHub Issues](https://github.com/shahriarhaqueabir/Sloppy/issues). Contributions: see [CONTRIBUTING.md](CONTRIBUTING.md).

## License

MIT - see [LICENSE](LICENSE).
