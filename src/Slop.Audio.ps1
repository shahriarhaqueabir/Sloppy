# Bundled Whisper transcription helpers. Headless: no WPF, no network, no registry.
#requires -Version 7.6
$ErrorActionPreference = 'Stop'

# SHA-256 of ggml-small.bin, matching tools/slop-assets.json. The published
# SHA-1 in docs/third-party-notices.md is provenance from whisper.cpp, not a
# security check: SHA-1 is collision-broken and must not gate integrity.
$script:SlopWhisperModelSha256 = '1be3a9b2063867b937e64e2ec7483364a79917e157fa98c5d94b5c1fffea987b'
$script:SlopWhisperExecutableExtensions = @('.exe', '.cmd', '.bat')

function Get-SlopWhisperLanguages {
    # Every language whisper-small can transcribe, as codes (the combo's text
    # IS the saved value, so no display names here). 'auto' lets it detect.
    return @(
        'auto',
        'af', 'am', 'ar', 'as', 'az', 'ba', 'be', 'bg', 'bn', 'bo', 'br', 'bs',
        'ca', 'cs', 'cy', 'da', 'de', 'el', 'en', 'es', 'et', 'eu', 'fa', 'fi',
        'fo', 'fr', 'gl', 'gu', 'ha', 'haw', 'he', 'hi', 'hr', 'hu', 'hy', 'id',
        'is', 'it', 'ja', 'jw', 'ka', 'kk', 'km', 'kn', 'ko', 'la', 'lb', 'ln',
        'lo', 'lt', 'lv', 'mg', 'mi', 'mk', 'ml', 'mn', 'mr', 'ms', 'mt', 'my',
        'ne', 'nl', 'nn', 'no', 'oc', 'pa', 'pl', 'ps', 'pt', 'ro', 'ru', 'sa',
        'sd', 'si', 'sk', 'sl', 'sn', 'so', 'sq', 'sr', 'su', 'sv', 'sw', 'ta',
        'te', 'tg', 'th', 'tk', 'tl', 'tr', 'tt', 'uk', 'ur', 'uz', 'vi', 'yi',
        'yo', 'zh'
    )
}

function Get-SlopVoiceInstallRoot {
    param([string]$InstallRoot)
    if (-not (Get-Command Get-SlopAppRoot -ErrorAction SilentlyContinue)) {
        . (Join-Path $PSScriptRoot 'Slop.Config.ps1')
    }
    if (-not [string]::IsNullOrWhiteSpace($env:SLOP_TEST_INSTALL_ROOT)) {
        return [IO.Path]::GetFullPath($env:SLOP_TEST_INSTALL_ROOT)
    }
    if (-not [string]::IsNullOrWhiteSpace($InstallRoot)) {
        return [IO.Path]::GetFullPath($InstallRoot)
    }
    return Get-SlopAppRoot
}

