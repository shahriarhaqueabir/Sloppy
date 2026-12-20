#requires -Version 7.6
Describe 'Sloppy voice recalibration' {
    BeforeAll {
        $script:root = Split-Path $PSScriptRoot -Parent
        $script:sloppy = Get-Content (Join-Path $script:root 'agent/SLOPPY.md') -Raw
        $script:companion = Get-Content (Join-Path $script:root 'agent/abilities/companion-voice.md') -Raw
        $script:brand = Get-Content (Join-Path $script:root 'agent/BRAND.md') -Raw
        $script:allAgentText = (Get-ChildItem (Join-Path $script:root 'agent') -Recurse -Filter *.md |
            ForEach-Object { Get-Content $_.FullName -Raw }) -join "`n"
    }
    It 'removes the caveman voice completely' {
        $script:allAgentText | Should -Not -Match '(?i)caveman'
        $script:sloppy | Should -Not -Match 'Sloppy see it|me think'
    }
    It 'keeps the creature identity and the speech-safe stage directions' {
        $script:sloppy | Should -Match 'kawaii'
        $script:sloppy | Should -Match 'not an assistant'
        $script:sloppy | Should -Match 'asterisk'
        $script:sloppy | Should -Match 'strips?'
    }
    It 'adds the presence rules' {
        $script:sloppy | Should -Match '## Presence'
        $script:sloppy | Should -Match 'never pad|do not pad'
        $script:sloppy | Should -Match 'flatter'
    }
    It 'makes companion-voice the concrete rulebook' {
        $script:companion | Should -Match 'filler'
        $script:companion | Should -Match 'flattery'
        $script:companion | Should -Match 'short'
    }
    It 'stays general for the public' {
        $script:allAgentText | Should -Not -Match 'Jes-E|Hawk|Jesse'
    }
    It 'speaks in words, with no animal noises by default' {
        $script:allAgentText | Should -Not -Match '(?i)\bnya\b|\bmrrp\b|\beep\b|\bhm\?'
    }
    It 'names the companion traits' {
        foreach ($word in @('smart', 'cheeky', 'warm', 'cuddly', 'friendly', 'honest', 'transparent', 'verbose', 'helpful')) {
            $script:sloppy | Should -Match $word
        }
    }
}
