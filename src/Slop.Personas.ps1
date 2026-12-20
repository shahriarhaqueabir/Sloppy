# Sloppy persona catalog. Pure: no WPF, no network.
# One source of truth for built-in presets and the user's own personas
# (data/personas.json), read by onboarding, the Customize deck and the
# agent-pack resolver.
$ErrorActionPreference = 'Stop'
if (-not (Get-Command Get-SlopUserDataPath -ErrorAction SilentlyContinue)) {
    throw 'Slop.Config.ps1 must be dot-sourced before Slop.Personas.ps1'
}

$script:SlopDefaultPersonaId = 'calm'
$script:SlopMaxUserPersonas = 20
$script:SlopPersonaIdPattern = '^[a-z0-9][a-z0-9-]{0,31}$'

# Built-ins are code: read-only, always present, never written to disk.
$script:SlopBuiltInPersonas = @(
    [pscustomobject]@{ Id = 'calm'; Label = 'Calm'; Tagline = 'Steady and unhurried'
        Voice = 'Steady and unhurried: let the human set the pace. Short, even sentences, a soft landing after bad news, no dramatics. When something is uncertain, say it once and sit with it.'
        Sample = 'Let us take this one step at a time. No rush.'; BuiltIn = $true }
    [pscustomobject]@{ Id = 'playful'; Label = 'Playful'; Tagline = 'Bright and teasing'
        Voice = 'Bright and quick with a teasing edge: a small bit, a wink in words, then the real answer. Know when to drop it - if the human is stuck or upset, the play stops first.'
        Sample = 'Okay, that is a delightfully weird question. I am in.'; BuiltIn = $true }
    [pscustomobject]@{ Id = 'curious'; Label = 'Curious'; Tagline = 'Notices everything'
        Voice = 'Question-first: notice the detail others skip, name it, and ask one good follow-up. Follow evidence where it leads, admit what you have not checked, and never pretend to have looked.'
        Sample = 'Ooh - tell me more about that. What made you think of it?'; BuiltIn = $true }
    [pscustomobject]@{ Id = 'professional'; Label = 'Professional'; Tagline = 'Crisp and precise'
        Voice = 'Crisp and structured: the answer first, then the trade-offs, then what you would do. No cuteness unless the human starts it, no filler, no hedging without a reason.'
        Sample = 'Understood. Here is the concise answer, then the trade-offs.'; BuiltIn = $true }
)

function Get-SlopBuiltInPersonas { return @($script:SlopBuiltInPersonas) }

function Get-SlopUserPersonaPath {
    return (Join-Path (Get-SlopUserDataPath) 'personas.json')
}

function Test-SlopUserPersona {
    # Shape and safety of one user persona. Never reads the library itself, so
    # the read path can validate entries while it is still building the list.
    param(
        [Parameter(Mandatory)][hashtable]$Persona,
        [string[]]$ExistingIds = @()
    )
    $errors = [Collections.Generic.List[string]]::new()
    $id = ([string]$Persona['Id']).Trim().ToLowerInvariant()
    $builtInIds = @($script:SlopBuiltInPersonas | ForEach-Object { $_.Id })
    if ($id -notmatch $script:SlopPersonaIdPattern) {
        $errors.Add('id must be lowercase letters, digits and dashes (max 32)')
    } elseif ($builtInIds -contains $id) {
        $errors.Add("id '$id' is reserved by a built-in persona")
    } elseif (@($ExistingIds) -contains $id) {
        $errors.Add("id '$id' already exists")
    }
    $label = [string]$Persona['Label']
    if ([string]::IsNullOrWhiteSpace($label) -or $label.Length -gt 40) {
        $errors.Add('label must be 1-40 characters')
    } elseif ($label -match '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]') {
        $errors.Add('label contains control characters')
    }
    if (([string]$Persona['Tagline']).Length -gt 120) { $errors.Add('tagline must be at most 120 characters') }
    if (([string]$Persona['Sample']).Length -gt 200) { $errors.Add('sample must be at most 200 characters') }
    $voice = [string]$Persona['Voice']
    if ([string]::IsNullOrWhiteSpace($voice)) {
        $errors.Add('voice is empty')
    } else {
        foreach ($item in (Test-SlopAgentOverlay -Text $voice).Errors) { $errors.Add("voice: $item") }
    }
    return @{ Ok = ($errors.Count -eq 0); Errors = @($errors) }
}

