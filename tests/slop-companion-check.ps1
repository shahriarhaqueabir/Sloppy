#requires -Version 7.6
Describe 'Sloppy companion nudges' {
    BeforeAll { . (Join-Path $PSScriptRoot '../src/Slop.Companion.ps1') }
    BeforeEach {
        $script:t = [datetime]'2026-12-20T14:00:00'
        $script:s = New-SlopCompanionState -Now $script:t
    }
    It 'stays silent while idle minutes keep it from accruing' {
        for ($i = 1; $i -le 20; $i++) {
            Get-SlopCompanionNudge -State $script:s -Now $script:t.AddMinutes($i) -IdleMinutes 6 -Settings @{} | Should -BeNullOrEmpty
        }
        $script:s.ActiveMinutes | Should -Be 0
    }
    It 'asks for water after an hour of active work' {
        $line = $null
        for ($i = 1; $i -le 61; $i++) {
            $got = Get-SlopCompanionNudge -State $script:s -Now $script:t.AddMinutes($i) -IdleMinutes 0 -Settings @{}
            if ($got) { $line = $got }
        }
        $line | Should -Match 'Water|water'
    }
    It 'cooldowns each kind' {
        $script:s.ActiveMinutes = 200
        $first = Get-SlopCompanionNudge -State $script:s -Now $script:t -IdleMinutes 0 -Settings @{}
        $first | Should -Not -BeNullOrEmpty
        Get-SlopCompanionNudge -State $script:s -Now $script:t.AddMinutes(1) -IdleMinutes 0 -Settings @{} | Should -BeNullOrEmpty
    }
    It 'honours quiet hours' {
        $script:s.ActiveMinutes = 200
        Get-SlopCompanionNudge -State $script:s -Now ([datetime]'2026-12-20T02:00:00') -IdleMinutes 0 -Settings @{} | Should -BeNullOrEmpty
    }
    It 'welcomes you back after a long idle' {
        $script:s = New-SlopCompanionState -Now $script:t
        Get-SlopCompanionNudge -State $script:s -Now $script:t.AddMinutes(31) -IdleMinutes 31 -Settings @{} | Should -BeNullOrEmpty
        Get-SlopCompanionNudge -State $script:s -Now $script:t.AddMinutes(32) -IdleMinutes 0 -Settings @{} | Should -Match 'back'
    }
}
