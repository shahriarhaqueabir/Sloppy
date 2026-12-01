# Pester contract for Tier 1 file tools (schemas + executors). Headless only.
BeforeAll {
    . (Join-Path $PSScriptRoot '..' 'src' 'Slop.Tools.ps1')
}

Describe 'Tier 1 tool schemas' {
    It 'defines exactly the three read-only tools' {
        $tools = @(Get-SlopTier1ToolDefinitions)
        $names = @($tools | ForEach-Object { $_.function.name })
        $names | Should -Be @('search_files', 'read_file', 'list_dir')
    }
    It 'marks required parameters per tool' {
        $tools = @(Get-SlopTier1ToolDefinitions)
        $byName = @{}
        foreach ($t in $tools) { $byName[$t.function.name] = $t }
        $byName['search_files'].function.parameters.required | Should -Be @('root', 'name_pattern')
        $byName['read_file'].function.parameters.required | Should -Be @('path')
        $byName['list_dir'].function.parameters.required | Should -Be @('path')
    }
    It 'exposes caps' {
        $caps = Get-SlopTier1ToolCaps
        $caps.SearchHits   | Should -Be 50
        $caps.ReadChars    | Should -Be 4000
        $caps.ListEntries  | Should -Be 200
        $caps.ToolCallsPerTurn | Should -Be 6
        $caps.LoopSeconds  | Should -Be 60
    }
    It 'names no write, delete or exec tool anywhere' {
        $raw = Get-Content -LiteralPath (Join-Path $PSScriptRoot '..' 'src' 'Slop.Tools.ps1') -Raw
        foreach ($bad in @('delete_file', 'remove_file', 'write_file', 'run_shell', 'exec_command', 'create_file')) {
            $raw | Should -Not -Match $bad
        }
    }
}