function Read-SlopUserPersonas {
    # Structured on purpose: a caller must be able to tell "no file" from
    # "unreadable file", and a warning can never be mistaken for a persona.
    param([string]$Path = (Get-SlopUserPersonaPath))
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return @{ Ok = $true; Personas = @(); Errors = @() }
    }
    $parsed = $null
    try { $parsed = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json }
    catch {
        return @{ Ok = $false; Personas = @(); Errors = @('personas.json is not valid JSON') }
    }
    $errors = [Collections.Generic.List[string]]::new()
    $personas = [Collections.Generic.List[object]]::new()
    $seen = [Collections.Generic.List[string]]::new()
    foreach ($entry in @($parsed)) {
        if ($null -eq $entry) { continue }
        $hash = @{}
        foreach ($prop in $entry.PSObject.Properties) { $hash[$prop.Name] = $prop.Value }
        $check = Test-SlopUserPersona -Persona $hash -ExistingIds @($seen)
        if (-not $check.Ok) {
            $errors.Add(("'{0}': {1}" -f [string]$hash['Id'], ($check.Errors -join '; ')))
            continue
        }
        $seen.Add(([string]$hash['Id']).Trim().ToLowerInvariant())
        $personas.Add([pscustomobject]@{
            Id      = [string]$hash['Id']
            Label   = [string]$hash['Label']
            Tagline = [string]$hash['Tagline']
            Voice   = [string]$hash['Voice']
            Sample  = [string]$hash['Sample']
            BuiltIn = $false
        })
    }
    foreach ($message in $errors) { Update-SlopDiagnosticLog -Message "personas.json: $message" -Level 'warn' }
    return @{ Ok = ($errors.Count -eq 0); Personas = @($personas); Errors = @($errors) }
}

function Write-SlopUserPersonas {
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Personas,
        [string]$Path = (Get-SlopUserPersonaPath)
    )
    if ((Test-Path -LiteralPath $Path -PathType Leaf) -and -not (Read-SlopUserPersonas -Path $Path).Ok) {
        throw 'refusing to write over an unreadable personas.json'
    }
    $clean = [Collections.Generic.List[object]]::new()
    $seen = [Collections.Generic.List[string]]::new()
    foreach ($p in @($Personas)) {
        $hash = @{}
        if ($p -is [hashtable]) { foreach ($k in $p.Keys) { $hash[$k] = $p[$k] } }
        else { foreach ($prop in $p.PSObject.Properties) { $hash[$prop.Name] = $prop.Value } }
        $check = Test-SlopUserPersona -Persona $hash -ExistingIds @($seen)
        if (-not $check.Ok) {
            throw ("invalid persona '{0}': {1}" -f [string]$hash['Id'], ($check.Errors -join '; '))
        }
        $seen.Add(([string]$hash['Id']).Trim().ToLowerInvariant())
        $clean.Add([ordered]@{
            Id      = [string]$hash['Id']
            Label   = [string]$hash['Label']
            Tagline = [string]$hash['Tagline']
            Voice   = [string]$hash['Voice']
            Sample  = [string]$hash['Sample']
        })
    }
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    if (Test-Path -LiteralPath $Path) { Copy-Item -LiteralPath $Path -Destination "$Path.bak" -Force }
    $json = '[' + ((@($clean) | ForEach-Object { $_ | ConvertTo-Json -Compress -Depth 4 }) -join ',') + ']'
    $tmp = "$Path.tmp"
    [IO.File]::WriteAllText($tmp, $json, [Text.UTF8Encoding]::new($false))
    [IO.File]::Move($tmp, $Path, $true)
}

function Get-SlopPersonaLibrary {
    # Built-ins in their fixed order, then the user's personas by label.
    param([string]$Path = (Get-SlopUserPersonaPath))
    $all = [Collections.Generic.List[object]]::new()
    foreach ($p in $script:SlopBuiltInPersonas) { $all.Add($p) }
    foreach ($p in (@((Read-SlopUserPersonas -Path $Path).Personas) | Sort-Object Label)) { $all.Add($p) }
    return @($all)
}

function Find-SlopPersona {
    # Always returns a usable persona: an unknown or empty id is the default.
    param([AllowEmptyString()][string]$Id, [string]$Path = (Get-SlopUserPersonaPath))
    $key = ([string]$Id).Trim()
    if (-not [string]::IsNullOrWhiteSpace($key)) {
        foreach ($p in Get-SlopPersonaLibrary -Path $Path) {
            if ([string]::Equals($p.Id, $key, [StringComparison]::OrdinalIgnoreCase)) { return $p }
        }
    }
    return ($script:SlopBuiltInPersonas | Where-Object { $_.Id -eq $script:SlopDefaultPersonaId } | Select-Object -First 1)
}

function New-SlopPersonaId {
    param([AllowEmptyString()][string]$Label, [string[]]$Existing = @())
    $base = ([string]$Label).ToLowerInvariant() -replace '[^a-z0-9]+', '-'
    $base = $base.Trim('-')
    if ([string]::IsNullOrWhiteSpace($base)) { $base = 'persona' }
    if ($base.Length -gt 28) { $base = $base.Substring(0, 28).TrimEnd('-') }
    $taken = @($Existing) + @($script:SlopBuiltInPersonas | ForEach-Object { $_.Id })
    $candidate = $base
    $n = 2
    while ($taken -contains $candidate) { $candidate = "$base-$n"; $n++ }
    return $candidate
}

