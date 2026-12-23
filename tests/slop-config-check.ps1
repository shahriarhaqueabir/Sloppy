#requires -Version 7.6
Describe 'Slop.Config' {
    BeforeAll {
        . (Join-Path $PSScriptRoot '../src/Slop.Config.ps1')
    }

    BeforeEach {
        $script:TestRoot = Join-Path ([IO.Path]::GetTempPath()) ('slop-config-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $script:TestRoot -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $script:TestRoot 'data') -Force | Out-Null
        $script:ConfigPath = Join-Path $script:TestRoot 'data\config.json'
        $script:PersonaPath = Join-Path $script:TestRoot 'data\persona.md'
    }

    AfterEach {
        if (Test-Path -LiteralPath $script:TestRoot) {
            Remove-Item -LiteralPath $script:TestRoot -Recurse -Force
        }
    }

    It 'honours the disposable install-root override without touching LOCALAPPDATA' {
        $previous = $env:SLOP_TEST_INSTALL_ROOT
        try {
            $env:SLOP_TEST_INSTALL_ROOT = $script:TestRoot
            Get-SlopAppRoot | Should -Be ([IO.Path]::GetFullPath($script:TestRoot))
            Get-SlopUserDataPath | Should -Be (Join-Path $script:TestRoot 'data')
            Get-SlopConfigPath | Should -Be $script:ConfigPath
            Get-SlopPersonaPath | Should -Be $script:PersonaPath
        } finally {
            if ($null -eq $previous) { Remove-Item Env:SLOP_TEST_INSTALL_ROOT -ErrorAction SilentlyContinue }
            else { $env:SLOP_TEST_INSTALL_ROOT = $previous }
        }
    }

    It 'default config passes validation' {
        $result = Test-SlopConfig -Config (New-SlopDefaultConfig)
        $result.Ok | Should -BeTrue
        @($result.Errors).Count | Should -Be 0
    }

    It 'owns the overlay validator and its cap' {
        (Test-SlopAgentOverlay -Text ('x' * 1200)).Ok | Should -BeTrue
        (Test-SlopAgentOverlay -Text ('x' * 1201)).Errors |
            Should -Contain 'persona overlay must be at most 1200 characters'
        (Test-SlopAgentOverlay -Text "a`0b").Ok | Should -BeFalse
    }

    It 'defaults autostart off' {
        (New-SlopDefaultConfig).autostart | Should -BeFalse
    }

    It 'defaults local bundled context and readiness for Gemma-4-E2B' {
        $cfg = New-SlopDefaultConfig
        $cfg.localModelName | Should -Be 'Gemma-4-E2B Q4_0'
        $cfg.localModelFile | Should -Match 'gemma-4-E2B_q4_0-it\.gguf$'
        $cfg.localContextSize | Should -Be 16384
    }

    It 'carries no vision or projector hook in config' {
        $cfg = New-SlopDefaultConfig
        $cfg.ContainsKey('localVisionReady') | Should -BeFalse
        $cfg.ContainsKey('localMmprojFile') | Should -BeFalse
    }

    It 'accepts allowed localContextSize values and normalizes invalid ones' {
        foreach ($size in 8192,16384,32768) {
            $cfg = New-SlopDefaultConfig
            $cfg.localContextSize = $size
            (Test-SlopConfig -Config $cfg).Ok | Should -BeTrue
        }
        $bad = New-SlopDefaultConfig
        $bad.localContextSize = 12345
        (Test-SlopConfig -Config $bad).Ok | Should -BeFalse

        [IO.File]::WriteAllText($script:ConfigPath, '{"name":"Pea","localContextSize":12345}', [Text.UTF8Encoding]::new($false))
        $r = Read-SlopConfig -ConfigPath $script:ConfigPath
        $r.Ok | Should -BeTrue
        $r.Config.localContextSize | Should -Be 8192
    }

    It 'defaults chat transparency off and validates its range' {
        (New-SlopDefaultConfig).chatTransparency | Should -Be 0.0
        $cfg = New-SlopDefaultConfig
        $cfg.chatTransparency = 0.3
        (Test-SlopConfig -Config $cfg).Ok | Should -BeTrue
        foreach ($badValue in @(-0.1, 0.9, 'lots')) {
            $bad = New-SlopDefaultConfig
            $bad.chatTransparency = $badValue
            (Test-SlopConfig -Config $bad).Ok | Should -BeFalse
        }
    }

    It 'repairs a malformed chat transparency to off when reading' {
        [IO.File]::WriteAllText($script:ConfigPath, '{"chatTransparency":9.5}', [Text.UTF8Encoding]::new($false))
        $r = Read-SlopConfig -ConfigPath $script:ConfigPath
        $r.Ok | Should -BeTrue
        $r.Config.chatTransparency | Should -Be 0.0
        [IO.File]::WriteAllText($script:ConfigPath, '{"chatTransparency":0.25}', [Text.UTF8Encoding]::new($false))
        $r2 = Read-SlopConfig -ConfigPath $script:ConfigPath
        $r2.Config.chatTransparency | Should -Be 0.25
    }

    It 'returns twelve identity colors, none of which is a semantic signal hex' {
        $colors = Get-SlopIdentityColors
        @($colors.Keys).Count | Should -Be 12
        $signals = @('#3B82F6', '#F59E0B', '#22C55E', '#EF4444')
        foreach ($hex in $colors.Values) { $signals | Should -Not -Contain $hex }
        Get-SlopIdentityColor ocean | Should -Be '#6366F1'
        Get-SlopIdentityColor mint | Should -Be '#6EE7B7'
        { Get-SlopIdentityColor 'not-a-swatch' } | Should -Throw
    }

    It 'lists both built-in and opt-in brains' {
        $brains = Get-SlopBrains
        $brains | Should -Contain 'builtin'
        $brains | Should -Contain 'custom'
        $brains | Should -Contain 'opencode'
    }

    It 'rejects invalid scalar and enum values' {
        $base = New-SlopDefaultConfig
        $cases = @(
            @{ key='color'; value='not-a-swatch' }
            @{ key='personality'; value='Not A Slug!' }
            @{ key='brain'; value='telepathy' }
            @{ key='name'; value=('x' * 41) }
            @{ key='autostart'; value='yes' }
            @{ key='providerLocality'; value='somewhere' }
            @{ key='capabilityProfile'; value='root' }
            @{ key='agent'; value='not-a-table' }
        )
        foreach ($case in $cases) {
            $cfg = @{} + $base
            $cfg[$case.key] = $case.value
            (Test-SlopConfig -Config $cfg).Ok | Should -BeFalse
        }
    }

    It 'accepts a user persona id and never resets the config over an unknown one' {
        $cfg = New-SlopDefaultConfig
        $cfg.personality = 'my-sidekick'
        (Test-SlopConfig -Config $cfg).Ok | Should -BeTrue
        $dir = Join-Path ([IO.Path]::GetTempPath()) ('slopcfg-' + [Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        try {
            $cfgPath = Join-Path $dir 'config.json'
            $cfg | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $cfgPath -Encoding utf8
            $r = Read-SlopConfig -ConfigPath $cfgPath
            $r.Ok | Should -BeTrue
            $r.Config.personality | Should -Be 'my-sidekick'
            $r.Config.name | Should -Be $cfg.name
        } finally { Remove-Item -LiteralPath $dir -Recurse -Force }
    }

    It 'accepts an OpenCode route config' {
        $cfg = New-SlopDefaultConfig
        $cfg.brain = 'opencode'
        $cfg.providerLocality = 'local'
        $cfg.provider = 'Ollama'
        $cfg.model = 'qwen3:8b'
        $cfg.capabilityProfile = 'companion'
        (Test-SlopConfig -Config $cfg).Ok | Should -BeTrue
    }

    It 'accepts a loopback openCodeBaseUrl and rejects non-loopback or credentialed values' {
        $cfg = New-SlopDefaultConfig
        $cfg.openCodeBaseUrl = 'http://127.0.0.1:28894'
        (Test-SlopConfig -Config $cfg).Ok | Should -BeTrue

        foreach ($bad in @('https://example.com', 'http://localhost:28894?x=1', 'http://user:pass@127.0.0.1:28894', 'http://127.0.0.1:28894#frag')) {
            $badCfg = New-SlopDefaultConfig
            $badCfg.openCodeBaseUrl = $bad
            $result = Test-SlopConfig -Config $badCfg
            $result.Ok | Should -BeFalse
            $result.Errors | Should -Contain 'openCodeBaseUrl must be a loopback http URL without embedded credentials or query data'
        }
    }

    It 'rejects a non-local endpointUrl only for the custom brain' {
        $cfg = New-SlopDefaultConfig
        $cfg.brain = 'custom'
        $cfg.endpointUrl = 'https://example.invalid/v1'
        (Test-SlopConfig -Config $cfg).Ok | Should -BeFalse
        $cfg2 = New-SlopDefaultConfig
        $cfg2.brain = 'opencode'
        $cfg2.endpointUrl = ''
        (Test-SlopConfig -Config $cfg2).Ok | Should -BeTrue
    }

    It 'reports a nonexistent config as absent with defaults' {
        $r = Read-SlopConfig -ConfigPath $script:ConfigPath
        $r.Ok | Should -BeTrue
        $r.Exists | Should -BeFalse
        $r.Config.name | Should -Be 'Sloppy'
        $r.Reason | Should -BeNullOrEmpty
    }

    It 'ignores unknown keys and fills missing known keys from defaults' {
        [IO.File]::WriteAllText($script:ConfigPath, '{"name":"Pea","futureKey":123}', [Text.UTF8Encoding]::new($false))
        $r = Read-SlopConfig -ConfigPath $script:ConfigPath
        $r.Ok | Should -BeTrue
        $r.Config.name | Should -Be 'Pea'
        $r.Config.color | Should -Be 'ocean'
        $r.Config.brain | Should -Be 'builtin'
        $r.Config.PSObject.Properties.Name | Should -Not -Contain 'futureKey'
    }

    It 'migrates version 0 and version 1 configs to version 3 in memory' {
        foreach ($version in 0, 1) {
            [IO.File]::WriteAllText($script:ConfigPath, ('{{"version":{0},"name":"Pea"}}' -f $version), [Text.UTF8Encoding]::new($false))
            $r = Read-SlopConfig -ConfigPath $script:ConfigPath
            $r.Ok | Should -BeTrue
            $r.Config.version | Should -Be 3
            $r.Config.name | Should -Be 'Pea'
        }
    }

    It 'fails closed on malformed JSON with a plain-language reason' {
        [IO.File]::WriteAllText($script:ConfigPath, '{ not json', [Text.UTF8Encoding]::new($false))
        $r = Read-SlopConfig -ConfigPath $script:ConfigPath
        $r.Ok | Should -BeFalse
        $r.Exists | Should -BeTrue
        $r.Reason | Should -Match 'not valid JSON'
        $r.Config.name | Should -Be 'Sloppy'
    }

    It 'keeps one backup whose content is the first config' {
        $first = New-SlopDefaultConfig
        $first.name = 'First'
        Write-SlopConfig -Config $first -ConfigPath $script:ConfigPath
        $second = New-SlopDefaultConfig
        $second.name = 'Second'
        Write-SlopConfig -Config $second -ConfigPath $script:ConfigPath
        Test-Path -LiteralPath "$script:ConfigPath.bak" | Should -BeTrue
        $bak = Get-Content -LiteralPath "$script:ConfigPath.bak" -Raw | ConvertFrom-Json
        $bak.name | Should -Be 'First'
    }

    It 'refuses to write an invalid config and creates no file' {
        $cfg = New-SlopDefaultConfig
        $cfg.brain = 'not-a-brain'
        { Write-SlopConfig -Config $cfg -ConfigPath $script:ConfigPath } | Should -Throw
        Test-Path -LiteralPath $script:ConfigPath | Should -BeFalse
    }

    It 'quotes and escapes an autostart executable path' {
        $plain = Get-SlopAutostartValue 'C:\Program Files\Sloppy\launch.exe'
        $plain | Should -Be '"C:\Program Files\Sloppy\launch.exe"'
        $tricky = Get-SlopAutostartValue 'C:\Odd"Name\launch.exe'
        $tricky | Should -Match '\\"'
    }

    It 'round-trips Unicode persona text through UTF-8 without BOM' {
        $text = "line one`nline two — café ☕ `n"
        Write-SlopPersona -Text $text -PersonaPath $script:PersonaPath
        Read-SlopPersona -PersonaPath $script:PersonaPath | Should -Be $text
        $bytes = [IO.File]::ReadAllBytes($script:PersonaPath)
        $bytes[0] | Should -Not -Be 0xEF
    }

    It 'defaults voice off with pinned Whisper relative paths' {
        $cfg = New-SlopDefaultConfig
        $cfg.version | Should -Be 3
        $cfg.voiceEnabled | Should -BeFalse
        $cfg.whisperRuntimeFile | Should -Be 'runtime\whisper\whisper-cli.exe'
        $cfg.whisperModelFile | Should -Be 'runtime\whisper\models\ggml-small.bin'
        $cfg.whisperLanguage | Should -Be 'auto'
        $cfg.voiceMaxSeconds | Should -Be 30
        (Test-SlopConfig -Config $cfg).Ok | Should -BeTrue
    }

    It 'normalizes malformed voice values to safe defaults and preserves valid ones' {
        [IO.File]::WriteAllText($script:ConfigPath, '{"version":2,"voiceEnabled":true,"whisperLanguage":"EN","whisperModelFile":"","voiceMaxSeconds":2}', [Text.UTF8Encoding]::new($false))
        $r = Read-SlopConfig -ConfigPath $script:ConfigPath
        $r.Ok | Should -BeTrue
        $r.Config.voiceEnabled | Should -BeTrue
        $r.Config.whisperLanguage | Should -Be 'auto'
        $r.Config.whisperModelFile | Should -Be 'runtime\whisper\models\ggml-small.bin'
        $r.Config.voiceMaxSeconds | Should -Be 30

        [IO.File]::WriteAllText($script:ConfigPath, '{"version":2,"voiceEnabled":true,"voiceMaxSeconds":45}', [Text.UTF8Encoding]::new($false))
        $r2 = Read-SlopConfig -ConfigPath $script:ConfigPath
        $r2.Ok | Should -BeTrue
        $r2.Config.voiceMaxSeconds | Should -Be 45
    }

    It 'rejects out-of-range voice settings in Test-SlopConfig' {
        $badLanguage = New-SlopDefaultConfig
        $badLanguage.whisperLanguage = 'EN'
        ((Test-SlopConfig -Config $badLanguage).Errors -join '; ') | Should -Match 'whisperLanguage'

        $badSeconds = New-SlopDefaultConfig
        $badSeconds.voiceMaxSeconds = 9
        ((Test-SlopConfig -Config $badSeconds).Errors -join '; ') | Should -Match 'voiceMaxSeconds'

        $badBool = New-SlopDefaultConfig
        $badBool.voiceEnabled = 'yes'
        ((Test-SlopConfig -Config $badBool).Errors -join '; ') | Should -Match 'voiceEnabled'
    }

    It 'defaults speakReplies to false' {
        $cfg = New-SlopDefaultConfig
        $cfg.ContainsKey('speakReplies') | Should -BeTrue
        $cfg.speakReplies | Should -Be $false
    }

    It 'rejects a non-boolean speakReplies' {
        $badSpeak = New-SlopDefaultConfig
        $badSpeak.speakReplies = 'yes'
        ((Test-SlopConfig -Config $badSpeak).Errors -join '; ') | Should -Match 'speakReplies'
    }

    It 'defaults debugLogging off and rejects a non-boolean' {
        $cfg = New-SlopDefaultConfig
        $cfg.ContainsKey('debugLogging') | Should -BeTrue
        $cfg.debugLogging | Should -Be $false
        $bad = New-SlopDefaultConfig
        $bad.debugLogging = 'on'
        ((Test-SlopConfig -Config $bad).Errors -join '; ') | Should -Match 'debugLogging'
        [IO.File]::WriteAllText($script:ConfigPath, '{"debugLogging":"on"}', [Text.UTF8Encoding]::new($false))
        $r = Read-SlopConfig -ConfigPath $script:ConfigPath
        $r.Ok | Should -BeTrue
        $r.Config.debugLogging | Should -Be $false
    }

    It 'defaults speechRate to 0 and rejects out-of-range values' {
        $cfg = New-SlopDefaultConfig
        $cfg.speechRate | Should -Be 0
        $bad = New-SlopDefaultConfig
        $bad.speechRate = 11
        ((Test-SlopConfig -Config $bad).Errors -join '; ') | Should -Match 'speechRate'
        [IO.File]::WriteAllText($script:ConfigPath, '{"speechRate":"fast"}', [Text.UTF8Encoding]::new($false))
        $r = Read-SlopConfig -ConfigPath $script:ConfigPath
        $r.Ok | Should -BeTrue
        $r.Config.speechRate | Should -Be 0
    }

    It 'normalizes a malformed speakReplies to the safe default' {
        [IO.File]::WriteAllText($script:ConfigPath, '{"speakReplies":"yes"}', [Text.UTF8Encoding]::new($false))
        $r = Read-SlopConfig -ConfigPath $script:ConfigPath
        $r.Ok | Should -BeTrue
        $r.Config.speakReplies | Should -Be $false
    }

    It 'defaults speechVoice to the system voice and rejects a non-string' {
        $cfg = New-SlopDefaultConfig
        $cfg.ContainsKey('speechVoice') | Should -BeTrue
        $cfg.speechVoice | Should -Be ''

        $bad = New-SlopDefaultConfig
        $bad.speechVoice = 42
        ((Test-SlopConfig -Config $bad).Errors -join '; ') | Should -Match 'speechVoice'

        [IO.File]::WriteAllText($script:ConfigPath, '{"speechVoice":42}', [Text.UTF8Encoding]::new($false))
        $r = Read-SlopConfig -ConfigPath $script:ConfigPath
        $r.Ok | Should -BeTrue
        $r.Config.speechVoice | Should -Be ''
    }

    It 'Set-SlopConfigIdentity changes identity fields without mutating the input or writing a file' {
        $cfg = New-SlopDefaultConfig
        $r = Set-SlopConfigIdentity -Config $cfg -Name 'Mochi' -Color 'plum' -Personality 'playful'
        $r.Ok | Should -BeTrue
        @($r.Errors).Count | Should -Be 0
        $r.Config.name | Should -Be 'Mochi'
        $r.Config.color | Should -Be 'plum'
        $r.Config.personality | Should -Be 'playful'
        $cfg.name | Should -Be 'Sloppy'
        Test-Path -LiteralPath $script:ConfigPath | Should -BeFalse
    }

    It 'Set-SlopConfigIdentity rejects an invalid swatch' {
        $r = Set-SlopConfigIdentity -Config (New-SlopDefaultConfig) -Name 'Mochi' -Color 'neon' -Personality 'calm'
        $r.Ok | Should -BeFalse
        ($r.Errors -join '; ') | Should -Match 'color'
    }

    It 'Set-SlopConfigBrain makes a valid custom route and clears stale discovered agent metadata' {
        $cfg = New-SlopDefaultConfig
        $cfg.agent = @{ model = 'stale-discovered-model' }
        $r = Set-SlopConfigBrain -Config $cfg -Brain 'custom' -Provider 'ignored' `
            -ProviderLocality 'remote' -EndpointUrl 'http://127.0.0.1:18080/' `
            -Model 'local-model' -AgentId 'ignored' -CapabilityProfile 'power'
        $r.Ok | Should -BeTrue
        @($r.Errors).Count | Should -Be 0
        $r.Config.brain | Should -Be 'custom'
        $r.Config.endpointUrl | Should -Be 'http://127.0.0.1:18080'
        $r.Config.model | Should -Be 'local-model'
        $r.Config.modelName | Should -Be 'local-model'
        $r.Config.provider | Should -Be ''
        $r.Config.providerLocality | Should -Be ''
        @($r.Config.agent.Keys).Count | Should -Be 0
        (Test-SlopConfig -Config $r.Config).Ok | Should -BeTrue
    }

    It 'Set-SlopConfigBrain rejects a non-loopback custom endpoint' {
        $r = Set-SlopConfigBrain -Config (New-SlopDefaultConfig) -Brain 'custom' -Provider '' `
            -ProviderLocality '' -EndpointUrl 'https://example.invalid/v1' `
            -Model 'local-model' -AgentId '' -CapabilityProfile 'companion'
        $r.Ok | Should -BeFalse
        ($r.Errors -join '; ') | Should -Match 'endpointUrl'
    }

    It 'Set-SlopConfigBrain requires a model for OpenCode and defaults the agent id' {
        $missing = Set-SlopConfigBrain -Config (New-SlopDefaultConfig) -Brain 'opencode' -Provider 'Probe' `
            -ProviderLocality 'local' -EndpointUrl '' -Model '' `
            -AgentId '' -CapabilityProfile 'companion'
        $missing.Ok | Should -BeFalse
        ($missing.Errors -join '; ') | Should -Match 'opencode model is required'

        $valid = Set-SlopConfigBrain -Config (New-SlopDefaultConfig) -Brain 'opencode' -Provider 'Probe' `
            -ProviderLocality 'local' -EndpointUrl '' -Model 'probe-model' `
            -AgentId '' -CapabilityProfile 'companion'
        $valid.Ok | Should -BeTrue
        $valid.Config.agentId | Should -Be 'sloppy'
        $valid.Config.model | Should -Be 'probe-model'
        @($valid.Config.agent.Keys).Count | Should -Be 0
    }

    It 'Set-SlopConfigBrain clears route fields for builtin and rejects unknown brains' {
        $configured = New-SlopDefaultConfig
        $configured.provider = 'Probe'
        $configured.providerLocality = 'remote'
        $configured.endpointUrl = 'http://127.0.0.1:1234'
        $configured.model = 'probe-model'
        $configured.modelName = 'probe-model'
        $r = Set-SlopConfigBrain -Config $configured -Brain 'builtin' -Provider '' `
            -ProviderLocality '' -EndpointUrl '' -Model '' `
            -AgentId '' -CapabilityProfile 'companion'
        $r.Ok | Should -BeTrue
        $r.Config.provider | Should -Be ''
        $r.Config.providerLocality | Should -Be ''
        $r.Config.endpointUrl | Should -Be ''
        $r.Config.model | Should -Be ''
        $r.Config.modelName | Should -Be ''

        $bad = Set-SlopConfigBrain -Config (New-SlopDefaultConfig) -Brain 'telepathy' -Provider '' `
            -ProviderLocality '' -EndpointUrl '' -Model '' `
            -AgentId '' -CapabilityProfile 'companion'
        $bad.Ok | Should -BeFalse
        ($bad.Errors -join '; ') | Should -Match 'brain'
    }

    It 'backs up existing persona text before overwriting it' {
        Write-SlopPersona -Text 'first persona' -PersonaPath $script:PersonaPath
        Write-SlopPersona -Text 'second persona' -PersonaPath $script:PersonaPath
        Get-Content -LiteralPath "$script:PersonaPath.bak" -Raw | Should -Be 'first persona'
        Get-Content -LiteralPath $script:PersonaPath -Raw | Should -Be 'second persona'
        $bytes = [IO.File]::ReadAllBytes($script:PersonaPath)
        $bytes[0] | Should -Not -Be 0xEF
    }

    It 'does not fall back to LOCALAPPDATA in production code' {
        $src = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Config.ps1') -Raw
        $src | Should -Not -Match 'Join-Path \$env:LOCALAPPDATA ''Sloppy'''
        $src | Should -Not -Match 'SLOP_TEST_APPDATA'
    }

    It 'has no free or paid tier field in the default config' {
        $cfg = New-SlopDefaultConfig
        $cfg.version | Should -Be 3
        $cfg.ContainsKey('providerTier') | Should -BeFalse
        $cfg.brain | Should -Be 'builtin'
        $cfg.model | Should -Be 'big-pickle'
    }

    It 'maps tier 1 and tier 2 to different model option sets' {
        @(Get-SlopBrainModelOptions -Brain 'builtin') | Should -Be @('Gemma-4-E2B Q4_0')
        @(Get-SlopBrainModelOptions -Brain 'opencode') | Should -Be @(
            'opencode/big-pickle', 'opencode/glm-5.3-flash', 'opencode-go/deepseek-v4.1-flash')
        @(Get-SlopBrainModelOptions -Brain 'custom') | Should -Be @()
        Resolve-SlopTier -Brain 'builtin' | Should -Be 1
        Resolve-SlopTier -Brain 'opencode' | Should -Be 2
        Resolve-SlopTier -Brain 'custom' | Should -Be 0
    }

    It 'migrates a v2 config with providerTier to v3 without rejecting it' {
        $path = Join-Path $script:TestRoot 'v2-config.json'
        $v2 = New-SlopDefaultConfig
        $v2.version = 2
        $v2.providerTier = 'paid'
        $v2 | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $path -Encoding utf8
        $result = Read-SlopConfig -ConfigPath $path
        $result.Ok | Should -BeTrue
        $result.Config.version | Should -Be 3
        $result.Config.ContainsKey('providerTier') | Should -BeFalse
        $result.Config.providerLocality | Should -Be 'remote'
    }

    It 'defaults capability toggles to all off' {
        $cfg = New-SlopDefaultConfig
        $cfg.ContainsKey('capabilityToggles') | Should -BeTrue
        @($cfg.capabilityToggles.Keys).Count | Should -Be 7
        foreach ($v in $cfg.capabilityToggles.Values) { $v | Should -BeFalse }
        (Test-SlopConfig -Config $cfg).Ok | Should -BeTrue
    }

    It 'repairs a v3 config missing capability toggles on read' {
        $cfg = New-SlopDefaultConfig
        $cfg.Remove('capabilityToggles')
        $cfg | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $script:ConfigPath -Encoding utf8
        $result = Read-SlopConfig -ConfigPath $script:ConfigPath
        $result.Ok | Should -BeTrue
        $result.Config.version | Should -Be 3
        @($result.Config.capabilityToggles.Keys).Count | Should -Be 7
        foreach ($v in $result.Config.capabilityToggles.Values) { $v | Should -BeFalse }
    }

    It 'normalizes a stored capabilityToggles object to booleans on read' {
        $cfg = New-SlopDefaultConfig
        $cfg.capabilityToggles.webAccess = $true
        $cfg | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $script:ConfigPath -Encoding utf8
        $result = Read-SlopConfig -ConfigPath $script:ConfigPath
        $result.Ok | Should -BeTrue
        $result.Config.capabilityToggles | Should -BeOfType [hashtable]
        $result.Config.capabilityToggles.webAccess | Should -BeTrue
        $result.Config.capabilityToggles.shellCommands | Should -BeFalse
    }

    It 'rejects unknown and non-boolean capability toggles in Test-SlopConfig' {
        $bad = New-SlopDefaultConfig
        $bad.capabilityToggles.bogus = $true
        (Test-SlopConfig -Config $bad).Ok | Should -BeFalse
        $bad2 = New-SlopDefaultConfig
        $bad2.capabilityToggles.webAccess = 'yes'
        (Test-SlopConfig -Config $bad2).Ok | Should -BeFalse
    }

    It 'exposes exactly two UI tiers with verified defaults' {
        $tiers = @(Get-SlopTierCatalog)
        $tiers.Count | Should -Be 2
        $tiers[0].Id | Should -Be 'tier-1'
        $tiers[0].Label | Should -Match 'Local LLM'
        $tiers[0].Brain | Should -Be 'builtin'
        $tiers[0].DefaultModel | Should -Be 'Gemma-4-E2B Q4_0'
        $tiers[1].Id | Should -Be 'tier-2'
        $tiers[1].Label | Should -Match 'OpenCode'
        $tiers[1].Brain | Should -Be 'opencode'
        $tiers[1].DefaultModel | Should -Be 'big-pickle'
    }

    It 'resolves a config to a UI tier and keeps the numeric wrapper' {
        Resolve-SlopTierFromConfig @{ brain = 'builtin' } | Should -Be 'tier-1'
        Resolve-SlopTierFromConfig @{ brain = 'opencode' } | Should -Be 'tier-2'
        Resolve-SlopTierFromConfig @{ brain = 'custom' } | Should -Be ''
        Resolve-SlopTierFromConfig @{ brain = 'unknown' } | Should -Be ''
        Resolve-SlopTierFromConfig $null | Should -Be ''
        Get-SlopTierDefaultModel -TierId 'tier-1' | Should -Be 'Gemma-4-E2B Q4_0'
        Get-SlopTierDefaultModel -TierId 'tier-2' | Should -Be 'big-pickle'
        Resolve-SlopTier -Brain 'builtin' | Should -Be 1
        Resolve-SlopTier -Brain 'opencode' | Should -Be 2
        Resolve-SlopTier -Brain 'custom' | Should -Be 0
    }

    It 'writes tier 1 through brain validation while preserving the bundled local file' {
        $cfg = New-SlopDefaultConfig
        $cfg.localModelFile = ''
        $result = Set-SlopTierConfig -Config $cfg -TierId 'tier-1' -Model 'ignored'
        $result.Ok | Should -BeTrue
        $result.Config.brain | Should -Be 'builtin'
        $result.Config.localModelName | Should -Be 'Gemma-4-E2B Q4_0'
        $result.Config.localModelFile | Should -Be 'runtime\models\gemma-4-E2B_q4_0-it.gguf'
        $result.Config.endpointUrl | Should -Be ''
        $result.Config.provider | Should -Be ''
    }

    It 'writes tier 2 through brain validation with a loopback base URL' {
        $result = Set-SlopTierConfig -Config (New-SlopDefaultConfig) -TierId 'tier-2' -Model 'big-pickle'
        $result.Ok | Should -BeTrue
        $result.Config.brain | Should -Be 'opencode'
        $result.Config.provider | Should -Be 'opencode'
        $result.Config.agentId | Should -Be 'sloppy'
        $result.Config.model | Should -Be 'big-pickle'
        $result.Config.openCodeBaseUrl | Should -Be 'http://127.0.0.1:28894'
        $result.Config.endpointUrl | Should -Be ''
    }

    It 'rejects invalid tier 2 input without mutating the source config' {
        $cfg = New-SlopDefaultConfig
        $badUrl = Set-SlopTierConfig -Config $cfg -TierId 'tier-2' -Model 'big-pickle' -BaseUrl 'http://example.test'
        $badUrl.Ok | Should -BeFalse
        $cfg.brain | Should -Be 'builtin'
        $badModel = Set-SlopTierConfig -Config $cfg -TierId 'tier-2' -Model ''
        $badModel.Ok | Should -BeFalse
        $cfg.model | Should -Be 'big-pickle'
    }

    It 'keeps the config source free of hardcoded user paths' {
        $src = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Config.ps1') -Raw
        $src | Should -Not -Match 'C:\\[A-Za-z0-9._-]+\\[A-Za-z0-9._-]+'
    }
}

Describe 'Tier 2 config drift guards' {
    BeforeAll {
        . (Join-Path $PSScriptRoot '../src/Slop.Config.ps1')
        . (Join-Path $PSScriptRoot '../src/Slop.CapabilityToggles.ps1')
        . (Join-Path $PSScriptRoot '../src/Slop.Personas.ps1')
    }
    It 'Read-SlopConfig coerces an empty tier-2 model to the tier default' {
        $dir = Join-Path ([IO.Path]::GetTempPath()) ('slopcfg-' + [Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        try {
            $cfgPath = Join-Path $dir 'config.json'
            $base = New-SlopDefaultConfig
            $base.brain = 'opencode'; $base.model = ''; $base.modelName = ''
            $base | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $cfgPath -Encoding utf8
            $r = Read-SlopConfig -ConfigPath $cfgPath
            $r.Ok | Should -BeTrue
            $r.Config.model | Should -Be 'big-pickle'
        } finally { Remove-Item -LiteralPath $dir -Recurse -Force }
    }

    It 'gives each personality its own voice paragraph' {
        $voices = @{}
        foreach ($p in Get-SlopPersonalities) {
            $v = Get-SlopPersonalityVoice -Personality $p
            $v | Should -Not -BeNullOrEmpty
            $voices[$p] = $v
        }
        @($voices.Values | Sort-Object -Unique).Count | Should -Be $voices.Count
        Get-SlopPersonalityVoice -Personality 'nope' | Should -Be (Get-SlopPersonalityVoice -Personality 'calm')
    }

    It 'splits legacy persona files into the user overlay' {
        $legacy = "You are Pip, a small kawaii digital companion who lives on this desktop.`n" +
                  "You live on the user's computer - no accounts, no cloud.`n" +
                  "Be honest about what you can and cannot do.`n`nAdditional instructions from the user:`n  Keep it short.  `n"
        Get-SlopUserPersonaText -Text $legacy | Should -Be 'Keep it short.'
        $generated = "You are Pip, a small kawaii digital companion who lives on this desktop.`nYou live on the user's computer - no accounts, no cloud.`nBe honest about what you can and cannot do.`n"
        Get-SlopUserPersonaText -Text $generated | Should -Be ''
        Get-SlopUserPersonaText -Text 'Always answer in metric units.' | Should -Be 'Always answer in metric units.'
        Get-SlopUserPersonaText -Text '' | Should -Be ''
    }

    It 'writes swallowed UI exceptions to a bounded diagnostic log' {
        $previous = $env:SLOP_TEST_INSTALL_ROOT
        try {
            $env:SLOP_TEST_INSTALL_ROOT = $script:TestRoot
            Update-SlopDiagnosticLog -Message "boom`r`nsecond line"
            $log = Join-Path $script:TestRoot 'data\error.log'
            Test-Path -LiteralPath $log | Should -BeTrue
            $text = Get-Content -LiteralPath $log -Raw
            $text | Should -Match '\[error\] boom \| second line'
            # Rotation: an oversized log is moved aside instead of growing forever.
            Set-Content -LiteralPath $log -Value ('x' * 600000) -Encoding utf8
            Update-SlopDiagnosticLog -Message 'after rotation'
            Test-Path -LiteralPath "$log.old" | Should -BeTrue
            (Get-Content -LiteralPath $log -Raw) | Should -Match 'after rotation'
        } finally {
            if ($null -eq $previous) { Remove-Item Env:SLOP_TEST_INSTALL_ROOT -ErrorAction SilentlyContinue }
            else { $env:SLOP_TEST_INSTALL_ROOT = $previous }
        }
    }
}

Describe 'Slop version and update check' {
    BeforeAll {
        . (Join-Path $PSScriptRoot '../src/Slop.Config.ps1')
    }

    It 'reports a dev build when no install marker exists' {
        $root = Join-Path ([IO.Path]::GetTempPath()) ('slop-ver-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $root -Force | Out-Null
        try {
            $v = Get-SlopInstalledVersion -AppRoot $root
            $v.Version | Should -Be 'dev'
            $v.Source | Should -Be 'dev'
        } finally { Remove-Item -LiteralPath $root -Recurse -Force }
    }

    It 'reads the installer version from the install marker' {
        $root = Join-Path ([IO.Path]::GetTempPath()) ('slop-ver-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $root -Force | Out-Null
        try {
            [IO.File]::WriteAllText((Join-Path $root '.sloppy-install.json'), '{"version":1,"appVersion":"0.5.1"}', [Text.UTF8Encoding]::new($false))
            $v = Get-SlopInstalledVersion -AppRoot $root
            $v.Version | Should -Be '0.5.1'
            $v.Source | Should -Be 'installer'
        } finally { Remove-Item -LiteralPath $root -Recurse -Force }
    }

    It 'compares dotted versions numerically' {
        Compare-SlopVersionText -Local '0.5.1' -Latest 'v0.5.1' | Should -Be 0
        Compare-SlopVersionText -Local '0.5.1' -Latest '0.5.2' | Should -Be -1
        Compare-SlopVersionText -Local '0.10.0' -Latest '0.9.9' | Should -Be 1
        Compare-SlopVersionText -Local '0.5' -Latest '0.5.0' | Should -Be 0
        Compare-SlopVersionText -Local 'dev' -Latest '0.5.2' | Should -BeNullOrEmpty
    }

    It 'turns a check into an honest sentence' {
        (Get-SlopUpdateCheckResult -LocalVersion '0.5.1' -LatestTag 'v0.5.1').State | Should -Be 'up-to-date'
        (Get-SlopUpdateCheckResult -LocalVersion '0.5.1' -LatestTag 'v0.5.2').State | Should -Be 'update-available'
        (Get-SlopUpdateCheckResult -LocalVersion 'dev' -LatestTag 'v0.5.2').State | Should -Be 'unknown'
        (Get-SlopUpdateCheckResult -LocalVersion '0.5.1' -LatestTag '').State | Should -Be 'unknown'
    }
}

Describe 'Slop quick replies' {    BeforeAll {
        . (Join-Path $PSScriptRoot '../src/Slop.QuickReply.ps1')
        . (Join-Path $PSScriptRoot '../src/Slop.Tools.ps1')
    }

    It 'states the live identity instead of a fixed slogan' {
        $reply = Resolve-SlopQuickReply -Text 'who are you' -Config @{ name = 'Mochi'; personality = 'playful' }
        $reply.Text | Should -Match 'Mochi'
        $reply.Text | Should -Match 'playful'
        $reply.Text | Should -Not -Match 'nya'
        (Resolve-SlopQuickReply -Text 'what are you' -Config @{ name = 'Mochi' }).Text | Should -Match 'Mochi'
    }

    It 'reports the tools the switches actually enable' {
        $on = Resolve-SlopQuickReply -Text 'what can you do' -Config @{ capabilityToggles = @{ workspaceFiles = $true; systemTools = $true } }
        $on.Text | Should -Match 'find and read files'
        $on.Text | Should -Match 'check this machine'
        $on.Text | Should -Not -Match 'read_file'
        $off = Resolve-SlopQuickReply -Text 'what can you do' -Config @{ capabilityToggles = @{ workspaceFiles = $false; systemTools = $false } }
        $off.Text | Should -Match 'no computer tools'
    }

    It 'names the brain and model that are configured' {
        $reply = Resolve-SlopQuickReply -Text 'show me your specs' -Config @{ brain = 'opencode'; model = 'opencode/big-pickle' }
        $reply.Text | Should -Match 'opencode'
        $reply.Text | Should -Match 'big-pickle'
    }

    It 'answers static questions about itself' {
        (Resolve-SlopQuickReply -Text 'Who are you?').Kind | Should -Be 'text'
        (Resolve-SlopQuickReply -Text 'sloppy, what can you do').Kind | Should -Be 'text'
        (Resolve-SlopQuickReply -Text 'show me your specs').Kind | Should -Be 'text'
        (Resolve-SlopQuickReply -Text 'list your commands').Kind | Should -Be 'text'
    }

    It 'turns a trick request into a real trick' {
        $reply = Resolve-SlopQuickReply -Text 'do some tricks'
        $reply.Kind | Should -Be 'trick'
        $reply.Trick | Should -Be 'dance'
    }

    It 'never hijacks questions about the user or their system' {
        Resolve-SlopQuickReply -Text 'where are my documents' | Should -BeNullOrEmpty
        Resolve-SlopQuickReply -Text 'what is using my disk' | Should -BeNullOrEmpty
        Resolve-SlopQuickReply -Text 'who are you and what do you know about me' | Should -BeNullOrEmpty
    }

    It 'builds a short curated help list and a full control list' {
        $help = Get-SlopCommandCatalogText -Scope help
        $help | Should -Match '/orbs'
        $help | Should -Match '/control'
        $help.Length | Should -BeLessThan 600
        $full = Get-SlopCommandCatalogText -Scope control
        $full | Should -Match 'control deck: Settings'
        $full | Should -Match '/feel'
        foreach ($trick in Get-SlopTrickNames) { $full | Should -Match ([regex]::Escape("/$trick")) }
    }
    It 'keeps the trick catalog in step with Invoke-SlopTrick' {
        $motion = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../src/Slop.Motion.ps1') -Raw
        $set = [regex]::Match($motion, 'Invoke-SlopTrick[\s\S]{0,400}?ValidateSet\(([^)]+)\)').Groups[1].Value
        $set | Should -Not -BeNullOrEmpty
        foreach ($trick in Get-SlopTrickNames) { $set | Should -Match ("'" + [regex]::Escape($trick) + "'") }
    }
}

Describe 'Brain tier preview' {
    BeforeAll {
        . (Join-Path $PSScriptRoot '../src/Slop.Config.ps1')
        . (Join-Path $PSScriptRoot '../src/Slop.ModelCatalog.ps1')
    }
    It 'describes each tier exactly as saving it would normalize' {
        $t1 = Get-SlopBrainTierPreview -Brain 'builtin'
        $t1.Provider | Should -Be ''
        $t1.Endpoint | Should -Be ''
        $t1.Model | Should -Be 'Gemma-4-E2B Q4_0'
        $t1.AgentId | Should -Be 'sloppy'
        $t2 = Get-SlopBrainTierPreview -Brain 'opencode'
        $t2.Provider | Should -Be 'opencode'
        $t2.Endpoint | Should -Be ''
        $t2.Model | Should -Be 'big-pickle'
        $t2.AgentId | Should -Be 'sloppy'
        $custom = Get-SlopBrainTierPreview -Brain 'custom'
        $custom.Endpoint | Should -Be 'http://127.0.0.1:11434'
        $custom.Profile | Should -Be 'companion'
        $custom.Model | Should -Be ''
    }
    It 'matches the saved config after Set-SlopConfigBrain' {
        $saved = Set-SlopConfigBrain -Config (New-SlopDefaultConfig) -Brain 'opencode' `
            -Provider 'opencode' -ProviderLocality 'remote' -EndpointUrl '' -Model 'big-pickle' `
            -AgentId 'sloppy' -CapabilityProfile 'companion'
        $saved.Ok | Should -BeTrue
        $preview = Get-SlopBrainTierPreview -Brain 'opencode' -Config $saved.Config
        $preview.Model | Should -Be $saved.Config.model
        $preview.Profile | Should -Be $saved.Config.capabilityProfile
    }
}

Describe 'Agent id validation' {
    BeforeAll {
        . (Join-Path $PSScriptRoot '../src/Slop.Config.ps1')
    }
    It 'keeps the configured agent when the service lists it' {
        Resolve-SlopAgentId -Configured 'build' -Available @('build', 'sloppy') | Should -Be 'build'
    }
    It 'falls back to sloppy when the configured agent is not available' {
        Resolve-SlopAgentId -Configured 'ghost' -Available @('build', 'sloppy') | Should -Be 'sloppy'
    }
    It 'falls back to sloppy when nothing is configured' {
        Resolve-SlopAgentId -Configured '' -Available @('build', 'sloppy') | Should -Be 'sloppy'
        Resolve-SlopAgentId -Configured '   ' -Available @('sloppy') | Should -Be 'sloppy'
    }
    It 'still returns sloppy when the service lists no agents' {
        Resolve-SlopAgentId -Configured 'build' -Available @() | Should -Be 'sloppy'
    }
    It 'reads agent names from the service config content' {
        (Get-SlopAgentIdsFromConfigContent -Content '{"agents":{"sloppy":{},"build":{}}}') -join ',' | Should -Be 'sloppy,build'
        @(Get-SlopAgentIdsFromConfigContent -Content '{"agents":{}}').Count | Should -Be 0
        @(Get-SlopAgentIdsFromConfigContent -Content '{}').Count | Should -Be 0
        @(Get-SlopAgentIdsFromConfigContent -Content '').Count | Should -Be 0
        @(Get-SlopAgentIdsFromConfigContent -Content 'not json').Count | Should -Be 0
        @(Get-SlopAgentIdsFromConfigContent -Content '{"agents":{"sloppy":{}}}').Count | Should -Be 1
    }
}
