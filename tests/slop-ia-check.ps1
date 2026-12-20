#requires -Version 7.6
# Static information-architecture contracts for Sloppy's four destinations.
# No WPF types: these guards run anywhere the CI suite runs.
Describe 'Slop information architecture' {
    BeforeAll {
        $script:ShellSrc = Get-Content (Join-Path $PSScriptRoot '../src/Slop.ps1') -Raw
        $script:WizardSrc = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Onboarding.ps1') -Raw
        $script:ChatSrc = Get-Content (Join-Path $PSScriptRoot '../src/Slop.ChatWindow.ps1') -Raw
        . (Join-Path $PSScriptRoot '../src/Slop.Disclosure.ps1')
        . (Join-Path $PSScriptRoot '../src/Slop.Surfaces.ps1')
    }

    It 'Settings owns app behaviour, not brain or appearance' {
        $settings = [regex]::Match($script:ChatSrc, 'x:Name="SettingsPanel"[\s\S]*?(?=x:Name="CustomizePanel")').Value
        $settings | Should -Match 'Text="\s*Voice"'
        $settings | Should -Match 'Text="\s*Startup behaviour"'
        $settings | Should -Not -Match 'Text="Companion"'
        $settings | Should -Not -Match 'Name, colour and personality are set in Customize\.'
        $settings | Should -Not -Match 'Text="Chat appearance"'
        # The brain picks live in their own named card, scoped by the Brain tests.
        $card = [regex]::Match($script:ChatSrc, 'x:Name="BrainCard"[\s\S]*?(?=x:Name="CustomizePanel")').Value
        $card | Should -Match 'x:Name="BrainTypeCombo"'
    }

    It 'the effective route is read-only text, never a brain editor' {
        $brain = [regex]::Match($script:ChatSrc, 'x:Name="BrainCard"[\s\S]*?(?=x:Name="CustomizePanel")').Value
        $brain | Should -Match 'x:Name="SettingsRouteText"'
        $brain | Should -Not -Match 'TextBox x:Name="SettingsRouteText"'
        $brain | Should -Not -Match 'x:Name="SettingsInstructionsBox"'
        $script:ShellSrc | Should -Not -Match 'SettingsInstructionsBox'
        $script:ShellSrc | Should -Not -Match '\$cfg\.instructions\s*=\s*\[string\]\$Settings'
    }

    It 'Brain keeps raw values behind one read-only-and-editable Advanced expander' {
        $brain = [regex]::Match($script:ChatSrc, 'x:Name="BrainCard"[\s\S]*?(?=x:Name="CustomizePanel")').Value
        $advanced = [regex]::Match($brain, '<Expander Header="Advanced"[\s\S]*?</Expander>').Value
        $advanced | Should -Not -BeNullOrEmpty
        foreach ($id in @('SettingsModelBox','SettingsBaseUrlBox','SettingsAgentIdBox')) {
            $advanced | Should -Match ('x:Name="' + $id + '"[^>]*IsReadOnly="True"')
        }
        foreach ($id in @('BrainProviderBox','BrainEndpointBox','BrainModelBox','BrainAgentIdBox','BrainProfileCombo')) {
            $advanced | Should -Match ('x:Name="' + $id + '"')
        }
        $brain | Should -Not -Match 'Advanced \(brain\)'
    }

    It 'Settings holds exactly two expanders: the brain Advanced and the developer one' {
        $settings = [regex]::Match($script:ChatSrc, 'x:Name="SettingsPanel"[\s\S]*?(?=x:Name="CustomizePanel")').Value
        ([regex]::Matches($settings, '<Expander ')).Count | Should -Be 2
        $settings | Should -Match '<Expander Header="Advanced / developer"'
        $settings | Should -Match 'x:Name="DeckUnderHoodText"'
    }

    It 'Settings no longer writes brain values that Brain owns' {
        $save = [regex]::Match($script:ShellSrc, 'function Save-SlopSettings[\s\S]*?function ').Value
        $save | Should -Not -Match '\$cfg\.model\s*='
        $save | Should -Not -Match '\$cfg\.modelName\s*='
        $save | Should -Not -Match '\$cfg\.openCodeBaseUrl\s*='
        $save | Should -Not -Match '\$cfg\.agentId\s*='
        $save | Should -Match '\$cfg\.voiceMaxSeconds\s*=\s*\$seconds'
    }

    It 'Brain has one tier picker, one model picker and one route line' {
        $brain = [regex]::Match($script:ChatSrc, 'x:Name="BrainCard"[\s\S]*?(?=x:Name="CustomizePanel")').Value
        ([regex]::Matches($brain, 'x:Name="(BrainTypeCombo|DeckTierCombo)"')).Count | Should -Be 1
        ([regex]::Matches($brain, 'x:Name="(BrainModelBox|DeckModelCombo)"')).Count | Should -Be 1
        ([regex]::Matches($brain, 'x:Name="(\w*RouteText|\w*EffectiveText)"')).Count | Should -Be 1
    }

    It 'Brain leads with the effective route and the model picker' {
        $brain = [regex]::Match($script:ChatSrc, 'x:Name="BrainCard"[\s\S]*?(?=x:Name="CustomizePanel")').Value
        $brain | Should -Match 'x:Name="SettingsRouteText"'
        $brain | Should -Match 'x:Name="BrainTypeCombo"'
        $brain | Should -Match 'x:Name="BrainModelBox"'
        $brain.IndexOf('x:Name="SettingsRouteText"') | Should -BeLessThan $brain.IndexOf('x:Name="BrainTypeCombo"')
    }

    It 'Customize is the only writable identity home' {
        $customize = [regex]::Match($script:ChatSrc, 'x:Name="CustomizePanel"[\s\S]*?(?=x:Name="PrivacyPanel")').Value
        $customize | Should -Match 'only place'
        foreach ($id in @('CustomizeNameBox','CustomizeColourCombo','PersonaListBox','CustomizePersonaBox','ChatTransparencySlider')) {
            $customize | Should -Match ('x:Name="' + $id + '"')
        }
        $customize | Should -Match 'x:Name="PersonaPreviewVoiceText"'
        $customize | Should -Match 'x:Name="PersonaEditorPanel"[^>]*Visibility="Collapsed"'
        $customize | Should -Match 'x:Name="PersonaVoiceCountText"'
        $customize | Should -Match 'x:Name="PersonaOverlayCountText"'
        $customize | Should -Not -Match 'x:Name="CustomizePersonalityCombo"'
    }

    It 'Privacy keeps three deletion actions and explains that they cannot be undone' {
        $privacy = [regex]::Match($script:ChatSrc, 'x:Name="PrivacyPanel"[\s\S]*?(?=x:Name="DeckStatusText")').Value
        foreach ($id in @('DeleteConversationButton','DeleteSessionButton','DeleteLocalDataButton','PrivacyStatusText')) {
            $privacy | Should -Match ('x:Name="' + $id + '"')
        }
        $privacy | Should -Match 'cannot be undone'
    }

    It 'Onboarding keeps plain route choices and hides raw setup behind Advanced setup' {
        $script:WizardSrc | Should -Match 'x:Name="BrainBuiltIn"'
        $script:WizardSrc | Should -Match 'x:Name="BrainCustom"'
        $script:WizardSrc | Should -Match 'x:Name="BrainOpenCodeLocal"'
        $script:WizardSrc | Should -Match 'x:Name="BrainOpenCodeRemote"'
        $advanced = [regex]::Match($script:WizardSrc, '<Expander Header="Advanced setup"[\s\S]*?</Expander>').Value
        $advanced | Should -Not -BeNullOrEmpty
        $advanced | Should -Match 'x:Name="EndpointRow"'
        $advanced | Should -Match 'x:Name="OpenCodeRow"'
        $script:WizardSrc | Should -Match 'open Advanced setup'
    }

    It 'owns voice in Settings and brain fields in Brain through the surface contract' {
        $settings = Get-SlopDestinationContract -Name 'Settings'
        $brain = Get-SlopDestinationContract -Name 'Brain'
        @($settings.Editable) | Should -Be @('VoiceEnabledCheck','SpeakRepliesCheck','SpeechVoiceCombo','SpeechRateBox','VoiceLanguageCombo','VoiceMaxSecondsBox','DebugLoggingCheck')
        @($brain.Editable) | Should -Contain 'BrainAgentIdBox'
        @($brain.Editable) | Should -Contain 'BrainModelBox'
        $map = Get-SlopDestinationMap
        $map.Settings | Should -Not -Contain 'Companion'
        $map.Settings | Should -Not -Contain 'Effective route'
        $map.Brain | Should -Contain 'Model (deck)'
        $map.Brain | Should -Contain 'Where answers come from'
        $map.Brain | Should -Contain 'Advanced'
        $map.Customize | Should -Contain 'Chat appearance'
    }

    It 'never reports success into a hidden chat bubble' {
        $script:ShellSrc | Should -Not -Match "Add-SlopThoughtBubble -Text '[^']*saved"
        $script:ShellSrc | Should -Not -Match 'Add-SlopThoughtBubble[\s\S]{0,120}Settings saved'
    }
}
