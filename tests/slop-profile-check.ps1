#requires -Version 7.6
Describe 'Sloppy user profile' {
    BeforeAll {
        . (Join-Path $PSScriptRoot '../src/Slop.Config.ps1')
        . (Join-Path $PSScriptRoot '../src/Slop.Profile.ps1')
        $env:SLOP_TEST_INSTALL_ROOT = Join-Path ([IO.Path]::GetTempPath()) ('slop-profile-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path (Join-Path $env:SLOP_TEST_INSTALL_ROOT 'data') -Force | Out-Null
        $script:Path = Join-Path $env:SLOP_TEST_INSTALL_ROOT 'data/profile.json'
    }
    AfterAll {
        Remove-Item -LiteralPath $env:SLOP_TEST_INSTALL_ROOT -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item Env:SLOP_TEST_INSTALL_ROOT -ErrorAction SilentlyContinue
    }
    It 'defaults cleanly when the file is missing' {
        $p = Read-SlopProfile -Path $script:Path
        $p.displayName | Should -Be ''
        $p.gender | Should -Be 'prefer-not-to-say'
    }
    It 'requires a name and accepts a full profile' {
        (Test-SlopProfile -Profile @{ displayName = '' }).Ok | Should -BeFalse
        $good = @{ displayName = 'Abir'; gender = 'man'; pronouns = 'he/him'; bio = 'Builder.'; occupation = 'Engineer'; timezone = 'Europe/Berlin'; languages = 'en, de'; interests = 'agents'; notes = '' }
        (Test-SlopProfile -Profile $good).Ok | Should -BeTrue
    }
    It 'rejects oversize and control-character fields' {
        (Test-SlopProfile -Profile @{ displayName = 'x'; bio = ('b' * 501) }).Ok | Should -BeFalse
        (Test-SlopProfile -Profile @{ displayName = "bad`0name" }).Ok | Should -BeFalse
        (Test-SlopProfile -Profile @{ displayName = 'x'; gender = 'robot' }).Ok | Should -BeFalse
        (Test-SlopProfile -Profile @{ displayName = 'x'; notes = ('n' * 301) }).Ok | Should -BeFalse
    }
    It 'round-trips atomically with a backup' {
        Write-SlopProfile -Profile @{ displayName = 'Abir'; gender = 'man'; pronouns = 'he/him'; bio = 'one' } -Path $script:Path
        (Read-SlopProfile -Path $script:Path).displayName | Should -Be 'Abir'
        Write-SlopProfile -Profile @{ displayName = 'Abir'; gender = 'man'; pronouns = 'he/him'; bio = 'two' } -Path $script:Path
        (Get-Content -LiteralPath "$($script:Path).bak" -Raw) | Should -Match 'one'
        (Read-SlopProfile -Path $script:Path).bio | Should -Be 'two'
    }
    It 'renders a prompt section and omits declined gender' {
        $text = Get-SlopProfilePrompt -Profile @{ displayName = 'Abir'; gender = 'prefer-not-to-say'; pronouns = 'they/them'; bio = 'Builder.' }
        $text | Should -Match 'Abir'
        $text | Should -Match 'they/them'
        $text | Should -Not -Match 'Gender'
        (Get-SlopProfilePrompt -Profile @{ displayName = '' }) | Should -Be ''
    }
}
