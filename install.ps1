<#
.SYNOPSIS
  Installs Sloppy on Windows.
.DESCRIPTION
  Prefers the packaged SloppySetup.exe from a GitHub release. When the release
  has no setup asset (or the download fails), falls back to the git bootstrap:
  clone or update the repo, pull the Git LFS artifacts, and create a Start Menu
  shortcut. The bootstrap needs git and git-lfs on PATH.
.EXAMPLE
  $installer = irm https://raw.githubusercontent.com/shahriarhaqueabir/Sloppy/main/install.ps1
  & ([scriptblock]::Create($installer)) -InstallDir 'D:\Sloppy' -DesktopShortcut
#>
param(
    [string]$InstallDir,
    [switch]$DesktopShortcut,
    [string]$ReleaseTag = 'v0.3.0',
    [string]$RepoUrl = 'https://github.com/shahriarhaqueabir/Sloppy.git'
)
$ErrorActionPreference = 'Stop'

function Test-SlopCommand($name) {
    return [bool](Get-Command $name -ErrorAction SilentlyContinue)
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
    Write-Host 'Fetching large runtime and model files (Git LFS) ...' -ForegroundColor Cyan
    git -C $TargetDir lfs pull
    if ($LASTEXITCODE -ne 0) { throw "git lfs pull failed with exit code $LASTEXITCODE" }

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
        Write-Host "No packaged installer found for $ReleaseTag; using the source install." -ForegroundColor Yellow
    }

    if (Test-Path -LiteralPath $setup) {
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
