#Requires -Version 7.4
BeforeAll {
    $script:Root = Split-Path $PSScriptRoot -Parent
    . (Join-Path $script:Root 'src/Slop.Speech.ps1')

    function New-FakeSynth {
        $fake = [pscustomobject]@{
            Spoken        = [System.Collections.Generic.List[string]]::new()
            Stopped       = $false
            Disposed      = $false
            SelectedVoice = $null
            Rate          = $null
        }
        $fake | Add-Member -MemberType ScriptMethod -Name SelectVoice -Value {
            param([string]$Name) $this.SelectedVoice = $Name
        }
        $fake | Add-Member -MemberType ScriptMethod -Name SpeakSsmlAsync -Value {
            param([string]$Ssml) $this.Spoken.Add($Ssml)
        }
        $fake | Add-Member -MemberType ScriptMethod -Name Stop -Value {
            $this.Stopped = $true
        }
        $fake | Add-Member -MemberType ScriptMethod -Name Dispose -Value {
            $this.Disposed = $true
        }
        return $fake
    }
}

Describe 'speakable text' {
    It 'strips markdown and emoji' {
        Get-SlopSpeakableText '**Hi** there 🎤 `code`' | Should -Be 'Hi there code'
    }
    It 'drops roleplay action spans instead of reading them' {
        Get-SlopSpeakableText '*tilts head* Hello there' | Should -Be 'Hello there'
        Get-SlopSpeakableText 'Hello *nuzzle* there *purr*' | Should -Be 'Hello there'
    }
    It 'keeps bold text but removes its markers' {
        Get-SlopSpeakableText '**Very** good' | Should -Be 'Very good'
    }
    It 'normalizes punctuation for speech prosody' {
        Get-SlopSpeakableText 'Wait - what... really?' | Should -Be 'Wait, what. really?'
        Get-SlopSpeakableText 'Done -- finally' | Should -Be 'Done, finally'
    }
    It 'drops bare URLs instead of spelling them out' {
        Get-SlopSpeakableText 'See https://example.com/x?y=1 for details' | Should -Be 'See for details'
    }
    It 'returns empty for blank input' {
        Get-SlopSpeakableText '   ' | Should -Be ''
    }
    It 'keeps list bullets intact' {
        Get-SlopSpeakableText "plan:`n- first item" | Should -Be "plan:`n- first item"
    }
    It 'preserves line structure for pause shaping' {
        Get-SlopSpeakableText "a`n`nb" | Should -Be "a`n`nb"
    }
    It 'drops underscore action spans but keeps snake_case words' {
        Get-SlopSpeakableText '_tilts head_ Hello there' | Should -Be 'Hello there'
        Get-SlopSpeakableText 'voice_enabled stays' | Should -Be 'voice enabled stays'
    }
    It 'drops fenced code blocks entirely' {
        $fence = '```'
        Get-SlopSpeakableText ('Look:' + "`n" + $fence + 'powershell' + "`n" + '$cfg.x = 1' + "`n" + $fence) | Should -Be 'Look:'
    }
    It 'keeps long text intact instead of truncating it' {
        $long = Get-SlopSpeakableText ('word ' * 200)
        $long.Length | Should -BeGreaterThan 400
        ($long -split ' ') | ForEach-Object { $_ | Should -Be 'word' }
    }
}

Describe 'ssml pauses' {
    It 'builds a speak document with breaks after commas and sentences' {
        $ssml = Get-SlopSpeechSsml 'Hi, there. Done'
        $ssml | Should -Match '^<speak'
        $ssml | Should -Match 'Hi,<break time="250ms"/> there\.<break time="600ms"/>'
        $ssml | Should -Match '</speak>$'
    }
    It 'gives bullets and sections their own longer breaks' {
        $bullet = Get-SlopSpeechSsml "- one`n- two"
        $bullet | Should -Match 'one<break time="450ms"/>'
        $bullet | Should -Match 'two<break time="450ms"/>'
        $section = Get-SlopSpeechSsml "Para.`n`nNext"
        $section | Should -Match '<break time="1000ms"/>'
    }
    It 'keeps bullets through the full sanitiser pipeline' {
        Get-SlopSpeechSsml (Get-SlopSpeakableText "- one`n- two") | Should -Match 'one<break time="450ms"/>'
    }
    It 'escapes xml metacharacters' {
        Get-SlopSpeechSsml 'a < b & c' | Should -Match 'a &lt; b &amp; c'
    }
    It 'returns empty for blank input' {
        Get-SlopSpeechSsml '  ' | Should -Be ''
    }
}

