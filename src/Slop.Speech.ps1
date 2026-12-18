# Local text-to-speech output. Headless: no WPF, no network. The synthesizer
# is created lazily so tests and headless callers never touch audio hardware.
$ErrorActionPreference = 'Stop'

$script:SlopSpeechSynthesizer = $null
$script:SlopSpeechMaxChars = 400

function Get-SlopSpeakableText {
    # Reply text is markdown with emoji; speech should read the words, not the
    # markup. Keep letters, digits, punctuation and spaces; drop symbols.
    param([AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return '' }
    $t = $Text
    $t = $t -replace '```[a-zA-Z0-9]*', ' '
    $t = $t -replace '`', ''
    # Roleplay actions (*tilts head*) are stage direction, not speech. Single
    # asterisks only, so markdown bold (**...**) survives.
    $t = $t -replace '(?<!\*)\*[^*\r\n]+\*(?!\*)', ' '
    $t = $t -replace '\[([^\]]+)\]\([^)]+\)', '$1'
    # Prosody pass: SAPI turns spaced dashes into long dead air and gags on
    # ellipses, and a URL is spelled out char by char. Normalize before speaking.
    $t = $t -replace 'https?://\S+', ' '
    $t = $t -replace '\s[\p{Pd}]+\s', ', '
    $t = $t -replace '\.{3,}', '.'
    $t = $t -replace '[#*_>|]+', ' '
    $t = $t -replace '[^\p{L}\p{N}\p{P}\p{Zs}]', ' '
    $t = ($t -replace '\s+', ' ').Trim()
    if ($t.Length -gt $script:SlopSpeechMaxChars) {
        $cut = $t.LastIndexOf(' ', $script:SlopSpeechMaxChars)
        if ($cut -lt 0) { $cut = $script:SlopSpeechMaxChars }
        $t = $t.Substring(0, $cut).Trim()
    }
    return $t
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
    return @{ Buffer = [System.Text.StringBuilder]::new() }
}

function Add-SlopSpeechChunk {
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [AllowEmptyString()][string]$Text
    )
    if ($Text) { [void]$State.Buffer.Append($Text) }
    $ready = [System.Collections.Generic.List[string]]::new()
    while ($true) {
        $m = [regex]::Match($State.Buffer.ToString(), "(?s)^(.+?[.!?][`"']?)(\s+)")
        if (-not $m.Success) { break }
        $ready.Add($m.Groups[1].Value)
        [void]$State.Buffer.Remove(0, $m.Index + $m.Length)
    }
    return $ready.ToArray()
}

function Complete-SlopSpeechStream {
    param([Parameter(Mandatory)][hashtable]$State)
    $tail = $State.Buffer.ToString().Trim()
    [void]$State.Buffer.Clear()
    return $tail
}

function Start-SlopSpeech {
    # SpeakAsync keeps the WPF dispatcher free; a long reply never freezes the UI.
    param(
        [AllowEmptyString()][string]$Text,
        [object]$Synthesizer = $null
    )
    $clean = Get-SlopSpeakableText -Text $Text
    if ([string]::IsNullOrWhiteSpace($clean)) { return $false }
    if ($null -eq $Synthesizer) { $Synthesizer = Get-SlopSpeechSynthesizer }
    $Synthesizer.SpeakAsync($clean) | Out-Null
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
    param([object]$Synthesizer = $null)
    if ($null -eq $Synthesizer) { $Synthesizer = $script:SlopSpeechSynthesizer }
    if ($null -eq $Synthesizer) { return }
    try { $Synthesizer.Stop() } catch { }
}
