# Local reminders: parse, store and due-check. Headless: no WPF, no network.
$ErrorActionPreference = 'Stop'

function New-SlopReminder {
    param(
        [Parameter(Mandatory)][string]$Message,
        [Parameter(Mandatory)][DateTime]$DueUtc
    )
    return [pscustomobject]@{
        Id      = [guid]::NewGuid().ToString('N')
        Message = $Message
        DueUtc  = $DueUtc.ToUniversalTime().ToString('o')
    }
}

function Resolve-SlopReminderRequest {
    # "remind me in 10 minutes to stretch" / "remind me at 15:30 to call mom".
    # Deliberately narrow: anything else falls through to the brain.
    param(
        [AllowEmptyString()][string]$Text,
        [DateTime]$NowLocal = (Get-Date)
    )
    $t = ([string]$Text).Trim()
    $relative = [regex]::Match($t, '(?i)^remind me in (?<n>\d{1,3})\s*(?<unit>minutes?|mins?|m|hours?|hrs?|h)\s+to\s+(?<msg>.+)$')
    if ($relative.Success) {
        $count = [int]$relative.Groups['n'].Value
        $minutes = if ($relative.Groups['unit'].Value.ToLowerInvariant() -like 'h*') { $count * 60 } else { $count }
        return @{ Ok = $true; DueUtc = $NowLocal.AddMinutes($minutes).ToUniversalTime(); Message = $relative.Groups['msg'].Value.Trim() }
    }
    $absolute = [regex]::Match($t, '(?i)^remind me at (?<h>\d{1,2}):(?<mm>\d{2})\s+to\s+(?<msg>.+)$')
    if ($absolute.Success) {
        $due = $NowLocal.Date.AddHours([int]$absolute.Groups['h'].Value).AddMinutes([int]$absolute.Groups['mm'].Value)
        if ($due -le $NowLocal) { $due = $due.AddDays(1) }
        return @{ Ok = $true; DueUtc = $due.ToUniversalTime(); Message = $absolute.Groups['msg'].Value.Trim() }
    }
    return @{ Ok = $false; DueUtc = $null; Message = '' }
}

function Convert-SlopReminderDueUtc {
    param([Parameter(Mandatory)][string]$DueUtc)
    return [DateTime]::Parse($DueUtc, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal)
}

function Get-SlopDueReminders {
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Reminders,
        [DateTime]$NowUtc = [DateTime]::UtcNow
    )
    return @($Reminders | Where-Object {
        $null -ne $_ -and (Convert-SlopReminderDueUtc -DueUtc ([string]$_.DueUtc)) -le $NowUtc
    })
}

function Format-SlopReminder {
    param([Parameter(Mandatory)]$Reminder)
    $due = (Convert-SlopReminderDueUtc -DueUtc ([string]$Reminder.DueUtc)).ToLocalTime()
    return ('Reminder: {0} (due {1})' -f $Reminder.Message, $due.ToString('HH:mm'))
}

function Read-SlopReminders {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return @() }
    try {
        $raw = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
        return @($raw | Where-Object { $_ -and $_.Message -and $_.DueUtc })
    }
    catch { return @() }
}

function Write-SlopReminders {
    param(
        [Parameter(Mandatory)][string]$Path,
        [AllowEmptyCollection()][object[]]$Reminders
    )
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    @($Reminders) | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $Path -Encoding utf8
}
