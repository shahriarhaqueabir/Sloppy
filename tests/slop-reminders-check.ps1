#requires -Version 7.6
Describe 'Slop.Reminders' {
    BeforeAll {
        . (Join-Path $PSScriptRoot '../src/Slop.Reminders.ps1')
    }

    It 'parses a relative reminder' {
        $r = Resolve-SlopReminderRequest -Text 'remind me in 10 minutes to stretch'
        $r.Ok | Should -BeTrue
        ([DateTime]$r.DueUtc - (Get-Date).ToUniversalTime().AddMinutes(10)).Duration().TotalSeconds | Should -BeLessThan 90
        $r.Message | Should -Be 'stretch'
    }

    It 'parses an absolute same-day reminder and rolls a past time to tomorrow' {
        $now = [DateTime]::new(2026, 12, 18, 10, 0, 0, [DateTimeKind]::Local)
        $r = Resolve-SlopReminderRequest -Text 'remind me at 15:30 to call mom' -NowLocal $now
        $r.Ok | Should -BeTrue
        $r.DueUtc | Should -Be $now.Date.AddHours(15).AddMinutes(30).ToUniversalTime()
        $late = Resolve-SlopReminderRequest -Text 'remind me at 09:00 to earlier' -NowLocal $now
        $late.DueUtc | Should -Be $now.Date.AddDays(1).AddHours(9).ToUniversalTime()
    }

    It 'ignores ordinary chat' {
        (Resolve-SlopReminderRequest -Text 'hello there').Ok | Should -BeFalse
        (Resolve-SlopReminderRequest -Text 'remind me later').Ok | Should -BeFalse
    }

    It 'returns only due reminders and formats them' {
        $now = [DateTime]::UtcNow
        $list = @(
            (New-SlopReminder -Message 'past' -DueUtc $now.AddMinutes(-1))
            (New-SlopReminder -Message 'future' -DueUtc $now.AddMinutes(5))
        )
        $due = @(Get-SlopDueReminders -Reminders $list -NowUtc $now)
        $due.Count | Should -Be 1
        $due[0].Message | Should -Be 'past'
        Format-SlopReminder -Reminder $due[0] | Should -Match 'past'
    }

    It 'round-trips the store' {
        $path = Join-Path $TestDrive 'reminders.json'
        @(Read-SlopReminders -Path $path).Count | Should -Be 0
        $r = New-SlopReminder -Message 'drink water' -DueUtc ([DateTime]::UtcNow.AddMinutes(30))
        Write-SlopReminders -Path $path -Reminders @($r)
        $back = @(Read-SlopReminders -Path $path)
        $back.Count | Should -Be 1
        $back[0].Message | Should -Be 'drink water'
    }
}
