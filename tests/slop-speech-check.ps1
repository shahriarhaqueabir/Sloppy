#Requires -Version 7.4
BeforeAll {
    $script:Root = Split-Path $PSScriptRoot -Parent
    . (Join-Path $script:Root 'src/Slop.Speech.ps1')

    function New-FakeSynth {
        $fake = [pscustomobject]@{
            Spoken   = [System.Collections.Generic.List[string]]::new()
            Stopped  = $false
            Disposed = $false
        }
        $fake | Add-Member -MemberType ScriptMethod -Name SpeakAsync -Value {
            param([string]$Text) $this.Spoken.Add($Text)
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
    It 'caps long text at a word boundary' {
        $out = Get-SlopSpeakableText ('word ' * 200)
        $out.Length | Should -BeLessOrEqual 400
        $out | Should -Not -Match '\S{1,}$\s\s'
        ($out -split ' ') | ForEach-Object { $_ | Should -Be 'word' }
    }
}

Describe 'streaming sentence buffer' {
    It 'emits nothing until a sentence is complete' {
        $st = New-SlopSpeechStream
        @(Add-SlopSpeechChunk -State $st -Text 'Hello there').Count | Should -Be 0
    }
    It 'emits a full sentence and keeps the remainder' {
        $st = New-SlopSpeechStream
        $out = Add-SlopSpeechChunk -State $st -Text 'First one. Second'
        @($out) | Should -Be @('First one.')
        Complete-SlopSpeechStream -State $st | Should -Be 'Second'
    }
    It 'emits several sentences from one chunk' {
        $st = New-SlopSpeechStream
        @(Add-SlopSpeechChunk -State $st -Text 'One. Two! Three? four').Count | Should -Be 3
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
        $fake.Spoken[0] | Should -Be 'Hello world'
    }
    It 'stops a running utterance' {
        $fake = New-FakeSynth
        Stop-SlopSpeech -Synthesizer $fake
        $fake.Stopped | Should -BeTrue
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
