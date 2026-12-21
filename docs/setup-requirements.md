# Sloppy Setup Requirements & Failsafe Contract

**Status:** draft v0.2 - three failsafes from v0.1 are now implemented (WPF boot message, WSH-free launcher, CPU retry); the rest is still definition only.
**Date:** 2026-12-21
**Scope:** what every end user needs to install, launch and use Sloppy - by setup EXE, by the
PowerShell one-liner, or by hand from source - plus what Sloppy must do when a piece is missing.

Legend: ✅ enforced or verified in code today · 🧭 proposed, needs Hawk's decision · ⚠️ known gap

---

## 1. Support baseline (the default standard)

| Level | Definition |
|---|---|
| **Supported** | Windows 10 22H2 or Windows 11, x64, interactive desktop session, PowerShell 7.6+ x64 with WPF available, 8 GB RAM, local writable folder, internet during install |
| **Best effort** | NVIDIA GPU acceleration (CUDA build ships, driver decides), voice input (any Windows capture device), speech output (installed SAPI voices), Tier 2 (OpenCode present and configured) |
| **Unsupported** | ARM64 Windows, Windows Server / no desktop shell, 32-bit, non-Windows, portable-copy installs, running from a UNC/network share or a synced OneDrive folder |

Sloppy is a WPF desktop app: it needs a real desktop session with a shell (tray, window station),
not a service session.

## 2. Minimum requirements (hard gates)

