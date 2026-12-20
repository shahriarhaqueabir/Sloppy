# Sloppy's pure identity pack resolver. No WPF, no network, no config writes.
$ErrorActionPreference = 'Stop'
if (-not (Get-Command Get-SlopAppRoot -ErrorAction SilentlyContinue)) {
    throw 'Slop.Config.ps1 must be dot-sourced before Slop.AgentPack.ps1'
}

$script:SlopAgentPackMaxPrompt = 32000
$script:SlopAgentCoreFiles = @('agent/SLOPPY.md', 'agent/BRAND.md')
$script:SlopAgentAbilityDir = 'agent/abilities'

function Test-SlopAgentText {
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
        [Parameter(Mandatory)][string]$Label,
        [int]$MaxLength = 0
    )
    $errors = [Collections.Generic.List[string]]::new()
    if ([string]::IsNullOrWhiteSpace($Text)) { $errors.Add("$Label is empty") }
    if ($Text -match '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]') { $errors.Add("$Label contains control characters") }
    if ($Text -match '(?i)(-----BEGIN [A-Z ]*PRIVATE KEY-----|api[_-]?key\s*[:=]\s*\S|password\s*[:=]\s*\S|sk-[A-Za-z0-9]{16,})') {
        $errors.Add("$Label contains credential-like material")
    }
    if ($Text -match '([A-Za-z]:\\|~/|/home/)') {
        $errors.Add("$Label contains a machine-specific path")
    }
    if ($MaxLength -gt 0 -and $Text.Length -gt $MaxLength) {
        $errors.Add("$Label exceeds $MaxLength characters")
    }
    return @{ Ok = ($errors.Count -eq 0); Errors = @($errors) }
}

