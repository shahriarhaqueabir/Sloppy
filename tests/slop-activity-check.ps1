#requires -Version 7.6
Describe 'Slop activity log' {
    BeforeAll {
        . (Join-Path $PSScriptRoot '../src/Slop.Config.ps1')
        $script:LogPath = Join-Path $TestDrive 'activity.jsonl'
    }
    BeforeEach { $script:SlopDebugLogging = $true }
    AfterEach { $script:SlopDebugLogging = $false }

    It 'writes nothing while debug logging is off' {
        $script:SlopDebugLogging = $false
        Update-SlopActivityLog -Event 'hidden' -Path $script:LogPath
        Test-Path -LiteralPath $script:LogPath | Should -BeFalse
    }

    It 'appends one JSON line per event with a timestamp and detail' {
        Update-SlopActivityLog -Event 'send' -Detail @{ chars = 12 } -Path $script:LogPath
        $lines = @(Get-Content -LiteralPath $script:LogPath)
        $lines.Count | Should -Be 1
        $entry = $lines[0] | ConvertFrom-Json
        $entry.event | Should -Be 'send'
        $entry.detail.chars | Should -Be 12
        [DateTime]::Parse($entry.ts) | Should -Not -BeNullOrEmpty
    }

    It 'appends rather than overwrites' {
        Update-SlopActivityLog -Event 'mic-start' -Path $script:LogPath
        Update-SlopActivityLog -Event 'mic-stop' -Path $script:LogPath
        @(Get-Content -LiteralPath $script:LogPath).Count | Should -Be 3
    }

    It 'rotates the log once it grows past the cap' {
        Set-Content -LiteralPath $script:LogPath -Value ('x' * 530000) -NoNewline
        Update-SlopActivityLog -Event 'after-rotate' -Path $script:LogPath
        Test-Path -LiteralPath "$script:LogPath.old" | Should -BeTrue
        $entry = (Get-Content -LiteralPath $script:LogPath) | ConvertFrom-Json
        $entry.event | Should -Be 'after-rotate'
    }

    It 'never throws when the path is unwritable' {
        { Update-SlopActivityLog -Event 'x' -Path 'Z:\nope\activity.jsonl' } | Should -Not -Throw
    }
}
