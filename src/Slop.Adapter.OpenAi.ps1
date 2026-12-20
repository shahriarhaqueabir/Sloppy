# OpenAI-compatible streaming adapter for the built-in model and custom endpoints.
# Enqueues only the control markers understood by Resolve-SlopStreamToken.
# When the request body carries `tools`, the builtin brain runs a bounded
# tool loop: intermediate passes buffer their text, tool results feed back to
# the model, and only the final no-tools pass streams to the visible queue.
$ErrorActionPreference = 'Stop'

function Invoke-SlopAdapter {
    param(
        [Parameter(Mandatory)][string]$BaseUrl,
        [Parameter(Mandatory)][string]$RequestBody,
        [Parameter(Mandatory)][string]$LifecyclePath,
        [Parameter(Mandatory)][System.Collections.Concurrent.ConcurrentQueue[string]]$Queue,
        [Parameter(Mandatory)][System.Threading.CancellationToken]$Token,
        [int]$TimeoutSeconds = 300,
        [hashtable]$ToolPolicy = @{}
    )
    . $LifecyclePath
    $parsedBody = $null
    try { $parsedBody = $RequestBody | ConvertFrom-Json } catch { $parsedBody = $null }
    $hasTools = $null -ne $parsedBody -and
        $null -ne $parsedBody.PSObject.Properties['tools'] -and @($parsedBody.tools).Count -gt 0
    $client = $null; $resp = $null; $stream = $null; $reader = $null
    try {
        if ($hasTools) {
            . (Join-Path (Split-Path -Parent $PSCommandPath) 'Slop.Tools.ps1')
            $messages = @($parsedBody.messages)
            $tools = @($parsedBody.tools)
            $maxTokens = [int]$parsedBody.max_tokens
            $state = @{ FinalEmitted = $false }
            $requestFn = {
                param($Msgs, $ToolDefs)
                $body = @{ model = $parsedBody.model; messages = $Msgs; stream = $true
                           temperature = $parsedBody.temperature; max_tokens = $maxTokens }
                if (@($ToolDefs).Count -gt 0) { $body.tools = $ToolDefs }
                if ($null -ne $parsedBody.chat_template_kwargs) {
                    $body.chat_template_kwargs = $parsedBody.chat_template_kwargs
                }
                $json = $body | ConvertTo-Json -Depth 12 -Compress
                $localResp = $null
                try {
                    $localReq = [Net.Http.HttpRequestMessage]::new('POST', "$BaseUrl/v1/chat/completions")
                    $localReq.Content = [Net.Http.StringContent]::new($json, [Text.Encoding]::UTF8, 'application/json')
                    $localResp = $client.SendAsync($localReq,
                        [Net.Http.HttpCompletionOption]::ResponseHeadersRead, $Token).GetAwaiter().GetResult()
                    if (-not $localResp.IsSuccessStatusCode) { throw "HTTP $([int]$localResp.StatusCode)" }
                    $localStream = $localResp.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
                    $localReader = [IO.StreamReader]::new($localStream)
                    try {
                        # Intermediate passes (tools still offered) buffer into a
                        # throwaway queue so pre-tool chatter never reaches the
                        # transcript; the final no-tools pass streams visible.
                        # NOTE: statement-form branches - an empty collection in
                        # `$x = if {}{}` output flattens to $null in PowerShell.
                        if (@($ToolDefs).Count -eq 0) {
                            $sink = $Queue
                            $state.FinalEmitted = $true
                        } else {
                            $sink = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()
                        }
                        $stats = Read-SlopSseStream -Reader $localReader -Queue $sink -Token $Token
                        return @{ Content = $stats.FullText; ToolCalls = @($stats.ToolCalls) }
                    } finally { $localReader.Dispose(); $localStream.Dispose() }
                } finally { if ($localResp) { $localResp.Dispose() } }
            }
            $client = [Net.Http.HttpClient]::new()
            $client.Timeout = [TimeSpan]::FromSeconds($TimeoutSeconds)
            $Queue.Enqueue('__CONNECTED__')
            # Phrase routing: when the human's wording names a tool intent, run
            # that exact call here. The brain never chooses - it only words the
            # result in one final pass with tools withdrawn.
            $lastUser = ''
            for ($i = $messages.Count - 1; $i -ge 0; $i--) {
                if ([string]$messages[$i].role -eq 'user' -and $messages[$i].content -is [string]) { $lastUser = [string]$messages[$i].content; break }
            }
            $phraseCall = Get-SlopPhraseToolCall -Text $lastUser -AvailableTools @($tools | ForEach-Object { [string]$_.function.name })
            if ($null -ne $phraseCall) {
                $Queue.Enqueue("__TOOL__$($phraseCall.Tool)")
                $phraseResult = Invoke-SlopFileTool -Name $phraseCall.Tool -Arguments $phraseCall.Arguments -Policy $ToolPolicy
                if ($phraseResult.Length -gt 12000) { $phraseResult = $phraseResult.Substring(0, 12000) }
                $messages += @{ role = 'user'; content = "[tool result: $($phraseCall.Tool)]`n$phraseResult" }
                $phraseResp = & $requestFn $messages @()
                if (-not $state.FinalEmitted -and $phraseResp.Content) { $Queue.Enqueue('__TOK__' + $phraseResp.Content) }
                return
            }
            # OnTool surfaces a status cue; Invoke-SlopToolLoop owns the
            # cap (6) and deadline (60 s) and forces a no-tools final pass.
            $loop = Invoke-SlopToolLoop -Messages $messages -Tools $tools `
                -RequestFn $requestFn -MaxToolCalls 6 -LoopSeconds 60 `
                -Policy $ToolPolicy `
                -OnTool { param($n) $Queue.Enqueue("__TOOL__$n") }
            if ($Token.IsCancellationRequested) { $Queue.Enqueue('__ERR__Cancelled'); return }
            if ($null -eq $loop -or -not $loop.Ok) { $Queue.Enqueue('__ERR__Tool loop failed'); return }
            # Guarantee visible text: a no-tool-call first turn was answered on
            # a buffered pass, so replay the settled text once at the end.
            if (-not $state.FinalEmitted -and $loop.Text) { $Queue.Enqueue('__TOK__' + $loop.Text) }
            return
        }
        $client = [Net.Http.HttpClient]::new()
        $client.Timeout = [TimeSpan]::FromSeconds($TimeoutSeconds)
        $req = [Net.Http.HttpRequestMessage]::new('POST', "$BaseUrl/v1/chat/completions")
        $req.Content = [Net.Http.StringContent]::new($RequestBody, [Text.Encoding]::UTF8, 'application/json')
        $resp = $client.SendAsync($req, [Net.Http.HttpCompletionOption]::ResponseHeadersRead, $Token).GetAwaiter().GetResult()
        if (-not $resp.IsSuccessStatusCode) {
            $Queue.Enqueue("__ERR__HTTP $([int]$resp.StatusCode)")
            return
        }
        $Queue.Enqueue('__CONNECTED__')
        $stream = $resp.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
        $reader = [IO.StreamReader]::new($stream)
        # Reuses the proven token-aware reader; no new SSE or cancellation code.
        $stats = Read-SlopSseStream -Reader $reader -Queue $Queue -Token $Token
        if ($stats.Cancelled) { $Queue.Enqueue('__ERR__Cancelled') }
        elseif ($stats.Malformed -gt 0 -and $stats.Tokens -eq 0) {
            $Queue.Enqueue("__ERR__Malformed stream ($($stats.Malformed) frame(s))")
        }
        elseif ($stats.Malformed -gt 0) {
            $Queue.Enqueue("__WARN__$($stats.Malformed) malformed frame(s)")
        }
    }
    catch [System.Threading.Tasks.TaskCanceledException] {
        if ($Token.IsCancellationRequested) { $Queue.Enqueue('__ERR__Cancelled') }
        else { $Queue.Enqueue("__ERR__Timeout $TimeoutSeconds") }
    }
    catch [System.OperationCanceledException] { $Queue.Enqueue('__ERR__Cancelled') }
    catch { $Queue.Enqueue("__ERR__$($_.Exception.Message)") }
    finally {
        if ($reader) { $reader.Dispose() }
        if ($stream) { $stream.Dispose() }
        if ($resp) { $resp.Dispose() }
        if ($client) { $client.Dispose() }
    }
}
