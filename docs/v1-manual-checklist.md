# v1 manual checklist

The v1 bar: a non-technical friend installs the .exe, finishes the wizard, chats with Tier 1 offline,
and never sees a PowerShell error. This is the human part the automated suites cannot click through.

## Before you start

- Fresh install root with no `data\config.json` (the proof install in `%TEMP%\sloppy-proof-*` is one).
- Close any other Sloppy instance.
- Offline check: disconnect the network (or watch that no request leaves) for the chat step.

## The click-through

- [ ] Launch from the Start Menu shortcut (not from a terminal). No console window appears.
- [ ] Welcome screen shows the Sloppy art.
- [ ] Wizard: who you are → who I am → brain → voice → abilities → start. Each Next works; Back works.
- [ ] Finishing the wizard closes it and the pet appears.
- [ ] Send one message with the built-in brain and get a reply (no network connected).
- [ ] No error bubble or dialog appears anywhere during the run.
- [ ] Tray icon is Sloppy's icon (not the generic Windows application icon).
- [ ] Taskbar and Alt-Tab show the Sloppy icon for the pet and chat windows.
- [ ] Start Menu entry shows the Sloppy icon.
- [ ] Deck opens; Tools switches are visible for Tier 1; toggling one saves.
- [ ] Close the app from the tray Exit. It exits cleanly.

## After the run

- [ ] `data\error.log` in the install root is absent or empty.
- [ ] `data\config.json` exists and passes `pwsh -File tools\slop-preflight.ps1 -InstallRoot <root>`.

## Record

- Date:
- Install root:
- Tester:
- Result (pass / fail):
- Notes:
