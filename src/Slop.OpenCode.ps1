# S.L.O.P. OpenCode bridge helpers: pure config, JSON, event and SSE logic. No WPF, no HTTP.
$ErrorActionPreference = 'Stop'

$script:SlopOpenCodeEventTypes = @(
    'session.text.delta',
    'session.tool.input.started',
    'session.step.first-token',
    'session.execution.succeeded',
    'session.execution.failed',
    'session.execution.interrupted',
    'session.idle',
    'permission.asked',
    'permission.replied'
)

function Get-SlopOpenCodeEventTypes { return @($script:SlopOpenCodeEventTypes) }

function Test-SlopOpenCodeConfig {
    param(
        [Parameter(Mandatory)][string]$RepoConfigPath,
        [string]$GlobalConfigPath
    )
    # The global config is now the permission model by design, so it is not
    # treated as an override. The tripwire only guards Sloppy's own invariants.
    $errors = [Collections.Generic.List[string]]::new()
    if (-not (Test-Path $RepoConfigPath)) { $errors.Add('repo config missing'); return @{ Ok = $false; Errors = $errors.ToArray() } }
    try { $repo = Get-Content $RepoConfigPath -Raw | ConvertFrom-Json } catch { $errors.Add('repo config invalid JSON'); return @{ Ok = $false; Errors = $errors.ToArray() } }

    $agent = $repo.agents.sloppy
    if (-not $agent) { $errors.Add('sloppy agent missing') }
    else {
        if ($agent.mode -ne 'primary') { $errors.Add('agent is not primary') }
        $system = [string]$agent.system
        $hasSloppyIdentity = $system -match '\{file:[^}]*agent[/\\]SLOPPY\.md\}' -and
            $system -match '\{file:[^}]*agent[/\\]BRAND\.md\}'
        $hasJesEIdentity = $system -match 'jes-e-(personality|index)\.md'
        if (-not $system -or -not $hasSloppyIdentity -or $hasJesEIdentity -or $system -notmatch 'Sloppy') {
            $errors.Add('Sloppy system must load app-root agent/SLOPPY.md and agent/BRAND.md, and must not load Jes-E personality files')
        }

        $rules = @($agent.permissions)
        if (@($rules | Where-Object {
            $_.action -eq '*' -and $_.resource -eq '*' -and $_.effect -eq 'deny'
        }).Count -gt 0) { $errors.Add('blanket deny rule would strip inherited permissions') }
        if (@($rules | Where-Object { $_.effect -eq 'ask' }).Count -gt 0) { $errors.Add('agent-level ask rules would change the inherited permission model') }

        # One allow only: harmless .env.example files. The agent contributes no
        # external_directory grant; the local service owns workspace scope.
        $allows = @($rules | Where-Object { $_.effect -eq 'allow' })
        $hasEnvExample = @($allows | Where-Object { $_.action -eq 'read' -and $_.resource -ceq '*.env.example' }).Count -eq 1
        $hasExternalGrant = @($allows | Where-Object { $_.action -eq 'external_directory' }).Count -gt 0
        if ($allows.Count -ne 1 -or -not $hasEnvExample -or $hasExternalGrant) {
            $errors.Add('only *.env.example may be allowed; external_directory grants are forbidden')
        }

        foreach ($p in @(
            '~/.config/opencode/service.json', '~/.ssh/*', '*.env', '*.env.*', '~/.aws/*', '~/.config/gcloud/*'
        )) {
            if (@($rules | Where-Object { $_.action -eq 'read' -and $_.resource -ceq $p -and $_.effect -eq 'deny' }).Count -eq 0) {
                $errors.Add("agent private read deny missing: $p")
            }
        }

        foreach ($p in @(
            '*127.0.0.1*', '*localhost*', '*169.254.169.254*', '*file://*',
            '*[::1]*', '*://127.*', '*metadata.google.internal*',
            '*100.100.100.200*', '*0.0.0.0*'
        )) {
            if (@($rules | Where-Object { $_.action -eq 'webfetch' -and $_.resource -ceq $p -and $_.effect -eq 'deny' }).Count -eq 0) {
                $errors.Add("agent private webfetch deny missing: $p")
            }
        }
    }

    # Top-level repo policies are intentionally muted: OpenCode applied them to
    # every agent in the repo, including the development session, and a deny
    # policy has no approval path. Fail closed if someone re-enables them.
    if ($null -ne $repo.policies -and @($repo.policies).Count -gt 0) { $errors.Add('repo-wide policies are active but must remain muted') }

    # The global config owns providers/permissions. It was previously accepted
    # as a parameter but never inspected. Fail closed on a missing/broken file
    # or an opt-in to outbound telemetry/auto-update. Remote MCP hosts are left
    # alone: those are intentional in this workspace.
    if ([string]::IsNullOrWhiteSpace($GlobalConfigPath) -or -not (Test-Path $GlobalConfigPath)) {
        $errors.Add('global config missing')
    } else {
        try { $globalCfg = Get-Content $GlobalConfigPath -Raw | ConvertFrom-Json }
        catch { $errors.Add('global config invalid JSON') }
        if ($null -ne $globalCfg) {
            foreach ($flag in @('telemetry','autoupdate','autoUpdate')) {
                $v = $globalCfg.PSObject.Properties[$flag]
                if ($null -ne $v -and $v.Value -is [bool] -and $v.Value) { $errors.Add("global config enables $flag") }
            }
        }
    }
    return @{ Ok = ($errors.Count -eq 0); Errors = $errors.ToArray() }
}

