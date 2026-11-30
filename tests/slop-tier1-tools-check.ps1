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
