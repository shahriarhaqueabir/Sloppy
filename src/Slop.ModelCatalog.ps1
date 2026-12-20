# Sloppy Tier 2 model catalog filter. Pure headless helpers; no WPF dependency.
# The shell dot-sources Slop.Config.ps1 first so Test-SlopLoopbackHttpUrl exists.
# Tier 2 is a thin front for OpenCode: every active, enabled chat model is
# offered regardless of provider or price. Only Id, Name, ProviderId and the
# canonical provider/id ref leave this boundary; raw payload, headers, exception
# text, service identifiers and credentials are never returned or logged here.

function Get-SlopChatModels {
    param([Parameter(Mandatory)][AllowNull()]$CatalogData)

    $items = @()
    if ($null -ne $CatalogData -and $CatalogData.PSObject.Properties['data']) {
        $items = @($CatalogData.data)
    } elseif ($null -ne $CatalogData -and $CatalogData -is [System.Collections.IEnumerable] -and $CatalogData -isnot [string]) {
        $items = @($CatalogData)
    }

    $byKey = [ordered]@{}
    $rankByKey = @{}
    foreach ($item in $items) {
        if ([string]$item.type -cne 'chat') { continue }
        if ($null -ne $item.enabled -and [bool]$item.enabled -eq $false) { continue }
        if ([string]$item.status -cne 'active') { continue }

        $id = [string]$item.id
        if ([string]::IsNullOrWhiteSpace($id)) { continue }
        $providerId = [string]$item.providerID
        $name = [string]$item.name
        if ([string]::IsNullOrWhiteSpace($name)) { $name = $id }
        $key = "$providerId/$id"
        # Duplicate model ids across providers keep one entry: preference order
        # opencode, then opencode-go, then arrival order. Cost is not a filter.
        $rank = switch ($providerId) { 'opencode' { 0 } 'opencode-go' { 1 } default { 2 } }
        $entry = @{ Id = $id; Name = $name; ProviderId = $providerId; Canonical = $key }

        $existingForId = @($byKey.Keys | Where-Object { $_ -like "*/$id" })
        foreach ($existing in $existingForId) {
            if ($rank -lt [int]$rankByKey[$existing]) {
                $byKey.Remove($existing) | Out-Null
                $rankByKey.Remove($existing) | Out-Null
            }
        }
        if (-not $byKey.Contains($key) -and -not $byKey.Keys.Where({ $_ -like "*/$id" }, 'First')) {
            $byKey[$key] = $entry
            $rankByKey[$key] = $rank
        }
    }

    $all = @($byKey.Values)
    $pinned = @($all | Where-Object { $_.Id -ceq 'big-pickle' })
    $rest = @($all | Where-Object { $_.Id -cne 'big-pickle' } | Sort-Object -Property Name -CaseSensitive)
    if ($pinned.Count -eq 0) {
        # The default must always be advertised, even when the live catalog
        # omits it - a provider can retire or meter a model at any time.
        $pinned = @(@{ Id = 'big-pickle'; Name = 'big-pickle'; ProviderId = 'opencode'; Canonical = 'opencode/big-pickle' })
    }
    return @($pinned + $rest)
}

function Get-SlopTier2SeedModels {
    # Shown when no live catalog exists yet; replaced wholesale by the first
    # successful fetch. These canonical refs match real OpenCode service model
    # ids, so a seed chosen while offline still switches cleanly once it's up.
    return @(
        @{ Id = 'big-pickle';          Name = 'big-pickle';        ProviderId = 'opencode';     Canonical = 'opencode/big-pickle' }
        @{ Id = 'glm-5.3-flash';       Name = 'glm-5.3-flash';     ProviderId = 'opencode';     Canonical = 'opencode/glm-5.3-flash' }
        @{ Id = 'deepseek-v4.1-flash'; Name = 'deepseek-v4.1-flash'; ProviderId = 'opencode-go'; Canonical = 'opencode-go/deepseek-v4.1-flash' }
    )
}

function Test-SlopCatalogRefreshDue {
    # A failed fetch leaves the cache empty; without a throttle every deck
    # open would retry synchronously on the UI thread.
    param([AllowNull()]$LastAttemptAt, [Parameter(Mandatory)][datetime]$Now, [int]$MinSeconds = 30)
    if ($null -eq $LastAttemptAt) { return $true }
    try { return ((([datetime]$Now) - ([datetime]$LastAttemptAt)).TotalSeconds -ge $MinSeconds) } catch { return $true }
}

function Get-SlopModelCatalogResult {
    param(
        [Parameter(Mandatory)][string]$BaseUrl,
        [hashtable]$Headers
    )

    if (-not (Test-SlopLoopbackHttpUrl -Url $BaseUrl)) {
        return @{ Ok = $false; Models = @(); Error = 'The OpenCode address must be a local (loopback) URL.' }
    }
    try {
        $uri = $BaseUrl.Trim().TrimEnd('/') + '/api/model'
        $response = Invoke-WebRequest -Uri $uri -Headers $Headers -UseBasicParsing -TimeoutSec 8
        if ([int]$response.StatusCode -ne 200) {
            return @{ Ok = $false; Models = @(); Error = 'I could not read the model list from OpenCode. Check that it is running, then reopen this panel.' }
        }
        $payload = $response.Content | ConvertFrom-Json
        $models = @(Get-SlopChatModels -CatalogData $payload)
        return @{ Ok = $true; Models = $models; Error = '' }
    } catch {
        return @{ Ok = $false; Models = @(); Error = 'I could not read the model list from OpenCode. Check that it is running, then reopen this panel.' }
    }
}

function Get-SlopModelCatalogStatusText {
    param([Parameter(Mandatory)][hashtable]$Result)
    if (-not [bool]$Result.Ok) { return [string]$Result.Error }
    $count = @($Result.Models).Count
    if ($count -eq 0) { return 'No models returned.' }
    return "$count models available."
}
