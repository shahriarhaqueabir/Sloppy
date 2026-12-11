#requires -Version 7.6
Describe 'Slop control deck' {
    BeforeAll {
        . (Join-Path $PSScriptRoot '../src/Slop.ControlDeck.ps1')
        $script:ShellSrc = Get-Content (Join-Path $PSScriptRoot '../src/Slop.ps1') -Raw
        $script:ChatSrc = Get-Content (Join-Path $PSScriptRoot '../src/Slop.ChatWindow.ps1') -Raw
    }

    It 'exposes exactly the six accepted sections' {
        $sections = Get-SlopControlDeckSections
        @($sections).Count | Should -Be 6
        @($sections).Name | Should -Be @('Overview','Settings','Data','Tools & Skills','Under the hood','Exit')
    }

    It 'declares the six capability toggles in the deck' {
        $toggles = Get-SlopControlDeckToggleIds
        @($toggles).Count | Should -Be 7
        $toggles | Should -Contain 'WorkspaceFilesToggle'
        $toggles | Should -Contain 'ExternalFoldersToggle'
        $toggles | Should -Contain 'SystemToolsToggle'
    }

    It 'shows switches only on Tier 1 and only the ones with a Tier 1 tool' {
        @(Get-SlopVisibleToggleIds -TierId 'tier-2').Count | Should -Be 0
        $tier1 = @(Get-SlopVisibleToggleIds -TierId 'tier-1')
        $tier1 | Should -Contain 'WorkspaceFilesToggle'
        $tier1 | Should -Contain 'ExternalFoldersToggle'
        $tier1 | Should -Contain 'SystemToolsToggle'
        foreach ($inert in @('WebAccessToggle','ShellCommandsToggle','SkillsPluginsToggle','SubagentsTasksToggle')) {
            $tier1 | Should -Not -Contain $inert
        }
        $script:ShellSrc | Should -Match 'Get-SlopVisibleToggleIds'
    }

    It 'does not expose copy, clipboard, read-aloud, or raw permission JSON controls' {
        foreach ($src in @($script:ShellSrc, $script:ChatSrc)) {
            $src | Should -Not -Match 'CopyButton'
            $src | Should -Not -Match 'Clipboard'
            $src | Should -Not -Match 'ReadAloud'
            $src | Should -Not -Match 'PermissionJson'
        }
    }

    It 'uses the existing deletion scope contracts in Data' {
        . (Join-Path $PSScriptRoot '../src/Slop.Surfaces.ps1')
        $contract = Get-SlopDestinationContract -Name Privacy
        $contract.Actions | Should -Contain 'DeleteConversationButton'
        $contract.Actions | Should -Contain 'DeleteSessionButton'
        $deletion = [regex]::Match($script:ShellSrc, 'function Invoke-SlopDeletion[\s\S]{0,3000}(?=\r?\nfunction )').Value
        $deletion | Should -Match 'Show-SlopConfirm'
        $script:ShellSrc | Should -Match "FindName\('DeleteConversationButton'\)\.Add_Click"
    }

    It 'shows copy-free Overview and read-only Under the hood state' {
        $script:ChatSrc | Should -Match 'x:Name="DeckOverviewText"'
        $script:ChatSrc | Should -Match 'x:Name="DeckConversationLengthText"'
        $script:ChatSrc | Should -Match 'x:Name="DeckUnderHoodText"[^>]*IsReadOnly="True"'
    }

    It 'keeps the deck closed on a view change and reveals it via a header button' {
        $script:ShellSrc | Should -Match 'x:Name="ControlDeckButton"'
        $script:ShellSrc | Should -Match '\$script:ChatDeckOpen\s*=\s*\$false'
        $script:ShellSrc | Should -Not -Match "ChatMode -eq 'Full'[\s\S]{0,200}ChatDeckOpen"
    }

    It 'shows disclosure copy for web and shell toggles' {
        $script:ChatSrc | Should -Match 'x:Name="WebAccessDisclosureText"'
        $script:ChatSrc | Should -Match 'x:Name="ShellCommandsDisclosureText"'
        $script:ChatSrc | Should -Match 'beyond this PC'
        $script:ChatSrc | Should -Match 'change files'
    }

    It 'declares six section buttons and six toggle controls in chat XAML' {
        foreach ($name in @('DeckOverviewButton','DeckSettingsButton','DeckDataButton','DeckToolsButton','DeckExitButton',
                            'WorkspaceFilesToggle','WebAccessToggle','ShellCommandsToggle','SkillsPluginsToggle','SubagentsTasksToggle','ExternalFoldersToggle','SystemToolsToggle')) {
            $script:ChatSrc | Should -Match ([regex]::Escape('x:Name="' + $name + '"'))
        }
        foreach ($gone in @('DeckBrainButton','DeckUnderHoodButton')) {
            $script:ChatSrc | Should -Not -Match ([regex]::Escape('x:Name="' + $gone + '"'))
        }
    }

    It 'sizes the deck body from the full window and clamps expanded height' {
        Get-SlopDeckBodyHeight -WindowHeight 760 -DeckOpen $true | Should -Be 656
        Get-SlopDeckBodyHeight -WindowHeight 1200 -DeckOpen $true | Should -Be 1096
        Get-SlopDeckBodyHeight -WindowHeight 760 -DeckOpen $false | Should -Be 0
        Get-SlopDeckBodyHeight -WindowHeight 80 -DeckOpen $true | Should -Be 0
        Get-SlopDeckExpandedWindowHeight -WorkAreaHeight 1200 -CurrentHeight 700 | Should -Be 700
        Get-SlopDeckExpandedWindowHeight -WorkAreaHeight 1200 -CurrentHeight 400 | Should -Be 620
        Get-SlopDeckExpandedWindowHeight -WorkAreaHeight 500 -CurrentHeight 900 | Should -Be 500
    }

    It 'builds a safe deck settings snapshot from a config' {
        $cfg = @{
            voiceEnabled = $true; whisperLanguage = 'de'; voiceMaxSeconds = 45
            brain = 'opencode'; model = 'beam-free'; modelName = 'beam-free'
        }
        $snapshot = Get-SlopDeckSettingsSnapshot -Config $cfg -ConfigPath 'C:/fixture/config.json' -Route 'OpenCode' -Readiness 'Ready'
        $snapshot.ConfigAvailable | Should -BeTrue
        $snapshot.VoiceEnabled | Should -BeTrue
        $snapshot.VoiceLanguage | Should -Be 'de'
        $snapshot.VoiceMaxSeconds | Should -Be 45
        $snapshot.VoiceReadyText | Should -Be 'Ready'
        $snapshot.RouteText | Should -Be 'OpenCode'
        $snapshot.Brain | Should -Be 'opencode'
        $snapshot.Model | Should -Be 'beam-free'
        $snapshot.DataPath | Should -Be 'C:/fixture/config.json'
    }

    It 'uses safe defaults when config is missing' {
        $snapshot = Get-SlopDeckSettingsSnapshot -Config $null -ConfigPath '' -Route '' -Readiness ''
        $snapshot.ConfigAvailable | Should -BeFalse
        $snapshot.VoiceEnabled | Should -BeFalse
        $snapshot.VoiceLanguage | Should -Be 'auto'
        $snapshot.VoiceMaxSeconds | Should -Be 30
        $snapshot.Brain | Should -Be 'unset'
        $snapshot.Model | Should -Be 'unset'
        $snapshot.DataPath | Should -Be 'unavailable'
    }

    It 'validates deck voice edits before a config write' {
        $cfg = @{ voiceEnabled = $false; whisperLanguage = 'auto'; voiceMaxSeconds = 30 }
        $good = Get-SlopDeckVoiceEdit -Config $cfg -Language 'DE' -MaxSeconds '45'
        $good.Ok | Should -BeTrue
        $good.Config.whisperLanguage | Should -Be 'de'
        $good.Config.voiceMaxSeconds | Should -Be 45
        $cfg.whisperLanguage | Should -Be 'auto'
        (Get-SlopDeckVoiceEdit -Config $cfg -Language 'auto' -MaxSeconds '9').Ok | Should -BeFalse
        (Get-SlopDeckVoiceEdit -Config $cfg -Language 'auto' -MaxSeconds '121').Ok | Should -BeFalse
        (Get-SlopDeckVoiceEdit -Config $cfg -Language 'auto' -MaxSeconds 'many').Ok | Should -BeFalse
        (Get-SlopDeckVoiceEdit -Config $null -Language 'auto' -MaxSeconds '30').Ok | Should -BeFalse
    }

    It 'builds model edit arguments that preserve other brain fields' {
        . (Join-Path $PSScriptRoot '../src/Slop.Config.ps1')
        # Set-SlopConfigBrain validates the whole config, so start from the real default
        # and override only route/voice fields under test.
        $cfg = New-SlopDefaultConfig
        $cfg.brain = 'opencode'
        $cfg.provider = 'opencode-go'
        $cfg.providerLocality = 'remote'
        $cfg.endpointUrl = 'http://127.0.0.1:28894'
        $cfg.model = 'old'
        $cfg.modelName = 'old'
        $cfg.agentId = 'sloppy'
        $cfg.capabilityProfile = 'companion'
        $cfg.voiceEnabled = $true
        $cfg.whisperLanguage = 'de'
        $cfg.voiceMaxSeconds = 45
        $edit = Get-SlopDeckModelEditArguments -Config $cfg -Model 'new-model'
        $edit.Ok | Should -BeTrue
        $edit.Brain | Should -Be 'opencode'
        $edit.Provider | Should -Be 'opencode-go'
        $edit.EndpointUrl | Should -Be 'http://127.0.0.1:28894'
        $edit.AgentId | Should -Be 'sloppy'
        $edit.CapabilityProfile | Should -Be 'companion'
        $result = Set-SlopConfigBrain -Config $cfg `
            -Brain $edit.Brain -Provider $edit.Provider -ProviderLocality $edit.ProviderLocality `
            -EndpointUrl $edit.EndpointUrl -Model $edit.Model -AgentId $edit.AgentId `
            -CapabilityProfile $edit.CapabilityProfile
        $result.Ok | Should -BeTrue
        $result.Config.voiceEnabled | Should -BeTrue
        $result.Config.whisperLanguage | Should -Be 'de'
        $result.Config.voiceMaxSeconds | Should -Be 45
        $result.Config.model | Should -Be 'new-model'
        (Get-SlopDeckModelEditArguments -Config $cfg -Model '').Ok | Should -BeFalse
        (Get-SlopDeckModelEditArguments -Config $null -Model 'new-model').Ok | Should -BeFalse
    }

    It 'hides the whole deck until the header toggle opens it' {
        $visibility = [regex]::Match($script:ShellSrc,
            'function Update-SlopControlDeckVisibility[\s\S]{0,1800}(?=\r?\nfunction )').Value
        $visibility | Should -Match 'ChatScroll\.Visibility[\s\S]{0,120}Collapsed'
        $visibility | Should -Match 'ChatInputChrome\.Visibility[\s\S]{0,120}Collapsed'
        $visibility | Should -Match 'ChatScroll\.Visibility[\s\S]{0,120}Visible'
        $visibility | Should -Match 'ChatInputChrome\.Visibility[\s\S]{0,120}Visible'
        $visibility | Should -Match 'ChatDeckPanel\.Visibility\s*=\s*if \(\$script:ChatDeckOpen\)'
        $visibility | Should -Match 'DeckBody\.Visibility\s*='
        $visibility | Should -Match 'Get-SlopDeckBodyHeight'
    }

    It 'keeps the deck body independent of the view and section switches away from transcript visibility' {
        $script:ShellSrc | Should -Not -Match '\$script:ChatDeckOpen\s*=\s*\(\$Mode -eq ''Full''\)'
        $section = [regex]::Match($script:ShellSrc,
            'function Set-SlopControlDeckSection[\s\S]{0,2400}(?=\r?\nfunction )').Value
        $section | Should -Not -Match 'ChatScroll\.Visibility'
        $section | Should -Match 'DeckOverviewButton'
        $section | Should -Match 'Background'
    }

    It 'wires deck collapse, voice save and model save handlers' {
        foreach ($fragment in @('DeckCollapseButton','DeckVoiceSaveButton','DeckModelSaveButton',
                                'Save-SlopDeckVoice','Save-SlopDeckModel','Update-SlopDeckSettingsUi')) {
            $script:ShellSrc | Should -Match ([regex]::Escape($fragment))
        }
        $voiceSave = [regex]::Match($script:ShellSrc,
            'function Save-SlopDeckVoice[\s\S]{0,2400}(?=\r?\nfunction )').Value
        $modelSave = [regex]::Match($script:ShellSrc,
            'function Save-SlopDeckModel[\s\S]{0,2400}(?=\r?\nfunction )').Value
        $voiceSave | Should -Not -Match 'Show-SlopDestination|Open-SlopChatWindow'
        $modelSave | Should -Match 'Set-SlopTierConfig'
        $modelSave | Should -Not -Match 'Show-SlopDestination|Open-SlopChatWindow'
    }

    It 'loads the catalog module and captures the tier model controls' {
        $script:ShellSrc | Should -Match "'Slop\.ModelCatalog\.ps1'"
        $controls = [regex]::Match($script:ShellSrc,
            'function Use-SlopChatControls[\s\S]{0,12000}(?=\r?\nfunction )').Value
        $controls | Should -Match "FindName\('DeckTierCombo'\)"
        $controls | Should -Match "FindName\('DeckModelCombo'\)"
        $controls | Should -Match "FindName\('DeckModelRefreshButton'\)"
        $restore = [regex]::Match($script:ShellSrc,
            'function Restore-SlopMainChatControls[\s\S]{0,12000}(?=\r?\nfunction )').Value
        $restore | Should -Match '\$script:DeckTierCombo\s*=\s*\$null'
        $restore | Should -Match '\$script:DeckModelCombo\s*=\s*\$null'
        $restore | Should -Match '\$script:DeckModelRefreshButton\s*=\s*\$null'
    }

    It 'selects the saved tier and model while preserving an unsaved model' {
        $settings = [regex]::Match($script:ShellSrc,
            'function Update-SlopDeckSettingsUi[\s\S]{0,3000}(?=\r?\nfunction )').Value
        $settings | Should -Match 'Update-SlopDeckModelUi'
        $ui = [regex]::Match($script:ShellSrc,
            'function Update-SlopDeckModelUi[\s\S]{0,4000}(?=\r?\nfunction )').Value
        $ui | Should -Match 'Resolve-SlopTierFromConfig'
        $ui | Should -Match 'Get-SlopTierCatalog'
        $ui | Should -Match 'Get-SlopTierDefaultModel'
        $ui | Should -Match 'Set-SlopComboItems'
        $ui | Should -Match 'IsEnabled\s*=\s*\$false'
        $ui | Should -Not -Match '\$script:DeckModelBox'
    }

    It 'saves the deck model through the tier contract' {
        $modelSave = [regex]::Match($script:ShellSrc,
            'function Save-SlopDeckModel[\s\S]{0,3000}(?=\r?\nfunction )').Value
        $modelSave | Should -Match 'Set-SlopTierConfig'
        $modelSave | Should -Match 'Write-SlopConfig'
        $modelSave | Should -Match 'Get-SlopEffectiveOpenCodeBaseUrl'
        $modelSave | Should -Match 'Update-SlopDeckSettingsUi'
        $modelSave | Should -Not -Match 'Get-SlopDeckModelEditArguments'
        $modelSave | Should -Not -Match '\$script:DeckModelBox'
    }

    It 'reads Tier 2 models only through the authenticated loopback catalog helper' {
        $refresh = [regex]::Match($script:ShellSrc,
            'function Invoke-SlopModelCatalogRefresh[\s\S]{0,4000}(?=\r?\nfunction )').Value
        $refresh | Should -Match 'Get-SlopEffectiveOpenCodeBaseUrl'
        $refresh | Should -Match 'New-SlopOpenCodeAuthHeader'
        $refresh | Should -Match 'ServiceConfigPath'
        $refresh | Should -Match 'Get-SlopModelCatalogResult'
        $refresh | Should -Match 'Get-SlopModelCatalogStatusText'
        $refresh | Should -Match 'try\s*\{'
        $refresh | Should -Match 'catch\s*\{'
        $refresh | Should -Not -Match 'Invoke-WebRequest'
        $refresh | Should -Not -Match '\.Content'
        $refresh | Should -Not -Match 'Authorization'
    }

    It 'wires the tier, catalog refresh and save controls in the shared handler' {
        $handlers = [regex]::Match($script:ShellSrc,
            'function Initialize-SlopChatControlHandlers[\s\S]{0,9000}(?=\r?\nfunction )').Value
        foreach ($name in @('DeckTierCombo','DeckModelRefreshButton','DeckModelSaveButton')) {
            $handlers | Should -Match ([regex]::Escape($name))
        }
    }

    It 'keeps main Settings on the static brain model helper' {
        $brainHandler = [regex]::Match($script:ShellSrc,
            '\$Target\.FindName\(''BrainTypeCombo''\)\.Add_SelectionChanged\(\{[\s\S]{0,1600}\}\)').Value
        $brainHandler | Should -Match 'Get-SlopBrainModelOptions'
        $brainHandler | Should -Not -Match 'Invoke-SlopModelCatalogRefresh'
    }

    It 'expands and collapses through one shared height-and-mode owner' {
        $script:ShellSrc | Should -Match 'function Set-SlopDeckExpandedState'
        $state = [regex]::Match($script:ShellSrc,
            'function Set-SlopDeckExpandedState[\s\S]{0,3000}(?=\r?\nfunction )').Value
        $state | Should -Match '\$script:DeckExpandedHeight\s*=\s*\$script:ChatWindow\.Height'
        $state | Should -Match '\$script:DeckExpandedMode\s*=\s*\$script:ChatMode'
        $state | Should -Match 'Get-SlopDeckExpandedWindowHeight'
        $state | Should -Match 'SystemParameters.*WorkArea'
        $state | Should -Match '\$script:ChatWindow\.Height\s*='
        $state | Should -Match 'Set-SlopChatWindowRect'
        $state | Should -Match 'ChatDeckOpen\s*=\s*\$true'
        $state | Should -Match 'ChatDeckOpen\s*=\s*\$false'
        $state | Should -Match 'DeckExpandedHeight\s*=\s*\$null'
        $state | Should -Match 'DeckExpandedMode\s*=\s*\$null'
        $state | Should -Match 'Update-SlopControlDeckVisibility'
    }

    It 'routes both header and strip toggles through the shared expand state' {
        $header = [regex]::Match($script:ShellSrc,
            '\$ControlDeckButton\.Add_Click\(\{[\s\S]{0,1200}\}\)').Value
        $header | Should -Match 'Set-SlopDeckExpandedState\s+-Open\s+\$true'
        $strip = [regex]::Match($script:ShellSrc,
            "chat\.FindName\('ChatDeckButton'\)\.Add_Click\(\{[\s\S]{0,1200}\}\)").Value
        $strip | Should -Match 'Set-SlopDeckExpandedState'
        $collapse = [regex]::Match($script:ShellSrc,
            "chat\.FindName\('DeckCollapseButton'\)\.Add_Click\(\{[\s\S]{0,1200}\}\)").Value
        $collapse | Should -Match 'Set-SlopDeckExpandedState'
    }

    It 'clears expand restore state on an explicit pane mode change' {
        $rect = [regex]::Match($script:ShellSrc,
            'function Set-SlopChatWindowRect[\s\S]{0,3000}(?=\r?\nfunction )').Value
        $rect | Should -Match 'DeckExpandedHeight\s*=\s*\$null'
        $rect | Should -Match 'DeckExpandedMode\s*=\s*\$null'
    }

    It 'never changes transcript visibility from a section switch' {
        $section = [regex]::Match($script:ShellSrc,
            'function Set-SlopControlDeckSection[\s\S]{0,2400}(?=\r?\nfunction )').Value
        $section | Should -Not -Match 'ChatScroll\.Visibility'
        $section | Should -Not -Match 'ChatInputChrome\.Visibility'
    }

    It 'does not recurse when the tier combo raises selection changes during a programmatic update' {
        $modelUi = [regex]::Match($script:ShellSrc,
            'function Update-SlopDeckModelUi[\s\S]{0,4600}(?=\r?\nfunction )').Value
        . ([scriptblock]::Create($modelUi))

        function Get-SlopTierCatalog { @(@{ Id = 'tier-1'; Label = 'Tier 1 local' }) }
        function Resolve-SlopTierFromConfig { param($Config) 'tier-1' }
        function Get-SlopTierDefaultModel { param($TierId) 'bundled-model' }
        function Set-SlopDeckStatus { param([AllowEmptyString()][string]$Text) }

        $script:SlopConfigResult = @{ Config = @{ model = 'bundled-model' } }
        $script:DeckModelCatalog = @()
        $script:DeckTierCombo = [pscustomobject]@{ Tag = 'tier-combo'; IsEnabled = $true }
        $script:DeckModelCombo = [pscustomobject]@{ Tag = 'model-combo'; IsEnabled = $false }
        $script:DeckModelRefreshButton = [pscustomobject]@{ Tag = 'refresh'; IsEnabled = $false }

        $script:DeckModelUpdateCalls = 0
        function Set-SlopComboItems {
            param($Combo, [object[]]$Items, [string]$Selected)
            $script:DeckModelUpdateCalls++
            if ($script:DeckModelUpdateCalls -lt 30 -and -not $script:DeckModelUiUpdating) {
                Update-SlopDeckModelUi
            }
        }

        Update-SlopDeckModelUi
        $script:DeckModelUpdateCalls | Should -BeLessThan 5
    }

    It 'ignores programmatic tier selection events in the shared handler' {
        $handlers = [regex]::Match($script:ShellSrc,
            'function Initialize-SlopChatControlHandlers[\s\S]{0,9000}(?=\r?\nfunction )').Value
        $tierHandler = [regex]::Match($handlers,
            '\$tierCombo\.Add_SelectionChanged\(\{[\s\S]{0,800}\}\)').Value
        $tierHandler | Should -Match 'if \(\$script:DeckModelUiUpdating\) \{ return \}'
    }

    It 'routes destinations through the deck instead of a separate overlay' {
        $show = [regex]::Match($script:ShellSrc,
            'function Show-SlopDestination[\s\S]{0,2600}(?=\r?\nfunction )').Value
        $show | Should -Match 'Set-SlopDeckExpandedState -Open \$true'
        $show | Should -Match 'Set-SlopControlDeckSection -Name \$Name'
        $show | Should -Match 'Set-SlopDeckExpandedState -Open \$false'
        $show | Should -Not -Match 'DestinationHost'
    }

    It 'refreshes the switches when Tools opens or the brain is saved' {
        $section = [regex]::Match($script:ShellSrc,
            'function Set-SlopControlDeckSection[\s\S]{0,2600}(?=\r?\nfunction )').Value
        $section | Should -Match 'Initialize-SlopControlDeckToggles'
        $brain = [regex]::Match($script:ShellSrc,
            'function Save-SlopBrain[\s\S]{0,3200}(?=\r?\nfunction )').Value
        $brain | Should -Match 'Initialize-SlopControlDeckToggles'
    }

    It 'summarizes OpenCode tools and skills read-only for Tier 2' {
        . (Join-Path $PSScriptRoot '../src/Slop.OpenCode.ps1')
        $globalCfg = Join-Path $TestDrive 'global.json'
        $projectCfg = Join-Path $TestDrive 'project.json'
        Set-Content -LiteralPath $globalCfg -Value @'
{
  // OpenCode's config is JSONC: comments and trailing commas are legal.
  "model": "opencode/big-pickle",
  "skills": ["C:/skills"],
  "mcp": { "servers": { "exa": { "type": "remote", "url": "https://mcp.exa.ai/a//b" } } },
  "permissions": [ { "action": "read", "resource": "*", "effect": "allow" }, ],
}
'@
        Set-Content -LiteralPath $projectCfg -Value '{"agents":{"sloppy":{"permissions":[{"action":"webfetch","resource":"*","effect":"ask"},{"action":"shell","resource":"git status *","effect":"allow"}]}}}'
        $summary = Get-SlopOpenCodeToolSummary -GlobalConfigPath $globalCfg -ProjectConfigPath $projectCfg
        $summary.Ok | Should -BeTrue
        $summary.Text | Should -Match 'exa'
        $summary.Text | Should -Match 'C:/skills'
        $summary.Text | Should -Match 'webfetch\s+\*\s+->\s+ask'
        $summary.Text | Should -Match 'shell\s+git status \*\s+->\s+allow'
        $summary.Text | Should -Match 'read-only'
        $script:ChatSrc | Should -Match 'x:Name="DeckToolsReadOnlyText"'
    }

    It 'normalizes JSONC without corrupting URL strings' {
        . (Join-Path $PSScriptRoot '../src/Slop.OpenCode.ps1')
        $text = @'
{
  // a line comment
  "url": "https://example.com/a//b",
  /* block comment */
  "list": [1, 2,],
  "nested": { "ok": true, },
}
'@
        $obj = ConvertFrom-SlopJsoncText -Text $text | ConvertFrom-Json
        $obj.url | Should -Be 'https://example.com/a//b'
        @($obj.list).Count | Should -Be 2
        $obj.nested.ok | Should -BeTrue
    }

    It 'throttles catalog refresh and skips it on visibility updates' {
        $refresh = [regex]::Match($script:ShellSrc,
            'function Invoke-SlopModelCatalogRefresh[\s\S]{0,4000}(?=\r?\nfunction )').Value
        $refresh | Should -Match 'Test-SlopCatalogRefreshDue'
        $visibility = [regex]::Match($script:ShellSrc,
            'function Update-SlopControlDeckVisibility[\s\S]{0,2400}(?=\r?\nfunction )').Value
        $visibility | Should -Match 'SkipCatalogRefresh'
    }
}

Describe 'Tier 2 picker resilience' {
    BeforeAll { $script:shell = Get-Content -LiteralPath (Join-Path $PSScriptRoot '..' 'src' 'Slop.ps1') -Raw }

    It 'falls back to the seed list when the catalog is empty' {
        $shell = $script:shell
        $uiBlock = [regex]::Match($shell,
            'function Update-SlopDeckModelUi[\s\S]{0,4600}(?=\r?\nfunction )').Value
        $uiBlock | Should -Match 'Get-SlopTier2SeedModels'
    }

    It 'surfaces a curated reason when the catalog fetch throws' {
        $shell = $script:shell
        $refreshBlock = [regex]::Match($shell,
            'function Invoke-SlopModelCatalogRefresh[\s\S]{0,2600}(?=\r?\nfunction )').Value
        $refreshBlock | Should -Match 'Model catalog unavailable: '
        $refreshBlock | Should -Match 'password'
    }

    It 'saves the canonical provider/id ref for tier 2' {
        $shell = $script:shell
        $saveBlock = [regex]::Match($shell,
            'function Save-SlopDeckModel[\s\S]{0,2400}(?=\r?\nfunction )').Value
        $saveBlock | Should -Match 'Canonical'
    }
}
