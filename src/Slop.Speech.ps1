# Local text-to-speech output. Headless: no WPF, no network. The synthesizer
# is created lazily so tests and headless callers never touch audio hardware.
$ErrorActionPreference = 'Stop'

$script:SlopSpeechSynthesizer = $null
# Measured pause defaults for the SAPI engine: it under-pauses periods and
# gives bullets/sections no pause at all, so speech shapes them explicitly.
$script:SlopSpeechPauses = @{
    CommaMs    = 250
    SentenceMs = 600
    BulletMs   = 450
    LineMs     = 400
    SectionMs  = 1000
}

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
    # Turn cleaned text into a SAPI speak document with an explicit break per
    # pause type. Breaks measured working on this engine (+1 s for 1000ms).
    param([AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return '' }
    $p = $script:SlopSpeechPauses
    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.Append('<speak version="1.0" xmlns="http://www.w3.org/2001/10/synthesis" xml:lang="en-US">')
    $previousWasContent = $false
    foreach ($rawLine in ($Text -split '\r?\n')) {
        $line = $rawLine.Trim()
        if (-not $line) {
            if ($previousWasContent) {
                [void]$sb.Append(('<break time="{0}ms"/>' -f $p.SectionMs))
                $previousWasContent = $false
            }
            continue
        }
        $isBullet = $line -match '^(?:[-•]|\d+[.)])\s+(?<item>.+)$'
        if ($isBullet) { $line = $Matches['item'] }
        $line = $line -replace '&', '&amp;' -replace '<', '&lt;' -replace '>', '&gt;'
        $line = $line -replace ',\s*', (',<break time="{0}ms"/> ' -f $p.CommaMs)
        $endsSentence = $line -match '[.!?]$'
        $line = $line -replace '([.!?])\s*', ('$1<break time="{0}ms"/> ' -f $p.SentenceMs)
        [void]$sb.Append($line)
        if ($isBullet) { [void]$sb.Append(('<break time="{0}ms"/>' -f $p.BulletMs)) }
        elseif (-not $endsSentence) { [void]$sb.Append(('<break time="{0}ms"/>' -f $p.LineMs)) }
        $previousWasContent = $true
    }
    [void]$sb.Append('</speak>')
    return $sb.ToString()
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
        if ($State.PendingSentences -ge 2 -or $State.Pending.Length -ge 240) {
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
    if ($null -eq $Synthesizer) { $Synthesizer = Get-SlopSpeechSynthesizer }
    if ($null -ne $Rate) {
        try { $Synthesizer.Rate = [int]$Rate } catch { }
    }
    if (-not [string]::IsNullOrWhiteSpace($Voice)) {
        # An uninstalled voice name must not kill the utterance; SAPI keeps its
        # current voice when SelectVoice fails.
        try { $Synthesizer.SelectVoice($Voice) } catch { }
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
    param([object]$Synthesizer = $null)
    if ($null -eq $Synthesizer) { $Synthesizer = $script:SlopSpeechSynthesizer }
    if ($null -eq $Synthesizer) { return }
    try { $Synthesizer.Stop() } catch { }
}
