# Tier 1 file tools: schemas, caps, and read-only executors. Pure headless.
# There are no write, delete, or exec tools by construction; the read-only
# promise is structural, not prompt-based. Results never leave the machine.

function Get-SlopTier1ToolCaps {
    return @{
        SearchHits        = 50
        ReadChars         = 4000
        ReadMaxFileBytes  = 2097152
        ListEntries       = 200
        ToolCallsPerTurn  = 6
        LoopSeconds       = 60
        GrepHits          = 30
        GrepFiles         = 20
        GrepLineChars     = 200
        TreeEntries       = 100
        TreeDepth         = 3
        ProcessEntries    = 60
        MemoryFiles       = 40
        ReadRangeMaxOffset = 1000000
    }
}

function Get-SlopToolPathDenySegments {
    # Credential stores the local brain must never quote into a reply. Matched
    # against the lower-cased full path as a whole segment sequence.
    return @(
        '.ssh', '.aws', '.azure', '.kube', '.password-store',
        '.config\gcloud', '.config\opencode\service.json', '.config\gh\hosts.yml',
        '.docker\config.json', '.git-credentials', '.netrc', '_netrc',
        'AppData\Roaming\Microsoft\Credentials',
        'AppData\Local\Microsoft\Credentials',
        'AppData\Local\Microsoft\Vault'
    )
}

function Get-SlopToolPathDenyNames {
    return @('id_rsa*', 'id_ed25519*', 'id_ecdsa*', 'id_dsa*', '*.pem', '*.pfx', '*.p12', '*.kdbx', '*.key')
}

