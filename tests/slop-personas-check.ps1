#requires -Version 7.6
Describe 'Sloppy persona library' {
    BeforeAll {
        $script:root = Split-Path $PSScriptRoot -Parent
        . (Join-Path $script:root 'src/Slop.Config.ps1')
        . (Join-Path $script:root 'src/Slop.Personas.ps1')
        $script:previousRoot = $env:SLOP_TEST_INSTALL_ROOT
        $script:TestRoot = Join-Path ([IO.Path]::GetTempPath()) ('slop-personas-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path (Join-Path $script:TestRoot 'data') -Force | Out-Null
        $env:SLOP_TEST_INSTALL_ROOT = $script:TestRoot
        $script:PersonasPath = Get-SlopUserPersonaPath

        function Set-TestPersonas {
            param([object[]]$Personas)
            $json = '[' + ((@($Personas) | ForEach-Object { $_ | ConvertTo-Json -Compress -Depth 4 }) -join ',') + ']'
            [IO.File]::WriteAllText($script:PersonasPath, $json, [Text.UTF8Encoding]::new($false))
        }
    }

    AfterAll {
        if ($null -eq $script:previousRoot) { Remove-Item Env:SLOP_TEST_INSTALL_ROOT -ErrorAction SilentlyContinue }
        else { $env:SLOP_TEST_INSTALL_ROOT = $script:previousRoot }
        if (Test-Path -LiteralPath $script:TestRoot) { Remove-Item -LiteralPath $script:TestRoot -Recurse -Force }
    }

    BeforeEach {
        foreach ($p in @($script:PersonasPath, "$($script:PersonasPath).bak")) {
            if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }
        }
    }

    It 'ships four built-in personas and a calm default' {
        $builtIns = @(Get-SlopBuiltInPersonas)
        $builtIns.Count | Should -Be 4
        @($builtIns.Id) | Should -Be @('calm', 'playful', 'curious', 'professional')
        (Find-SlopPersona -Id '').Id | Should -Be 'calm'
    }

    It 'merges built-ins first, then user personas by label' {
        Set-TestPersonas @(
            @{ Id = 'zeta-user'; Label = 'Zeta'; Tagline = 'z'; Voice = 'v'; Sample = '' },
            @{ Id = 'aaa-user'; Label = 'Aaa'; Tagline = 'a'; Voice = 'v'; Sample = '' }
        )
        $lib = @(Get-SlopPersonaLibrary)
        $lib.Count | Should -Be 6
        @($lib.Id) | Should -Be @('calm', 'playful', 'curious', 'professional', 'aaa-user', 'zeta-user')
        $lib[4].BuiltIn | Should -BeFalse
    }

    It 'rejects a built-in id in Test-SlopUserPersona' {
        $r = Test-SlopUserPersona -Persona @{ Id = 'calm'; Label = 'X'; Tagline = ''; Voice = 'v'; Sample = '' }
        $r.Ok | Should -BeFalse
        ($r.Errors -join ' ') | Should -Match 'built-in'
    }

    It 'rejects a duplicate id when creating' {
        Save-SlopUserPersona -Persona @{ Id = 'dup-user'; Label = 'Dup'; Tagline = ''; Voice = 'v'; Sample = '' } | Out-Null
        $r = Save-SlopUserPersona -Persona @{ Id = 'dup-user'; Label = 'Other'; Tagline = ''; Voice = 'w'; Sample = '' } -CreateOnly
        $r.Ok | Should -BeFalse
        (Find-SlopPersona -Id 'dup-user').Label | Should -Be 'Dup'
    }

    It 'caps the voice at 1200 characters through the shared overlay validator' {
        $r = Test-SlopUserPersona -Persona @{ Id = 'long-user'; Label = 'Long'; Tagline = ''; Voice = ('v' * 1201); Sample = '' }
        $r.Ok | Should -BeFalse
        ($r.Errors -join ' ') | Should -Match '1200'
    }

    It 'drops invalid entries on read and reports them' {
        Set-TestPersonas @(
            @{ Id = 'good-user'; Label = 'Good'; Tagline = ''; Voice = 'v'; Sample = '' },
            @{ Id = 'Bad Id'; Label = 'Bad'; Tagline = ''; Voice = 'v'; Sample = '' }
        )
        $r = Read-SlopUserPersonas
        $r.Ok | Should -BeFalse
        @($r.Personas).Count | Should -Be 1
        @($r.Errors).Count | Should -BeGreaterThan 0
    }

    It 'refuses to write over an unreadable library' {
        [IO.File]::WriteAllText($script:PersonasPath, '{oops', [Text.UTF8Encoding]::new($false))
        { Write-SlopUserPersonas -Personas @() } | Should -Throw
        Get-Content -LiteralPath $script:PersonasPath -Raw | Should -Be '{oops'
    }

    It 'falls back to calm for an unknown id' {
        (Find-SlopPersona -Id 'nope').Id | Should -Be 'calm'
        (Find-SlopPersona -Id 'ZETA-USER').Id | Should -Be 'calm'
        Set-TestPersonas @(@{ Id = 'zeta-user'; Label = 'Zeta'; Tagline = ''; Voice = 'v'; Sample = '' })
        (Find-SlopPersona -Id 'ZETA-USER').Id | Should -Be 'zeta-user'
    }

    It 'generates a unique slug from a label' {
        New-SlopPersonaId -Label 'My Sidekick' | Should -Be 'my-sidekick'
        New-SlopPersonaId -Label 'My Sidekick' -Existing @('my-sidekick') | Should -Be 'my-sidekick-2'
        New-SlopPersonaId -Label '  !!  ' | Should -Match '^persona'
    }

    It 'caps the library at 20 user personas' {
        $many = @(1..20 | ForEach-Object { @{ Id = "p$_"; Label = "P$_"; Tagline = ''; Voice = 'v'; Sample = '' } })
        Set-TestPersonas $many
        (Save-SlopUserPersona -Persona @{ Id = 'p21'; Label = 'P21'; Tagline = ''; Voice = 'v'; Sample = '' } -CreateOnly).Ok | Should -BeFalse
    }

    It 'reassigns calm when the selected persona is deleted' {
        Resolve-SlopPersonaAfterDelete -ConfigId 'my-sidekick' -DeletedId 'my-sidekick' | Should -Be 'calm'
        Resolve-SlopPersonaAfterDelete -ConfigId 'playful' -DeletedId 'my-sidekick' | Should -Be 'playful'
    }

    It 'keeps a .bak of the previous library and rewrites it after a delete' {
        Save-SlopUserPersona -Persona @{ Id = 'gone-user'; Label = 'Gone'; Tagline = ''; Voice = 'bye'; Sample = '' } | Out-Null
        Save-SlopUserPersona -Persona @{ Id = 'stay-user'; Label = 'Stay'; Tagline = ''; Voice = 'hi'; Sample = '' } | Out-Null
        (Get-Content -LiteralPath "$($script:PersonasPath).bak" -Raw) | Should -Match 'gone-user'
        (Remove-SlopUserPersona -Id 'gone-user').Ok | Should -BeTrue
        (Get-Content -LiteralPath "$($script:PersonasPath).bak" -Raw) | Should -Not -Match 'gone-user'
    }

    It 'refuses to delete a built-in persona' {
        (Remove-SlopUserPersona -Id 'calm').Ok | Should -BeFalse
        (Find-SlopPersona -Id 'calm').Label | Should -Be 'Calm'
    }

    It 'ships distinct, caveman-free built-in voices from the same family' {
        $voices = @((Get-SlopBuiltInPersonas) | ForEach-Object { [string]$_.Voice })
        $voices.Count | Should -Be 4
        ($voices | Sort-Object -Unique).Count | Should -Be 4
        foreach ($v in $voices) {
            $v | Should -Not -Match '(?i)caveman|me think|Sloppy see'
            $v.Length | Should -BeLessOrEqual 1200
            @($v -split '[.!?]' | Where-Object { $_.Trim() }).Count | Should -BeGreaterOrEqual 2
        }
    }

    It 'resolves a personality voice through the library fallback' {
        Get-SlopPersonalityVoice -Personality '' | Should -Be ''
        Get-SlopPersonalityVoice -Personality 'playful' | Should -Be (Find-SlopPersona -Id 'playful').Voice
        Get-SlopPersonalityVoice -Personality 'nope' | Should -Be (Find-SlopPersona -Id 'calm').Voice
    }
}
