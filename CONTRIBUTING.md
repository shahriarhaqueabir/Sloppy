# Contributing to Sloppy

Thanks for your interest in contributing to Sloppy! 🐾

## How to contribute

1. **Fork** the repo and create a branch from `main`.
2. **Make your changes** — keep them focused and small.
3. **Run the test suite** before submitting:
   ```powershell
   pwsh -File tests/Slop.Tests.ps1
   ```
   Or run the full preflight:
   ```powershell
   pwsh -File tools/slop-preflight.ps1
   ```
4. **Open a Pull Request** against `main` with a clear description of what changed and why.

## What we welcome

- Bug reports and fixes
- New capabilities and tools (see `agent/abilities/` for the pattern)
- Documentation improvements
- Test coverage additions
- Accessibility and usability improvements

## What to avoid

- Changes that break the read-only-by-default safety model
- Adding telemetry or network calls without explicit opt-in
- Modifying the shutdown sequence (it's carefully ordered for safety)

## Reporting issues

Open an issue at [github.com/shahriarhaqueabir/Sloppy/issues](https://github.com/shahriarhaqueabir/Sloppy/issues) with:
- What you expected vs. what happened
- Steps to reproduce
- Your Windows/PowerShell version

## Code style

- PowerShell 7.6+ syntax
- Follow existing patterns in `src/Slop.*.ps1`
- Keep functions focused (one responsibility per file where possible)

## License

By contributing, you agree that your contributions will be licensed under the MIT License.