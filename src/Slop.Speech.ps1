# Local text-to-speech output. Headless: no WPF, no network. The synthesizer
# is created lazily so tests and headless callers never touch audio hardware.
$ErrorActionPreference = 'Stop'

$script:SlopSpeechSynthesizer = $null
# Hush must hold: a streaming reply speaks sentence by sentence, so stopping the
# queue alone lets the next sentence start talking again. This stays set until
# the next message is sent.
$script:SlopSpeechSuppressed = $false

function Get-SlopSpeakableText {
    # Reply text is markdown with emoji; speech should read the words, not the
    # markup. Keep letters, digits, punctuation and spaces; drop symbols.
    param([AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return '' }
    $t = $Text
    $t = $t -replace '(?s)```.*?```', ' '
    $t = $t -replace '`', ''
    # Roleplay actions (*tilts head*) are stage direction, not speech. Single
    # asterisks only, so markdown bold (**...**) survives.
    $t = $t -replace '(?<!\*)\*[^*\r\n]+\*(?!\*)', ' '
    # Same convention with underscores; word guards keep snake_case intact.
    $t = $t -replace '(?<![\w_])_[^_\r\n]+_(?![\w_])', ' '
    $t = $t -replace '\[([^\]]+)\]\([^)]+\)', '$1'
    # Prosody pass: SAPI turns spaced dashes into long dead air and gags on
    # ellipses, and a URL is spelled out char by char. Normalize before speaking.
    $t = $t -replace 'https?://\S+', ' '
    # Spaced dashes become commas for prosody, but a line-leading dash is a
    # list bullet, not a dash - keep those for the SSML pause builder.
    $t = (($t -split '\r?\n') | ForEach-Object {
        if ($_ -match '^\s*(?:[-•]|\d+[.)])\s') { $_ } else { $_ -replace '\s[\p{Pd}]+\s', ', ' }
    }) -join "`n"
    $t = $t -replace '\.{3,}', '.'
    $t = $t -replace '[#*_>|]+', ' '
    $t = $t -replace '[^\p{L}\p{N}\p{P}\p{Zs}\r\n]', ' '
    # Keep line structure: the SSML builder turns newlines into pause types.
    $t = (($t -split '\r?\n') | ForEach-Object { ($_ -replace '[ \t]+', ' ').Trim() }) -join "`n"
    $t = $t.Trim("`n")
    # No length cap: sentence chunking already bounds each utterance, and
    # truncating here silently swallowed the tail of long paragraphs.
    return $t
}

function Get-SlopSpeechSsml {
    # Wrap cleaned text in a speak document. The only explicit <break> is a
    # short silent buffer at the very start: it absorbs audio-device startup
    # latency, and with no preceding audio there is nothing to splice, unlike
    # the mid-sentence breaks that were removed for sounding like a cut and a
    # fade-in. Pauses inside the prompt come from punctuation instead; lines
    # without a terminator get one so list items and paragraphs still pause.
    param([AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return '' }
    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($rawLine in ($Text -split '\r?\n')) {
        $line = $rawLine.Trim()
        if (-not $line) { continue }
        $line = $line -replace '^(?:[-•]|\d+[.)])\s+', ''
        if ($line -match '[:;]$') { $line = $line.Substring(0, $line.Length - 1) + '.' }
        elseif ($line -notmatch '[.!?]$') { $line += '.' }
        $lines.Add($line)
    }
    # Drop prose commas (SAPI over-pauses on them) but keep them inside numbers.
    $body = ($lines -join ' ') -replace ',(?=\s)', '' -replace '&', '&amp;' -replace '<', '&lt;' -replace '>', '&gt;'
    return '<speak version="1.0" xmlns="http://www.w3.org/2001/10/synthesis" xml:lang="en-US"><break time="150ms"/>' + $body + '</speak>'
}

function Get-SlopSpeechSynthesizer {
    if ($null -eq $script:SlopSpeechSynthesizer) {
        Add-Type -AssemblyName System.Speech
        $synth = [System.Speech.Synthesis.SpeechSynthesizer]::new()
        $synth.Rate = 1
        $script:SlopSpeechSynthesizer = $synth
    }
    return $script:SlopSpeechSynthesizer
}

function New-SlopSpeechStream {
    # Streaming replies arrive token by token; speech wants whole sentences so
    # prosody has a clause to work with and the first words play long before
    # the reply finishes.
    return @{ Buffer = [System.Text.StringBuilder]::new(); InCode = $false; Pending = [System.Text.StringBuilder]::new(); PendingSentences = 0 }
}

function Add-SlopSpeechChunk {
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [AllowEmptyString()][string]$Text
    )
    if ($Text) {
        # A fence can be split across stream chunks, so code state lives on the
        # buffer: text between fences is dropped instead of being read aloud.
        $parts = [string]$Text -split '```'
        $inCode = [bool]$State.InCode
        $visible = [System.Text.StringBuilder]::new()
        for ($i = 0; $i -lt $parts.Count; $i++) {
            if (-not $inCode -and $parts[$i]) { [void]$visible.Append($parts[$i]) }
            if ($i -lt $parts.Count - 1) { $inCode = -not $inCode }
        }
        $State.InCode = $inCode
        [void]$State.Buffer.Append($visible.ToString())
    }
    while ($true) {
        $m = [regex]::Match($State.Buffer.ToString(), "(?s)^(.+?[.!?][`"']?)(\s+)")
        if (-not $m.Success) { break }
        # Merge consecutive sentences into one SAPI prompt: every prompt
        # boundary clips the attack slightly, fewer longer prompts sound steadier.
        [void]$State.Pending.Append($m.Groups[1].Value.TrimStart(' ')).Append(' ')
        $State.PendingSentences++
        # Remove only the sentence: the separator stays so the next sentence
        # knows whether it follows a space, a newline or a list item.
        [void]$State.Buffer.Remove(0, $m.Groups[1].Length)
        if ($State.PendingSentences -ge 3 -or $State.Pending.Length -ge 400) {
            $merged = $State.Pending.ToString().Trim()
            [void]$State.Pending.Clear()
            $State.PendingSentences = 0
            return $merged
        }
    }
    return ''
}

function Complete-SlopSpeechStream {
    param([Parameter(Mandatory)][hashtable]$State)
    $tail = ($State.Pending.ToString() + ' ' + $State.Buffer.ToString()).Trim()
    [void]$State.Buffer.Clear()
    [void]$State.Pending.Clear()
    $State.PendingSentences = 0
    return $tail
}

function Get-SlopInstalledSpeechVoices {
    # SAPI voices installed on this machine, for the Settings picker.
    Add-Type -AssemblyName System.Speech
    $probe = [System.Speech.Synthesis.SpeechSynthesizer]::new()
    try { return @($probe.GetInstalledVoices() | Where-Object Enabled | ForEach-Object { $_.VoiceInfo.Name }) }
    finally { $probe.Dispose() }
}

function Get-SlopNaturalVoiceAdapterPath {
    return (Join-Path (Join-Path (Get-SlopAppRoot) 'data\tools') 'NaturalVoiceSAPIAdapter')
}

function Test-SlopNaturalVoiceAdapterRegistered {
    # The adapter registers its SAPI engine COM class under HKCR; either the
    # 64-bit or the 32-bit view counts as installed.
    foreach ($view in @('', 'Wow6432Node\')) {
        $clsid = "HKLM:\SOFTWARE\Classes\${view}CLSID\{013ab33b-ad1a-401c-8bee-f6e2b046a94e}"
        if (Test-Path -LiteralPath $clsid) { return $true }
    }
    return $false
}

function Get-SlopNaturalVoiceSetupState {
    # Read-only snapshot for the Settings voice card.
    $voices = @(Get-SlopInstalledSpeechVoices)
    $ava = @($voices | Where-Object { $_ -match '(?i)\bAva\b' })
    $avaPackage = @(Get-AppxPackage -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '(?i)^MicrosoftWindows\.Voice\..*Ava' })
    return @{
        AdapterRegistered   = (Test-SlopNaturalVoiceAdapterRegistered)
        AvaInstalled        = ($ava.Count -gt 0)
        AvaPackageInstalled = ($avaPackage.Count -gt 0)
        AvaVoice            = if ($ava.Count -gt 0) { [string]$ava[0] } else { '' }
        AdapterPath         = (Get-SlopNaturalVoiceAdapterPath)
        Voices              = $voices
    }
}

function Get-SlopNaturalVoiceNextStep {
    # Pure ordering for the setup flow, so the plan is testable without a machine.
    # The SAPI voice catalog is read once per process: a freshly registered
    # adapter needs an app restart before Ava can appear.
    param([Parameter(Mandatory)][hashtable]$State)
    if (-not $State.AdapterRegistered) { return 'install-adapter' }
    if ($State.AvaInstalled) { return 'select-ava' }
    if ($State.AvaPackageInstalled) { return 'restart-app' }
    return 'install-ava'
}

function Install-SlopNaturalVoiceAdapter {
    # Downloads the MIT-licensed SAPI adapter and registers its 64-bit engine
    # (one UAC prompt for the COM registration). It never touches the Store
    # voice package itself - that install stays with the user and Microsoft.
    $dir = Get-SlopNaturalVoiceAdapterPath
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $release = Invoke-RestMethod -Uri 'https://api.github.com/repos/gexgd0419/NaturalVoiceSAPIAdapter/releases/latest' `
        -Headers @{ 'User-Agent' = 'Sloppy' }
    $assets = @($release.assets | Where-Object { $_.name -match '\.zip$' })
    $asset = @($assets | Where-Object { $_.name -match '(?i)x64|x86' } | Select-Object -First 1)
    if ($asset.Count -eq 0) { $asset = @($assets | Select-Object -First 1) }
    if ($asset.Count -eq 0) { throw 'No adapter download found in the latest release.' }
    $zip = Join-Path $dir 'adapter.zip'
    Invoke-WebRequest -Uri $asset[0].browser_download_url -OutFile $zip -UseBasicParsing
    Expand-Archive -LiteralPath $zip -DestinationPath $dir -Force
    Remove-Item -LiteralPath $zip -Force
    $dll = @(Get-ChildItem -LiteralPath $dir -Recurse -Filter 'NaturalVoiceSAPIAdapter.dll' -File |
        Where-Object { $_.FullName -match '(?i)[\\/](x64|64)[\\/]' } | Select-Object -First 1)
    if ($dll.Count -eq 0) { $dll = @(Get-ChildItem -LiteralPath $dir -Recurse -Filter 'NaturalVoiceSAPIAdapter.dll' -File | Select-Object -First 1) }
    if ($dll.Count -eq 0) { throw 'Adapter DLL not found after download.' }
    $proc = Start-Process -FilePath 'regsvr32.exe' -ArgumentList @('/s', ('"' + $dll[0].FullName + '"')) -Verb RunAs -Wait -PassThru
    if ($proc.ExitCode -ne 0) { throw "Adapter registration failed (regsvr32 exit $($proc.ExitCode))." }
    # Local Narrator voices on, online voices off: offline and private by default.
    $enumerator = 'HKCU:\Software\NaturalVoiceSAPIAdapter\Enumerator'
    New-Item -Path $enumerator -Force | Out-Null
    Set-ItemProperty -Path $enumerator -Name 'NoNarratorVoices' -Value 0 -Type DWord
    Set-ItemProperty -Path $enumerator -Name 'NoEdgeVoices' -Value 1 -Type DWord
    Set-ItemProperty -Path $enumerator -Name 'NoAzureVoices' -Value 1 -Type DWord
    return @{ Ok = $true; Dll = $dll[0].FullName }
}

function Start-SlopSpeech {
    # SpeakAsync keeps the WPF dispatcher free; a long reply never freezes the UI.
    param(
        [AllowEmptyString()][string]$Text,
        [AllowEmptyString()][string]$Voice = '',
        [Nullable[int]]$Rate = $null,
        [object]$Synthesizer = $null
    )
    $clean = Get-SlopSpeakableText -Text $Text
    if ([string]::IsNullOrWhiteSpace($clean)) { return $false }
    if ($script:SlopSpeechSuppressed) { return $false }
    if ($null -eq $Synthesizer) { $Synthesizer = Get-SlopSpeechSynthesizer }
    if ($null -ne $Rate -and [int]$Synthesizer.Rate -ne [int]$Rate) {
        try { $Synthesizer.Rate = [int]$Rate } catch { }
    }
    if (-not [string]::IsNullOrWhiteSpace($Voice)) {
        # An uninstalled voice name must not kill the utterance; SAPI keeps its
        # current voice when SelectVoice fails. Re-selecting the current voice
        # can reset the engine mid-queue and clip the next attack, so only
        # switch when the voice actually differs.
        $currentVoice = ''
        try { $currentVoice = [string]$Synthesizer.Voice.Name } catch { }
        if (-not [string]::Equals($currentVoice, $Voice, [StringComparison]::OrdinalIgnoreCase)) {
            try { $Synthesizer.SelectVoice($Voice) } catch { }
        }
    }
    $Synthesizer.SpeakSsmlAsync((Get-SlopSpeechSsml -Text $clean)) | Out-Null
    return $true
}

function Close-SlopSpeech {
    # App exit: end the utterance and release the SAPI engine.
    if ($null -eq $script:SlopSpeechSynthesizer) { return }
    try { $script:SlopSpeechSynthesizer.Stop() } catch { }
    try { $script:SlopSpeechSynthesizer.Dispose() } catch { }
    $script:SlopSpeechSynthesizer = $null
}

function Stop-SlopSpeech {
    # Cancel whatever is speaking now. -Hold additionally keeps the rest of
    # this reply silent - Hush wants that, a new message taking the floor
    # does not, so holding is a caller decision, not a side effect of stop.
    [CmdletBinding()]
    param([object]$Synthesizer = $null, [switch]$Hold)
    if ($Hold) { $script:SlopSpeechSuppressed = $true }
    if ($null -eq $Synthesizer) { $Synthesizer = $script:SlopSpeechSynthesizer }
    if ($null -eq $Synthesizer) { return }
    try { $Synthesizer.Stop() } catch { }
    try { $Synthesizer.SpeakAsyncCancelAll() } catch { }
}