function New-SlopPromptBody {
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
        [int]$MaxLength = 8000,
        [string]$Instructions = '',
        [string]$Persona = '',
        [string]$Name = '',
        [string]$OwnerName = ''
    )
    # Thin front: the persona and identity live in the OpenCode sloppy agent.
    # Whatever the human typed is exactly what the service receives. The extra
    # parameters stay so existing callers do not change shape; unused here.
    $text = [string]$Text
    if ($text.Length -gt $MaxLength) { throw "prompt exceeds $MaxLength characters" }
    return @{ text = $text } | ConvertTo-Json -Depth 4 -Compress
}

function New-SlopOpenCodeModelBody {
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Model,
        [AllowEmptyString()][string]$ProviderId = ''
    )
    # OpenCode v2.4.3 model switch takes a nested Model.Ref: { model =
    # { id, providerID, variant? } }. Model may arrive as a bare id, the
    # canonical provider/id form, or provider/id#variant. ProviderId is the
    # fallback when the model reference carries no provider prefix.
    $provider = [string]$ProviderId
    $ref = [string]$Model
    $variant = ''
    if ($ref -match '#') {
        $variant = $ref.Substring($ref.IndexOf('#') + 1)
        $ref = $ref.Substring(0, $ref.IndexOf('#'))
    }
    if ($ref -match '^([^/]+)/(.+)$') {
        $provider = $Matches[1]
        $ref = $Matches[2]
    }
    # NOTE: $modelRef, never $model: PowerShell variables are case-insensitive,
    # so $model would collide with the type-constrained [string]$Model param
    # and silently stringify any hashtable assigned to it.
    $modelRef = @{ id = $ref; providerID = $provider }
    if (-not [string]::IsNullOrWhiteSpace($variant)) { $modelRef.variant = $variant }
    return @{ model = $modelRef } | ConvertTo-Json -Depth 6 -Compress
}

function New-SlopPermissionReply {
    param([Parameter(Mandatory)][ValidateSet('once','reject')][string]$Decision)
    return @{ decision = $Decision } | ConvertTo-Json -Depth 4 -Compress
}

function Test-SlopOpenCodeServiceUrl {
    param([Parameter(Mandatory)][string]$BaseUrl)
    $uri = $null
    if (-not [Uri]::TryCreate($BaseUrl, [UriKind]::Absolute, [ref]$uri)) { return $false }
    if ($uri.Scheme -ne 'http' -or -not $uri.IsLoopback) { return $false }
    if (-not [string]::IsNullOrEmpty($uri.UserInfo) -or
        -not [string]::IsNullOrEmpty($uri.Query) -or
        -not [string]::IsNullOrEmpty($uri.Fragment)) { return $false }
    return $true
}

function Resolve-SlopOpenCodeServiceConfigPath {
    # Sloppy never stores the service password. This only locates OpenCode's
    # own service.json: explicit config first, then the documented default.
    param([Parameter(Mandatory)][AllowNull()]$Config)
    $explicit = if ($null -ne $Config) { [string]$Config.serviceConfigPath } else { '' }
    if (-not [string]::IsNullOrWhiteSpace($explicit)) { return $explicit }
    $default = Join-Path $env:USERPROFILE '.config/opencode/service.json'
    if (Test-Path -LiteralPath $default) { return $default }
    return ''
}