| # | Requirement | Why | Check | Status |
|---|---|---|---|---|
| 1 | Windows 10 22H2+ / Windows 11, **x64** | llama.cpp and whisper.cpp binaries are win-x64; WPF is Windows-only | OS version + `[Environment]::Is64BitOperatingSystem` | ✅ binaries · 🧭 OS floor |
| 2 | **PowerShell 7.6+** (`pwsh`) x64 | `#requires -Version 7.6` in `src/Slop.ps1`, `tools/slop-preflight.ps1`, `tools/slop-fetch-assets.ps1` | `$PSVersionTable.PSVersion` | ✅ |
| 3 | **.NET Desktop Runtime** matching pwsh's .NET major (7.6 → .NET 10) | WPF (`PresentationFramework`, `PresentationCore`, `WindowsBase`, `System.Xaml`) | `Add-Type -AssemblyName PresentationFramework` | 🧭 not checked anywhere |
| 4 | ~**8 GB free disk** | install ≈ 4.2 GB steady (payload ≈ 0.35 GB + models ≈ 3.83 GB) plus a transient `.part` copy during download | `Get-PSDrive` free space | 🧭 |
| 5 | **8 GB RAM minimum, 16 GB recommended** | Gemma-4-E2B Q4_0 ≈ 3.35 GB weights + 8k context + WPF host | `Get-CimInstance Win32_ComputerSystem` | 🧭 estimate, needs measurement |
| 6 | Local, writable install folder | `data\` is written at first run; binaries execute from it | create/write probe | ✅ installer is per-user |
| 7 | Internet during install | two model downloads (§7); re-runs reuse verified files | manifest fetch | ✅ |
| 8 | Free loopback ports **18080** (Tier 1) and **28894** (Tier 2 default) | llama-server and the OpenCode service | `Get-NetTCPConnection -State Listen` | ✅ Tier 1 refuses a busy port |

No GPU, no microphone and no OpenCode are required for the default Tier 1 experience.

## 3. Install prerequisites by method

| Method | What the user needs | What is done for them |
|---|---|---|
| **SloppySetup.exe** (release) | PowerShell 7.6+ (installer offers `winget install Microsoft.PowerShell` if missing), internet | per-user install, Start Menu shortcut, model download |
| **`install.ps1` one-liner** | PowerShell 7.6+ to run it; internet | downloads and SHA-256-verifies `SloppySetup.exe` from the release; falls back to source install |
| **`install.cmd`** (double-click) | nothing but Windows | uses `pwsh` if present, else Windows PowerShell 5.1 to run `install.ps1` |
| **Source install (git bootstrap)** | `git`, `git-lfs`, PowerShell 7.6+, internet | clone, `git lfs pull`, model download |
| **Manual from a checkout** | `git` + `git-lfs` (once, to get runtime binaries), PowerShell 7.6+ | `git lfs pull`, then fetch models (§7) |

The source-install fallback is the only path that needs `git`/`git-lfs`; the packaged setup does not.

## 4. Additional installations (feature-gated, never required to start)

| Feature | Extra install | Notes |
|---|---|---|
| **Tier 2** (OpenCode harness) | OpenCode **≥ 2.3.2** (verified 2.4.2), running local service | Not bundled. Sloppy talks to it over loopback HTTP+SSE (`127.0.0.1:28894` by default). Needs a provider/model configured in OpenCode and a credential in `~/.config/opencode/service.json` or `OPENCODE_PASSWORD`. The `opencode` CLI on PATH enables `tools/slop-control.ps1` to start the service and install the fallback agent config. |
| **GPU acceleration** | NVIDIA GPU + a driver supporting CUDA 13.5 | The CUDA build ships; `nvidia-smi` or an NVIDIA display adapter selects it, CPU build otherwise. No CUDA toolkit install needed. |
| **Voice input** | A Windows microphone (capture device) | whisper.cpp + `ggml-small.bin` ship/download. Muted device is detected and warned about. |
| **Speech output** | Windows SAPI voices (Ava and friends ship with Windows) | Optional extra voices are a Windows setting. |
| **Development / build** | Pester 6, Inno Setup 6.5.4+ | Tests and installer compilation only. |

## 5. Optional installations

- Extra SAPI voices, a better microphone, an NVIDIA GPU.
- A desktop shortcut (installer checkbox, unchecked by default).
- Autostart at login (app setting, off by default).
- A custom OpenCode agent config (Sloppy's bundled fallback is used only when none exists).
- Qwen3.5-2B or another GGUF as an alternative Tier 1 model, and a `mmproj` for future multimodal - neither is bundled.

## 6. Bundled payload inventory

The setup EXE carries (~0.35 GB, measured):

| Component | Contents | Size |
|---|---|---|
| `src\` | 37 PowerShell modules (WPF app) | 0.7 MB |
| `agent\` | `SLOPPY.md`, `BRAND.md`, `abilities\*.md` | < 0.1 MB |
| `.opencode\` | hardened fallback agent config | < 0.1 MB |
| `tools\` | control, preflight, asset fetch, verifiers | 0.1 MB |
| `assets\` | hero art, icon | 5.9 MB |
| `runtime\llama-...-cpu-x64\` | `llama-server.exe`, `llama.dll`, `ggml*.dll` (CPU variants), `libomp.dll` | 63.2 MB |
| `runtime\llama-...-cuda-13.5-x64\` | same + `ggml-cuda.dll` | 269.5 MB |
| `runtime\whisper\` | `whisper-cli.exe`, `whisper.dll`, `ggml*.dll` | ~11 MB (model excluded) |
| `run.cmd`, `run.vbs`, `README.md`, `LICENSE` | launchers and notices | small |

**Not bundled:** OpenCode itself, the .NET runtime, any CUDA toolkit, model weights (§7), VC++ redist DLLs (the current llama/whisper builds carry their own runtime; 🧭 verify on a clean VM).

## 7. Downloaded assets (SHA-256 verified)

Manifest: `tools/slop-assets.json` (release `v0.4.1`), fetched headlessly by `tools/slop-fetch-assets.ps1`.

| Asset | Destination | Size | Source |
|---|---|---|---|
| `gemma-4-E2B_q4_0-it.gguf` | `runtime\models\` | 3,349,516,256 B | Google official HF repo |
| `ggml-small.bin` | `runtime\whisper\models\` | 487,601,967 B | Sloppy release |

Downloads go to `<dest>.part`, are hash-checked, then moved into place. Re-runs reuse an existing file only if the hash matches; a previous install's verified copy is reused via the installer marker. A failure is retryable and never leaves a zero-byte file.

## 8. Install layout and locations

```
{app}\                    # user-chosen folder (default %LOCALAPPDATA%\Programs\Sloppy)
  src\ agent\ tools\ assets\ .opencode\
  runtime\llama-...-cpu-x64\  runtime\llama-...-cuda-13.5-x64\  runtime\whisper\  runtime\models\
  data\                   # config.json, persona.md, personas.json, runtime-identity.md  (never uninstalled)
  run.cmd  run.vbs  README.md  LICENSE
  .sloppy-install.json    # version + root marker
