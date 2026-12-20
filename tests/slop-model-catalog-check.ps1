#requires -Version 7.6
Describe 'Slop.ModelCatalog' {
    BeforeAll {
        $script:Src = Join-Path $PSScriptRoot '../src'
        . (Join-Path $script:Src 'Slop.Config.ps1')
        . (Join-Path $script:Src 'Slop.ModelCatalog.ps1')

        $fixtureData = @{
            data = @(
                @{ id = 'big-pickle'; name = 'Big Pickle'; type = 'chat'; status = 'active'; enabled = $true; providerID = 'opencode'; cost = @(@{ input = '0.30'; output = '1.20' }) }
                @{ id = 'z-free'; name = 'Z Free'; type = 'chat'; status = 'active'; enabled = $true; providerID = 'other'; cost = @(@{ input = '0'; output = '0' }) }
                @{ id = 'a-free'; name = 'A Free'; type = 'chat'; status = 'active'; enabled = $true; providerID = 'other'; cost = @(@{ input = '0'; output = '0' }) }
                @{ id = 'dup'; name = 'Wrong'; type = 'chat'; status = 'active'; enabled = $true; providerID = 'other'; cost = @(@{ input = '0'; output = '0' }) }
                @{ id = 'dup'; name = 'Right'; type = 'chat'; status = 'active'; enabled = $true; providerID = 'opencode'; cost = @(@{ input = '0'; output = '0' }) }
                @{ id = 'paid'; name = 'Paid'; type = 'chat'; status = 'active'; enabled = $true; providerID = 'opencode-go'; cost = @(@{ input = '1'; output = '2' }) }
                @{ id = 'off'; name = 'Off'; type = 'chat'; status = 'active'; enabled = $false; providerID = 'other'; cost = @(@{ input = '0'; output = '0' }) }
                @{ id = 'idle'; name = 'Idle'; type = 'chat'; status = 'inactive'; enabled = $true; providerID = 'other'; cost = @(@{ input = '0'; output = '0' }) }
                @{ id = 'tool'; name = 'Tool'; type = 'tool'; status = 'active'; enabled = $true; providerID = 'other'; cost = @(@{ input = '0'; output = '0' }) }
            )
        }
        $script:Fixture = ($fixtureData | ConvertTo-Json -Depth 8) | ConvertFrom-Json
    }

    It 'throttles repeated catalog attempts' {
        $now = [datetime]'2026-12-11T00:00:00Z'
        (Test-SlopCatalogRefreshDue -LastAttemptAt $null -Now $now) | Should -BeTrue
        (Test-SlopCatalogRefreshDue -LastAttemptAt $now.AddSeconds(-5) -Now $now) | Should -BeFalse
        (Test-SlopCatalogRefreshDue -LastAttemptAt $now.AddSeconds(-31) -Now $now) | Should -BeTrue
    }

    It 'keeps every active, enabled chat model regardless of cost or provider' {
        $models = @(Get-SlopChatModels -CatalogData $script:Fixture)
        $models.Count | Should -Be 5
        $models.Id | Should -Be @('big-pickle', 'a-free', 'paid', 'dup', 'z-free')
    }

    It 'always advertises big-pickle first even when the catalog omits it' {
        $without = @{ data = @(
            @{ id = 'a-free'; name = 'A Free'; type = 'chat'; status = 'active'; enabled = $true; providerID = 'other' }
            @{ id = 'go-model'; name = 'Go'; type = 'chat'; status = 'active'; enabled = $true; providerID = 'opencode-go' }
        ) } | ConvertTo-Json -Depth 6 | ConvertFrom-Json
        $models = @(Get-SlopChatModels -CatalogData $without)
        $models[0].Id | Should -Be 'big-pickle'
        $models[0].Canonical | Should -Be 'opencode/big-pickle'
        @($models.Id) | Should -Contain 'go-model'
        @($models.Id) | Should -Contain 'a-free'
    }

    It 'still drops non-chat, inactive and disabled entries' {
        $ids = @(Get-SlopChatModels -CatalogData $script:Fixture).Id
        $ids | Should -Not -Contain 'tool'
        $ids | Should -Not -Contain 'idle'
        $ids | Should -Not -Contain 'off'
    }

    It 'deduplicates by id and prefers the opencode provider entry' {
        $models = @(Get-SlopChatModels -CatalogData $script:Fixture)
        @($models | Where-Object { $_.Id -eq 'dup' }).Count | Should -Be 1
        ($models | Where-Object { $_.Id -eq 'dup' }).ProviderId | Should -Be 'opencode'
    }

    It 'exposes ProviderId and the canonical provider/id ref' {
        $models = @(Get-SlopChatModels -CatalogData $script:Fixture)
        $paid = @($models | Where-Object { $_.Id -eq 'paid' })[0]
        $paid.ProviderId | Should -Be 'opencode-go'
        $paid.Canonical | Should -Be 'opencode-go/paid'
    }

    It 'pins big-pickle first and sorts the remaining models by name' {
        $models = @(Get-SlopChatModels -CatalogData $script:Fixture)
        $models[0].Id | Should -Be 'big-pickle'
        $rest = @($models | Select-Object -Skip 1 | ForEach-Object { $_.Name })
        $rest | Should -Be @($rest | Sort-Object -CaseSensitive)
    }

    It 'exposes only Id, Name, ProviderId and Canonical from the filter' {
        foreach ($model in @(Get-SlopChatModels -CatalogData $script:Fixture)) {
            @($model.Keys | Sort-Object) | Should -Be @('Canonical', 'Id', 'Name', 'ProviderId')
        }
    }

    It 'accepts a bare decoded data array' {
        $models = @(Get-SlopChatModels -CatalogData @($script:Fixture.data))
        $models.Count | Should -Be 5
        $models[0].Id | Should -Be 'big-pickle'
    }

    It 'refuses a non-loopbase URL before making a request' {
        $result = Get-SlopModelCatalogResult -BaseUrl 'http://example.test'
        $result.Ok | Should -BeFalse
        @($result.Models).Count | Should -Be 0
        $result.Error | Should -Be 'The OpenCode address must be a local (loopback) URL.'
    }

    It 'renders short status copy for failure, empty and populated results' {
        Get-SlopModelCatalogStatusText -Result @{ Ok = $false; Models = @(); Error = 'Offline.' } | Should -Be 'Offline.'
        Get-SlopModelCatalogStatusText -Result @{ Ok = $true; Models = @() } | Should -Be 'No models returned.'
        Get-SlopModelCatalogStatusText -Result @{ Ok = $true; Models = @(@{ Id = 'a'; Name = 'A' }) } | Should -Be '1 models available.'
    }

    It 'seeds tier 2 with big-pickle first and an opencode-go entry' {
        $seed = @(Get-SlopTier2SeedModels)
        $seed.Count | Should -BeGreaterOrEqual 3
        $seed[0].Canonical | Should -Be 'opencode/big-pickle'
        @($seed | Where-Object { $_.Canonical -like 'opencode-go/*' }).Count | Should -BeGreaterThan 0
        foreach ($entry in $seed) {
            @($entry.Keys | Sort-Object) | Should -Be @('Canonical', 'Id', 'Name', 'ProviderId')
        }
    }

    It 'keeps the catalog module free of machine paths and service identifiers' {
        $src = Get-Content (Join-Path $script:Src 'Slop.ModelCatalog.ps1') -Raw
        $src | Should -Not -Match 'C:\\[A-Za-z0-9._-]+\\[A-Za-z0-9._-]+'
        $src | Should -Not -Match 'x-[a-z]+-[a-z-]+'
        $src | Should -Not -Match 'Get-SlopFreeChatModels'
    }
}
