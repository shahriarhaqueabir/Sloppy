# src/Slop.Profile.ps1 -- the human's profile. Pure: no WPF, no network.
# Facts about the person Sloppy helps, kept apart from config so they survive a
# config reset and can be wiped on their own.
$ErrorActionPreference = 'Stop'

$script:SlopProfileVersion = 1
$script:SlopProfileGenders = @('man', 'woman', 'diverse', 'prefer-not-to-say')

function Get-SlopProfileDefaults {
    return [ordered]@{
        version     = $script:SlopProfileVersion
        updatedAt   = ''
        displayName = ''
        gender      = 'prefer-not-to-say'
        pronouns    = ''
        bio         = ''
        occupation  = ''
        timezone    = ''
        languages   = ''
        interests   = ''
        notes       = ''
    }
}

function Get-SlopProfilePath {
    return (Join-Path (Get-SlopUserDataPath) 'profile.json')
}

function Get-SlopProfileFieldMax {
    return @{ displayName = 40; pronouns = 20; bio = 500; occupation = 80; timezone = 64; languages = 120; interests = 120; notes = 300 }
}

function Get-SlopProfileLanguageChoices {
    # Suggestions for the editable Languages picker. The profile field can hold
    # several languages, so this list is a starting point, never a restriction.
    return @(
        'English', 'Bangla', 'Hindi', 'Urdu', 'Arabic', 'Spanish', 'French',
        'German', 'Portuguese', 'Italian', 'Dutch', 'Russian', 'Turkish',
        'Polish', 'Indonesian', 'Vietnamese', 'Thai', 'Japanese', 'Korean',
        'Mandarin Chinese'
    )
}

function Test-SlopProfile {
    # Shape and safety only: never reads the file, so the read path can use it
    # while it is still building defaults.
    param([Parameter(Mandatory)][hashtable]$Profile)
    $errors = [Collections.Generic.List[string]]::new()
    $name = ([string]$Profile['displayName']).Trim()
    if ([string]::IsNullOrWhiteSpace($name) -or $name.Length -gt 40) { $errors.Add('name must be 1-40 characters') }
    $gender = [string]$Profile['gender']
    if (-not [string]::IsNullOrWhiteSpace($gender) -and $script:SlopProfileGenders -notcontains $gender) {
        $errors.Add("gender must be one of: $($script:SlopProfileGenders -join ', ')")
    }
    foreach ($entry in (Get-SlopProfileFieldMax).GetEnumerator()) {
        $value = [string]$Profile[$entry.Key]
        if ($value.Length -gt $entry.Value) { $errors.Add("$($entry.Key) must be at most $($entry.Value) characters") }
        if ($value -match '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]') { $errors.Add("$($entry.Key) contains control characters") }
    }
    return @{ Ok = ($errors.Count -eq 0); Errors = @($errors) }
}

function Read-SlopProfile {
    # A missing or broken file is a default, never an error.
    param([string]$Path = (Get-SlopProfilePath))
    $profile = Get-SlopProfileDefaults
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $profile }
    try {
        $raw = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
        foreach ($prop in $raw.PSObject.Properties) {
            if ($profile.Contains($prop.Name)) { $profile[$prop.Name] = $prop.Value }
        }
    } catch { }
    return $profile
}

function Write-SlopProfile {
    param([Parameter(Mandatory)][hashtable]$Profile, [string]$Path = (Get-SlopProfilePath))
    $check = Test-SlopProfile -Profile $Profile
    if (-not $check.Ok) { throw ("invalid profile: " + ($check.Errors -join '; ')) }
    $merged = Get-SlopProfileDefaults
    foreach ($key in $Profile.Keys) { if ($merged.Contains($key)) { $merged[$key] = $Profile[$key] } }
    $merged.version = $script:SlopProfileVersion
    $merged.updatedAt = [DateTime]::UtcNow.ToString('o')
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    if (Test-Path -LiteralPath $Path) { Copy-Item -LiteralPath $Path -Destination "$Path.bak" -Force }
    $tmp = "$Path.tmp"
    [IO.File]::WriteAllText($tmp, ($merged | ConvertTo-Json -Depth 4), [Text.UTF8Encoding]::new($false))
    [IO.File]::Move($tmp, $Path, $true)
}

function Get-SlopProfilePrompt {
    # One compact section for the identity pack. Gender appears only when the
    # human chose to share it; an empty profile renders nothing.
    param([hashtable]$Profile = @{})
    $name = ([string]$Profile['displayName']).Trim()
    if ([string]::IsNullOrWhiteSpace($name)) { return '' }
    $lines = [Collections.Generic.List[string]]::new()
    $lines.Add("Name: $name")
    $gender = [string]$Profile['gender']
    if (-not [string]::IsNullOrWhiteSpace($gender) -and $gender -ne 'prefer-not-to-say') { $lines.Add("Gender: $gender") }
    $roles = [ordered]@{ pronouns = 'Pronouns'; occupation = 'Occupation'; timezone = 'Time zone'; languages = 'Languages'; interests = 'Interests'; bio = 'About'; notes = 'Notes' }
    foreach ($entry in $roles.GetEnumerator()) {
        $value = ([string]$Profile[$entry.Key]).Trim()
        if (-not [string]::IsNullOrWhiteSpace($value)) { $lines.Add("$($entry.Value): $value") }
    }
    $text = 'About the human' + "`n" + ($lines -join "`n")
    if ($text.Length -gt 800) { $text = $text.Substring(0, 800) }
    return $text
}
