# Pester contract for Tier 1 file tools (schemas + executors). Headless only.
BeforeAll {
    . (Join-Path $PSScriptRoot '..' 'src' 'Slop.Tools.ps1')
}

Describe 'Tier 1 tool schemas' {
    It 'defines exactly the read-only tool catalog' {
        $tools = @(Get-SlopTier1ToolDefinitions)
        $names = @($tools | ForEach-Object { $_.function.name })
        $names | Should -Be @(
            'search_files', 'read_file', 'list_dir',
            'grep_text', 'read_file_range', 'list_tree',
            'get_time', 'system_info', 'battery_status', 'port_listeners', 'process_list',
            'memory_list', 'memory_read'
        )
        foreach ($t in $tools) {
            $t.function.description.Length | Should -BeLessThan 90
        }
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

Describe 'Text-emitted tool calls' {
    It 'parses the XML tool_call form and removes it from the text' {
        $raw = "Let me check.`n<tool_call>`n<function=memory_read>`n<parameter=name>`nstate.md`n</parameter>`n</function>`n</tool_call>"
        $r = ConvertFrom-SlopTextToolCalls -Text $raw
        @($r.ToolCalls).Count | Should -Be 1
        $r.ToolCalls[0].name | Should -Be 'memory_read'
        ($r.ToolCalls[0].arguments | ConvertFrom-Json).name | Should -Be 'state.md'
        $r.Text | Should -Not -Match '<tool_call>'
        $r.Text | Should -Match 'Let me check'
    }
    It 'parses the JSON tool_call form' {
        $raw = '<tool_call>{"name":"get_time","arguments":{}}</tool_call>'
        $r = ConvertFrom-SlopTextToolCalls -Text $raw
        @($r.ToolCalls).Count | Should -Be 1
        $r.ToolCalls[0].name | Should -Be 'get_time'
        $r.Text | Should -Be ''
    }
    It 'leaves ordinary text alone' {
        $r = ConvertFrom-SlopTextToolCalls -Text 'Just a normal answer.'
        @($r.ToolCalls).Count | Should -Be 0
        $r.Text | Should -Be 'Just a normal answer.'
    }
    It 'runs a text-emitted tool in the loop so the markup never becomes the answer' {
        $script:fakeCalls = 0
        $requestFn = {
            param($msgs, $tools)
            $script:fakeCalls++
            if ($script:fakeCalls -eq 1) {
                return @{ Content = "Let me check the time.`n<tool_call>`n<function=get_time>`n</function>`n</tool_call>"; ToolCalls = @() }
            }
            return @{ Content = 'It is noon.'; ToolCalls = @() }
        }
        $offered = @(@{ type='function'; function=@{ name='get_time'; description='Get time'; parameters=@{ type='object'; properties=@{}; required=@() } } })
        $loop = Invoke-SlopToolLoop -Messages @(@{ role='user'; content='what time is it' }) -Tools $offered -RequestFn $requestFn
        $loop.Ok | Should -BeTrue
        $loop.Executed | Should -Contain 'get_time'
        $loop.Text | Should -Not -Match '<tool_call>'
        $loop.Text | Should -Match 'noon'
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

Describe 'Tier 1 path policy' {
    BeforeAll {
        $script:UserHome = if ($env:USERPROFILE) { $env:USERPROFILE } else { $HOME }
        $script:AllowedRoot = Join-Path $env:TEMP ('slop-policy-' + [Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $script:AllowedRoot -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $script:AllowedRoot 'notes.txt') -Value 'hello'
    }
    AfterAll {
        if ($script:AllowedRoot -and (Test-Path -LiteralPath $script:AllowedRoot)) {
            Remove-Item -LiteralPath $script:AllowedRoot -Recurse -Force
        }
    }

    It 'allows ordinary files under the user profile and temp' {
        (Resolve-SlopToolPath -Path (Join-Path $script:AllowedRoot 'notes.txt')).Ok | Should -BeTrue
        (Resolve-SlopToolPath -Path (Join-Path $script:UserHome 'Documents')).Ok | Should -BeTrue
    }
    It 'denies credential stores by path, case-insensitively' {
        foreach ($p in @(
            (Join-Path $script:UserHome '.ssh\id_ed25519'),
            (Join-Path $script:UserHome '.AWS\credentials'),
            (Join-Path $script:UserHome '.config\gcloud\application_default_credentials.json'),
            (Join-Path $script:UserHome '.config\opencode\service.json'),
            (Join-Path $script:UserHome '.kube\config'),
            (Join-Path $script:UserHome '.docker\config.json'),
            (Join-Path $script:UserHome '.git-credentials'),
            (Join-Path $script:UserHome '.netrc')
        )) {
            (Resolve-SlopToolPath -Path $p).Ok | Should -BeFalse -Because $p
        }
    }
    It 'denies dotenv files but keeps the example' {
        (Resolve-SlopToolPath -Path (Join-Path $script:AllowedRoot '.env')).Ok | Should -BeFalse
        (Resolve-SlopToolPath -Path (Join-Path $script:AllowedRoot '.env.local')).Ok | Should -BeFalse
        (Resolve-SlopToolPath -Path (Join-Path $script:AllowedRoot '.env.example')).Ok | Should -BeTrue
    }
    It 'denies key material by file name' {
        (Resolve-SlopToolPath -Path (Join-Path $script:AllowedRoot 'id_rsa')).Ok | Should -BeFalse
        (Resolve-SlopToolPath -Path (Join-Path $script:AllowedRoot 'id_ed25519.pub')).Ok | Should -BeFalse
        (Resolve-SlopToolPath -Path (Join-Path $script:AllowedRoot 'server.pem')).Ok | Should -BeFalse
    }
    It 'rejects UNC and device paths' {
        (Resolve-SlopToolPath -Path '\\attacker\share\file.txt').Ok | Should -BeFalse
        (Resolve-SlopToolPath -Path '\\.\pipe\slop').Ok | Should -BeFalse
    }
    It 'the read_file tool refuses a denied path before touching it' {
        $out = Invoke-SlopFileTool -Name 'read_file' -Arguments @{ path = (Join-Path $script:UserHome '.ssh\id_ed25519') }
        $out | Should -Match 'not allowed'
    }
    It 'the search_files tool refuses a UNC root' {
        $out = Invoke-SlopFileTool -Name 'search_files' -Arguments @{ root = '\\attacker\share'; name_pattern = '*' }
        $out | Should -Match 'not allowed'
    }
}

Describe 'Tier 1 extended tools' {
    BeforeAll {
        $script:ExtRoot = Join-Path $env:TEMP ('slopext-' + [Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path (Join-Path $script:ExtRoot 'sub') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $script:ExtRoot 'alpha.txt') -Value "first line`nneedle here`nlast"
        Set-Content -LiteralPath (Join-Path $script:ExtRoot 'sub\beta.md') -Value 'beta needle'
        [IO.File]::WriteAllBytes((Join-Path $script:ExtRoot 'blob.bin'), ([byte[]](0,1,2,3)))
        Set-Content -LiteralPath (Join-Path $script:ExtRoot 'range.txt') -Value '0123456789'
        $script:MemoryRoot = Join-Path $env:TEMP ('slopmem-' + [Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path (Join-Path $script:MemoryRoot '.memory\topics') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $script:MemoryRoot '.memory\state.md') -Value 'state notes'
        Set-Content -LiteralPath (Join-Path $script:MemoryRoot '.memory\topics\foo.md') -Value 'topic notes'
    }
    AfterAll {
        if (Test-Path -LiteralPath $script:ExtRoot) { Remove-Item -LiteralPath $script:ExtRoot -Recurse -Force }
        if (Test-Path -LiteralPath $script:MemoryRoot) { Remove-Item -LiteralPath $script:MemoryRoot -Recurse -Force }
    }

    It 'grep_text finds literal text across files and skips binary' {
        $out = Invoke-SlopFileTool -Name 'grep_text' -Arguments @{ pattern = 'needle'; root = $script:ExtRoot } | ConvertFrom-Json
        @($out.matches).Count | Should -Be 2
        ($out.matches | ForEach-Object { $_.text }) -join '|' | Should -Match 'needle'
        ($out.matches | ForEach-Object { $_.path }) -join '|' | Should -Not -Match 'blob\.bin'
    }
    It 'grep_text requires a pattern and refuses a denied root' {
        (Invoke-SlopFileTool -Name 'grep_text' -Arguments @{ root = $script:ExtRoot }) | Should -Match 'pattern is required'
        (Invoke-SlopFileTool -Name 'grep_text' -Arguments @{ pattern = 'x'; root = (Join-Path $env:USERPROFILE '.ssh') }) | Should -Match 'not allowed'
    }
    It 'read_file_range returns an offset slice with a truncation flag' {
        $out = Invoke-SlopFileTool -Name 'read_file_range' -Arguments @{
            path = (Join-Path $script:ExtRoot 'range.txt'); offset = 3; max_chars = 4
        } | ConvertFrom-Json
        $out.content | Should -Be '3456'
        $out.offset | Should -Be 3
        $out.truncated | Should -BeTrue
    }
    It 'read_file_range refuses binary files and bad offsets' {
        (Invoke-SlopFileTool -Name 'read_file_range' -Arguments @{ path = (Join-Path $script:ExtRoot 'blob.bin') }) | Should -Match 'binary'
        (Invoke-SlopFileTool -Name 'read_file_range' -Arguments @{ path = (Join-Path $script:ExtRoot 'range.txt'); offset = -1 }) | Should -Match 'offset'
    }
    It 'list_tree shows depth levels' {
        $one = Invoke-SlopFileTool -Name 'list_tree' -Arguments @{ path = $script:ExtRoot; depth = 1 } | ConvertFrom-Json
        ($one.entries | ForEach-Object { $_.path }) | Should -Contain 'sub'
        ($one.entries | ForEach-Object { $_.path }) | Should -Not -Contain 'sub/beta.md'
        $two = Invoke-SlopFileTool -Name 'list_tree' -Arguments @{ path = $script:ExtRoot; depth = 2 } | ConvertFrom-Json
        ($two.entries | ForEach-Object { $_.path }) | Should -Contain 'sub/beta.md'
    }
    It 'get_time reports local, utc and timezone' {
        $out = Invoke-SlopFileTool -Name 'get_time' -Arguments @{} | ConvertFrom-Json
        $out.local | Should -Not -BeNullOrEmpty
        $out.utc | Should -Not -BeNullOrEmpty
        $out.timezone | Should -Not -BeNullOrEmpty
    }
    It 'system_info reports the platform' {
        $out = Invoke-SlopFileTool -Name 'system_info' -Arguments @{} | ConvertFrom-Json
        $out.os | Should -Not -BeNullOrEmpty
        $out.cpu_count | Should -BeGreaterOrEqual 1
    }
    It 'battery_status always returns parseable output' {
        $raw = Invoke-SlopFileTool -Name 'battery_status' -Arguments @{}
        { $raw | ConvertFrom-Json } | Should -Not -Throw
    }
    It 'port_listeners and process_list return bounded JSON' {
        $ports = Invoke-SlopFileTool -Name 'port_listeners' -Arguments @{} | ConvertFrom-Json
        $ports.PSObject.Properties.Name | Should -Contain 'listeners'
        $procs = Invoke-SlopFileTool -Name 'process_list' -Arguments @{} | ConvertFrom-Json
        $procs.total | Should -BeGreaterThan 0
        @($procs.processes).Count | Should -BeLessOrEqual 60
    }
    It 'memory tools stay inside the memory root' {
        $saved = $env:SLOP_TEST_INSTALL_ROOT
        $env:SLOP_TEST_INSTALL_ROOT = $script:MemoryRoot
        try {
            $list = Invoke-SlopFileTool -Name 'memory_list' -Arguments @{} | ConvertFrom-Json
            ($list.entries | ForEach-Object { $_.name }) -join '|' | Should -Match 'topics/foo\.md'
            $read = Invoke-SlopFileTool -Name 'memory_read' -Arguments @{ name = 'topics/foo.md' } | ConvertFrom-Json
            $read.content.Trim() | Should -Be 'topic notes'
            (Invoke-SlopFileTool -Name 'memory_read' -Arguments @{ name = '../config.json' }) | Should -Match 'invalid'
        } finally {
            if ($null -eq $saved) { Remove-Item Env:SLOP_TEST_INSTALL_ROOT -ErrorAction SilentlyContinue }
            else { $env:SLOP_TEST_INSTALL_ROOT = $saved }
        }
    }
}

Describe 'Tier 1 tool gating' {
    BeforeAll {
        $script:AllOff = @{
            workspaceFiles = $false; webAccess = $false; shellCommands = $false
            skillsPlugins = $false; subagentsTasks = $false; externalFolders = $false
            systemTools = $false
        }
    }
    It 'offers no tools when every switch is off' {
        @(Get-SlopTier1EnabledTools -Toggles $script:AllOff).Count | Should -Be 0
    }
    It 'offers the file tools when workspace files is on' {
        $t = @{} + $script:AllOff; $t.workspaceFiles = $true
        @(Get-SlopTier1EnabledTools -Toggles $t) | Should -Be @(
            'search_files', 'read_file', 'list_dir', 'grep_text', 'read_file_range', 'list_tree',
            'memory_list', 'memory_read'
        )
    }
    It 'treats external folders as a file-tool scope switch' {
        $t = @{} + $script:AllOff; $t.externalFolders = $true
        $names = @(Get-SlopTier1EnabledTools -Toggles $t)
        $names.Count | Should -Be 6
        $names | Should -Not -Contain 'memory_list'
    }
    It 'offers machine-status tools only from the system switch' {
        $t = @{} + $script:AllOff; $t.systemTools = $true
        $names = @(Get-SlopTier1EnabledTools -Toggles $t)
        $names | Should -Be @('get_time', 'system_info', 'battery_status', 'port_listeners', 'process_list')
    }
    It 'never offers web, shell, skill or subagent tools to the built-in brain' {
        $t = @{}
        foreach ($k in $script:AllOff.Keys) { $t[$k] = $true }
        Get-SlopTier1EnabledTools -Toggles $t | Should -Not -Contain 'webfetch'
        Get-SlopTier1EnabledTools -Toggles $t | Should -Not -Contain 'shell'
        Get-SlopTier1EnabledTools -Toggles $t | Should -Not -Contain 'subagent'
    }
    It 'confines paths to the workspace unless external folders are allowed' {
        $workspace = Join-Path $env:TEMP ('slop-ws-' + [Guid]::NewGuid().ToString('N'))
        $outside = Join-Path $env:TEMP ('slop-outside-' + [Guid]::NewGuid().ToString('N') + '.txt')
        try {
            New-Item -ItemType Directory -Path $workspace -Force | Out-Null
            $inside = Join-Path $workspace 'notes.txt'
            Set-Content -LiteralPath $inside -Value 'hello'
            Set-Content -LiteralPath $outside -Value 'hello'
            (Resolve-SlopToolPath -Path $inside -WorkspaceRoot $workspace).Ok | Should -BeTrue
            (Resolve-SlopToolPath -Path $outside -WorkspaceRoot $workspace).Ok | Should -BeFalse
            (Resolve-SlopToolPath -Path $outside -WorkspaceRoot $workspace -AllowExternal).Ok | Should -BeTrue
        } finally {
            if (Test-Path $workspace) { Remove-Item $workspace -Recurse -Force }
            if (Test-Path $outside) { Remove-Item $outside -Force }
        }
    }
    It 'refuses a tool call that was not offered to the model' {
        $tools = @(Get-SlopTier1ToolDefinitions | Where-Object { $_.function.name -eq 'search_files' })
        $calls = 0
        $requestFn = {
            param($Msgs, $ToolDefs)
            $script:Calls++
            if ($script:Calls -eq 1) {
                return @{ Content = ''; ToolCalls = @(@{ id = 'c1'; name = 'read_file'; arguments = '{"path":"x"}' }) }
            }
            return @{ Content = 'done'; ToolCalls = @() }
        }
        $script:Calls = 0
        $loop = Invoke-SlopToolLoop -Messages @() -Tools $tools -RequestFn $requestFn -MaxToolCalls 1
        $loop.Ok | Should -BeTrue
        $loop.Executed | Should -Not -Contain 'read_file'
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

    It 'retries once when a path question is answered without any tool call' {
        $script:passes = 0
        $rf = { param($Messages, $Tools)
            $script:passes++
            if ($script:passes -eq 1) { return @{ Content = 'The file says hello'; ToolCalls = @() } }
            if ($script:passes -eq 2) {
                $reminder = @($Messages | Where-Object { $_.role -eq 'user' -and [string]$_.content -match 'reminder' }).Count
                if ($reminder -lt 1) { throw 'no corrective reminder in the retry' }
                return @{ Content = ''; ToolCalls = @(@{ id = 'c1'; name = 'list_dir'
                    arguments = '{"path": "' + ($env:TEMP -replace '\\','\\') + '"}' }) }
            }
            return @{ Content = 'listed'; ToolCalls = @() }
        }
        $r = Invoke-SlopToolLoop -Messages @(@{ role = 'user'; content = 'what files are in my Downloads folder?' }) `
            -Tools @(Get-SlopTier1ToolDefinitions) -RequestFn $rf
        $r.Text | Should -Be 'listed'
        $script:passes | Should -Be 3
    }

    It 'retries at most once, then accepts the answer' {
        $script:passes = 0
        $rf = { param($Messages, $Tools) $script:passes++; @{ Content = 'no tools for you'; ToolCalls = @() } }
        $r = Invoke-SlopToolLoop -Messages @(@{ role = 'user'; content = 'read C:\temp\x.txt' }) `
            -Tools @(Get-SlopTier1ToolDefinitions) -RequestFn $rf
        $r.Text | Should -Be 'no tools for you'
        $script:passes | Should -Be 2
    }

    It 'retries once when a reply quotes file contents without any tool call' {
        $script:passes = 0
        $rf = { param($Messages, $Tools)
            $script:passes++
            if ($script:passes -eq 1) { return @{ Content = 'The first line of C:\temp\x.txt is hello world'; ToolCalls = @() } }
            $reminder = @($Messages | Where-Object { $_.role -eq 'user' -and [string]$_.content -match 'reminder' }).Count
            if ($reminder -lt 1) { throw 'no corrective reminder in the retry' }
            return @{ Content = 'I did not actually look at the file.'; ToolCalls = @() }
        }
        $r = Invoke-SlopToolLoop -Messages @(@{ role = 'user'; content = 'summarize the notes' }) `
            -Tools @(Get-SlopTier1ToolDefinitions) -RequestFn $rf
        $r.Text | Should -Be 'I did not actually look at the file.'
        $script:passes | Should -Be 2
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
    It 'routes human phrases to a direct call before the tool loop' {
        $script:adapter | Should -Match 'Get-SlopPhraseToolCall'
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
    It 'gives every tier 1 tool its own hardwired status phrase' {
        $shell = Get-Content -LiteralPath (Join-Path $PSScriptRoot '..' 'src' 'Slop.ps1') -Raw
        foreach ($t in @(Get-SlopTier1ToolDefinitions)) {
            $name = [string]$t.function.name
            $shell | Should -Match ([regex]::Escape("'$name' {")) -Because "$name must not fall back to the generic cue"
        }
    }
}

Describe 'Phrase-driven tool calls' {
    It 'maps machine questions to their exact tool' {
        (Get-SlopPhraseToolCall 'what time is it?').Tool | Should -Be 'get_time'
        (Get-SlopPhraseToolCall 'check the battery').Tool | Should -Be 'battery_status'
        (Get-SlopPhraseToolCall 'what is running?').Tool | Should -Be 'process_list'
        (Get-SlopPhraseToolCall 'open ports').Tool | Should -Be 'port_listeners'
        (Get-SlopPhraseToolCall 'system info').Tool | Should -Be 'system_info'
        (Get-SlopPhraseToolCall 'what do you remember').Tool | Should -Be 'memory_list'
    }
    It 'extracts path arguments for file phrases' {
        $find = Get-SlopPhraseToolCall 'where is report.pdf in D:\Docs'
        $find.Tool | Should -Be 'search_files'
        $parsed = $find.Arguments | ConvertFrom-Json
        $parsed.root | Should -Be 'D:\Docs'
        $parsed.name_pattern | Should -Be 'report.pdf'
        $read = Get-SlopPhraseToolCall 'read C:\notes.txt'
        $read.Tool | Should -Be 'read_file'
        ($read.Arguments | ConvertFrom-Json).path | Should -Be 'C:\notes.txt'
        $grep = Get-SlopPhraseToolCall 'search TODO in C:\code'
        $grep.Tool | Should -Be 'grep_text'
        ($grep.Arguments | ConvertFrom-Json).pattern | Should -Be 'TODO'
        (Get-SlopPhraseToolCall 'list D:\Photos').Tool | Should -Be 'list_dir'
        (Get-SlopPhraseToolCall 'memory file topics/foo.md').Tool | Should -Be 'memory_read'
    }
    It 'prefers the file phrase when a path is present' {
        (Get-SlopPhraseToolCall 'find battery.txt in D:\temp').Tool | Should -Be 'search_files'
    }
    It 'tolerates polite lead-ins before the phrase' {
        (Get-SlopPhraseToolCall 'hey sloppy, could you find report.pdf in D:\Docs').Tool | Should -Be 'search_files'
        (Get-SlopPhraseToolCall 'please check the battery').Tool | Should -Be 'battery_status'
    }
    It 'does not read a folder just because a path appears' {
        Get-SlopPhraseToolCall 'show me the files in D:\Photos' | Should -BeNullOrEmpty
    }
    It 'accepts a drive root and a quoted path with spaces' {
        (Get-SlopPhraseToolCall 'list D:\').Tool | Should -Be 'list_dir'
        $read = Get-SlopPhraseToolCall 'read "D:\my notes.txt"'
        $read.Tool | Should -Be 'read_file'
        ($read.Arguments | ConvertFrom-Json).path | Should -Be 'D:\my notes.txt'
    }
    It 'never routes to a tool the request did not offer' {
        Get-SlopPhraseToolCall 'what time is it' -AvailableTools @('read_file') | Should -BeNullOrEmpty
        (Get-SlopPhraseToolCall 'what time is it' -AvailableTools @('get_time')).Tool | Should -Be 'get_time'
    }
    It 'leaves ordinary conversation to the model' {
        Get-SlopPhraseToolCall 'tell me a joke about robots' | Should -BeNullOrEmpty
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

Describe 'grep_text file cap honesty' {
    BeforeAll {
        $root = Join-Path $env:TEMP ('slopgrep-' + [Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $root -Force | Out-Null
        foreach ($n in 1..3) { Set-Content -LiteralPath (Join-Path $root ("file$n.txt")) -Value 'no match here' }
        $script:GrepRoot = $root
    }
    AfterAll {
        if ($script:GrepRoot -and (Test-Path -LiteralPath $script:GrepRoot)) {
            Remove-Item -LiteralPath $script:GrepRoot -Recurse -Force
        }
    }
    It 'flags truncation when the file list hits the GrepFiles cap' {
        $caps = Get-SlopTier1ToolCaps
        $caps.GrepFiles = 2
        $out = Search-SlopText -Arguments @{ pattern = 'needle'; root = $script:GrepRoot } `
            -Caps $caps -Policy @{ WorkspaceRoot = $script:GrepRoot } | ConvertFrom-Json
        $out.files_scanned | Should -Be 2
        $out.truncated | Should -BeTrue
    }
    It 'does not flag truncation when every file fits under the cap' {
        $caps = Get-SlopTier1ToolCaps
        $caps.GrepFiles = 3
        $out = Search-SlopText -Arguments @{ pattern = 'needle'; root = $script:GrepRoot } `
            -Caps $caps -Policy @{ WorkspaceRoot = $script:GrepRoot } | ConvertFrom-Json
        $out.files_scanned | Should -Be 3
        $out.truncated | Should -BeFalse
    }
}
