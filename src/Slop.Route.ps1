# Route taxonomy and badge resolution. Headless: no WPF, no network, no registry.
$ErrorActionPreference = 'Stop'

function Get-SlopRouteCatalog {
    return @{
        'local-bundled'   = @{ Harness='bundled';  Locality='Local';  TermsRequired=$false }
        'custom'          = @{ Harness='Custom';   Locality='Local';  TermsRequired=$false }
        'opencode-local'  = @{ Harness='OpenCode'; Locality='Local';  TermsRequired=$false }
        'opencode-remote' = @{ Harness='OpenCode'; Locality='Remote'; TermsRequired=$true  }
    }
}

function Resolve-SlopRouteKind {
    param([Parameter(Mandatory)][hashtable]$Config)
    if ([string]$Config.brain -eq 'custom') { return 'custom' }
    if ([string]$Config.brain -ne 'opencode') { return 'local-bundled' }
    if ([string]$Config.providerLocality -eq 'local') { return 'opencode-local' }
    return 'opencode-remote'
}

function Resolve-SlopEffectiveModel {
    param(
        [Parameter(Mandatory)][hashtable]$Agent,
        [Parameter(Mandatory)][hashtable]$Config
    )
    $preferred = [string]$Agent.model
    if (-not [string]::IsNullOrWhiteSpace($preferred)) { return $preferred }
    return [string]$Config.model
}

function Resolve-SlopRouteProvider {
    # The canonical model reference carries the provider; an explicit choice wins.
    param([AllowEmptyString()][string]$Provider, [AllowEmptyString()][string]$Model)
    if (-not [string]::IsNullOrWhiteSpace($Provider)) { return [string]$Provider }
    if ([string]$Model -match '^(?<p>[^/#]+)/') { return $Matches['p'] }
    return ''
}

function Get-SlopRouteBadge {
    param(
        [Parameter(Mandatory)][string]$Kind,
        [Parameter(Mandatory)][string]$Provider,
        [Parameter(Mandatory)][string]$Model
    )
    $catalog = Get-SlopRouteCatalog
    if (-not $catalog.ContainsKey($Kind)) { throw "unknown route kind: $Kind" }
    $entry = $catalog[$Kind]
    return ('{0} · {1} · {2}' -f $entry.Locality, $Provider, $Model)
}