function New-SlopOpenCodeAuthHeader {
    param(
        # Optional path to the OpenCode service credential file. Credentials are
        # never copied into Sloppy's own config; this only reads the password.
        [string]$ServiceConfigPath,
        [string]$BaseUrl = $(if ($env:OPENCODE_BASE_URL) { $env:OPENCODE_BASE_URL } else { 'http://127.0.0.1:28894' })
    )
    if ([string]::IsNullOrWhiteSpace($ServiceConfigPath)) {
        $ServiceConfigPath = Resolve-SlopOpenCodeServiceConfigPath -Config $null
    }
    if (-not (Test-SlopOpenCodeServiceUrl -BaseUrl $BaseUrl)) {
        throw 'OpenCode service URL must be loopback http; refusing to attach its credential'
    }
    $password = $env:OPENCODE_PASSWORD
    if ([string]::IsNullOrEmpty($password) -and -not [string]::IsNullOrWhiteSpace($ServiceConfigPath) -and
        (Test-Path -LiteralPath $ServiceConfigPath)) {
        try {
            $serviceConfig = Get-Content -LiteralPath $ServiceConfigPath -Raw | ConvertFrom-Json
            if ($serviceConfig.password) { $password = [string]$serviceConfig.password }
        }
        catch { # malformed service config falls through to the clear error below
        }
    }
    if ([string]::IsNullOrEmpty($password)) { throw 'OPENCODE_PASSWORD is not set' }
    $token = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("opencode:$password"))
    return @{ Authorization = "Basic $token" }
}

function Test-SlopOpenCodeEvent {
    param(
        [Parameter(Mandatory)][string]$Json,
        [Parameter(Mandatory)][string]$SessionID,
        [Parameter(Mandatory)][string[]]$AllowedTypes
    )
    $reject = @{ Accepted = $false; Type = $null; Text = $null; RequestID = $null; Action = $null; Resources = @(); ToolName = $null; ErrorText = $null }
    try { $evt = $Json | ConvertFrom-Json } catch { return $reject }
    if (-not $evt.type -or $evt.type -notin $AllowedTypes) { return $reject }
    if (-not $evt.data -or -not $evt.data.sessionID -or $evt.data.sessionID -cne $SessionID) { return $reject }
    $result = @{ Accepted = $true; Type = $evt.type; Text = $null; RequestID = $null; Action = $null; Resources = @(); ToolName = $null; ErrorText = $null }
    switch ($evt.type) {
        'session.text.delta' {
            if ($null -eq $evt.data.delta) { return $reject }
            $result.Text = [string]$evt.data.delta
        }
        'permission.asked' {
            if (-not $evt.data.id -or -not $evt.data.action) { return $reject }
            $result.RequestID = [string]$evt.data.id
            $result.Action = [string]$evt.data.action
            if ($evt.data.resources) { $result.Resources = @($evt.data.resources | ForEach-Object { [string]$_ }) }
        }
        'session.tool.input.started' {
            if (-not $evt.data.name) { return $reject }
            $result.ToolName = [string]$evt.data.name
        }
        'session.execution.failed' {
            # The service sends the real reason (quota, provider, auth) - keep
            # it on one sanitized line so the UI can say why, not just "failed".
            $err = $evt.data.error
            $text = if ($err -is [string]) { $err }
                elseif ($err -and $err.message) { [string]$err.message }
                elseif ($err) { ($err | ConvertTo-Json -Compress -Depth 2) }
                else { '' }
            $text = (($text -replace '[\x00-\x1F\x7F]', ' ') -replace '\s+', ' ').Trim()
            if ($text.Length -gt 160) { $text = $text.Substring(0, 160) + '...' }
            $result.ErrorText = $text
        }
    }
    return $result
}