function Resolve-SlopToolPath {
    # Returns @{ Ok; Path; Reason }. Rejects network/device paths (an outbound
    # SMB read would leak a Net-NTLM hash) and credential stores, and judges a
    # junction/symlink by its target. It does not require the path to exist:
    # the tool reports "not found" afterwards.
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Path,
        [AllowEmptyString()][string]$WorkspaceRoot = '',
        [switch]$AllowExternal
    )
    $fail = { param($reason) @{ Ok = $false; Path = ''; Reason = $reason } }
    if ([string]::IsNullOrWhiteSpace($Path)) { return & $fail 'path is empty' }
    $full = ''
    try { $full = [IO.Path]::GetFullPath($Path.Trim()) } catch { return & $fail 'path is not valid' }
    if ($full -match '^\\\\') { return & $fail 'network and device paths are not allowed' }
    try {
        $item = Get-Item -LiteralPath $full -Force -ErrorAction Stop
        if ($item.LinkType) {
            $target = @($item.Target)[0]
            if (-not [string]::IsNullOrWhiteSpace([string]$target)) {
                $full = [IO.Path]::GetFullPath([string]$target)
                if ($full -match '^\\\\') { return & $fail 'network and device paths are not allowed' }
            }
        }
    } catch { }
    $normalized = $full.ToLowerInvariant()
    if (-not $AllowExternal -and -not [string]::IsNullOrWhiteSpace($WorkspaceRoot)) {
        $workspace = [IO.Path]::GetFullPath($WorkspaceRoot).TrimEnd('\', '/').ToLowerInvariant()
        if (-not ($normalized -eq $workspace -or $normalized.StartsWith($workspace + '\', [StringComparison]::Ordinal))) {
            return & $fail 'outside the Sloppy workspace; enable external folders to read it'
        }
    }
    $leaf = [IO.Path]::GetFileName($normalized)
    if ($leaf -match '^\.env(\..+)?$' -and $leaf -ne '.env.example') {
        return & $fail "reading '$leaf' is not allowed"
    }
    foreach ($name in (Get-SlopToolPathDenyNames)) {
        if ($leaf -like $name.ToLowerInvariant()) { return & $fail "reading '$leaf' is not allowed" }
    }
    foreach ($segment in (Get-SlopToolPathDenySegments)) {
        $needle = '\' + $segment.ToLowerInvariant()
        if ($normalized.Contains($needle + '\') -or $normalized.EndsWith($needle) -or $normalized -eq $needle.TrimStart('\')) {
            return & $fail 'that location holds credentials and is not allowed'
        }
    }
    return @{ Ok = $true; Path = $full; Reason = '' }
}

function Get-SlopTier1ToolDefinitions {
    # Descriptions stay one short sentence: a 2B model picks tools badly when
    # the catalog is chatty. Parameters carry the detail.
    return @(
        @{ type = 'function'; function = @{
            name = 'search_files'
            description = 'Find files by name under a folder.'
            parameters = @{ type = 'object'; properties = @{
                root = @{ type = 'string'; description = 'Folder to search' }
                name_pattern = @{ type = 'string'; description = 'Filename pattern, e.g. *.pdf' }
                recursive = @{ type = 'boolean'; description = 'Include subfolders; default true' }
            }; required = @('root', 'name_pattern') } } }
        @{ type = 'function'; function = @{
            name = 'read_file'
            description = 'Read the start of a text file.'
            parameters = @{ type = 'object'; properties = @{
                path = @{ type = 'string'; description = 'File to read' }
                max_chars = @{ type = 'integer'; description = 'Maximum characters; default 4000' }
            }; required = @('path') } } }
        @{ type = 'function'; function = @{
            name = 'list_dir'
            description = 'List the direct children of a folder.'
            parameters = @{ type = 'object'; properties = @{
                path = @{ type = 'string'; description = 'Folder to list' }
            }; required = @('path') } } }
        @{ type = 'function'; function = @{
            name = 'grep_text'
            description = 'Search inside text files for a literal string.'
            parameters = @{ type = 'object'; properties = @{
                pattern = @{ type = 'string'; description = 'Literal text to find' }
                root = @{ type = 'string'; description = 'Folder to search; defaults to the workspace' }
                name_pattern = @{ type = 'string'; description = 'Limit to filenames like *.md' }
            }; required = @('pattern') } } }
        @{ type = 'function'; function = @{
            name = 'read_file_range'
            description = 'Read a slice of a text file at an offset.'
            parameters = @{ type = 'object'; properties = @{
                path = @{ type = 'string'; description = 'File to read' }
                offset = @{ type = 'integer'; description = 'Characters to skip; default 0' }
                max_chars = @{ type = 'integer'; description = 'Maximum characters; default 4000' }
            }; required = @('path') } } }
        @{ type = 'function'; function = @{
            name = 'list_tree'
            description = 'Show a shallow folder tree.'
            parameters = @{ type = 'object'; properties = @{
                path = @{ type = 'string'; description = 'Folder to start from' }
                depth = @{ type = 'integer'; description = 'Levels to show; default 2, max 3' }
            }; required = @('path') } } }
        @{ type = 'function'; function = @{
            name = 'get_time'
            description = 'Get the current local date and time.'
            parameters = @{ type = 'object'; properties = @{}; required = @() } } }
        @{ type = 'function'; function = @{
            name = 'system_info'
            description = 'Report OS, CPU count, memory and free disk.'
            parameters = @{ type = 'object'; properties = @{}; required = @() } } }
        @{ type = 'function'; function = @{
            name = 'battery_status'
            description = 'Report battery charge and power state.'
            parameters = @{ type = 'object'; properties = @{}; required = @() } } }
        @{ type = 'function'; function = @{
            name = 'port_listeners'
            description = 'List local TCP ports that are listening.'
            parameters = @{ type = 'object'; properties = @{}; required = @() } } }
        @{ type = 'function'; function = @{
            name = 'process_list'
            description = 'List running processes by memory use.'
            parameters = @{ type = 'object'; properties = @{}; required = @() } } }
        @{ type = 'function'; function = @{
            name = 'memory_list'
            description = 'List Sloppy memory files.'
            parameters = @{ type = 'object'; properties = @{}; required = @() } } }
        @{ type = 'function'; function = @{
            name = 'memory_read'
            description = 'Read one Sloppy memory file by name.'
            parameters = @{ type = 'object'; properties = @{
                name = @{ type = 'string'; description = 'Relative name from memory_list, e.g. topics/foo.md' }
            }; required = @('name') } } }
    )
}

function Get-SlopTier1ToolSwitches {
    return @{
        FileTools   = @('search_files', 'read_file', 'list_dir', 'grep_text', 'read_file_range', 'list_tree')
        MemoryTools = @('memory_list', 'memory_read')
        SystemTools = @('get_time', 'system_info', 'battery_status', 'port_listeners', 'process_list')
    }
}

function Get-SlopTier1EnabledTools {
    # The deck switches decide whether the built-in brain may call a tool:
    #   workspaceFiles  -> file tools inside the Sloppy workspace + memory tools
    #   externalFolders -> the file tools may leave that workspace
    #   systemTools     -> local machine status (time, CPU, battery, ports, processes)
    # No switch can conjure a web, shell, skill or subagent tool: those do not
    # exist on this route by construction.
    param([AllowNull()][hashtable]$Toggles)
    if (-not $Toggles) { return @() }
    $switches = Get-SlopTier1ToolSwitches
    $enabled = [Collections.Generic.List[string]]::new()
    if ($Toggles.workspaceFiles -eq $true -or $Toggles.externalFolders -eq $true) {
        foreach ($n in $switches.FileTools) { $enabled.Add($n) }
    }
    if ($Toggles.workspaceFiles -eq $true) {
        foreach ($n in $switches.MemoryTools) { $enabled.Add($n) }
    }
    if ($Toggles.systemTools -eq $true) {
        foreach ($n in $switches.SystemTools) { $enabled.Add($n) }
    }
    # Keep schema order so the model sees a stable catalog.
    return @(Get-SlopTier1ToolDefinitions | ForEach-Object { $_.function.name } | Where-Object { $enabled -contains $_ })
}

function ConvertFrom-SlopToolArguments {
    param([Parameter(Mandatory)][AllowNull()]$Arguments)
    if ($null -eq $Arguments) { return @{} }
    if ($Arguments -is [hashtable]) { return $Arguments }
    $parsed = $Arguments | ConvertFrom-Json
    $ht = @{}
    foreach ($prop in $parsed.PSObject.Properties) { $ht[$prop.Name] = $prop.Value }
    return $ht
}

function Search-SlopFiles {
    param([hashtable]$Arguments, [hashtable]$Caps, [hashtable]$Policy = @{})
    $root = [string]$Arguments.root
    $pattern = [string]$Arguments.name_pattern
    $recursive = if ($null -ne $Arguments.recursive) { [bool]$Arguments.recursive } else { $true }
    $resolved = Resolve-SlopToolPath -Path $root -WorkspaceRoot ([string]$Policy.WorkspaceRoot) -AllowExternal:([bool]$Policy.AllowExternal)
    if (-not $resolved.Ok) { return "error: $($resolved.Reason): $root" }
    $root = $resolved.Path
    if (-not (Test-Path -LiteralPath $root)) {
        return "error: search root not found: $root"
    }
    $params = @{ LiteralPath = $root; Filter = $pattern; ErrorAction = 'SilentlyContinue' }
    if ($recursive) { $params.Recurse = $true }
    $all = @(Get-ChildItem @params | Where-Object { -not $_.PSIsContainer })
    $truncated = $all.Count -gt [int]$Caps.SearchHits
    $top = @($all | Select-Object -First ([int]$Caps.SearchHits) | ForEach-Object {
        @{ path = $_.FullName; size_bytes = $_.Length; modified = $_.LastWriteTime.ToString('s') }
    })
    return (@{ matches = $top; total = $all.Count; truncated = $truncated } | ConvertTo-Json -Depth 6 -Compress)
}

function Read-SlopToolFile {
    param([hashtable]$Arguments, [hashtable]$Caps, [hashtable]$Policy = @{})
    $path = [string]$Arguments.path
    $resolved = Resolve-SlopToolPath -Path $path -WorkspaceRoot ([string]$Policy.WorkspaceRoot) -AllowExternal:([bool]$Policy.AllowExternal)
    if (-not $resolved.Ok) { return "error: $($resolved.Reason): $path" }
    $path = $resolved.Path
    if (-not (Test-Path -LiteralPath $path)) {
        return "error: file not found: $path"
    }
    $item = Get-Item -LiteralPath $path
    if ($item.PSIsContainer) { return 'error: path is a folder, use list_dir instead' }
    if ($item.Length -gt [int64]$Caps.ReadMaxFileBytes) {
        return "error: file too large to read ($($item.Length) bytes, limit $($Caps.ReadMaxFileBytes))"
    }
    $probeLen = [Math]::Min(8192, [int]$item.Length)
    $probe = [byte[]]::new($probeLen)
    $fs = [IO.File]::OpenRead($path)
    try { [void]$fs.Read($probe, 0, $probeLen) } finally { $fs.Dispose() }
    if ($probe -contains 0) { return 'error: file looks binary; refusing to read' }
    $limit = [int]$Caps.ReadChars
    if ($null -ne $Arguments.max_chars -and [int]$Arguments.max_chars -gt 0 -and [int]$Arguments.max_chars -lt $limit) {
        $limit = [int]$Arguments.max_chars
    }
    $text = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)
    $truncated = $text.Length -gt $limit
    if ($truncated) { $text = $text.Substring(0, $limit) }
    return (@{ content = $text; truncated = $truncated; size_bytes = $item.Length } | ConvertTo-Json -Depth 4 -Compress)
}

function Get-SlopToolDirList {
    param([hashtable]$Arguments, [hashtable]$Caps, [hashtable]$Policy = @{})
    $path = [string]$Arguments.path
    $resolved = Resolve-SlopToolPath -Path $path -WorkspaceRoot ([string]$Policy.WorkspaceRoot) -AllowExternal:([bool]$Policy.AllowExternal)
    if (-not $resolved.Ok) { return "error: $($resolved.Reason): $path" }
    $path = $resolved.Path
    if (-not (Test-Path -LiteralPath $path)) {
        return "error: folder not found: $path"
    }
    $all = @(Get-ChildItem -LiteralPath $path -Force -ErrorAction 'SilentlyContinue')
    $truncated = $all.Count -gt [int]$Caps.ListEntries
    $entries = @($all | Select-Object -First ([int]$Caps.ListEntries) | ForEach-Object {
        @{ name = $_.Name; directory = [bool]$_.PSIsContainer; size_bytes = $(if ($_.PSIsContainer) { $null } else { $_.Length }) }
    })
    return (@{ entries = $entries; total = $all.Count; truncated = $truncated } | ConvertTo-Json -Depth 6 -Compress)
}

function Test-SlopBinaryContent {
    param([Parameter(Mandatory)][string]$Path)
    $item = Get-Item -LiteralPath $Path
    $probeLen = [Math]::Min(8192, [int]$item.Length)
    if ($probeLen -le 0) { return $false }
    $probe = [byte[]]::new($probeLen)
    $fs = [IO.File]::OpenRead($Path)
    try { [void]$fs.Read($probe, 0, $probeLen) } finally { $fs.Dispose() }
    return ($probe -contains 0)
}

function Get-SlopToolMemoryRoot {
    if (-not [string]::IsNullOrWhiteSpace($env:SLOP_TEST_INSTALL_ROOT)) {
        return Join-Path ([IO.Path]::GetFullPath($env:SLOP_TEST_INSTALL_ROOT)) '.memory'
    }
    if (Get-Command Get-SlopAppRoot -ErrorAction SilentlyContinue) { return Join-Path (Get-SlopAppRoot) '.memory' }
    return Join-Path ([IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))) '.memory'
}

function Get-SlopMemoryDigest {
    # What Sloppy remembers, compact enough to sit in every prompt: the state
    # head plus the topic index. Topic bodies stay on disk, read on demand.
    param([string]$MemoryRoot = (Get-SlopToolMemoryRoot), [int]$MaxLength = 2000)
    if ([string]::IsNullOrWhiteSpace($MemoryRoot) -or -not (Test-Path -LiteralPath $MemoryRoot)) { return '' }
    $parts = [Collections.Generic.List[string]]::new()
    $statePath = Join-Path $MemoryRoot 'state.md'
    if (Test-Path -LiteralPath $statePath) { $parts.Add((Get-Content -LiteralPath $statePath -Raw).Trim()) }
    $indexPath = Join-Path $MemoryRoot 'index.md'
    if (Test-Path -LiteralPath $indexPath) { $parts.Add((Get-Content -LiteralPath $indexPath -Raw).Trim()) }
    $text = ($parts -join "`n`n").Trim()
    if ($MaxLength -le 0) { return '' }
    if ($text.Length -gt $MaxLength) { $text = $text.Substring(0, [Math]::Max(0, $MaxLength - 3)).TrimEnd() + '...' }
    return $text
}

function Resolve-SlopRememberCommand {
    # '/remember <text>' -> the text to store. One place owns the limits so the
    # command and the writer never disagree.
    param([AllowEmptyString()][string]$Text)
    $value = ((([string]$Text) -replace '^\s*/remember\b', '') -replace '\s+', ' ').Trim()
    if ([string]::IsNullOrWhiteSpace($value)) { return @{ Ok = $false; Text = ''; Reason = 'Tell me what to remember: /remember <something>' } }
    if ($value.Length -gt 500) { return @{ Ok = $false; Text = ''; Reason = 'That is too long to remember at once - keep it under 500 characters.' } }
    return @{ Ok = $true; Text = $value; Reason = '' }
}

function Add-SlopMemoryEntry {
    # Append one dated line to the journal and keep the index pointing at it.
    # UTF-8 without BOM, the same convention as config and persona files.
    param([Parameter(Mandatory)][string]$MemoryRoot, [Parameter(Mandatory)][string]$Text, [datetime]$Now = [datetime]::Now)
    $topics = Join-Path $MemoryRoot 'topics'
    if (-not (Test-Path -LiteralPath $topics)) { New-Item -ItemType Directory -Path $topics -Force | Out-Null }
    $journal = Join-Path $topics 'journal.md'
    $line = "- $($Now.ToString('yyyy-MM-dd')): $Text"
    if (-not (Test-Path -LiteralPath $journal)) {
        [IO.File]::WriteAllText($journal, "# Journal`n`n$line`n", [Text.UTF8Encoding]::new($false))
    } else {
        [IO.File]::AppendAllText($journal, "$line`n", [Text.UTF8Encoding]::new($false))
    }
    $index = Join-Path $MemoryRoot 'index.md'
    $indexText = if (Test-Path -LiteralPath $index) { Get-Content -LiteralPath $index -Raw } else { "# Memory index`n" }
    if ($indexText -notmatch 'topics/journal\.md') {
        $indexText = $indexText.TrimEnd() + "`n- topics/journal.md: things the human asked me to remember`n"
        [IO.File]::WriteAllText($index, $indexText, [Text.UTF8Encoding]::new($false))
    }
    return $journal
}

function Get-SlopTimeInfo {
    $now = [DateTimeOffset]::Now
    return (@{
        local     = $now.ToString('yyyy-MM-dd HH:mm:ss zzz')
        utc       = $now.UtcDateTime.ToString('yyyy-MM-dd HH:mm:ss')
        timezone  = [TimeZoneInfo]::Local.Id
    } | ConvertTo-Json -Compress)
}

function Get-SlopSystemInfo {
    $result = @{
        os        = [Environment]::OSVersion.VersionString
        arch      = [string][Runtime.InteropServices.RuntimeInformation]::OSArchitecture
        cpu_count = [Environment]::ProcessorCount
        user      = $env:USERNAME
    }
    try {
        if (-not ('Microsoft.VisualBasic.Devices.ComputerInfo' -as [type])) { Add-Type -AssemblyName Microsoft.VisualBasic }
        $ci = [Microsoft.VisualBasic.Devices.ComputerInfo]::new()
        $result.memory_total_mb = [int][Math]::Round($ci.TotalPhysicalMemory / 1MB)
        $result.memory_available_mb = [int][Math]::Round($ci.AvailablePhysicalMemory / 1MB)
    } catch { }
    try {
        $drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($env:SystemDrive))
        $result.disk_free_gb = [Math]::Round($drive.AvailableFreeSpace / 1GB, 1)
        $result.disk_total_gb = [Math]::Round($drive.TotalSize / 1GB, 1)
    } catch { }
    return ($result | ConvertTo-Json -Compress)
}

