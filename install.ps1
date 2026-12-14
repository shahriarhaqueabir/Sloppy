<#
.SYNOPSIS
  Installs Sloppy on Windows.
.DESCRIPTION
  Prefers the packaged SloppySetup.exe from a GitHub release. When the release
  has no setup asset (or the download fails), falls back to the git bootstrap:
  clone or update the repo, pull the Git LFS binaries, download the model
  weights from tools/slop-assets.json (the Sloppy release for the bundled
  voice, Google's official Gemma repo for the brain), and create a Start Menu
  shortcut. The bootstrap needs git and git-lfs on PATH.
.EXAMPLE
  $installer = irm https://raw.githubusercontent.com/shahriarhaqueabir/Sloppy/main/install.ps1
  & ([scriptblock]::Create($installer)) -InstallDir 'D:\Sloppy' -DesktopShortcut
#>
param(
    [string]$InstallDir,
    [switch]$DesktopShortcut,
    [string]$ReleaseTag = 'v0.5.2',
    [string]$RepoUrl = 'https://github.com/shahriarhaqueabir/Sloppy.git'
)
$ErrorActionPreference = 'Stop'

function Test-SlopCommand($name) {
    return [bool](Get-Command $name -ErrorAction SilentlyContinue)
}

function Test-SlopSetupChecksum {
    # The release publishes SHA256SUMS.txt next to SloppySetup.exe. A missing
    # file, a missing entry or a mismatched hash all mean "do not run it".
    param(
        [Parameter(Mandatory)][string]$SetupPath,
        [AllowEmptyString()][string]$SumsText,
        [string]$FileName = 'SloppySetup.exe'
    )
    if (-not (Test-Path -LiteralPath $SetupPath -PathType Leaf)) { return $false }
    if ([string]::IsNullOrWhiteSpace($SumsText)) { return $false }
    $expected = $null
    foreach ($line in ($SumsText -split '\r?\n')) {
        if ($line -match '^\s*([0-9A-Fa-f]{64})\s+\*?(\S+)\s*$' -and $Matches[2] -eq $FileName) {
            $expected = $Matches[1].ToUpperInvariant()
            break
        }
    }
    if (-not $expected) { return $false }
    $actual = (Get-FileHash -LiteralPath $SetupPath -Algorithm SHA256).Hash.ToUpperInvariant()
    return ($actual -eq $expected)
}

function New-SlopShortcut($targetDir, $linkPath) {
    $wsh = New-Object -ComObject WScript.Shell
    $lnk = $wsh.CreateShortcut($linkPath)
    $lnk.TargetPath = Join-Path $env:SystemRoot 'System32\wscript.exe'
    $lnk.Arguments = '"' + (Join-Path $targetDir 'run.vbs') + '"'
    $lnk.WorkingDirectory = $targetDir
    $icon = Join-Path $targetDir 'assets\sloppy.ico'
    if (Test-Path -LiteralPath $icon) { $lnk.IconLocation = $icon }
    $lnk.Save()
}

function Install-SlopFromGit {
    param([string]$TargetDir)
    if (-not (Test-SlopCommand git)) {
        throw 'git is required for the source install. Install it from https://git-scm.com'
    }
    if (-not (Test-SlopCommand git-lfs)) {
        throw 'git-lfs is required for the source install. Install it from https://git-lfs.com'
    }
    if (Test-Path -LiteralPath (Join-Path $TargetDir '.git')) {
        Write-Host "Updating existing install at $TargetDir ..." -ForegroundColor Cyan
        git -C $TargetDir pull --ff-only
    }
    elseif (Test-Path -LiteralPath $TargetDir) {
        $entries = @(Get-ChildItem -LiteralPath $TargetDir -Force)
        if ($entries.Count -gt 0) {
            throw "Install folder already exists and is not a Sloppy checkout: $TargetDir"
        }
        git clone $RepoUrl $TargetDir
    }
    else {
        Write-Host "Cloning Sloppy into $TargetDir ..." -ForegroundColor Cyan
        git clone $RepoUrl $TargetDir
    }
    if ($LASTEXITCODE -ne 0) { throw "git failed with exit code $LASTEXITCODE" }
    Write-Host 'Fetching large runtime binaries (Git LFS) ...' -ForegroundColor Cyan
    git -C $TargetDir lfs pull
    if ($LASTEXITCODE -ne 0) { throw "git lfs pull failed with exit code $LASTEXITCODE" }

    # Model weights are not stored in the repo: the manifest points at the
    # Sloppy release (bundled voice) and Google's official Gemma repo (brain).
    Write-Host 'Downloading bundled models ...' -ForegroundColor Cyan
    $fetch = Join-Path $TargetDir 'tools\slop-fetch-assets.ps1'
    $manifest = Join-Path $TargetDir 'tools\slop-assets.json'
    if ($PSVersionTable.PSVersion.Major -ge 7) {
        & $fetch -InstallRoot $TargetDir -ManifestPath $manifest
    } else {
        if (-not (Test-SlopCommand pwsh)) {
            throw 'PowerShell 7.6+ (pwsh) is required to download the bundled models. Install it from https://aka.ms/powershell and re-run.'
        }
        & pwsh -NoProfile -File $fetch -InstallRoot $TargetDir -ManifestPath $manifest
    }
    if ($LASTEXITCODE -ne 0) { throw "model download failed with exit code $LASTEXITCODE" }

    $startMenu = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'
    New-SlopShortcut -targetDir $TargetDir -linkPath (Join-Path $startMenu 'Sloppy.lnk')
    if ($DesktopShortcut) {
        $desktop = [Environment]::GetFolderPath('Desktop')
        New-SlopShortcut -targetDir $TargetDir -linkPath (Join-Path $desktop 'Sloppy.lnk')
    }
    Write-Host ''
    Write-Host "Sloppy installed to $TargetDir" -ForegroundColor Green
    Write-Host "Launch from the Start Menu, or run: $TargetDir\run.cmd" -ForegroundColor Yellow
}

# --- preferred: packaged setup exe from a release ---------------------------
$base = 'https://github.com/shahriarhaqueabir/Sloppy/releases/download/' + $ReleaseTag
$setupUrl = $base + '/SloppySetup.exe'
$sumsUrl = $base + '/SHA256SUMS.txt'
$temp = Join-Path ([IO.Path]::GetTempPath()) ('sloppy-setup-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $temp -Force | Out-Null
$setup = Join-Path $temp 'SloppySetup.exe'
$usedSetup = $false
try {
    Write-Host "Downloading the Sloppy installer ($ReleaseTag) ..." -ForegroundColor Cyan
    try {
        Invoke-WebRequest -Uri $setupUrl -OutFile $setup -UseBasicParsing
    }
    catch {
        # A failed transfer can leave a partial file behind; never execute it.
        if (Test-Path -LiteralPath $setup) { Remove-Item -LiteralPath $setup -Force }
        Write-Host "No packaged installer found for $ReleaseTag; using the source install." -ForegroundColor Yellow
    }

    if (Test-Path -LiteralPath $setup) {
        $sumsText = ''
        try { $sumsText = [string](Invoke-WebRequest -Uri $sumsUrl -UseBasicParsing).Content } catch { }
        if (-not (Test-SlopSetupChecksum -SetupPath $setup -SumsText $sumsText)) {
            Write-Host 'The downloaded installer could not be verified against SHA256SUMS.txt; using the source install.' -ForegroundColor Yellow
        }
        else {
            $argsList = [Collections.Generic.List[string]]::new()
            if (-not [string]::IsNullOrWhiteSpace($InstallDir)) {
                $argsList.Add('/DIR="' + [IO.Path]::GetFullPath($InstallDir) + '"')
                $argsList.Add('/VERYSILENT')
                $argsList.Add('/SUPPRESSMSGBOXES')
            }
            if ($DesktopShortcut) { $argsList.Add('/TASKS=desktopicon') }
            else { $argsList.Add('/TASKS=') }

            $proc = Start-Process -FilePath $setup -ArgumentList $argsList.ToArray() -Wait -PassThru
            if ($proc.ExitCode -ne 0) { throw "Sloppy setup exited with code $($proc.ExitCode)" }
            $usedSetup = $true
        }
    }
}
finally {
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
}

# --- fallback: source bootstrap (the only path that exists today) -----------
if (-not $usedSetup) {
    $target = if (-not [string]::IsNullOrWhiteSpace($InstallDir)) {
        [IO.Path]::GetFullPath($InstallDir)
    } else {
        Join-Path $env:LOCALAPPDATA 'Sloppy'
    }
    Install-SlopFromGit -TargetDir $target
}