function Read-SlopOpenCodeSse {
    param(
        [Parameter(Mandatory)][IO.TextReader]$Reader,
        [Parameter(Mandatory)][Collections.Concurrent.ConcurrentQueue[string]]$Queue,
        [Parameter(Mandatory)][string]$SessionID,
        [Parameter(Mandatory)][string[]]$AllowedTypes,
        [Parameter(Mandatory)][Threading.CancellationTokenSource]$Cts
    )
    $events = 0; $malformed = 0
    while (-not $Cts.IsCancellationRequested) {
        # Token-aware read inherited from Slop.Lifecycle.ps1 — a stalled server cannot hold the UI.
        $line = $Reader.ReadLineAsync($Cts.Token).GetAwaiter().GetResult()
        if ($null -eq $line) { break }
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        if (-not $line.StartsWith('data:')) { $malformed++; continue }
        $payload = $line.Substring(5).Trim()
        if (-not $payload) { continue }
        $ev = Test-SlopOpenCodeEvent -Json $payload -SessionID $SessionID -AllowedTypes $AllowedTypes
        if (-not $ev.Accepted) { continue }
        $events++
        $terminal = $false
        switch ($ev.Type) {
            'session.text.delta'   { if ($ev.Text) { $Queue.Enqueue("__TOK__$($ev.Text)") } }
            'session.tool.input.started' { if ($ev.ToolName) { $Queue.Enqueue("__TOOL__$($ev.ToolName)") } }
            'permission.asked'     { $Queue.Enqueue("__OCASK__$($ev.RequestID)|$($ev.Action)|$(($ev.Resources -join ',') -replace '[\|\r\n]',' ')") }
            'permission.replied'   { $Queue.Enqueue('__OCREPLIED__') }
            # OpenCode v2.3.2 emits execution terminals but no session.idle after a
            # rejected permission. Finalize on the terminal so Send is re-enabled
            # instead of waiting for the whole request timeout. __DONE__ is queued
            # after the signal so the overlay is rendered before finalize.
            'session.execution.succeeded'    { $Queue.Enqueue('__OCSUCCESS__');   $Queue.Enqueue('__DONE__'); $terminal = $true }
            'session.execution.failed'       { $detail = if ($ev.ErrorText) { " - $($ev.ErrorText)" } else { '' }; $Queue.Enqueue("__ERR__OpenCode execution failed$detail"); $Queue.Enqueue('__DONE__'); $terminal = $true }
            'session.execution.interrupted'  { $Queue.Enqueue('__ERR__Cancelled'); $Queue.Enqueue('__DONE__'); $terminal = $true }
            'session.idle'                   { $Queue.Enqueue('__DONE__'); $terminal = $true }
        }
        if ($terminal) { break }
    }
    return @{ Events = $events; Malformed = $malformed; Cancelled = $Cts.IsCancellationRequested }
}

