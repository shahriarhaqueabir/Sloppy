# src/Slop.Companion.ps1 -- deterministic companion nudges. Pure: no WPF, no
# network. Care, not facts: every line is a template chosen from activity time,
# so it works offline in both tiers and can never invent a system claim.
$ErrorActionPreference = 'Stop'

function New-SlopCompanionState {
    param([Parameter(Mandatory)][datetime]$Now)
    return @{
        ActiveMinutes = 0.0
        LastTick      = $Now
        LastNudge     = @{}
        WasIdle       = $false
        IdleSince     = $null
    }
}

function Get-SlopCompanionQuietHours {
    param([hashtable]$Settings = @{})
    $start = if ($Settings.ContainsKey('QuietStart')) { [int]$Settings['QuietStart'] } else { 23 }
    $end = if ($Settings.ContainsKey('QuietEnd')) { [int]$Settings['QuietEnd'] } else { 7 }
    return @{ Start = $start; End = $end }
}

function Test-SlopCompanionQuiet {
    param([Parameter(Mandatory)][datetime]$Now, [hashtable]$Settings = @{})
    $quiet = Get-SlopCompanionQuietHours -Settings $Settings
    $hour = $Now.Hour
    if ($quiet.Start -le $quiet.End) { return ($hour -ge $quiet.Start -and $hour -lt $quiet.End) }
    return ($hour -ge $quiet.Start -or $hour -lt $quiet.End)
}

function Get-SlopCompanionNudge {
    # Returns at most one line and updates the state. Active time accrues while
    # the human is present (idle under 5 minutes); a longer idle resets the
    # streak and earns one welcome-back line on return.
    param(
        [Parameter(Mandatory)][hashtable]$State,
        [Parameter(Mandatory)][datetime]$Now,
        [int]$IdleMinutes = 0,
        [hashtable]$Settings = @{}
    )
    $elapsed = ($Now - [datetime]$State.LastTick).TotalMinutes
    $State.LastTick = $Now
    if ($elapsed -lt 0) { $elapsed = 0 }
    if ($elapsed -gt 5) { $elapsed = 5 }

    if ($IdleMinutes -ge 5) {
        if (-not $State.WasIdle) {
            $State.WasIdle = $true
            # The idle started earlier than this poll; keep its real start.
            $State.IdleSince = $Now.AddMinutes(-$IdleMinutes)
        }
        return $null
    }

    if ($State.WasIdle) {
        $away = if ($State.IdleSince) { ($Now - [datetime]$State.IdleSince).TotalMinutes } else { [double]$IdleMinutes }
        $State.WasIdle = $false
        $State.IdleSince = $null
        $State.ActiveMinutes = 0.0
        if ($away -ge 30 -and -not (Test-SlopCompanionQuiet -Now $Now -Settings $Settings)) {
            $State.LastNudge['welcome-back'] = $Now
            $State.LastNudge['any'] = $Now
            return "Welcome back - you were away $([int]$away) minutes. Where were we?"
        }
        return $null
    }

    $State.ActiveMinutes = [double]$State.ActiveMinutes + $elapsed
    if (Test-SlopCompanionQuiet -Now $Now -Settings $Settings) { return $null }
    if ($State.LastNudge.ContainsKey('any') -and ($Now - [datetime]$State.LastNudge['any']).TotalMinutes -lt 10) { return $null }

    $waterMinutes = if ($Settings.ContainsKey('WaterMinutes')) { [int]$Settings['WaterMinutes'] } else { 60 }
    $breakMinutes = if ($Settings.ContainsKey('BreakMinutes')) { [int]$Settings['BreakMinutes'] } else { 90 }
    $kinds = @(
        @{ Kind = 'water'; At = $waterMinutes; Cooldown = 60; Text = 'Water break - drink something, then come back to it.' }
        @{ Kind = 'break'; At = $breakMinutes; Cooldown = 90; Text = 'Long stretch. Stand up, stretch, look far away for a minute.' }
        @{ Kind = 'work-question'; At = 120; Cooldown = 120; Text = 'What are you working on? Say it out loud if it helps - I am listening.' }
        @{ Kind = 'checkin'; At = 180; Cooldown = 180; Text = 'You have been at it a while. You ok? Keep going or take a breath?' }
    ) | Sort-Object { $_.At }
    foreach ($kind in $kinds) {
        if ($State.ActiveMinutes -lt $kind.At) { continue }
        if ($State.LastNudge.ContainsKey($kind.Kind) -and ($Now - [datetime]$State.LastNudge[$kind.Kind]).TotalMinutes -lt $kind.Cooldown) { continue }
        $State.LastNudge[$kind.Kind] = $Now
        $State.LastNudge['any'] = $Now
        return [string]$kind.Text
    }
    return $null
}