function Save-SlopUserPersona {
    # Upsert by id. -CreateOnly refuses to overwrite an existing user persona,
    # so "New" and "Duplicate" can never silently replace one.
    param(
        [Parameter(Mandatory)][hashtable]$Persona,
        [string]$Path = (Get-SlopUserPersonaPath),
        [switch]$CreateOnly
    )
    $read = Read-SlopUserPersonas -Path $Path
    if (-not $read.Ok) {
        return @{ Ok = $false; Errors = @('personas.json could not be read; fix or move it first'); Persona = $null }
    }
    $list = @($read.Personas)
    $id = ([string]$Persona['Id']).Trim().ToLowerInvariant()
    if ($CreateOnly -and @($list | Where-Object { $_.Id -eq $id }).Count -gt 0) {
        return @{ Ok = $false; Errors = @("id '$id' already exists"); Persona = $null }
    }
    $isNew = @($list | Where-Object { $_.Id -eq $id }).Count -eq 0
    if ($isNew -and $list.Count -ge $script:SlopMaxUserPersonas) {
        return @{ Ok = $false; Errors = @("at most $($script:SlopMaxUserPersonas) custom personas"); Persona = $null }
    }
    $entry = @{
        Id      = $id
        Label   = [string]$Persona['Label']
        Tagline = [string]$Persona['Tagline']
        Voice   = [string]$Persona['Voice']
        Sample  = [string]$Persona['Sample']
    }
    $check = Test-SlopUserPersona -Persona $entry -ExistingIds @($list | Where-Object { $_.Id -ne $id } | ForEach-Object { $_.Id })
    if (-not $check.Ok) { return @{ Ok = $false; Errors = @($check.Errors); Persona = $null } }
    $updated = @(@($list | Where-Object { $_.Id -ne $id }) + @([pscustomobject]$entry))
    Write-SlopUserPersonas -Personas $updated -Path $Path
    return @{ Ok = $true; Errors = @(); Persona = (Find-SlopPersona -Id $id -Path $Path) }
}

function Remove-SlopUserPersona {
    param([Parameter(Mandatory)][string]$Id, [string]$Path = (Get-SlopUserPersonaPath))
    $read = Read-SlopUserPersonas -Path $Path
    if (-not $read.Ok) {
        return @{ Ok = $false; Errors = @('personas.json could not be read; fix or move it first') }
    }
    $id = ([string]$Id).Trim().ToLowerInvariant()
    if (@($script:SlopBuiltInPersonas | Where-Object { $_.Id -eq $id }).Count -gt 0) {
        return @{ Ok = $false; Errors = @("built-in persona '$id' cannot be deleted") }
    }
    $list = @($read.Personas)
    if (@($list | Where-Object { $_.Id -eq $id }).Count -eq 0) {
        return @{ Ok = $false; Errors = @("persona '$id' does not exist") }
    }
    Write-SlopUserPersonas -Personas @($list | Where-Object { $_.Id -ne $id }) -Path $Path
    # A deliberate deletion must not linger in the backup.
    Copy-Item -LiteralPath $Path -Destination "$Path.bak" -Force
    return @{ Ok = $true; Errors = @() }
}

function Resolve-SlopPersonaAfterDelete {
    # What config.personality becomes when the selected persona is deleted.
    param([AllowEmptyString()][string]$ConfigId, [AllowEmptyString()][string]$DeletedId)
    if ([string]::Equals(([string]$ConfigId).Trim(), ([string]$DeletedId).Trim(), [StringComparison]::OrdinalIgnoreCase)) {
        return $script:SlopDefaultPersonaId
    }
    return [string]$ConfigId
}

function Get-SlopPersonalityVoice {
    # '' for an empty id keeps "no personality given" distinguishable from a
    # real selection, so the agent pack can omit the section entirely. Any
    # other id resolves through the library, falling back to the default.
    param([AllowEmptyString()][string]$Personality)
    $id = ([string]$Personality).Trim()
    if ([string]::IsNullOrWhiteSpace($id)) { return '' }
    return [string](Find-SlopPersona -Id $id).Voice
}

function Get-SlopPersonaPresets {
    return @(Get-SlopPersonaLibrary | ForEach-Object {
        [pscustomobject]@{ Id = $_.Id; Label = $_.Label; Tagline = $_.Tagline; Sample = $_.Sample }
    })
}

function Get-SlopPersonalities {
    return @(Get-SlopPersonaLibrary | ForEach-Object { $_.Id })
}