```

Outside `{app}`: the Start Menu shortcut (and optional desktop shortcut), both launching
`wscript.exe run.vbs`; and OpenCode's own config/credential store. No admin rights are required -
the installer is per-user (`PrivilegesRequired=lowest`).

## 9. Runtime baseline per tier

**Tier 1 (default, fully local after install):** WPF host, a writable `data\`, `llama-server.exe`,
the Gemma GGUF, free port 18080, and a microphone only for voice input. No network, OpenCode,
GPU or account.

**Tier 2 (opt-in):** everything above plus a running OpenCode service ≥ 2.3.2 on loopback, its
credential, the `sloppy` agent (bundled fallback or merged into the user's own config), and a
provider/model. If any is missing, Tier 1 must stay usable and Tier 2 must fail visibly - never
silently.

## 10. Failsafe fallback matrix

| Failure | Detection | Today | Required fallback |
|---|---|---|---|
| `pwsh` missing | installer `FileSearch` | winget install; abort with a message if that fails | ✅ keep; add manual link to the MSI/Store page |
| PowerShell < 7.6 | file version check | treated as missing | ✅ same winget path, then re-check |
| `winget` missing | `Exec` fails | message + abort | 🧭 open the PowerShell download page and offer the git path with Windows PowerShell |
| WPF / Desktop Runtime missing | `Add-Type` at `Slop.ps1:6` | message box naming `winget install Microsoft.DotNet.DesktopRuntime.<major>`, then exit | ✅ launch guard; 🧭 installer probe still open |
| Windows Script Host disabled | `run.vbs`/shortcut fails | nothing obvious | ✅ ship `run-ps.cmd` (`pwsh -STA -File src\Slop.ps1`) and document it |
| Execution policy blocks scripts | pwsh error | console hidden, no feedback | 🧭 document `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` |
| SmartScreen warning | unsigned setup | user sees a scary prompt | ✅ verify against release `SHA256SUMS.txt`; document "More info → Run anyway"; signing is the real fix |
| Model download fails | fetch script exit 1 | installer message + abort, retryable | ✅ keep; add "re-run setup, verified files are reused" |
| Git LFS pointer instead of binary | file size < 1 KB | explicit message "run git lfs pull" | ✅ |
| `llama-server.exe` / model missing | preflight | `[FAIL]` + route error | ✅ keep |
| Port 18080 busy | listener probe | refuses to use it: "another program is using the local brain port" | ✅ never connect to an unverified service; 🧭 surface it in the UI earlier |
| No NVIDIA GPU | `nvidia-smi` / adapter name | CPU build | ✅ |
| NVIDIA driver too old for CUDA 13.5 | process exits during startup | one bounded retry on the CPU build, with a chat note | ✅ |
| No OpenCode service | route check | Tier 2 route error, Tier 1 unaffected | ✅ keep; 🧭 offer "start it" guidance |
| OpenCode too old / route missing | compat contract | checked in `Slop.OpenCodeCompat.ps1` | 🧭 show the version reason in the UI |
| No credential | `service.json` / env | clear authentication error | ✅ |
| No agent config (user has own config) | `OPENCODE_CONFIG_CONTENT` non-empty | fallback is *not* installed - user must add the `sloppy` agent | 🧭 document the merge; offer a snippet |
| No microphone / muted | WinMM probe | voice is skipped; muted is warned | ✅ |
| No SAPI voice | synthesizer probe | speech is off | ✅ verify graceful |
| Install folder not writable | install/prepare step | installer error | ✅ Inno Setup handles |

## 11. Preflight checks to implement (ordered)

1. OS x64 desktop session; Windows version.
2. `pwsh` ≥ 7.6 and WPF assemblies loadable.
3. Free disk ≥ 2 × missing model bytes + 1 GB.
4. RAM ≥ 8 GB (warn below 16 GB).
5. Install root writable; `data\` creatable.
6. llama-server + model present and hash-valid; whisper CLI + model (voice only).
7. Port 18080 free; report 28894 state.
8. NVIDIA driver presence; fall back to CPU on any failure.
9. OpenCode: installed? version? service reachable? credential? agent config? (informational for Tier 1).
10. Microphone present/unmuted (informational).

Each result should be `OK / WARN / FAIL` with a plain-language reason and one repair action.

## 12. Manual setup checklist

```powershell
# 0. prerequisites: Windows 10/11 x64, PowerShell 7.6+, .NET Desktop Runtime, internet
# 1. get the code and binaries
git clone https://github.com/shahriarhaqueabir/Sloppy.git C:\Sloppy
cd C:\Sloppy; git lfs pull
# 2. fetch the two models (hash-verified)
pwsh -NoProfile -File tools\slop-fetch-assets.ps1 -InstallRoot C:\Sloppy -ManifestPath tools\slop-assets.json
# 3. check readiness
pwsh -NoProfile -File tools\slop-preflight.ps1 -InstallRoot C:\Sloppy
# 4. launch
pwsh -STA -NoProfile -File src\Slop.ps1      # or run.cmd / Start Menu shortcut
```

Tier 2 additionally: install OpenCode ≥ 2.3.2, `opencode service start`, set
`OPENCODE_PASSWORD` (or let Sloppy read `~/.config/opencode/service.json`), and give the service a
provider/model plus the `sloppy` agent (bundled fallback is installed by `tools/slop-control.ps1`
only when the service has no config of its own).

## 13. Verification

```powershell
pwsh -NoProfile -File tools/slop-preflight.ps1 -InstallRoot <app-root>
pwsh -NoProfile -Command "Import-Module Pester -MinimumVersion 6.0; Invoke-Pester -Path 'tests/Slop.Tests.ps1' -CI"
```

## 14. Open decisions

1. Should the installer check/install the .NET Desktop Runtime instead of assuming it? (Recommended: yes - WPF is the app.)
2. Hard RAM/OS gates, or warnings only? (Recommended: warn, never block.)
3. ~~Detect and fall back when the CUDA build cannot start on an old driver?~~ Done: one CPU retry.
4. ~~Ship a WSH-free launcher fallback?~~ Done: `run-ps.cmd`.
5. Runtime OpenCode version check in the UI, or only at send time? (Recommended: show it in Settings.)
6. ARM64: unsupported-and-say-so, or a future goal?
7. Offline/full-bundle installer SKU - still deferred?