function ConvertFrom-SlopJsoncText {
    # Normalize OpenCode's JSONC (comments, trailing commas) to strict JSON.
    # String contents are copied verbatim, so https://x//y survives untouched.
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    $sb = [Text.StringBuilder]::new($Text.Length)
    $inString = $false
    $escaped = $false
    $i = 0
    while ($i -lt $Text.Length) {
        $c = $Text[$i]
        if ($inString) {
            [void]$sb.Append($c)
            if ($escaped) { $escaped = $false }
            elseif ($c -eq '\') { $escaped = $true }
            elseif ($c -eq '"') { $inString = $false }
            $i++
            continue
        }
        if ($c -eq '"') { $inString = $true; [void]$sb.Append($c); $i++; continue }
        if ($c -eq '/' -and $i + 1 -lt $Text.Length -and $Text[$i + 1] -eq '/') {
            $i += 2
            while ($i -lt $Text.Length -and $Text[$i] -ne "`n" -and $Text[$i] -ne "`r") { $i++ }
            continue
        }
        if ($c -eq '/' -and $i + 1 -lt $Text.Length -and $Text[$i + 1] -eq '*') {
            $i += 2
            while ($i + 1 -lt $Text.Length -and -not ($Text[$i] -eq '*' -and $Text[$i + 1] -eq '/')) { $i++ }
            $i = [Math]::Min($i + 2, $Text.Length)
            continue
        }
        if ($c -eq ',') {
            # Drop the comma only when the next significant character closes
            # the container (trailing comma), skipping comments and whitespace.
            $j = $i + 1
            while ($j -lt $Text.Length) {
                $nc = $Text[$j]
                if ([char]::IsWhiteSpace($nc)) { $j++; continue }
                if ($nc -eq '/' -and $j + 1 -lt $Text.Length -and $Text[$j + 1] -eq '/') {
                    $j += 2
                    while ($j -lt $Text.Length -and $Text[$j] -ne "`n") { $j++ }
                    continue
                }
                if ($nc -eq '/' -and $j + 1 -lt $Text.Length -and $Text[$j + 1] -eq '*') {
                    $j += 2
                    while ($j + 1 -lt $Text.Length -and -not ($Text[$j] -eq '*' -and $Text[$j + 1] -eq '/')) { $j++ }
                    $j = [Math]::Min($j + 2, $Text.Length)
                    continue
                }
                break
            }
            if ($j -lt $Text.Length -and ($Text[$j] -eq '}' -or $Text[$j] -eq ']')) { $i++; continue }
        }
        [void]$sb.Append($c)
        $i++
    }
    return $sb.ToString()
}

function Get-SlopOpenCodeToolSummary {
    # Read-only view of what OpenCode owns: its agent, MCP servers, skill roots
    # and permission rules. Sloppy displays this; it never changes it.
    param(
        [string]$GlobalConfigPath = '',
        [string]$ProjectConfigPath = ''
    )
    $read = {
        param($path)
        if ([string]::IsNullOrWhiteSpace($path) -or -not (Test-Path -LiteralPath $path)) { return $null }
        try {
            $text = Get-Content -LiteralPath $path -Raw
            return (ConvertFrom-SlopJsoncText -Text $text | ConvertFrom-Json)
        } catch { return $null }
    }
    $globalCfg = & $read $GlobalConfigPath
    $projectCfg = & $read $ProjectConfigPath
    if ($null -eq $globalCfg -and $null -eq $projectCfg) {
        return @{ Ok = $false; Text = 'OpenCode config could not be read. Tools and skills stay owned by OpenCode.' }
    }
    $lines = [Collections.Generic.List[string]]::new()
    $lines.Add('Owned by OpenCode - read-only here.')

    $agent = $null
    foreach ($cfg in @($projectCfg, $globalCfg)) {
        if ($null -eq $agent -and $cfg -and $cfg.agents -and $cfg.agents.sloppy) { $agent = $cfg.agents.sloppy }
    }
    $model = ''
    if ($agent -and $agent.model) { $model = [string]$agent.model }
    elseif ($globalCfg -and $globalCfg.model) { $model = [string]$globalCfg.model }
    if ([string]::IsNullOrWhiteSpace($model)) { $model = 'unset' }
    $lines.Add("Agent: sloppy  Model: $model")

    $mcpNames = @()
    foreach ($cfg in @($globalCfg, $projectCfg)) {
        if ($cfg -and $cfg.mcp -and $cfg.mcp.servers) { $mcpNames += @($cfg.mcp.servers.PSObject.Properties.Name) }
    }
    $mcpNames = @($mcpNames | Sort-Object -Unique)
    $lines.Add('MCP tools: ' + $(if ($mcpNames.Count -gt 0) { $mcpNames -join ', ' } else { 'none configured' }))

    $skillRoots = @()
    foreach ($cfg in @($globalCfg, $projectCfg)) {
        if ($cfg -and $cfg.skills) { $skillRoots += @($cfg.skills | ForEach-Object { [string]$_ }) }
    }
    $skillRoots = @($skillRoots | Sort-Object -Unique)
    $lines.Add('Skill roots: ' + $(if ($skillRoots.Count -gt 0) { $skillRoots -join ', ' } else { 'none configured' }))

    $rules = @()
    foreach ($cfg in @($globalCfg, $projectCfg)) {
        if ($cfg -and $cfg.permissions) { $rules += @($cfg.permissions) }
    }
    if ($agent -and $agent.permissions) { $rules += @($agent.permissions) }
    $lines.Add('Permission rules:')
    if (@($rules).Count -eq 0) { $lines.Add('  none reported') }
    $shown = 0
    foreach ($rule in $rules) {
        if ($null -eq $rule) { continue }
        if ($shown -ge 24) {
            $lines.Add("  ... and $(@($rules).Count - $shown) more")
            break
        }
        $lines.Add(('  {0} {1} -> {2}' -f [string]$rule.action, [string]$rule.resource, [string]$rule.effect))
        $shown++
    }
    return @{ Ok = $true; Text = ($lines -join "`n") }
}