Describe 'Invoke-SlopFileTool executors' {
    BeforeAll {
        $root = Join-Path $env:TEMP ('sloptools-' + [Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path (Join-Path $root 'sub') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $root 'document-A.txt') -Value ('hello ' * 10)
        Set-Content -LiteralPath (Join-Path $root 'sub\document-A.pdf') -Value 'nested'
        [IO.File]::WriteAllBytes((Join-Path $root 'binary.bin'), ([byte[]](0,1,2,3)))
        $script:Root = $root
    }
    AfterAll {
        if ($script:Root -and (Test-Path -LiteralPath $script:Root)) {
            Remove-Item -LiteralPath $script:Root -Recurse -Force
        }
    }

    It 'search_files finds nested matches recursively' {
        $out = Invoke-SlopFileTool -Name 'search_files' -Arguments @{
            root = $script:Root; name_pattern = 'document-A*'
        } | ConvertFrom-Json
        @($out.matches).Count | Should -Be 2
        ($out.matches | ForEach-Object { $_.path }) -join '|' | Should -Match 'document-A\.pdf'
        $out.truncated | Should -BeFalse
    }
    It 'search_files missing root returns recoverable error text' {
        $out = Invoke-SlopFileTool -Name 'search_files' -Arguments @{
            root = (Join-Path $script:Root 'nope'); name_pattern = '*'
        }
        $out | Should -Match 'not found'
    }
    It 'read_file returns capped text with truncated flag' {
        $out = Invoke-SlopFileTool -Name 'read_file' -Arguments @{
            path = (Join-Path $script:Root 'document-A.txt'); max_chars = 12
        } | ConvertFrom-Json
        $out.content.Length | Should -BeLessOrEqual 12
        $out.truncated | Should -BeTrue
    }
    It 'read_file refuses binary sniff' {
        $out = Invoke-SlopFileTool -Name 'read_file' -Arguments @{
            path = (Join-Path $script:Root 'binary.bin')
        }
        $out | Should -Match 'binary'
    }
    It 'list_dir lists shallow children capped' {
        $out = Invoke-SlopFileTool -Name 'list_dir' -Arguments @{ path = $script:Root } | ConvertFrom-Json
        ($out.entries | ForEach-Object { $_.name }) -join '|' | Should -Match 'document-A\.txt'
        @($out.entries | Where-Object { $_.directory }).Count | Should -Be 1
    }
    It 'unknown tool is refused' {
        $out = Invoke-SlopFileTool -Name 'delete_file' -Arguments @{}
        $out | Should -Match 'unknown tool'
    }
    It 'malformed arguments JSON returns recoverable error text' {
        $out = Invoke-SlopFileTool -Name 'read_file' -Arguments '{"path": "C:\Users\bad"}'
        $out | Should -Match 'malformed'
    }
    It 'accepts JSON string arguments' {
        $out = Invoke-SlopFileTool -Name 'list_dir' -Arguments ('{"path": "' + ($script:Root -replace '\\','\\') + '"}') | ConvertFrom-Json
        @($out.entries).Count | Should -BeGreaterThan 0
    }
}

Describe 'Read-SlopSseStream tool-call stitching' {
    BeforeAll {
        . (Join-Path $PSScriptRoot '..' 'src' 'Slop.Lifecycle.ps1')
    }
    It 'accumulates fragmented tool_calls across frames and reports them' {
        $q = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()
        $frames = @(
            'data: {"choices":[{"delta":{"tool_calls":[{"index":0,"id":"call_1","function":{"name":"search_","arguments":""}}]}}]}'
            'data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"name":"files","arguments":"{\"root\":\"X\""}}]}}]}'
            'data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":",\"name_pattern\":\"*\"}"}}]}}]}'
            'data: [DONE]'
        )
        $reader = [IO.StringReader]::new(($frames -join "`n"))
        $stats = Read-SlopSseStream -Reader $reader -Queue $q
        @($stats.ToolCalls).Count | Should -Be 1
        $stats.ToolCalls[0].id | Should -Be 'call_1'
        $stats.ToolCalls[0].name | Should -Be 'search_files'
        $stats.ToolCalls[0].arguments | Should -Be '{"root":"X","name_pattern":"*"}'
    }
    It 'keeps content streaming and full text separate from tool calls' {
        $q = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()
        $frames = @(
            'data: {"choices":[{"delta":{"content":"he"}}]}'
            'data: {"choices":[{"delta":{"content":"llo"}}]}'
            'data: [DONE]'
        )
        $reader = [IO.StringReader]::new(($frames -join "`n"))
        $stats = Read-SlopSseStream -Reader $reader -Queue $q
        $stats.FullText | Should -Be 'hello'
        @($stats.ToolCalls).Count | Should -Be 0
    }
}

Describe 'Invoke-SlopToolLoop' {
    BeforeAll { . (Join-Path $PSScriptRoot '..' 'src' 'Slop.Tools.ps1') }

    It 'returns immediately when the model answers with text' {
        $script:passes = 0
        $rf = { param($Messages, $Tools) $script:passes++; @{ Content = 'done!'; ToolCalls = @() } }
        $r = Invoke-SlopToolLoop -Messages @(@{ role = 'user'; content = 'hi' }) `
            -Tools @(Get-SlopTier1ToolDefinitions) -RequestFn $rf
        $r.Ok | Should -BeTrue
        $r.Text | Should -Be 'done!'
        $script:passes | Should -Be 1
    }

    It 'executes tool calls, feeds results back, ends on text' {
        $script:calls = 0
        $rf = { param($Messages, $Tools)
            $script:calls++
            if ($script:calls -eq 1) {
                return @{ Content = ''; ToolCalls = @(@{ id = 'c1'; name = 'list_dir'
                    arguments = '{"path": "' + ($env:TEMP -replace '\\','\\') + '"}' }) }
            }
            $hasToolMsg = @($Messages | Where-Object { $_.role -eq 'tool' }).Count -gt 0
            if (-not $hasToolMsg) { throw 'tool result missing from messages' }
            return @{ Content = 'found it'; ToolCalls = @() }
        }
        $r = Invoke-SlopToolLoop -Messages @(@{ role = 'user'; content = 'ls' }) `
            -Tools @(Get-SlopTier1ToolDefinitions) -RequestFn $rf
        $r.Text | Should -Be 'found it'
        $script:calls | Should -Be 2
    }

    It 'caps tool calls per turn and forces a final answer without tools' {
        $script:calls = 0; $script:sawEmptyTools = $false
        $rf = { param($Messages, $Tools)
            $script:calls++
            if (@($Tools).Count -eq 0) { $script:sawEmptyTools = $true; return @{ Content = 'final'; ToolCalls = @() } }
            return @{ Content = ''; ToolCalls = @(1..3 | ForEach-Object {
                @{ id = "c$_"; name = 'list_dir'; arguments = '{"path": "' + ($env:TEMP -replace '\\','\\') + '"}' } }) }
        }
        $r = Invoke-SlopToolLoop -Messages @(@{ role = 'user'; content = 'ls' }) `
            -Tools @(Get-SlopTier1ToolDefinitions) -RequestFn $rf -MaxToolCalls 6
        $script:sawEmptyTools | Should -BeTrue
        $r.Text | Should -Be 'final'
        $r.StoppedOnCap | Should -BeTrue
    }

    It 'respects the deadline and still forces the final pass' {
        $rf = { param($Messages, $Tools)
            if (@($Tools).Count -eq 0) { return @{ Content = 'late'; ToolCalls = @() } }
            return @{ Content = ''; ToolCalls = @(@{ id = 'c1'; name = 'list_dir'
                arguments = '{"path": "' + ($env:TEMP -replace '\\','\\') + '"}' }) }
        }
        $r = Invoke-SlopToolLoop -Messages @(@{ role = 'user'; content = 'ls' }) `
            -Tools @(Get-SlopTier1ToolDefinitions) -RequestFn $rf -LoopSeconds 0
        $r.Text | Should -Be 'late'
        $r.StoppedOnDeadline | Should -BeTrue
    }
}

Describe 'OpenAI adapter tool-loop branch' {
    BeforeAll {
        $script:adapter = Get-Content -LiteralPath (Join-Path $PSScriptRoot '..' 'src' 'Slop.Adapter.OpenAi.ps1') -Raw
    }
    It 'detects tools in the request body and loads the tools module' {
        $script:adapter | Should -Match 'Invoke-SlopToolLoop'
        $script:adapter | Should -Match 'Slop\.Tools\.ps1'
    }
    It 'buffers intermediate passes and streams only the final pass' {
        $script:adapter | Should -Match '__TOOL__'
        $script:adapter | Should -Match 'sink = \$Queue'
        $script:adapter | Should -Match 'FinalEmitted'
        # regression: never `$x = if {} {}` with an empty collection - it flattens to null
        $script:adapter | Should -Not -Match 'sink = if'
    }
    It 'cancellation stays honoured inside the loop' {
        $script:adapter | Should -Match 'IsCancellationRequested'
    }
}

Describe 'Dispatcher tool cue' {
    It 'intercepts __TOOL__ before the OpenCode bridge markers' {
        $shell = Get-Content -LiteralPath (Join-Path $PSScriptRoot '..' 'src' 'Slop.ps1') -Raw
        $toolIdx = $shell.IndexOf('__TOOL__')
        $ocIdx = $shell.IndexOf("StartsWith('__OC')")
        $toolIdx | Should -BeGreaterThan 0
        $ocIdx | Should -BeGreaterThan $toolIdx
    }
}

Describe 'Tier 1 conversation history wiring' {
    BeforeAll { $script:shell = Get-Content -LiteralPath (Join-Path $PSScriptRoot '..' 'src' 'Slop.ps1') -Raw }
    It 'maintains a capped conversation log' {
        $shell = $script:shell
        $shell | Should -Match '\$script:ConversationLog'
        $shell | Should -Match 'ConversationLog\.RemoveRange'
    }
    It 'Start-Stream passes history into the stream plan' {
        $shell = $script:shell
        $planBlock = $shell.Substring($shell.IndexOf('function Start-Stream'), 3400)
        $planBlock | Should -Match '-History \$script:ConversationLog'
    }
    It 'records assistant answers only on clean completion' {
        $shell = $script:shell
        $doneIdx = $shell.IndexOf("'done' {")
        $doneIdx | Should -BeGreaterThan 0
        $doneBlock = $shell.Substring($doneIdx, 1300)
        $doneBlock | Should -Match "Add-SlopConversationTurn -Role 'assistant'"
    }
    It 'conversation deletion clears the log too' {
        $shell = $script:shell
        $delIdx = $shell.IndexOf("Conversation cleared on this device")
        $delIdx | Should -BeGreaterThan 0
        $delBlock = $shell.Substring($delIdx - 1200, 1400)
        $delBlock | Should -Match 'ConversationLog\.Clear\(\)'
    }
}

Describe 'Adapter tool loop end-to-end (loopback listener)' {
    BeforeAll {
        . (Join-Path $PSScriptRoot '..' 'src' 'Slop.Lifecycle.ps1')
        . (Join-Path $PSScriptRoot '..' 'src' 'Slop.Tools.ps1')
        . (Join-Path $PSScriptRoot '..' 'src' 'Slop.Adapter.OpenAi.ps1')
        $fixture = Join-Path ([IO.Path]::GetTempPath()) ('slop-loop-' + [Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $fixture -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $fixture 'document-A.md') -Value 'here I am'
        $script:FixtureDir = $fixture
        # arguments is JSON-inside-JSON: build the tool args with ConvertTo-Json,
        # then JSON-encode that string again for embedding in the SSE frame.
        $argJson = @{ path = $fixture } | ConvertTo-Json -Compress
        $argJsonInFrame = $argJson | ConvertTo-Json -Compress
        $script:Req1 = 'data: {"choices":[{"delta":{"tool_calls":[{"index":0,"id":"call_1","function":{"name":"list_dir","arguments":' +
            $argJsonInFrame + '}}]}}]}' + "`n`ndata: [DONE]`n`n"
        $script:Req2 = 'data: {"choices":[{"delta":{"content":"found it!"}}]}' + "`n`ndata: [DONE]`n`n"
        $script:ListenerJob = $null
        foreach ($port in 39180..39199) {
            $job = Start-ThreadJob -ScriptBlock {
                param($p, $r1, $r2)
                $l = [System.Net.HttpListener]::new()
                $l.Prefixes.Add("http://localhost:$p/")
                try { $l.Start() } catch { return }
                $served = 0
                foreach ($body in @($r1, $r2)) {
                    if (-not $l.IsListening) { break }
                    $task = $l.GetContextAsync()
                    # bounded: the whole listener lives at most 25 s, never hangs the suite
                    $left = 25 - $served * 12
                    if (-not $task.Wait($left * 1000)) { break }
                    $ctx = $task.Result
                    $drain = [IO.StreamReader]::new($ctx.Request.InputStream); [void]$drain.ReadToEnd(); $drain.Dispose()
                    $bytes = [Text.Encoding]::UTF8.GetBytes($body)
                    $ctx.Response.ContentType = 'text/event-stream'
                    $ctx.Response.StatusCode = 200
                    $os = $ctx.Response.OutputStream
                    $os.Write($bytes, 0, $bytes.Length)
                    $os.Flush()
                    $ctx.Response.Close()
                    $served++
                }
                $l.Stop(); $l.Close()
                "served=$served"
            } -ArgumentList $port, $script:Req1, $script:Req2
            Start-Sleep -Milliseconds 300
            if ($job.State -eq 'Running') { $script:ListenerJob = $job; $script:ListenerPort = $port; break }
            Remove-Job -Job $job -Force
        }
    }
    AfterAll {
        if ($script:ListenerJob) {
            Wait-Job -Job $script:ListenerJob -Timeout 15 | Out-Null
            Remove-Job -Job $script:ListenerJob -Force -ErrorAction SilentlyContinue
        }
        if ($script:FixtureDir -and (Test-Path -LiteralPath $script:FixtureDir)) {
            Remove-Item -LiteralPath $script:FixtureDir -Recurse -Force
        }
    }
    It 'executes the real tool call and delivers the final answer to the queue' {
        if (-not $script:ListenerJob) { Set-ItResult -Skipped -Because 'no localhost listener port available' }
        $body = @{
            model = 'sloppy'; stream = $true; temperature = 0.8; max_tokens = 2048
            messages = @(@{ role = 'user'; content = 'where is document-A' })
            tools = @(Get-SlopTier1ToolDefinitions)
        } | ConvertTo-Json -Depth 12 -Compress
        $q = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()
        $cts = [System.Threading.CancellationTokenSource]::new()
        $sw = [Diagnostics.Stopwatch]::StartNew()
        Invoke-SlopAdapter -BaseUrl "http://localhost:$script:ListenerPort" -RequestBody $body `
            -LifecyclePath (Join-Path $PSScriptRoot '..' 'src' 'Slop.Lifecycle.ps1') `
            -Queue $q -Token $cts.Token -TimeoutSeconds 30
        $sw.Stop(); $script:AdapterSeconds = [Math]::Round($sw.Elapsed.TotalSeconds, 1)
        $toks = @(); $t = $null
        while ($q.TryDequeue([ref]$t)) { $toks += $t; $t = $null }
        $script:AdapterToks = $toks
        $errs = @($toks | Where-Object { $_ -like '__ERR__*' })
        ($errs -join ' | ') | Should -Be ''
        $toks | Should -Contain '__CONNECTED__'
        $toks | Should -Contain '__TOOL__list_dir'
        ($toks -join '') | Should -Match 'found it!'
    }

    It 'completes the whole loop quickly with both responses served' {
        if (-not $script:ListenerJob) { Set-ItResult -Skipped -Because 'no localhost listener port available' }
        if (-not $script:ListenerReport) {
            Wait-Job -Job $script:ListenerJob -Timeout 30 | Out-Null
            $script:ListenerReport = (Receive-Job -Job $script:ListenerJob -ErrorAction SilentlyContinue) -join ';'
        }
        $script:AdapterSeconds | Should -BeLessThan 25
        $script:ListenerReport | Should -Match 'served=2'
    }
}