function Get-SlopBatteryInfo {
    try {
        if (-not ('System.Windows.Forms.SystemInformation' -as [type])) { Add-Type -AssemblyName System.Windows.Forms }
        $power = [System.Windows.Forms.SystemInformation]::PowerStatus
        $percent = if ($power.BatteryLifePercent -ge 0) { [int][Math]::Round($power.BatteryLifePercent * 100) } else { $null }
        return (@{
            charge_status = [string]$power.BatteryChargeStatus
            battery_percent = $percent
            power_line    = [string]$power.PowerLineStatus
        } | ConvertTo-Json -Compress)
    } catch { return "error: battery status unavailable: $($_.Exception.Message)" }
}

function Get-SlopPortListeners {
    param([hashtable]$Caps)
    $all = @([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() |
        Sort-Object Port | ForEach-Object { @{ address = [string]$_.Address; port = [int]$_.Port } })
    $limit = [int]$Caps.ListEntries
    $truncated = $all.Count -gt $limit
    $entries = @($all | Select-Object -First $limit)
    return (@{ listeners = $entries; total = $all.Count; truncated = $truncated } | ConvertTo-Json -Depth 4 -Compress)
}

function Get-SlopProcessList {
    param([hashtable]$Caps)
    $all = [Collections.Generic.List[object]]::new()
    foreach ($p in [Diagnostics.Process]::GetProcesses()) {
        try {
            $all.Add(@{ name = $p.ProcessName; id = $p.Id; memory_mb = [int][Math]::Round($p.WorkingSet64 / 1MB) })
        } catch { }
        finally { $p.Dispose() }
    }
    $limit = [int]$Caps.ProcessEntries
    $sorted = @($all | Sort-Object { -[int]$_.memory_mb } | Select-Object -First $limit)
    return (@{ processes = $sorted; total = $all.Count; truncated = ($all.Count -gt $limit) } | ConvertTo-Json -Depth 4 -Compress)
}

function Get-SlopMemoryList {
    param([hashtable]$Caps)
    $root = Get-SlopToolMemoryRoot
    if (-not (Test-Path -LiteralPath $root)) {
        return (@{ entries = @(); total = 0; truncated = $false } | ConvertTo-Json -Depth 4 -Compress)
    }
    $limit = [int]$Caps.MemoryFiles
    $files = @(Get-ChildItem -LiteralPath $root -Recurse -File -Filter '*.md' -ErrorAction SilentlyContinue |
        Sort-Object FullName | Select-Object -First ($limit + 1))
    $truncated = $files.Count -gt $limit
    if ($truncated) { $files = @($files | Select-Object -First $limit) }
    $entries = @($files | ForEach-Object {
        @{ name = ([IO.Path]::GetRelativePath($root, $_.FullName) -replace '\\', '/'); size_bytes = $_.Length }
    })
    return (@{ entries = $entries; total = $entries.Count; truncated = $truncated } | ConvertTo-Json -Depth 4 -Compress)
}

function Read-SlopMemoryFile {
    param([hashtable]$Arguments, [hashtable]$Caps)
    $name = ([string]$Arguments.name).Trim() -replace '\\', '/'
    if ([string]::IsNullOrWhiteSpace($name)) { return 'error: name is required' }
    if ($name -notmatch '^[A-Za-z0-9][A-Za-z0-9._/-]*\.md$' -or $name -match '\.\.') {
        return 'error: invalid memory file name'
    }
    $root = [IO.Path]::GetFullPath((Get-SlopToolMemoryRoot))
    $path = [IO.Path]::GetFullPath((Join-Path $root $name))
    if (-not $path.StartsWith($root + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
        return 'error: invalid memory file name'
    }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return "error: memory file not found: $name" }
    $text = [IO.File]::ReadAllText($path)
    $limit = [int]$Caps.ReadChars
    $truncated = $text.Length -gt $limit
    if ($truncated) { $text = $text.Substring(0, $limit) }
    return (@{ name = $name; content = $text; truncated = $truncated } | ConvertTo-Json -Depth 4 -Compress)
}

function Search-SlopText {
    param([hashtable]$Arguments, [hashtable]$Caps, [hashtable]$Policy = @{})
    $pattern = [string]$Arguments.pattern
    if ([string]::IsNullOrWhiteSpace($pattern)) { return 'error: pattern is required' }
    if ($pattern.Length -gt 200) { return 'error: pattern is too long (max 200 characters)' }
    $root = [string]$Arguments.root
    if ([string]::IsNullOrWhiteSpace($root)) { $root = [string]$Policy.WorkspaceRoot }
    $resolved = Resolve-SlopToolPath -Path $root -WorkspaceRoot ([string]$Policy.WorkspaceRoot) -AllowExternal:([bool]$Policy.AllowExternal)
    if (-not $resolved.Ok) { return "error: $($resolved.Reason): $root" }
    $root = $resolved.Path
    if (-not (Test-Path -LiteralPath $root)) { return "error: search root not found: $root" }
    $namePattern = if ([string]::IsNullOrWhiteSpace([string]$Arguments.name_pattern)) { '*' } else { [string]$Arguments.name_pattern }
    # Fetch one past the cap so truncation is exact: a full list of exactly the
    # cap size is not truncated, one more file is. Reporting truncated:false
    # while silently dropping files made "not found" lie.
    $cap = [int]$Caps.GrepFiles
    $files = @(Get-ChildItem -LiteralPath $root -File -Filter $namePattern -Recurse -ErrorAction SilentlyContinue |
        Select-Object -First ($cap + 1))
    $truncated = $files.Count -gt $cap
    if ($truncated) { $files = @($files | Select-Object -First $cap) }
    $matches = [Collections.Generic.List[object]]::new()
    foreach ($file in $files) {
        if ($matches.Count -ge [int]$Caps.GrepHits) { $truncated = $true; break }
        try {
            if (Test-SlopBinaryContent -Path $file.FullName) { continue }
            $lineNo = 0
            foreach ($line in [IO.File]::ReadLines($file.FullName)) {
                $lineNo++
                if ($line.IndexOf($pattern, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
                $text = if ($line.Length -gt [int]$Caps.GrepLineChars) { $line.Substring(0, [int]$Caps.GrepLineChars) } else { $line }
                $matches.Add(@{ path = $file.FullName; line = $lineNo; text = $text })
                if ($matches.Count -ge [int]$Caps.GrepHits) { $truncated = $true; break }
            }
        } catch { }
    }
    return (@{ matches = @($matches); files_scanned = $files.Count; truncated = $truncated } | ConvertTo-Json -Depth 6 -Compress)
}

function Read-SlopToolFileRange {
    param([hashtable]$Arguments, [hashtable]$Caps, [hashtable]$Policy = @{})
    $path = [string]$Arguments.path
    $resolved = Resolve-SlopToolPath -Path $path -WorkspaceRoot ([string]$Policy.WorkspaceRoot) -AllowExternal:([bool]$Policy.AllowExternal)
    if (-not $resolved.Ok) { return "error: $($resolved.Reason): $path" }
    $path = $resolved.Path
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return "error: file not found: $path" }
    if (Test-SlopBinaryContent -Path $path) { return 'error: file looks binary; refusing to read' }
    $offset = 0
    if ($null -ne $Arguments.offset) {
        if (-not [int]::TryParse([string]$Arguments.offset, [ref]$offset) -or $offset -lt 0) {
            return 'error: offset must be a non-negative integer'
        }
    }
    if ($offset -gt [int]$Caps.ReadRangeMaxOffset) { return "error: offset exceeds $($Caps.ReadRangeMaxOffset)" }
    $limit = [int]$Caps.ReadChars
    if ($null -ne $Arguments.max_chars) {
        $wanted = 0
        if ([int]::TryParse([string]$Arguments.max_chars, [ref]$wanted) -and $wanted -gt 0 -and $wanted -lt $limit) { $limit = $wanted }
    }
    $sb = [Text.StringBuilder]::new()
    $reader = $null
    try {
        $reader = [IO.StreamReader]::new([IO.File]::OpenRead($path), [Text.Encoding]::UTF8, $true)
        $buffer = [char[]]::new(4096)
        $toSkip = $offset
        while ($toSkip -gt 0) {
            $read = $reader.Read($buffer, 0, [Math]::Min($buffer.Length, $toSkip))
            if ($read -le 0) { break }
            $toSkip -= $read
        }
        while ($sb.Length -lt $limit) {
            $read = $reader.Read($buffer, 0, [Math]::Min($buffer.Length, $limit - $sb.Length))
            if ($read -le 0) { break }
            [void]$sb.Append($buffer, 0, $read)
        }
        $more = -not $reader.EndOfStream
    } finally { if ($reader) { $reader.Dispose() } }
    return (@{ content = $sb.ToString(); offset = $offset; truncated = $more; size_bytes = (Get-Item -LiteralPath $path).Length } | ConvertTo-Json -Depth 4 -Compress)
}

function Get-SlopToolTree {
    param([hashtable]$Arguments, [hashtable]$Caps, [hashtable]$Policy = @{})
    $path = [string]$Arguments.path
    $resolved = Resolve-SlopToolPath -Path $path -WorkspaceRoot ([string]$Policy.WorkspaceRoot) -AllowExternal:([bool]$Policy.AllowExternal)
    if (-not $resolved.Ok) { return "error: $($resolved.Reason): $path" }
    $path = $resolved.Path
    if (-not (Test-Path -LiteralPath $path -PathType Container)) { return "error: folder not found: $path" }
    $depth = 2
    if ($null -ne $Arguments.depth) {
        if (-not [int]::TryParse([string]$Arguments.depth, [ref]$depth) -or $depth -lt 1) { $depth = 1 }
    }
    $depth = [Math]::Min($depth, [int]$Caps.TreeDepth)
    $entries = [Collections.Generic.List[object]]::new()
    $queue = [Collections.Generic.Queue[object]]::new()
    $queue.Enqueue(@{ Path = $path; Depth = 0; Prefix = '' })
    $truncated = $false
    while ($queue.Count -gt 0 -and -not $truncated) {
        $node = $queue.Dequeue()
        if ($node.Depth -ge $depth) { continue }
        $children = @(Get-ChildItem -LiteralPath $node.Path -Force -ErrorAction SilentlyContinue |
            Sort-Object { -not $_.PSIsContainer }, Name)
        foreach ($child in $children) {
            if ($entries.Count -ge [int]$Caps.TreeEntries) { $truncated = $true; break }
            $rel = if ($node.Prefix) { $node.Prefix + '/' + $child.Name } else { $child.Name }
            $entries.Add(@{
                path = $rel
                directory = [bool]$child.PSIsContainer
                size_bytes = $(if ($child.PSIsContainer) { $null } else { $child.Length })
            })
            if ($child.PSIsContainer) {
                $queue.Enqueue(@{ Path = $child.FullName; Depth = $node.Depth + 1; Prefix = $rel })
            }
        }
    }
    return (@{ entries = @($entries); truncated = $truncated } | ConvertTo-Json -Depth 6 -Compress)
}

function Invoke-SlopFileTool {
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Name,
        [AllowNull()]$Arguments = @{},
        [hashtable]$Policy = @{}
    )
    $caps = Get-SlopTier1ToolCaps
    $toolArgs = @{}
    try { $toolArgs = ConvertFrom-SlopToolArguments -Arguments $Arguments }
    catch { return 'error: malformed arguments JSON; retry with valid JSON' }
    switch ([string]$Name) {
        'search_files'    { return Search-SlopFiles -Arguments $toolArgs -Caps $caps -Policy $Policy }
        'read_file'       { return Read-SlopToolFile -Arguments $toolArgs -Caps $caps -Policy $Policy }
        'list_dir'        { return Get-SlopToolDirList -Arguments $toolArgs -Caps $caps -Policy $Policy }
        'grep_text'       { return Search-SlopText -Arguments $toolArgs -Caps $caps -Policy $Policy }
        'read_file_range' { return Read-SlopToolFileRange -Arguments $toolArgs -Caps $caps -Policy $Policy }
        'list_tree'       { return Get-SlopToolTree -Arguments $toolArgs -Caps $caps -Policy $Policy }
        'get_time'        { return Get-SlopTimeInfo }
        'system_info'     { return Get-SlopSystemInfo }
        'battery_status'  { return Get-SlopBatteryInfo }
        'port_listeners'  { return Get-SlopPortListeners -Caps $caps }
        'process_list'    { return Get-SlopProcessList -Caps $caps }
        'memory_list'     { return Get-SlopMemoryList -Caps $caps }
        'memory_read'     { return Read-SlopMemoryFile -Arguments $toolArgs -Caps $caps }
        default           { return "error: unknown tool '$Name'" }
    }
}

function ConvertFrom-SlopTextToolCalls {
    # Recover tool calls a model emitted as text instead of structured
    # tool_calls. Handles the XML form
    #   <tool_call><function=NAME><parameter=KEY>VALUE</parameter></function></tool_call>
    # and the JSON form <tool_call>{"name":...,"arguments":...}</tool_call>.
    # Returns the text with the markup removed plus normalized call objects.
    param([AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return @{ Text = $Text; ToolCalls = @() } }
    $calls = [Collections.Generic.List[object]]::new()
    $clean = $Text
    $xmlPattern = '(?s)<tool_call>\s*<function=([A-Za-z0-9_.-]+)>(.*?)</function>\s*</tool_call>'
    foreach ($m in [regex]::Matches($Text, $xmlPattern)) {
        $toolArgs = @{}
        foreach ($p in [regex]::Matches($m.Groups[2].Value, '(?s)<parameter=([A-Za-z0-9_.-]+)>(.*?)</parameter>')) {
            $toolArgs[$p.Groups[1].Value] = $p.Groups[2].Value.Trim()
        }
        $calls.Add(@{
            id        = "text-call-$($calls.Count + 1)"
            name      = $m.Groups[1].Value
            arguments = ($toolArgs | ConvertTo-Json -Compress)
        })
        $clean = $clean.Replace($m.Value, '')
    }
    if ($calls.Count -eq 0) {
        $jsonPattern = '(?s)<tool_call>\s*(\{.*?\})\s*</tool_call>'
        foreach ($m in [regex]::Matches($Text, $jsonPattern)) {
            try {
                $obj = $m.Groups[1].Value | ConvertFrom-Json
                if ([string]::IsNullOrWhiteSpace([string]$obj.name)) { continue }
                $argText = if ($obj.arguments -is [string]) { [string]$obj.arguments } else { ($obj.arguments | ConvertTo-Json -Compress) }
                $calls.Add(@{ id = "text-call-$($calls.Count + 1)"; name = [string]$obj.name; arguments = $argText })
                $clean = $clean.Replace($m.Value, '')
            } catch { }
        }
    }
    return @{ Text = $clean.Trim(); ToolCalls = @($calls) }
}

function Get-SlopPhraseToolCall {
    # Deterministic phrase -> tool mapping. The human names what they want in
    # plain words, the app makes the call, and the brain only words the answer.
    # Patterns stay narrow on purpose: a phrase that misfires is worse than a
    # phrase that misses and falls back to the normal tool loop.
    param(
        [AllowEmptyString()][string]$Text,
        [string[]]$AvailableTools = @()
    )
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    $t = $Text.Trim()
    # Loose lead-ins: "hey sloppy, could you ..." still names the same intent.
    # Strip stacked fillers, then match the phrase itself.
    while ($true) {
        $stripped = $t -replace '^(?i)(?:hey\s+sloppy|sloppy|ok(?:ay)?|so|please|can you|could you|would you|will you|i want you to|go ahead and)\b[\s,]*', ''
        if ($stripped -eq $t) { break }
        $t = $stripped
    }
    $pathMatch = [regex]::Match($t, '("(?<q>[^"]*[\\/][^"]*)"|(?<p>[A-Za-z]:\\[^\s"]*))')
    $path = if (-not $pathMatch.Success) { '' }
        elseif ($pathMatch.Groups['q'].Success) { $pathMatch.Groups['q'].Value }
        else { $pathMatch.Groups['p'].Value }
    # Match the wording with the path removed, so "show me the files in D:\x"
    # cannot be mistaken for "read D:\x".
    $rest = if ($pathMatch.Success) { ($t.Remove($pathMatch.Index, $pathMatch.Length)).Trim() } else { $t }
    $call = $null
    if ($path) {
        if ($rest -match '^(?:where is|find)\s+(?<name>[^\s"]+)\s+in$') {
            $call = @{ Tool = 'search_files'; Arguments = (@{ root = $path; name_pattern = $Matches['name'] } | ConvertTo-Json -Compress) }
        }
        elseif ($rest -match '^(?:grep|search)(?:\s+for)?\s+(?<q>.+?)\s+in$') {
            $call = @{ Tool = 'grep_text'; Arguments = (@{ pattern = $Matches['q'].Trim(); root = $path } | ConvertTo-Json -Compress) }
        }
        elseif ($rest -match '^(?:read|open|show)(?:\s+me)?(?:\s+the)?(?:\s+file)?$') {
            $call = @{ Tool = 'read_file'; Arguments = (@{ path = $path } | ConvertTo-Json -Compress) }
        }
        elseif ($rest -match '^(?:tree|folder tree)$') {
            $call = @{ Tool = 'list_tree'; Arguments = (@{ path = $path } | ConvertTo-Json -Compress) }
        }
        elseif ($rest -match '^(?:list|ls)(?:\s+the)?(?:\s+(?:folder|dir|directory|files))?$') {
            $call = @{ Tool = 'list_dir'; Arguments = (@{ path = $path } | ConvertTo-Json -Compress) }
        }
    }
    if (-not $call) {
        if ($t -match '\b(what time is it|what''s the time|what is the time|current time|what''s the date|what is the date|current date|today''s date|check the clock)\b') {
            $call = @{ Tool = 'get_time'; Arguments = '{}' }
        }
        elseif ($t -match '\b(open ports|listening ports|port listeners)\b') {
            $call = @{ Tool = 'port_listeners'; Arguments = '{}' }
        }
        elseif ($t -match '\b(running processes|process list|running apps|what is running)\b') {
            $call = @{ Tool = 'process_list'; Arguments = '{}' }
        }
        elseif ($t -match '\b(battery|charging|power status)\b') {
            $call = @{ Tool = 'battery_status'; Arguments = '{}' }
        }
        elseif ($t -match '^\s*(system info|machine info|check the system)\s*$') {
            $call = @{ Tool = 'system_info'; Arguments = '{}' }
        }
        elseif ($t -match '\b(what do you remember|list your memory|memory list)\b') {
            $call = @{ Tool = 'memory_list'; Arguments = '{}' }
        }
        elseif ($t -match '^\s*memory\s+file\s+(?<name>\S+)\s*$') {
            $call = @{ Tool = 'memory_read'; Arguments = (@{ name = $Matches['name'] } | ConvertTo-Json -Compress) }
        }
    }
    if (-not $call) { return $null }
    if (@($AvailableTools).Count -gt 0 -and $AvailableTools -notcontains $call.Tool) { return $null }
    return $call
}

function Invoke-SlopToolLoop {
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][array]$Messages,
        [Parameter(Mandatory)][AllowEmptyCollection()][array]$Tools,
        # RequestFn param($Messages, $Tools) -> @{ Content; ToolCalls }.
        # The caller owns transport and streaming; the loop owns the policy:
        # at most MaxToolCalls tool calls per turn, hard LoopSeconds deadline,
        # and a forced final pass with tools withdrawn once either bites.
        [Parameter(Mandatory)][scriptblock]$RequestFn,
        [scriptblock]$OnTool = $null,
        [int]$MaxToolCalls = 6,
        [int]$LoopSeconds = 60,
        [hashtable]$Policy = @{}
    )
    # Structural gate: the model may only call tools this request offered.
    $allowedNames = @($Tools | ForEach-Object { [string]$_.function.name })
    $msgs = [Collections.Generic.List[object]]::new([object[]]$Messages)
    # The last human message decides whether a no-tool answer is suspicious.
    # Small models sometimes answer a path question from imagination instead
    # of calling the tool; one corrective retry is cheaper than a wrong answer.
    $lastUser = ''
    for ($i = $msgs.Count - 1; $i -ge 0; $i--) {
        if ([string]$msgs[$i].role -eq 'user' -and $msgs[$i].content -is [string]) { $lastUser = [string]$msgs[$i].content; break }
    }
    $looksLikeLookup = $lastUser -match '(?i)\b[A-Za-z]:|\\\\|\w[/\\]\w|\b(downloads|documents|desktop)\b'
    $retriedForTool = $false
    $executed = @()
    $callsUsed = 0
    $deadline = (Get-Date).AddSeconds($LoopSeconds)
    $stoppedOnCap = $false
    $stoppedOnDeadline = $false
    while ($true) {
        $pastDeadline = $LoopSeconds -ge 0 -and (Get-Date) -gt $deadline
        $activeTools = @($Tools)
        if ($callsUsed -ge $MaxToolCalls -or $pastDeadline -or @($Tools).Count -eq 0) {
            $activeTools = @()
            if ($callsUsed -ge $MaxToolCalls) { $stoppedOnCap = $true }
            if ($pastDeadline -and @($Tools).Count -gt 0) { $stoppedOnDeadline = $true }
        }
        $resp = & $RequestFn $msgs.ToArray() $activeTools
        $content = if ($null -ne $resp) { [string]$resp.Content } else { '' }
        # @() wraps the whole statement: an empty if/else output would flatten
        # to $null and $null-tool-call handling would then rely on luck.
        $tcs = @(if ($null -ne $resp) { $resp.ToolCalls })
        # A model that emits the chat template's tool-call markup as plain text
        # would otherwise be mistaken for a final answer and leak the markup.
        if ($tcs.Count -eq 0 -and @($activeTools).Count -gt 0) {
            $recovered = ConvertFrom-SlopTextToolCalls -Text $content
            if (@($recovered.ToolCalls).Count -gt 0) {
                $content = [string]$recovered.Text
                $tcs = @($recovered.ToolCalls)
            }
        }
        if (@($activeTools).Count -eq 0 -or $tcs.Count -eq 0) {
            # A 2B model fabricates file contents when asked or even when not:
            # retry once when the answer quotes a file or an absolute path but
            # no tool ran, whatever the question looked like.
            $looksFabricated = @($executed).Count -eq 0 -and (
                $content -match '(?i)\b(contents? of|first line|file says|the file (is|contains))\b' -or
                $content -match '[A-Za-z]:\\')
            if (-not $retriedForTool -and ($looksLikeLookup -or $looksFabricated) -and @($executed).Count -eq 0 -and @($activeTools).Count -gt 0) {
                $retriedForTool = $true
                $msgs.Add(@{ role = 'user'; content = '[reminder from the app: if this needs file contents, a folder listing or machine state, call the tool now with the exact path the human gave. Never invent file contents.]' }) | Out-Null
                continue
            }
            return @{
                Ok = $true; Text = $content; Executed = $executed
                StoppedOnCap = $stoppedOnCap; StoppedOnDeadline = $stoppedOnDeadline
            }
        }
        $assistantToolCalls = @($tcs | ForEach-Object {
            @{ id = [string]$_.id; type = 'function'
               function = @{ name = [string]$_.name; arguments = [string]$_.arguments } }
        })
        $msgs.Add(@{ role = 'assistant'; content = $content; tool_calls = $assistantToolCalls }) | Out-Null
        foreach ($tc in $tcs) {
            $toolName = [string]$tc.name
            $result = if ($toolName -notin $allowedNames) {
                "error: tool '$toolName' is not enabled for this request"
            } else {
                Invoke-SlopFileTool -Name $toolName -Arguments ([string]$tc.arguments) -Policy $Policy
            }
            if ($result.Length -gt 12000) { $result = $result.Substring(0, 12000) }
            $msgs.Add(@{ role = 'tool'; tool_call_id = [string]$tc.id; content = $result }) | Out-Null
            if ($toolName -in $allowedNames) {
                $executed += $toolName
                if ($OnTool) { & $OnTool $toolName }
            }
        }
        $callsUsed += $tcs.Count
    }
}