function Get-SlopRoutePlan {
    param(
        [Parameter(Mandatory)][hashtable]$Config,
        [Parameter(Mandatory)][string]$UserText,
        [string]$PersonaText = '',
        [object[]]$History = @(),
        [object[]]$Attachments = @(),
        [string]$ObservedProviderEndpointUrl = '',
        [System.Diagnostics.Process]$LocalModelProcess,
        [Parameter(Mandatory)][string]$ScriptRootPath,
        [Parameter(Mandatory)][string]$RepoRootPath
    )
    $kind = Resolve-SlopRouteKind -Config $Config
    if ($kind -like 'opencode-*') {
        # Config locality is a preference, not evidence. Until provider discovery
        # supplies the active endpoint, use the remote label and require disclosure.
        $providerUri = $null
        $observedLocal = [Uri]::TryCreate($ObservedProviderEndpointUrl, [UriKind]::Absolute, [ref]$providerUri) -and
            $providerUri.Scheme -in @('http','https') -and $providerUri.IsLoopback -and
            [string]::IsNullOrEmpty($providerUri.UserInfo) -and
            [string]::IsNullOrEmpty($providerUri.Query) -and
            [string]::IsNullOrEmpty($providerUri.Fragment)
        if ($observedLocal) { $kind = 'opencode-local' }
        else { $kind = 'opencode-remote' }
    }
    $catalog = Get-SlopRouteCatalog
    $agent = if ($Config.agent) { $Config.agent } else { @{} }
    $model = Resolve-SlopEffectiveModel -Agent $agent -Config $Config
    $provider = Resolve-SlopRouteProvider -Provider ([string]$Config.provider) -Model $model

    if ($kind -eq 'custom') {
        $lifecyclePath = Join-Path $ScriptRootPath 'Slop.Lifecycle.ps1'
        return @{
            Ok=$true; Kind='custom'; StatusText='Waiting for response'
            ReadyToSend=$true
            AdapterPath=(Join-Path $ScriptRootPath 'Slop.Adapter.OpenAi.ps1')
            AdapterArgs=@{
                BaseUrl=([string]$Config.endpointUrl).TrimEnd('/')
                RequestBody=(New-SlopChatRequestBody -SystemPrompt $PersonaText -UserText $UserText -History $History -Attachments $Attachments)
                LifecyclePath=$lifecyclePath; TimeoutSeconds=300
            }
            Badge=(Get-SlopRouteBadge -Kind 'custom' -Provider 'Custom' -Model $model)
            RouteKind='custom'; RequiresDisclosure=$false; PermissionProfile='companion'
        }
    }

    if ($kind -like 'opencode-*') {
        # Thin front: Sloppy forwards to OpenCode and stops second-guessing it.
        # The service enforces its own permissions; permission asks relay to the
        # UI as approval cards. Credential stays loopback-gated.
        $baseUrl = if ($Config.openCodeBaseUrl) { [string]$Config.openCodeBaseUrl } else { 'http://127.0.0.1:28894' }
        if (-not (Test-SlopOpenCodeServiceUrl -BaseUrl $baseUrl)) {
            return @{ Ok=$false; Kind=$kind; Reason='OpenCode service must be on this PC over loopback http.' }
        }
        if ([string]::IsNullOrWhiteSpace($provider) -or [string]::IsNullOrWhiteSpace($model) -or
            [string]::IsNullOrWhiteSpace([string]$Config.agentId)) {
            return @{ Ok=$false; Kind=$kind; Reason='Choose an available OpenCode agent, provider, and model before sending.' }
        }
        $bridge = Join-Path $ScriptRootPath 'Slop.OpenCode.ps1'
        $lifecycle = Join-Path $ScriptRootPath 'Slop.Lifecycle.ps1'
        $auth = @{}
        try {
            $auth = New-SlopOpenCodeAuthHeader `
                -ServiceConfigPath (Resolve-SlopOpenCodeServiceConfigPath -Config $Config) -BaseUrl $baseUrl
        } catch {
            return @{ Ok=$false; Kind=$kind; Reason='OpenCode credential unavailable - start OpenCode or set serviceConfigPath' }
        }
        return @{
            Ok=$true; Kind=$kind; StatusText='Using OpenCode'
            ReadyToSend=$true
            AdapterPath=(Join-Path $ScriptRootPath 'Slop.Adapter.OpenCode.ps1')
            AdapterArgs=@{
                BaseUrl=$baseUrl; PromptBody=(New-SlopPromptBody -Text $UserText)
                LifecyclePath=$lifecycle; BridgePath=$bridge
                Auth=$auth
                EventTypes=@(Get-SlopOpenCodeEventTypes); TimeoutSeconds=300
                SessionId=$Config.openCodeSessionId; AgentId=[string]$Config.agentId
                ProviderId=$provider; Model=$model
                WorkspaceDirectory=[IO.Path]::GetFullPath($RepoRootPath)
            }
            Badge=(Get-SlopRouteBadge -Kind $kind -Provider $provider -Model $model)
            RouteKind=$kind
            RequiresDisclosure=[bool]$catalog[$kind].TermsRequired
            PermissionProfile=[string]$Config.capabilityProfile
        }
    }

    $lifecyclePath = Join-Path $ScriptRootPath 'Slop.Lifecycle.ps1'
    # Load the tool schemas from the caller's module directory, falling back to
    # this module's own directory so a relocated ScriptRootPath never strands
    # the builtin route without its read-only tools.
    if (-not (Get-Command Get-SlopTier1ToolDefinitions -ErrorAction SilentlyContinue)) {
        $toolsPath = Join-Path $ScriptRootPath 'Slop.Tools.ps1'
        if (-not (Test-Path -LiteralPath $toolsPath)) {
            $toolsPath = Join-Path (Split-Path -Parent $PSCommandPath) 'Slop.Tools.ps1'
        }
        . $toolsPath
    }
    # The deck switches gate the built-in brain's tools. No switch can grant a
    # tool this route does not have: there is no web, shell, skill or subagent
    # tool on the builtin route by construction.
    $toggles = if ($Config.capabilityToggles -is [hashtable]) { $Config.capabilityToggles } else { Get-SlopDefaultCapabilityToggles }
    $enabledNames = @(Get-SlopTier1EnabledTools -Toggles $toggles)
    $toolDefs = @(Get-SlopTier1ToolDefinitions | Where-Object { $enabledNames -contains [string]$_.function.name })
    # State the live tool set in the system prompt so the model stops
    # hallucinating tools the switches turned off.
    $toolLine = if (@($toolDefs).Count -gt 0) {
        'Tools available this turn: ' + (@($toolDefs | ForEach-Object { $_.function.name }) -join ', ') +
            '. Call only these; never invent a tool. Never invent file contents: call read_file before quoting a file.' +
            ' Example: human asks "what is in C:\notes.txt?" -> call read_file {"path": "C:\notes.txt"} -> answer from the result.'
    } else {
        'No tools are available this turn. Answer in text and say plainly when you cannot inspect files.'
    }
    $systemPrompt = @($PersonaText, $toolLine) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Join-String -Separator "`n`n"
    $body = New-SlopChatRequestBody -SystemPrompt $systemPrompt -UserText $UserText -History $History `
        -Attachments $Attachments -Tools $toolDefs -MaxTokens 2048 `
        -DisableThinking
    # The bundled runtime lives under the app root the caller passed in, not
    # a hard-coded install directory. This is the same root used when Sloppy is
    # installed under LOCALAPPDATA and when it is launched straight from a clone.
    $paths = Get-SlopRuntimePaths -InstallRoot $RepoRootPath -ModelFile ([string]$Config.localModelFile)
    $pre = Test-SlopLocalModelPaths -Paths $paths
    if (-not $pre.Ok) { return @{ Ok=$false; Kind=$kind; Reason=$pre.Reason } }
    if ($LocalModelProcess -and -not (Test-SlopOwnedModelProcess -Paths $paths -Process $LocalModelProcess)) {
        return @{ Ok=$false; Kind=$kind; Reason='the existing local brain is not the verified Sloppy-owned process' }
    }
    $contextSize = Resolve-SlopLocalContextSize -ContextSize ([int]$Config.localContextSize)
    $modelName = if (-not [string]::IsNullOrWhiteSpace([string]$Config.localModelName)) { [string]$Config.localModelName } else { Get-SlopBundledModelName }
    return @{
        Ok=$true; Kind='builtin'; StatusText=$(if ($LocalModelProcess) { 'Ready' } else { 'Waking up' })
        ReadyToSend=[bool]$LocalModelProcess
        Process=$LocalModelProcess; LocalModelPaths=$paths; LocalModelContextSize=$contextSize
        NeedsLocalModelStart=(-not [bool]$LocalModelProcess)
        AdapterPath=(Join-Path $ScriptRootPath 'Slop.Adapter.OpenAi.ps1')
        AdapterArgs=@{
            BaseUrl=("http://127.0.0.1:$($paths.Port)")
            RequestBody=$body; LifecyclePath=$lifecyclePath; TimeoutSeconds=300
            ToolPolicy=@{ WorkspaceRoot=$RepoRootPath; AllowExternal=[bool]$toggles.externalFolders }
        }
        Badge=(Get-SlopRouteBadge -Kind 'local-bundled' -Provider 'bundled' -Model $modelName)
        RouteKind='local-bundled'; RequiresDisclosure=$false; PermissionProfile='companion'
    }
}