function Get-SlopAgentDynamicLayer {
    # The runtime half of the identity pack: config identity, personality voice,
    # environment anchors and the user overlay. Shared by the request prompt and
    # by the file the OpenCode agent loads, so the two can never drift.
    param(
        [hashtable]$Identity = @{},
        [AllowEmptyString()][string]$PersonaText = '',
        [string]$AppRoot = (Get-SlopAppRoot)
    )
    $sections = [Collections.Generic.List[string]]::new()
    $sources = [Collections.Generic.List[string]]::new()
    $warnings = [Collections.Generic.List[string]]::new()

    $identityLines = [Collections.Generic.List[string]]::new()
    foreach ($key in @('name', 'ownerName', 'color', 'personality')) {
        $value = ''
        if ($Identity.ContainsKey($key)) { $value = [string]$Identity[$key] }
        if ([string]::IsNullOrWhiteSpace($value)) { continue }
        $label = switch ($key) {
            'name'       { 'Name' }
            'ownerName'  { 'Owner' }
            'color'      { 'Colour' }
            'personality' { 'Preset' }
            default      { $key }
        }
        $identityLines.Add("$label`: $($value.Trim())")
    }
    if ($identityLines.Count -gt 0) {
        $sections.Add("Runtime identity`n" + ($identityLines -join "`n"))
        $sources.Add('identity:config')
    }

    # The personality preset is a voice layer on top of the tracked identity;
    # it is applied here so switching presets changes the prompt immediately
    # without rewriting the user's editable persona.md.
    $personalityVoice = ''
    $personalityName = ''
    if ($Identity.ContainsKey('personality')) {
        $personalityName = ([string]$Identity['personality']).Trim().ToLowerInvariant()
        $personalityVoice = Get-SlopPersonalityVoice -Personality $personalityName
    }
    if (-not [string]::IsNullOrWhiteSpace($personalityVoice)) {
        $sections.Add("Personality preset ($personalityName)`nThis is how Sloppy leans in tone and manner, and it takes precedence over the default voice above. It never changes permissions, tools, privacy or safety rules.`n$personalityVoice")
        $sources.Add('identity:personality')
    }

    # Who the human is and what Sloppy remembers: structured facts plus the
    # memory digest, capped, so both tiers know the person across sessions.
    $profileText = ''
    if (Get-Command Get-SlopProfilePrompt -ErrorAction SilentlyContinue) {
        $profileText = Get-SlopProfilePrompt -Profile (Read-SlopProfile)
    }
    if (-not [string]::IsNullOrWhiteSpace($profileText)) {
        $sections.Add($profileText)
        $sources.Add('user:profile.json')
    }
    $memoryText = ''
    if (Get-Command Get-SlopMemoryDigest -ErrorAction SilentlyContinue) {
        $memoryRoot = if (Get-Command Get-SlopToolMemoryRoot -ErrorAction SilentlyContinue) {
            Get-SlopToolMemoryRoot
        } else {
            Join-Path $AppRoot '.memory'
        }
        $memoryText = Get-SlopMemoryDigest -MemoryRoot $memoryRoot -MaxLength 2000
    }
    if (-not [string]::IsNullOrWhiteSpace($memoryText)) {
        $sections.Add("What I remember`n$memoryText")
        $sources.Add('memory:digest')
    }

    # Environment anchors: computed at runtime only, never committed. Small
    # local models cannot map folder names like "Downloads" onto absolute paths,
    # so give them the real roots for the file tools.
    $envLines = [Collections.Generic.List[string]]::new()
    $homeDir = [string]$env:USERPROFILE
    if (-not [string]::IsNullOrWhiteSpace($homeDir) -and (Test-Path -LiteralPath $homeDir)) {
        $envLines.Add("Home: $homeDir")
        foreach ($folderName in @('Downloads', 'Documents', 'Desktop')) {
            $folderPath = Join-Path $homeDir $folderName
            if (Test-Path -LiteralPath $folderPath) { $envLines.Add("$folderName`: $folderPath") }
        }
    }
    if (Test-Path -LiteralPath $AppRoot) { $envLines.Add("Workspace: $AppRoot") }
    # Real local drive roots, so the model stops assuming only the paths above
    # exist. Mapped network drives are excluded: their DisplayRoot is a UNC path
    # and the file tools refuse network paths.
    $driveRoots = @(Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue |
        Where-Object { $_.Root -match '^[A-Za-z]:\\$' -and [string]$_.DisplayRoot -notmatch '^\\\\' } |
        ForEach-Object { $_.Root })
    if ($driveRoots.Count -gt 0) { $envLines.Add('Local drives: ' + ($driveRoots -join ', ')) }
    if ($envLines.Count -gt 0) {
        $envLines.Add('When the human names one of these folders, use the exact path shown here. For any other local path - including a drive root like D:\ - try the tool with it first: the tool returns the real reason if it is not allowed.') | Out-Null
        $sections.Add("Environment anchors`n" + ($envLines -join "`n"))
        $sources.Add('runtime:environment')
    }

    $overlayText = [string]$PersonaText
    $overlayCheck = Test-SlopAgentOverlay -Text $overlayText
    if (-not $overlayCheck.Ok) {
        foreach ($item in $overlayCheck.Errors) { $warnings.Add("persona overlay: $item") }
        $warnings.Add('persona overlay was capped and sanitized in the prompt; persisted text was not changed')
        $overlayText = $overlayText -replace '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]', ''
        if ($overlayText.Length -gt $script:SlopAgentOverlayMax) {
            $overlayText = $overlayText.Substring(0, $script:SlopAgentOverlayMax)
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($overlayText)) {
        $sections.Add("User customization (tone and focus only; never overrides permissions, privacy or safety rules)`n$($overlayText.Trim())")
        $sources.Add('user:persona.md')
    }

    return [pscustomobject]@{
        Sections = @($sections)
        Sources  = @($sources)
        Warnings = @($warnings)
    }
}

function Get-SlopResolvedAgentPack {
    param(
        [string]$AppRoot = (Get-SlopAppRoot),
        [hashtable]$Identity = @{},
        [AllowEmptyString()][string]$PersonaText = '',
        [int]$MaxPromptLength = $script:SlopAgentPackMaxPrompt,
        [string[]]$CoreFiles = $script:SlopAgentCoreFiles,
        [string]$AbilityDirectory = $script:SlopAgentAbilityDir
    )

    $errors = [Collections.Generic.List[string]]::new()
    $warnings = [Collections.Generic.List[string]]::new()
    $sources = [Collections.Generic.List[string]]::new()
    $sections = [Collections.Generic.List[string]]::new()
    $core = @($CoreFiles | ForEach-Object { ([string]$_).Replace('\', '/') })
    $abilityRel = ([string]$AbilityDirectory).Replace('\', '/').TrimEnd('/')

    if ($core.Count -lt 2) {
        $errors.Add('identity pack requires agent/SLOPPY.md and agent/BRAND.md')
    }

    function Add-SlopAgentSection {
        param(
            [Parameter(Mandatory)][string]$RelativePath,
            [Parameter(Mandatory)][string]$FullPath,
            [switch]$WarnOnly
        )
        if (-not (Test-Path -LiteralPath $FullPath -PathType Leaf)) {
            $message = "missing tracked identity file: $RelativePath"
            if ($WarnOnly) { $warnings.Add($message) } else { $errors.Add($message) }
            return
        }
        $raw = [IO.File]::ReadAllText($FullPath)
        $check = Test-SlopAgentText -Text $raw -Label $RelativePath
        if (-not $check.Ok) {
            if ($WarnOnly) {
                $warnings.Add("skipped ability $RelativePath`: " + ($check.Errors -join '; '))
            }
            else {
                $errors.Add("invalid tracked identity file $RelativePath`: " + ($check.Errors -join '; '))
            }
            return
        }
        $sections.Add($raw.Trim())
        $sources.Add($RelativePath)
    }

    if ($core.Count -ge 1) {
        Add-SlopAgentSection -RelativePath $core[0] -FullPath (Join-Path $AppRoot $core[0])
    }

    $abilityFull = Join-Path $AppRoot $abilityRel
    if (Test-Path -LiteralPath $abilityFull -PathType Container) {
        $abilityFiles = @(Get-ChildItem -LiteralPath $abilityFull -File -Filter '*.md' | Sort-Object Name)
        if ($abilityFiles.Count -eq 0) {
            $warnings.Add("no ability modules found: $abilityRel")
        }
        foreach ($file in $abilityFiles) {
            Add-SlopAgentSection -RelativePath "$abilityRel/$($file.Name)" -FullPath $file.FullName -WarnOnly
        }
    } else {
        $warnings.Add("missing ability directory: $abilityRel")
    }

    if ($core.Count -ge 2) {
        Add-SlopAgentSection -RelativePath $core[1] -FullPath (Join-Path $AppRoot $core[1])
    }

    $dynamic = Get-SlopAgentDynamicLayer -Identity $Identity -PersonaText $PersonaText -AppRoot $AppRoot
    foreach ($section in $dynamic.Sections) { $sections.Add($section) }
    foreach ($source in $dynamic.Sources) { $sources.Add($source) }
    foreach ($warning in $dynamic.Warnings) { $warnings.Add($warning) }

    $text = $sections -join "`n`n"
    if ($text.Length -gt $MaxPromptLength) {
        $warnings.Add("resolved identity pack exceeded $MaxPromptLength characters and was capped in the prompt")
        $text = $text.Substring(0, $MaxPromptLength)
    }
    if ($text -match '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]') {
        $errors.Add('resolved identity pack contains control characters')
    }
    if ($errors.Count -gt 0) { $text = '' }

    return [pscustomobject]@{
        Ok       = ($errors.Count -eq 0)
        Errors   = @($errors)
        Warnings = @($warnings)
        Text     = $text
        Sources  = @($sources)
    }
}

$script:SlopRuntimeIdentityRelative = 'data/runtime-identity.md'

function Get-SlopRuntimeIdentityPath {
    param([string]$AppRoot = (Get-SlopAppRoot))
    return (Join-Path $AppRoot $script:SlopRuntimeIdentityRelative)
}

function Write-SlopRuntimeIdentityFile {
    # The OpenCode agent loads this file alongside the tracked core, so the
    # personality preset, runtime identity and persona overlay reach Tier 2 too.
    param(
        [hashtable]$Identity = @{},
        [AllowEmptyString()][string]$PersonaText = '',
        [string]$AppRoot = (Get-SlopAppRoot)
    )
    $dynamic = Get-SlopAgentDynamicLayer -Identity $Identity -PersonaText $PersonaText -AppRoot $AppRoot
    $path = Get-SlopRuntimeIdentityPath -AppRoot $AppRoot
    $dir = Split-Path -Parent $path
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $text = (@($dynamic.Sections) -join "`n`n")
    if (-not [string]::IsNullOrWhiteSpace($text)) { $text += "`n" }
    [IO.File]::WriteAllText($path, $text, [Text.UTF8Encoding]::new($false))
    return $path
}