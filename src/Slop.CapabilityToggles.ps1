# Pure capability toggle validation and profile resolution. No WPF.
$ErrorActionPreference = 'Stop'

function Get-SlopCapabilityToggleMap {
    return @{
        workspaceFiles   = 'read'
        webAccess        = 'webfetch'
        shellCommands    = 'shell'
        skillsPlugins    = 'tool.use'
        subagentsTasks   = 'subagent'
        externalFolders  = 'external_directory'
        systemTools      = 'tool.use'
    }
}

function Get-SlopCapabilityToggleControlName {
    # One mapping for the deck's initialize and save paths: a missing entry
    # here silently drops a toggle on save.
    param([Parameter(Mandatory)][string]$Key)
    $names = @{
        workspaceFiles  = 'WorkspaceFilesToggle'
        webAccess       = 'WebAccessToggle'
        shellCommands   = 'ShellCommandsToggle'
        skillsPlugins   = 'SkillsPluginsToggle'
        subagentsTasks  = 'SubagentsTasksToggle'
        externalFolders = 'ExternalFoldersToggle'
        systemTools     = 'SystemToolsToggle'
    }
    if ($names.ContainsKey($Key)) { return $names[$Key] }
    return $null
}

function Get-SlopDefaultCapabilityToggles {
    $result = @{}
    foreach ($key in (Get-SlopCapabilityToggleMap).Keys) { $result[$key] = $false }
    return $result
}

function Test-SlopCapabilityToggles {
    param([Parameter(Mandatory)][hashtable]$Toggles)
    $errors = [System.Collections.Generic.List[string]]::new()
    $valid = Get-SlopCapabilityToggleMap
    foreach ($key in $Toggles.Keys) {
        if (-not $valid.ContainsKey([string]$key)) {
            $errors.Add("unknown capability toggle: $key")
            continue
        }
        if ($Toggles[$key] -isnot [bool]) {
            $errors.Add("capability toggle must be boolean: $key")
        }
    }
    foreach ($key in $valid.Keys) {
        if (-not $Toggles.ContainsKey($key)) {
            $errors.Add("missing capability toggle: $key")
        }
    }
    return [pscustomobject]@{ Ok = ($errors.Count -eq 0); Errors = $errors.ToArray() }
}

function Get-SlopCapabilityProfile {
    param([Parameter(Mandatory)][hashtable]$Toggles)
    $check = Test-SlopCapabilityToggles -Toggles $Toggles
    if (-not $check.Ok) { return 'companion' }
    if ($Toggles.shellCommands) { return 'power' }
    if ($Toggles.workspaceFiles -or $Toggles.webAccess -or $Toggles.externalFolders) { return 'workspace' }
    return 'companion'
}

function Get-SlopCapabilityDisclosure {
    return @{
        workspaceFiles  = 'Can search, list and read files inside the Sloppy workspace folder.'
        webAccess       = 'Can fetch web content; requests can reach beyond this PC.'
        shellCommands   = 'Can run shell commands that may change files on this PC.'
        skillsPlugins   = 'Can load local skills and plugins from the active workspace.'
        subagentsTasks  = 'Can start bounded subagents and tasks for the current request.'
        externalFolders = 'Can also read files outside the Sloppy workspace, except protected credential stores.'
        systemTools     = 'Can read local system status: time, CPU, battery, listening ports, running processes.'
    }
}