function Get-SlopVoiceReadinessText {
    param(
        [Parameter(Mandatory)][hashtable]$Config,
        [string]$InstallRoot = (Get-SlopVoiceInstallRoot)
    )
    $paths = Get-SlopWhisperPaths -InstallRoot $InstallRoot `
        -CliFile ([string]$Config.whisperRuntimeFile) -ModelFile ([string]$Config.whisperModelFile)
    $ready = Test-SlopWhisperReady -Paths $paths
    if ($ready.Ok) { return 'Ready' }
    return ($ready.Errors -join '; ')
}

function Get-SlopCaptureDeviceState {
    # Default Windows capture endpoint: name, mute and level. A muted mic is
    # the silent-recording failure that looks like a broken app. Returns
    # $null when COM or the device is unavailable - never throws.
    try {
        if (-not ('SlopAudioEndpoint' -as [type])) {
            Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class SlopAudioEndpoint {
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumeratorComObject { }

    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceEnumerator {
        int EnumAudioEndpoints(int dataFlow, int stateMask, out IMMDeviceCollection devices);
        int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice device);
    }

    [ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceCollection {
        int GetCount(out int count);
        int Item(int index, out IMMDevice device);
    }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDevice {
        int Activate(ref Guid iid, int clsCtx, IntPtr activationParams, [MarshalAs(UnmanagedType.IUnknown)] out object iface);
        int OpenPropertyStore(int stgmAccess, out IPropertyStore properties);
        int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
        int GetState(out int state);
    }

    [ComImport, Guid("886d8eeb-8cf2-4446-8d02-cdba1dbdcf99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IPropertyStore {
        int GetCount(out int count);
        int GetAt(int index, out PROPERTYKEY key);
        int GetValue(ref PROPERTYKEY key, out PROPVARIANT value);
    }

    [StructLayout(LayoutKind.Sequential)]
    struct PROPERTYKEY { public Guid fmtid; public int pid; }

    [StructLayout(LayoutKind.Sequential)]
    struct PROPVARIANT {
        public short vt; public short r1; public short r2; public short r3;
        public IntPtr ptr;
    }

    [ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioEndpointVolume {
        int RegisterControlChangeNotify(IntPtr p);
        int UnregisterControlChangeNotify(IntPtr p);
        int GetChannelCount(out int count);
        int SetMasterVolumeLevel(float level, Guid ctx);
        int SetMasterVolumeLevelScalar(float level, Guid ctx);
        int GetMasterVolumeLevel(out float level);
        int GetMasterVolumeLevelScalar(out float level);
        int SetChannelVolumeLevel(uint ch, float level, Guid ctx);
        int SetChannelVolumeLevelScalar(uint ch, float level, Guid ctx);
        int GetChannelVolumeLevel(uint ch, out float level);
        int GetChannelVolumeLevelScalar(uint ch, out float level);
        int SetMute([MarshalAs(UnmanagedType.Bool)] bool mute, Guid ctx);
        int GetMute([MarshalAs(UnmanagedType.Bool)] out bool mute);
    }

    [DllImport("ole32.dll")] static extern int PropVariantClear(ref PROPVARIANT pv);

    static string FriendlyName(IMMDevice device) {
        IPropertyStore store;
        device.OpenPropertyStore(0, out store);
        var key = new PROPERTYKEY { fmtid = new Guid("a45c254e-df1c-4efd-8020-67d146a850e0"), pid = 14 };
        PROPVARIANT value;
        store.GetValue(ref key, out value);
        string name = value.vt == 31 && value.ptr != IntPtr.Zero ? Marshal.PtrToStringUni(value.ptr) : "";
        PropVariantClear(ref value);
        return name;
    }

    public static string Name;
    public static bool Muted;
    public static float Level;

    public static bool Probe() {
        try {
            var enumerator = (IMMDeviceEnumerator)new MMDeviceEnumeratorComObject();
            IMMDevice device;
            if (enumerator.GetDefaultAudioEndpoint(1, 0, out device) != 0) { return false; }
            Name = FriendlyName(device);
            var iid = new Guid("5CDF2C82-841E-4546-9722-0CF74078229A");
            object o;
            if (device.Activate(ref iid, 23, IntPtr.Zero, out o) != 0) { return false; }
            var vol = (IAudioEndpointVolume)o;
            bool muted; float level;
            vol.GetMute(out muted);
            vol.GetMasterVolumeLevelScalar(out level);
            Muted = muted; Level = level;
            return true;
        } catch { return false; }
    }
}
"@
        }
        if (-not [SlopAudioEndpoint]::Probe()) { return $null }
        return @{ Name = [SlopAudioEndpoint]::Name; Muted = [SlopAudioEndpoint]::Muted; Level = [SlopAudioEndpoint]::Level }
    }
    catch { return $null }
}

function Get-SlopWhisperPaths {
    param(
        [Parameter(Mandatory)][string]$InstallRoot,
        [Parameter(Mandatory)][AllowEmptyString()][string]$CliFile,
        [Parameter(Mandatory)][AllowEmptyString()][string]$ModelFile
    )
    $cli = if ([IO.Path]::IsPathRooted($CliFile)) { $CliFile } else { Join-Path $InstallRoot $CliFile }
    $model = if ([IO.Path]::IsPathRooted($ModelFile)) { $ModelFile } else { Join-Path $InstallRoot $ModelFile }
    return @{
        Cli   = [IO.Path]::GetFullPath($cli)
        Model = [IO.Path]::GetFullPath($model)
    }
}

function Test-SlopWhisperReady {
    param([Parameter(Mandatory)][hashtable]$Paths)

    $errors = [Collections.Generic.List[string]]::new()
    if ([string]::IsNullOrWhiteSpace([string]$Paths.Cli)) {
        $errors.Add('whisperRuntimeFile is empty')
    }
    elseif (-not (Test-Path -LiteralPath $Paths.Cli -PathType Leaf)) {
        $errors.Add("whisperRuntimeFile is missing: $($Paths.Cli)")
    }
    else {
        $ext = [IO.Path]::GetExtension([string]$Paths.Cli)
        if ($script:SlopWhisperExecutableExtensions -notcontains $ext) {
            $errors.Add("whisperRuntimeFile must be an executable file: $($Paths.Cli)")
        }
    }

    if ([string]::IsNullOrWhiteSpace([string]$Paths.Model)) {
        $errors.Add('whisperModelFile is empty')
    }
    elseif (-not (Test-Path -LiteralPath $Paths.Model -PathType Leaf)) {
        $errors.Add("whisperModelFile is missing: $($Paths.Model)")
    }

    return @{ Ok = ($errors.Count -eq 0); Errors = $errors.ToArray() }
}

function Test-SlopWhisperIntegrity {
    param(
        [Parameter(Mandatory)][hashtable]$Paths,
        [string]$ExpectedSha256 = $script:SlopWhisperModelSha256
    )
    if (-not (Test-Path -LiteralPath $Paths.Model -PathType Leaf)) {
        return @{ Ok = $false; Expected = $ExpectedSha256; Actual = $null; Reason = "whisperModelFile is missing: $($Paths.Model)" }
    }
    $actual = (Get-FileHash -LiteralPath $Paths.Model -Algorithm SHA256).Hash.ToLowerInvariant()
    $ok = ($actual -eq $ExpectedSha256.ToLowerInvariant())
    return @{
        Ok       = $ok
        Expected = $ExpectedSha256.ToLowerInvariant()
        Actual   = $actual
        Reason   = if ($ok) { '' } else { "whisperModelFile has the wrong SHA-256: $($Paths.Model)" }
    }
}

function Convert-SlopWhisperOutput {
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Raw)
    $lines = @(
        $Raw -split '\r?\n' |
            ForEach-Object { ($_ -replace '^\s*\[[^\]]+\]\s*', '').Trim() } |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )
    return ($lines -join ' ')
}

function Invoke-SlopWhisperTranscription {
    param(
        [Parameter(Mandatory)][hashtable]$Paths,
        [Parameter(Mandatory)][string]$WavPath,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Language,
        [ValidateRange(1, 300)][int]$TimeoutSeconds = 60
    )

    $ready = Test-SlopWhisperReady -Paths $Paths
    if (-not $ready.Ok) {
        return @{ Ok = $false; Text = ''; Reason = ($ready.Errors -join '; '); ExitCode = $null }
    }

    try {
        $argList = @(
            '-m', ('"' + $Paths.Model + '"')
            '-f', ('"' + $WavPath + '"')
            '-l', $Language
            '-nt', '-np'
            '-t', '4'
        ) -join ' '
        # System.Diagnostics.Process, not Start-Process: -PassThru returns $null
        # when a crashing CLI exits before the handle is captured, which turned
        # a fast crash into a null-method error instead of its exit code.
        $psi = [System.Diagnostics.ProcessStartInfo]::new()
        if ([IO.Path]::GetExtension([string]$Paths.Cli) -in @('.cmd', '.bat')) {
            $psi.FileName = $env:ComSpec
            $psi.Arguments = '/c ""' + $Paths.Cli + '" ' + $argList + '"'
        }
        else {
            $psi.FileName = [string]$Paths.Cli
            $psi.Arguments = $argList
        }
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        # whisper-cli writes UTF-8. Without this, .NET decodes redirected output
        # with the console's OEM code page and non-ASCII text (Bangla, German,
        # emoji) arrives as mojibake.
        $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
        $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
        $process = [System.Diagnostics.Process]::new()
        $process.StartInfo = $psi
        if (-not $process.Start()) {
            return @{ Ok = $false; Text = ''; Reason = 'whisper-cli could not be started'; ExitCode = $null }
        }
        $outTask = $process.StandardOutput.ReadToEndAsync()
        $errTask = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            try { $process.Kill() } catch {}
            return @{ Ok = $false; Text = ''; Reason = "whisper-cli timed out after $TimeoutSeconds seconds"; ExitCode = $null }
        }
        $process.WaitForExit()
        $raw = [string]$outTask.GetAwaiter().GetResult()
        $text = Convert-SlopWhisperOutput -Raw $raw
        if ($process.ExitCode -ne 0) {
            $stderr = ([string]$errTask.GetAwaiter().GetResult()).Trim()
            $reason = if ($stderr) { "whisper-cli exited $($process.ExitCode): $stderr" } else { "whisper-cli exited $($process.ExitCode)" }
            return @{ Ok = $false; Text = ''; Reason = $reason; ExitCode = $process.ExitCode }
        }
        return @{ Ok = $true; Text = $text; Reason = ''; ExitCode = 0 }
    }
    catch {
        return @{ Ok = $false; Text = ''; Reason = $_.Exception.Message; ExitCode = $null }
    }
    finally {
        if ($process) { $process.Dispose() }
    }
}
