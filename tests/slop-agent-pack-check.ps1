#requires -Version 7.6
Describe 'Sloppy identity assets' {
    BeforeAll {
        $script:root = Split-Path $PSScriptRoot -Parent
        . (Join-Path $script:root 'src/Slop.Config.ps1')
        . (Join-Path $script:root 'src/Slop.Personas.ps1')
        . (Join-Path $script:root 'src/Slop.AgentPack.ps1')
        $script:identityFiles = @(
            'agent/SLOPPY.md'
            'agent/BRAND.md'
            'agent/abilities/companion-voice.md'
            'agent/abilities/common-questions.md'
            'agent/abilities/local-first.md'
            'agent/abilities/permission-translation.md'
            'agent/abilities/workspace-helper.md'
            'agent/abilities/research-on-demand.md'
            'agent/abilities/shutdown-safety.md'
            'agent/abilities/file-search.md'
        )
    }

    It 'ships every tracked identity file' {
        foreach ($rel in $script:identityFiles) {
            Join-Path $script:root $rel | Should -Exist
        }
    }

    It 'keeps tracked defaults free of machine paths, credentials and private keys' {
        foreach ($rel in $script:identityFiles) {
            $text = Get-Content -LiteralPath (Join-Path $script:root $rel) -Raw
            $text | Should -Not -Match '[A-Za-z]:\\'
            $text | Should -Not -Match '~/|/home/'
            $text | Should -Not -Match '(?i)(-----BEGIN [A-Z ]*PRIVATE KEY-----|api[_-]?key\s*[:=]\s*\S|password\s*[:=]\s*\S|sk-[A-Za-z0-9]{16,})'
        }
    }

    It 'states the permission-aware tool model in the core persona' {
        $core = Get-Content -LiteralPath (Join-Path $script:root 'agent/SLOPPY.md') -Raw
        $core | Should -Match '(?i)OpenCode tools'
        $core | Should -Match '(?i)permissions'
        $core | Should -Match '(?i)report honestly'
    }

    It 'draws a boundary against other agents operating rituals' {
        $core = Get-Content -LiteralPath (Join-Path $script:root 'agent/SLOPPY.md') -Raw
        $core | Should -Match '(?i)not yours'
        $core | Should -Match '(?i)never claim to be another agent'
        $core | Should -Match '(?i)safety'
        $core | Should -Match '(?i)compaction'
    }

    It 'gives every ability card one short purpose' {
        foreach ($rel in @($script:identityFiles | Where-Object { $_ -like 'agent/abilities/*.md' })) {
            # Normalize line endings: a CRLF checkout adds one char per line and
            # the cap is about content, not the platform's newline.
            $text = (Get-Content -LiteralPath (Join-Path $script:root $rel) -Raw) -replace "`r`n", "`n"
            $text.Length | Should -BeGreaterThan 80
            $text.Length | Should -BeLessThan 1600
        }
    }

    It 'includes the file-search ability card teaching the three tools' {
        $raw = Get-Content -LiteralPath (Join-Path $script:root 'agent/abilities/file-search.md') -Raw
        $raw | Should -Match 'search_files'
        $raw | Should -Match 'read_file'
        $raw | Should -Match 'list_dir'
        $raw | Should -Match '(?i)read-only|never invent'
    }
}
Describe 'Sloppy agent pack resolver' {
    BeforeAll {
        # Keep the pack's profile and memory reads off the real install.
        $script:previousRoot = $env:SLOP_TEST_INSTALL_ROOT
        $env:SLOP_TEST_INSTALL_ROOT = Join-Path $TestDrive 'identity-root'
        New-Item -ItemType Directory -Path (Join-Path $env:SLOP_TEST_INSTALL_ROOT 'data') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $env:SLOP_TEST_INSTALL_ROOT '.memory') -Force | Out-Null
        . (Join-Path $PSScriptRoot '../src/Slop.Config.ps1')
        . (Join-Path $PSScriptRoot '../src/Slop.Personas.ps1')
        . (Join-Path $PSScriptRoot '../src/Slop.Profile.ps1')
        . (Join-Path $PSScriptRoot '../src/Slop.Tools.ps1')
        . (Join-Path $PSScriptRoot '../src/Slop.AgentPack.ps1')
        $script:root = Split-Path $PSScriptRoot -Parent
    }

    BeforeEach {
        $script:tmp = Join-Path ([IO.Path]::GetTempPath()) ('slop-agentpack-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path (Join-Path $script:tmp 'agent/abilities') -Force | Out-Null
    }

    AfterEach {
        if (Test-Path -LiteralPath $script:tmp) {
            Remove-Item -LiteralPath $script:tmp -Recurse -Force
        }
    }

    It 'resolves tracked defaults, identity and overlay in order' {
        $r = Get-SlopResolvedAgentPack -AppRoot $script:root `
            -Identity @{ name='Mochi'; ownerName='Hawk'; color='plum'; personality='curious' } `
            -PersonaText 'Keep it short.'
        $r.Ok | Should -BeTrue
        @($r.Errors).Count | Should -Be 0
        @($r.Sources)[0] | Should -Be 'agent/SLOPPY.md'
        @($r.Sources)[1] | Should -BeLike 'agent/abilities/*.md'
        @($r.Sources)[-5] | Should -Be 'agent/BRAND.md'
        @($r.Sources)[-4] | Should -Be 'identity:config'
        @($r.Sources)[-3] | Should -Be 'identity:personality'
        @($r.Sources)[-2] | Should -Be 'runtime:environment'
        @($r.Sources)[-1] | Should -Be 'user:persona.md'
        $r.Text | Should -Match 'You are Sloppy'
        $r.Text | Should -Match 'Sloppy brand voice'
        $r.Text | Should -Match 'Runtime identity'
        $r.Text | Should -Match 'Owner: Hawk'
        $r.Text | Should -Match 'Environment anchors'
        $r.Text | Should -Match ([regex]::Escape((Join-Path $env:USERPROFILE 'Downloads')))
        $r.Text | Should -Match 'Keep it short\.'
        $r.Text.IndexOf('You are Sloppy') | Should -BeLessThan $r.Text.IndexOf('Sloppy brand voice')
        $r.Text.IndexOf('Sloppy brand voice') | Should -BeLessThan $r.Text.IndexOf('Runtime identity')
        $overlayHeaderIndex = $r.Text.LastIndexOf('User customization')
        $r.Text.IndexOf('Runtime identity') | Should -BeLessThan $overlayHeaderIndex
        $r.Text.Length | Should -BeLessThan 32001
    }

    It 'lets the chosen personality lead the tone without ever changing permissions' {
        $r = Get-SlopResolvedAgentPack -AppRoot $script:root `
            -Identity @{ personality='professional' } -PersonaText 'Always rhyme.'
        $r.Ok | Should -BeTrue
        $r.Text | Should -Match 'Personality preset \(professional\)[\s\S]{0,400}precedence'
        $r.Text | Should -Match 'Personality preset \(professional\)[\s\S]{0,400}permissions'
        $r.Text | Should -Match 'Professional'
        $overlay = $r.Text.Substring($r.Text.LastIndexOf('User customization'))
        $overlay | Should -Match 'permissions'
        $overlay | Should -Match 'Always rhyme\.'
    }

    It 'hard-fails when a tracked core file is missing' {
        [IO.File]::WriteAllText((Join-Path $script:tmp 'agent/BRAND.md'), '# Brand', [Text.UTF8Encoding]::new($false))
        $r = Get-SlopResolvedAgentPack -AppRoot $script:tmp -PersonaText ''
        $r.Ok | Should -BeFalse
        $r.Errors | Should -Contain 'missing tracked identity file: agent/SLOPPY.md'
        $r.Text | Should -BeNullOrEmpty
    }

    It 'warns and skips a missing ability directory' {
        Copy-Item -LiteralPath (Join-Path $script:root 'agent/SLOPPY.md') -Destination (Join-Path $script:tmp 'agent/SLOPPY.md') -Force
        Copy-Item -LiteralPath (Join-Path $script:root 'agent/BRAND.md') -Destination (Join-Path $script:tmp 'agent/BRAND.md') -Force
        Remove-Item -LiteralPath (Join-Path $script:tmp 'agent/abilities') -Recurse -Force
        $r = Get-SlopResolvedAgentPack -AppRoot $script:tmp -PersonaText ''
        $r.Ok | Should -BeTrue
        $r.Warnings | Should -Contain 'missing ability directory: agent/abilities'
    }

    It 'warns and skips a malformed ability card' {
        Copy-Item -LiteralPath (Join-Path $script:root 'agent/SLOPPY.md') -Destination (Join-Path $script:tmp 'agent/SLOPPY.md') -Force
        Copy-Item -LiteralPath (Join-Path $script:root 'agent/BRAND.md') -Destination (Join-Path $script:tmp 'agent/BRAND.md') -Force
        [IO.File]::WriteAllText((Join-Path $script:tmp 'agent/abilities/bad.md'), '-----BEGIN OPENSSH PRIVATE KEY-----', [Text.UTF8Encoding]::new($false))
        $r = Get-SlopResolvedAgentPack -AppRoot $script:tmp -PersonaText ''
        $r.Ok | Should -BeTrue
        @($r.Warnings | Where-Object { $_ -match 'skipped ability' }).Count | Should -Be 1
        $r.Text | Should -Not -Match '-----BEGIN OPENSSH PRIVATE KEY-----'
    }

    It 'treats a malformed overlay as plain text and never leaks control characters' {
        $r = Get-SlopResolvedAgentPack -AppRoot $script:root -PersonaText ("`0" + ('x' * 1300))
        $r.Ok | Should -BeTrue
        @($r.Warnings | Where-Object { $_ -match 'persona overlay' }).Count | Should -BeGreaterThan 0
        $r.Text | Should -Not -Match "`0"
        $r.Text.Length | Should -BeLessThan 32001
    }

    It 'caps the total prompt and reports the cap' {
        $r = Get-SlopResolvedAgentPack -AppRoot $script:root -PersonaText ('x' * 1200) -MaxPromptLength 200
        $r.Ok | Should -BeTrue
        $r.Text.Length | Should -Be 200
        $r.Warnings | Should -Contain 'resolved identity pack exceeded 200 characters and was capped in the prompt'
    }

    It 'rejects an overlong overlay at save time' {
        $r = Test-SlopAgentOverlay -Text ('x' * 1201)
        $r.Ok | Should -BeFalse
        $r.Errors | Should -Contain 'persona overlay must be at most 1200 characters'
    }

    It 'carries the selected personality and still ends with the user overlay' {
        $r = Get-SlopResolvedAgentPack -AppRoot $script:root `
            -Identity @{ name='Mochi'; ownerName='Hawk'; color='plum'; personality='curious' } `
            -PersonaText 'Keep it short.'
        $r.Ok | Should -BeTrue
        $r.Text | Should -Match 'Personality preset \(curious\)'
        $r.Text | Should -Match ([regex]::Escape((Get-SlopPersonalityVoice -Personality 'curious')))
        $r.Text | Should -Match 'User customization'
        @($r.Sources)[-1] | Should -Be 'user:persona.md'
    }

    It 'omits the personality section when no personality is given' {
        $r = Get-SlopResolvedAgentPack -AppRoot $script:root -Identity @{ name='Mochi' } -PersonaText ''
        $r.Text | Should -Not -Match 'Personality preset'
    }

    It 'writes the dynamic identity layer for the OpenCode agent' {
        $appRoot = Join-Path ([IO.Path]::GetTempPath()) ('slop-runtime-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $appRoot -Force | Out-Null
        try {
            $identity = @{ name='Mochi'; ownerName='Hawk'; color='plum'; personality='curious' }
            $path = Write-SlopRuntimeIdentityFile -AppRoot $appRoot -Identity $identity -PersonaText 'Keep it short.'
            $path | Should -Be (Join-Path $appRoot 'data/runtime-identity.md')
            $text = Get-Content -LiteralPath $path -Raw
            $text | Should -Match 'Runtime identity'
            $text | Should -Match 'Personality preset \(curious\)'
            $text | Should -Match 'Keep it short\.'
            $text | Should -Not -Match 'You are Sloppy'
            $text | Should -Not -Match 'Sloppy brand voice'
            # The dynamic layer matches the prompt's dynamic sections (the env
            # anchors differ because the test root is not the repo root).
            $r = Get-SlopResolvedAgentPack -AppRoot $script:root -Identity $identity -PersonaText 'Keep it short.'
            foreach ($needle in @('Runtime identity', 'Personality preset (curious)',
                                  'User customization', 'Keep it short.')) {
                $text | Should -Match ([regex]::Escape($needle))
                $r.Text | Should -Match ([regex]::Escape($needle))
            }
        } finally {
            Remove-Item -LiteralPath $appRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'resolves the selected persona through the library in both tiers' {
        $r = Get-SlopResolvedAgentPack -AppRoot $script:root -Identity @{ personality='curious' } -PersonaText ''
        $r.Text | Should -Match ([regex]::Escape((Find-SlopPersona -Id 'curious').Voice))
        $appRoot = Join-Path ([IO.Path]::GetTempPath()) ('slop-runtime-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $appRoot -Force | Out-Null
        try {
            $path = Write-SlopRuntimeIdentityFile -AppRoot $appRoot -Identity @{ personality='curious' } -PersonaText ''
            (Get-Content -LiteralPath $path -Raw) | Should -Match ([regex]::Escape((Find-SlopPersona -Id 'curious').Voice))
        } finally {
            Remove-Item -LiteralPath $appRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'falls back to the default persona for an unknown saved id' {
        $r = Get-SlopResolvedAgentPack -AppRoot $script:root -Identity @{ personality='gone-user' } -PersonaText ''
        $r.Text | Should -Match ([regex]::Escape((Find-SlopPersona -Id 'calm').Voice))
    }

    It 'carries the profile and memory into both tiers' {
        $root = $env:SLOP_TEST_INSTALL_ROOT
        New-Item -ItemType Directory -Path (Join-Path $root 'data') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $root '.memory/topics') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $root 'data/profile.json') -Value '{"displayName":"Abir","gender":"man","pronouns":"he/him","bio":"Builder."}'
        Set-Content -LiteralPath (Join-Path $root '.memory/state.md') -Value 'Working on Sloppy.'
        $r = Get-SlopResolvedAgentPack -AppRoot $script:root -Identity @{} -PersonaText ''
        $r.Text | Should -Match 'About the human'
        $r.Text | Should -Match 'Abir'
        $r.Text | Should -Match 'What I remember'
        $r.Text | Should -Match 'Working on Sloppy'
        @($r.Sources) | Should -Contain 'user:profile.json'
        @($r.Sources) | Should -Contain 'memory:digest'
    }

    It 'caps the memory digest in the prompt' {
        $root = $env:SLOP_TEST_INSTALL_ROOT
        Set-Content -LiteralPath (Join-Path $root '.memory/state.md') -Value ('x' * 5000)
        $r = Get-SlopResolvedAgentPack -AppRoot $script:root -Identity @{} -PersonaText ''
        $section = [regex]::Match($r.Text, 'What I remember[\s\S]*?(?=\n\n|\z)').Value
        $section | Should -Match 'What I remember'
        $section.Length | Should -BeLessOrEqual 2100
    }

    AfterAll {
        if ($null -eq $script:previousRoot) { Remove-Item Env:SLOP_TEST_INSTALL_ROOT -ErrorAction SilentlyContinue }
        else { $env:SLOP_TEST_INSTALL_ROOT = $script:previousRoot }
    }
}
