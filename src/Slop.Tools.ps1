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
    }
}

function Get-SlopTier1ToolDefinitions {
    return @(
        @{ type = 'function'; function = @{
            name = 'search_files'
            description = 'Recursively search a folder for files whose name matches a pattern. Returns path, size bytes, last modified.'
            parameters = @{ type = 'object'; properties = @{
                root = @{ type = 'string'; description = 'Folder to search inside' }
                name_pattern = @{ type = 'string'; description = 'Filename pattern like *.pdf or document-A*' }
                recursive = @{ type = 'boolean'; description = 'Search subfolders too; defaults to true' }
            }; required = @('root', 'name_pattern') } } }
        @{ type = 'function'; function = @{
            name = 'read_file'
            description = 'Read a UTF-8 text file. Large or binary files are refused; long text is truncated.'
            parameters = @{ type = 'object'; properties = @{
                path = @{ type = 'string'; description = 'File to read' }
                max_chars = @{ type = 'integer'; description = 'Maximum characters to return; defaults to 4000' }
            }; required = @('path') } } }
        @{ type = 'function'; function = @{
            name = 'list_dir'
            description = 'List the direct children of a folder (names, type, size).'
            parameters = @{ type = 'object'; properties = @{
                path = @{ type = 'string'; description = 'Folder to list' }
            }; required = @('path') } } }
    )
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
    param([hashtable]$Arguments, [hashtable]$Caps)
    $root = [string]$Arguments.root
    $pattern = [string]$Arguments.name_pattern
    $recursive = if ($null -ne $Arguments.recursive) { [bool]$Arguments.recursive } else { $true }
    if ([string]::IsNullOrWhiteSpace($root) -or -not (Test-Path -LiteralPath $root)) {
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
    param([hashtable]$Arguments, [hashtable]$Caps)
    $path = [string]$Arguments.path
    if ([string]::IsNullOrWhiteSpace($path) -or -not (Test-Path -LiteralPath $path)) {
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
    param([hashtable]$Arguments, [hashtable]$Caps)
    $path = [string]$Arguments.path
    if ([string]::IsNullOrWhiteSpace($path) -or -not (Test-Path -LiteralPath $path)) {
        return "error: folder not found: $path"
    }
    $all = @(Get-ChildItem -LiteralPath $path -Force -ErrorAction 'SilentlyContinue')
    $truncated = $all.Count -gt [int]$Caps.ListEntries
    $entries = @($all | Select-Object -First ([int]$Caps.ListEntries) | ForEach-Object {
        @{ name = $_.Name; directory = [bool]$_.PSIsContainer; size_bytes = $(if ($_.PSIsContainer) { $null } else { $_.Length }) }
    })
    return (@{ entries = $entries; total = $all.Count; truncated = $truncated } | ConvertTo-Json -Depth 6 -Compress)
}

function Invoke-SlopFileTool {
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Name,
        [AllowNull()]$Arguments = @{}
    )
    $caps = Get-SlopTier1ToolCaps
    $toolArgs = @{}
    try { $toolArgs = ConvertFrom-SlopToolArguments -Arguments $Arguments }
    catch { return 'error: malformed arguments JSON; retry with valid JSON' }
    switch ([string]$Name) {
        'search_files' { return Search-SlopFiles -Arguments $toolArgs -Caps $caps }
        'read_file'    { return Read-SlopToolFile -Arguments $toolArgs -Caps $caps }
        'list_dir'     { return Get-SlopToolDirList -Arguments $toolArgs -Caps $caps }
        default        { return "error: unknown tool '$Name'" }
    }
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
        [int]$LoopSeconds = 60
    )
    $msgs = [Collections.Generic.List[object]]::new([object[]]$Messages)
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
        if (@($activeTools).Count -eq 0 -or $tcs.Count -eq 0) {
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
            $result = Invoke-SlopFileTool -Name ([string]$tc.name) -Arguments ([string]$tc.arguments)
            if ($result.Length -gt 12000) { $result = $result.Substring(0, 12000) }
            $msgs.Add(@{ role = 'tool'; tool_call_id = [string]$tc.id; content = $result }) | Out-Null
            $executed += [string]$tc.name
            if ($OnTool) { & $OnTool ([string]$tc.name) }
        }
        $callsUsed += $tcs.Count
    }
}
