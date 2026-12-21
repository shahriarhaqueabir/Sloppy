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

Describe 'ssml document' {
    It 'leads the prompt with one short silent buffer' {
        $ssml = Get-SlopSpeechSsml 'Hi, there. Done'
        $ssml | Should -Match '^<speak[^>]*><break time="150ms"/>Hi there\. Done\.</speak>$'
        ([regex]::Matches($ssml, '<break ')).Count | Should -Be 1
    }
    It 'wraps punctuation-shaped text and keeps the buffer as the only break' {
        $ssml = Get-SlopSpeechSsml 'Hi, there. Done'
        $ssml | Should -Match '^<speak'
        $ssml | Should -Match 'Hi there\. Done\.'
        $ssml | Should -Match '</speak>$'
        ([regex]::Matches($ssml, '<break ')).Count | Should -Be 1
    }
    It 'turns bullets and sections into sentence punctuation, never extra breaks' {
        $bullet = Get-SlopSpeechSsml "- one`n- two"
        $bullet | Should -Match 'one\. two\.'
        ([regex]::Matches($bullet, '<break ')).Count | Should -Be 1
        $section = Get-SlopSpeechSsml "Para.`n`nNext"
        $section | Should -Match 'Para\. Next\.'
        ([regex]::Matches($section, '<break ')).Count | Should -Be 1
    }
    It 'keeps bullets through the full sanitiser pipeline' {
        Get-SlopSpeechSsml (Get-SlopSpeakableText "- one`n- two") | Should -Match 'one\. two\.'
    }
    It 'keeps commas inside numbers' {
        Get-SlopSpeechSsml 'It costs 1,000 dollars' | Should -Match '1,000'
    }
    It 'turns a trailing colon into a sentence end' {
        Get-SlopSpeechSsml "Plan:`nnext step" | Should -Match 'Plan\. next step\.'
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
    It 'holds two sentences and merges them with the next to cut prompt boundaries' {
        $st = New-SlopSpeechStream
        Add-SlopSpeechChunk -State $st -Text 'First one. ' | Should -BeNullOrEmpty
        Add-SlopSpeechChunk -State $st -Text 'Second. ' | Should -BeNullOrEmpty
        Add-SlopSpeechChunk -State $st -Text 'Third. ' | Should -Be 'First one. Second. Third.'
    }
    It 'emits several sentences from one chunk as one merged prompt' {
        $st = New-SlopSpeechStream
        Add-SlopSpeechChunk -State $st -Text 'One. Two! Three? four' | Should -Be 'One. Two! Three?'
        Complete-SlopSpeechStream -State $st | Should -Be 'four'
    }
    It 'keeps newline structure inside the merged prompt' {
        $st = New-SlopSpeechStream
        Add-SlopSpeechChunk -State $st -Text "One.`nTwo" | Out-Null
        $next = Complete-SlopSpeechStream -State $st
        $next | Should -Match "(?s)One\.\s+`nTwo"
    }
    It 'flushes a long single sentence once it passes the length cap' {
        $st = New-SlopSpeechStream
        Add-SlopSpeechChunk -State $st -Text (('word ' * 90) + 'done. ') | Should -Not -BeNullOrEmpty
    }
    It 'skips code that spans chunks, fence to fence' {
        $fence = '```'
        $st = New-SlopSpeechStream
        Add-SlopSpeechChunk -State $st -Text ('Before. ' + $fence + 'powershell') | Should -BeNullOrEmpty
        Add-SlopSpeechChunk -State $st -Text ("`n" + '$cfg.x = 1') | Should -BeNullOrEmpty
        Add-SlopSpeechChunk -State $st -Text ("`n" + $fence + ' After. ') | Should -BeNullOrEmpty
        Complete-SlopSpeechStream -State $st | Should -Be 'Before. After.'
    }
    It 'flushes the tail at completion and empties the buffer' {
        $st = New-SlopSpeechStream
        Add-SlopSpeechChunk -State $st -Text 'No terminator yet' | Out-Null
        Complete-SlopSpeechStream -State $st | Should -Be 'No terminator yet'
        Complete-SlopSpeechStream -State $st | Should -Be ''
    }
}

Describe 'natural voice setup plan' {
    It 'orders adapter, restart, voice, then selection' {
        Get-SlopNaturalVoiceNextStep -State @{ AdapterRegistered = $false; AvaInstalled = $false } | Should -Be 'install-adapter'
        Get-SlopNaturalVoiceNextStep -State @{ AdapterRegistered = $true; AvaInstalled = $false; AvaPackageInstalled = $false } | Should -Be 'install-ava'
        Get-SlopNaturalVoiceNextStep -State @{ AdapterRegistered = $true; AvaInstalled = $false; AvaPackageInstalled = $true } | Should -Be 'restart-app'
        Get-SlopNaturalVoiceNextStep -State @{ AdapterRegistered = $true; AvaInstalled = $true } | Should -Be 'select-ava'
    }
}

Describe 'speech playback' {
    BeforeEach { $script:SlopSpeechSuppressed = $false }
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
        $fake.Spoken[0] | Should -Not -Match '<break time="\d+ms"/>\s*</speak>'
    }
    It 'applies the configured rate' {
        $fake = New-FakeSynth
        Start-SlopSpeech -Text 'Hello there' -Rate 3 -Synthesizer $fake | Out-Null
        $fake.Rate | Should -Be 3
    }
    It 'stops a running utterance without muting the next reply' {
        $fake = New-FakeSynth
        Stop-SlopSpeech -Synthesizer $fake
        $fake.Stopped | Should -BeTrue
        # A new message takes the floor: it must still be able to speak.
        Start-SlopSpeech -Text 'next sentence' -Synthesizer $fake | Should -BeTrue
    }
    It 'holds the silence for the rest of the reply when hush asks' {
        $fake = New-FakeSynth
        Stop-SlopSpeech -Hold -Synthesizer $fake
        $fake.Stopped | Should -BeTrue
        # A streaming reply keeps sending sentences: none may speak after Hush.
        Start-SlopSpeech -Text 'next sentence' -Synthesizer $fake | Should -BeFalse
    }
    It 'applies the configured voice and leaves the selection alone when unset' {
        $fake = New-FakeSynth
        Start-SlopSpeech -Text 'Hello there' -Voice 'Microsoft Mark' -Synthesizer $fake | Out-Null
        $fake.SelectedVoice | Should -Be 'Microsoft Mark'
        $other = New-FakeSynth
        Start-SlopSpeech -Text 'Hello there' -Synthesizer $other | Out-Null
        $other.SelectedVoice | Should -BeNullOrEmpty
    }
    It 'does not re-apply a voice that is already current' {
        $fake = New-FakeSynth
        $fake | Add-Member -NotePropertyName Voice -NotePropertyValue ([pscustomobject]@{ Name = 'Microsoft Mark' })
        Start-SlopSpeech -Text 'Hello there' -Voice 'Microsoft Mark' -Synthesizer $fake | Out-Null
        $fake.SelectedVoice | Should -BeNullOrEmpty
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