Describe 'streaming sentence buffer' {
    It 'emits nothing until a sentence is complete' {
        $st = New-SlopSpeechStream
        Add-SlopSpeechChunk -State $st -Text 'Hello there' | Should -BeNullOrEmpty
    }
    It 'holds one sentence and merges it with the next to cut prompt boundaries' {
        $st = New-SlopSpeechStream
        Add-SlopSpeechChunk -State $st -Text 'First one. ' | Should -BeNullOrEmpty
        Add-SlopSpeechChunk -State $st -Text 'Second. ' | Should -Be 'First one. Second.'
    }
    It 'emits several sentences from one chunk as one merged prompt' {
        $st = New-SlopSpeechStream
        Add-SlopSpeechChunk -State $st -Text 'One. Two! Three? four' | Should -Be 'One. Two!'
        Complete-SlopSpeechStream -State $st | Should -Be 'Three? four'
    }
    It 'keeps newline structure inside the merged prompt' {
        $st = New-SlopSpeechStream
        Add-SlopSpeechChunk -State $st -Text "One.`nTwo" | Out-Null
        $next = Add-SlopSpeechChunk -State $st -Text ' more. '
        @($next)[0] | Should -Match "(?s)One\.\s+`nTwo more\."
    }
    It 'skips code that spans chunks, fence to fence' {
        $fence = '```'
        $st = New-SlopSpeechStream
        Add-SlopSpeechChunk -State $st -Text ('Before. ' + $fence + 'powershell') | Should -BeNullOrEmpty
        Add-SlopSpeechChunk -State $st -Text ("`n" + '$cfg.x = 1') | Should -BeNullOrEmpty
        Add-SlopSpeechChunk -State $st -Text ("`n" + $fence + ' After. ') | Should -Be 'Before. After.'
    }
    It 'flushes the tail at completion and empties the buffer' {
        $st = New-SlopSpeechStream
        Add-SlopSpeechChunk -State $st -Text 'No terminator yet' | Out-Null
        Complete-SlopSpeechStream -State $st | Should -Be 'No terminator yet'
        Complete-SlopSpeechStream -State $st | Should -Be ''
    }
}

Describe 'speech playback' {
    It 'does not speak blank text' {
        $fake = New-FakeSynth
        Start-SlopSpeech -Text '  ' -Synthesizer $fake | Should -BeFalse
        $fake.Spoken.Count | Should -Be 0
    }
    It 'speaks cleaned text asynchronously' {
        $fake = New-FakeSynth
        Start-SlopSpeech -Text 'Hello **world**' -Synthesizer $fake | Should -BeTrue
        $fake.Spoken[0] | Should -Match '^<speak'
        $fake.Spoken[0] | Should -Match 'Hello world'
        $fake.Spoken[0] | Should -Match '<break'
    }
    It 'applies the configured rate' {
        $fake = New-FakeSynth
        Start-SlopSpeech -Text 'Hello there' -Rate 3 -Synthesizer $fake | Out-Null
        $fake.Rate | Should -Be 3
    }
    It 'stops a running utterance' {
        $fake = New-FakeSynth
        Stop-SlopSpeech -Synthesizer $fake
        $fake.Stopped | Should -BeTrue
    }
    It 'applies the configured voice and leaves the selection alone when unset' {
        $fake = New-FakeSynth
        Start-SlopSpeech -Text 'Hello there' -Voice 'Microsoft Mark' -Synthesizer $fake | Out-Null
        $fake.SelectedVoice | Should -Be 'Microsoft Mark'
        $other = New-FakeSynth
        Start-SlopSpeech -Text 'Hello there' -Synthesizer $other | Out-Null
        $other.SelectedVoice | Should -BeNullOrEmpty
    }
    It 'tolerates stop with no synthesizer created' {
        { Stop-SlopSpeech -Synthesizer $null } | Should -Not -Throw
    }
    It 'closes the synthesizer on app exit' {
        $fake = New-FakeSynth
        $script:SlopSpeechSynthesizer = $fake
        Close-SlopSpeech
        $fake.Stopped | Should -BeTrue
        $fake.Disposed | Should -BeTrue
        $script:SlopSpeechSynthesizer | Should -BeNullOrEmpty
    }
}
