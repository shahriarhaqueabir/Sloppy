# Headless Tier 1 readiness report. Never downloads, never writes user config.
#requires -Version 7.6
param(
    [string]$InstallRoot,
    [string]$ConfigPath,
    [string]$ExpectedModelSha256,
    [switch]$ReportOnly
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '../src/Slop.Config.ps1')
. (Join-Path $PSScriptRoot '../src/Slop.LocalModel.ps1')
. (Join-Path $PSScriptRoot '../src/Slop.Audio.ps1')

function Invoke-SlopPreflight {
    param(
        [string]$InstallRoot,
        [string]$ConfigPath,
        [string]$ExpectedModelSha256,
        # Injectable so tests are machine-independent; the real probe reads
        # the Windows capture endpoint.
        [scriptblock]$CaptureProbe = { Get-SlopCaptureDeviceState }
    )
    $root = if ([string]::IsNullOrWhiteSpace($InstallRoot)) { Get-SlopAppRoot } else { [IO.Path]::GetFullPath($InstallRoot) }
    $cfgPath = if ([string]::IsNullOrWhiteSpace($ConfigPath)) { Get-SlopConfigPath } else { $ConfigPath }
    $lines = [Collections.Generic.List[string]]::new()
    $errors = [Collections.Generic.List[string]]::new()

    $configResult = Read-SlopConfig -ConfigPath $cfgPath
    if ($configResult.Ok) {
        $cfg = $configResult.Config
        $configText = if ($configResult.Exists) {
            "config version $($cfg.version), voiceEnabled=$($cfg.voiceEnabled), whisperLanguage=$($cfg.whisperLanguage), voiceMaxSeconds=$($cfg.voiceMaxSeconds)"
        }
        else {
            "config defaults (not written yet), version $($cfg.version), voiceEnabled=$($cfg.voiceEnabled)"
        }
        $lines.Add("[OK] config: $configText")
    }
    else {
        $errors.Add("config: $($configResult.Reason)")
        $lines.Add("[FAIL] config: $($configResult.Reason)")
        $cfg = New-SlopDefaultConfig
    }

    $modelPaths = Get-SlopRuntimePaths -InstallRoot $root -ModelFile ([string]$cfg.localModelFile)
    $artifacts = @(
        @{ Label = 'llama server'; Path = $modelPaths.ServerExe },
        @{ Label = 'local model'; Path = $modelPaths.ModelFile }
    )
    foreach ($entry in $artifacts) {
        if (Test-Path -LiteralPath $entry.Path -PathType Leaf) { $lines.Add("[OK] $($entry.Label): $($entry.Path)") }
        else {
            $errors.Add("$($entry.Label) is missing: $($entry.Path)")
            $lines.Add("[FAIL] $($entry.Label): $($entry.Path)")
        }
    }

    $whisperPaths = Get-SlopWhisperPaths -InstallRoot $root `
        -CliFile ([string]$cfg.whisperRuntimeFile) -ModelFile ([string]$cfg.whisperModelFile)
    $whisperReady = Test-SlopWhisperReady -Paths $whisperPaths
    if ($whisperReady.Ok) { $lines.Add("[OK] Whisper CLI: $($whisperPaths.Cli)") }
    else {
        $errors.AddRange([string[]]$whisperReady.Errors)
        foreach ($message in $whisperReady.Errors) { $lines.Add("[FAIL] Whisper CLI/model: $message") }
    }

    if (Test-Path -LiteralPath $whisperPaths.Model -PathType Leaf) {
        $integrityParams = @{ Paths = $whisperPaths }
        if (-not [string]::IsNullOrWhiteSpace($ExpectedModelSha256)) { $integrityParams.ExpectedSha256 = $ExpectedModelSha256 }
        $integrity = Test-SlopWhisperIntegrity @integrityParams
        if ($integrity.Ok) { $lines.Add("[OK] Whisper model SHA-256: $($integrity.Actual)") }
        else {
            $errors.Add($integrity.Reason)
            $lines.Add("[FAIL] Whisper model SHA-256: expected $($integrity.Expected), got $($integrity.Actual)")
        }
    }

    $capture = & $CaptureProbe
    if ($null -ne $capture) {
        if ($capture.Muted) {
            $lines.Add("[WARN] microphone: '$($capture.Name)' is MUTED at the Windows level - voice input records silence")
        }
        else {
            $lines.Add("[OK] microphone: $($capture.Name), level $([int]([double]$capture.Level * 100))%")
        }
    }

    return @{ Ok = ($errors.Count -eq 0); InstallRoot = $root; Lines = $lines.ToArray(); Errors = $errors.ToArray() }
}

if ($MyInvocation.InvocationName -ne '.') {
    $report = Invoke-SlopPreflight -InstallRoot $InstallRoot -ConfigPath $ConfigPath -ExpectedModelSha256 $ExpectedModelSha256
    $report.Lines | ForEach-Object { Write-Host $_ }
    if (-not $report.Ok -and -not $ReportOnly) { exit 1 }
}
