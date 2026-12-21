#requires -Version 7.6
Describe 'Slop.Onboarding' {
    BeforeAll {
        . (Join-Path $PSScriptRoot '../src/Slop.Config.ps1')
        . (Join-Path $PSScriptRoot '../src/Slop.Personas.ps1')
        . (Join-Path $PSScriptRoot '../src/Slop.Route.ps1')
        . (Join-Path $PSScriptRoot '../src/Slop.Dialogs.ps1')
        . (Join-Path $PSScriptRoot '../src/Slop.Onboarding.ps1')
    }

    It 'offers the persona library with non-empty live preview copy' {
        $presets = @(Get-SlopPersonaPresets)
        $presets.Count | Should -BeGreaterOrEqual 4
        foreach ($id in @('calm', 'curious', 'playful', 'professional')) { @($presets.Id) | Should -Contain $id }
        foreach ($p in $presets) {
            [string]::IsNullOrWhiteSpace([string]$p.Label) | Should -BeFalse
            [string]::IsNullOrWhiteSpace([string]$p.Sample) | Should -BeFalse
        }
    }

    It 'produces a distinct voice for every preset' {
        $presets = @(Get-SlopPersonaPresets)
        $voices = @($presets | ForEach-Object { Get-SlopPersonalityVoice -Personality $_.Id })
        ($voices | Select-Object -Unique).Count | Should -Be $presets.Count
    }

    It 'generates the swatches from the config palette and keeps the honest brain note' {
        $src = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Onboarding.ps1') -Raw
        $src | Should -Match 'Get-SlopIdentityColors'
        $src | Should -Match 'Get-SlopIdentityColor -ColorKey'
        $src | Should -Match 'foreach \(\$entry in \(Get-SlopIdentityColors\)'
        $src | Should -Not -Match 'BrainNote'
        $src | Should -Match 'Choose where answers come from\. Built-in works offline'
        $src | Should -Match 'BrainCustom'
        $src | Should -Match 'BrainOpenCodeLocal'
        $src | Should -Match 'BrainOpenCodeRemote'
    }

    It 'returns a complete fallback result when a first run is dismissed' {
        $result = New-SlopFallbackOnboardingResult -Config @{ name = 'Pip' }
        (Test-SlopConfig -Config $result).Ok | Should -BeTrue
        # personaText is the user overlay only; with nothing typed it stays
        # empty and the preset voice is composed at runtime.
        $result.personaText | Should -Be ''
        $result.personality | Should -Be 'calm'
        $result.brain | Should -Be 'builtin'
    }

    It 'keeps four screens and exposes voice controls on Screen 4' {
        $src = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Onboarding.ps1') -Raw
        $src | Should -Match 'x:Name="Screen4"'
        $src | Should -Match 'x:Name="VoiceEnabledCheck"'
        $src | Should -Match 'x:Name="VoiceLanguageCombo"'
        $src | Should -Match 'x:Name="VoiceReadyText"'
        $src | Should -Match 'Get-SlopWhisperLanguages'
        $src | Should -Match 'Get-SlopVoiceReadinessText -Config \$Config'
        $src | Should -Match '<Expander Header="Advanced setup"'
        $src | Should -Match 'open Advanced setup'
        $src | Should -Not -Match 'ValidateRange\(1,5\)'
    }

    It 'writes voice settings from the wizard into the version 3 result' {
        $src = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Onboarding.ps1') -Raw
        $src | Should -Match '\$result\.voiceEnabled = \[bool\]\$VoiceEnabledCheck\.IsChecked'
        $src | Should -Match '\$result\.whisperLanguage = \(\[string\]\$VoiceLanguageCombo\.SelectedItem\)\.Trim\(\)\.ToLowerInvariant\(\)'
        $fallback = New-SlopFallbackOnboardingResult -Config @{ name = 'Pip'; voiceEnabled = $true }
        (Test-SlopConfig -Config $fallback).Ok | Should -BeTrue
        $fallback.version | Should -Be 3
        $fallback.voiceEnabled | Should -BeTrue
        $fallback.whisperLanguage | Should -Be 'auto'
    }

    It 'does not offer a paid-provider checkbox' {
        $src = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Onboarding.ps1') -Raw
        $src | Should -Not -Match 'PaidProvider'
        $src | Should -Not -Match 'providerTier'
        $src | Should -Not -Match 'opencode-paid'
    }

    It 'pre-fills the OpenCode model from the Tier 2 default' {
        $src = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Onboarding.ps1') -Raw
        $src | Should -Match "Get-SlopTierDefaultModel -TierId 'tier-2'"
        $src | Should -Not -Match "Get-SlopBrainModelOptions -Brain 'opencode'\[0\]"
        Get-SlopTierDefaultModel -TierId 'tier-2' | Should -Be 'big-pickle'
    }

    It 'documents exactly two UI tiers with honest route and full-deck behavior' {
        $docs = Get-Content (Join-Path $PSScriptRoot '../docs/architecture.md') -Raw
        $docs | Should -Match 'exactly two UI tiers'
        $docs | Should -Not -Match 'Tier 3'
        $docs | Should -Match 'Tier 1'
        $docs | Should -Match 'app-root'
        $docs | Should -Match 'gemma-4-E2B_q4_0-it\.gguf'
        $docs | Should -Match 'local llama\.cpp loopback'
        $docs | Should -Match 'Tier 2'
        $docs | Should -Match 'loopback OpenCode service'
        $docs | Should -Match 'sloppy agent'
        $docs | Should -Match 'defaults to `big-pickle`'
        $docs | Should -Match 'expanded deck hides chat'
        $docs | Should -Match 'without an inner scrollbar'
    }

    It 'keeps onboarding and docs free of provider pricing and sensitive transport details' {
        $onboarding = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Onboarding.ps1') -Raw
        $onboarding | Should -Not -Match 'PaidProvider'
        $onboarding | Should -Not -Match 'providerTier'
        $onboarding | Should -Not -Match 'opencode-paid'
        $onboarding | Should -Not -Match 'priceTier'
        $docs = Get-Content (Join-Path $PSScriptRoot '../docs/architecture.md') -Raw
        $docs | Should -Not -Match 'providerID'
        $docs | Should -Not -Match 'x-opencode-org-id|orgId'
        $docs | Should -Not -Match 'OPENCODE_PASSWORD'
        $docs | Should -Not -Match 'C:\\Users\\'
    }

    It 'rounds colour swatches with a Button template instead of an unsupported CornerRadius property' {
        $src = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Onboarding.ps1') -Raw
        $src | Should -Not -Match '\$swatch\.CornerRadius\s*='
        $src | Should -Match 'x:Key="SlopSwatchButton"'
        $src | Should -Match 'CornerRadius="15"'
        $src | Should -Match '\$swatch\.Template = \$dlg\.Resources\[''SlopSwatchButton''\]'
        $src | Should -Match '\$swatch\.Style = \$dlg\.Resources\[''SlopButton''\]'
        $src | Should -Not -Match '\$swatch\.Style = \$window\.Resources'
    }

    It 'never reads a function-local XAML variable from an event handler' {
        $src = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Onboarding.ps1') -Raw
        $src | Should -Match '\$script:PreviewPea = \$dlg\.FindName\(''PreviewPea''\)'
        $src | Should -Match '\$script:SampleLine = \$dlg\.FindName\(''SampleLine''\)'
        $src | Should -Match '\$script:PreviewPea\.Fill ='
        $src | Should -Match '\$script:SampleLine\.Text ='
        $src | Should -Not -Match '(?m)^\s+\$PreviewPea\.Fill ='
        $src | Should -Not -Match '(?m)^\s+\$SampleLine\.Text ='
    }

    It 'binds every named wizard control that code uses before touching it' {
        $src = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Onboarding.ps1') -Raw
        $names = @([regex]::Matches($src, 'x:Name="([A-Za-z][A-Za-z0-9]*)"') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
        $names.Count | Should -BeGreaterThan 20
        $unbound = @()
        foreach ($name in $names) {
            if ($name -match '^Screen[1-4]$') { continue }
            if ($src -notmatch ('\$' + [regex]::Escape($name) + '\b')) { continue }
            $binding = '\${0}\s*=\s*\$dlg\.FindName\([\x27]{0}[\x27]\)' -f $name
            if ($src -notmatch $binding) { $unbound += $name }
        }
        $unbound | Should -Be @()
    }

    It 'shows persona taglines and keeps profiles out of the persona list' {
        $src = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Onboarding.ps1') -Raw
        $src | Should -Match 'PresetList'
        $src | Should -Match '\$preset\.Tagline'
        $src | Should -Not -Match 'foreach \(\$preset in Get-SlopPersonalities\) \{ \$ProfileCombo\.Items\.Add'
    }

    It 'walks the conversation phases in order' {
        $src = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Onboarding.ps1') -Raw
        $order = @('x:Name="Screen1"', 'x:Name="Screen2"', 'x:Name="ProfileNameBox"', 'x:Name="Screen3"', 'x:Name="NameBox"',
                   'x:Name="Screen4"', 'x:Name="BrainBuiltIn"', 'x:Name="Screen5"', 'x:Name="VoiceEnabledCheck"',
                   'x:Name="Screen6"', 'x:Name="AbilitiesList"', 'x:Name="Screen7"', 'x:Name="TutorialText"')
        $last = -1
        foreach ($needle in $order) {
            $i = $src.IndexOf($needle)
            $i | Should -BeGreaterThan $last -Because "$needle comes after the previous phase"
            $last = $i
        }
    }
    It 'requires a profile name on the you step' {
        $src = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Onboarding.ps1') -Raw
        $src | Should -Match 'Number -eq 2[\s\S]{0,400}ProfileNameBox'
    }
    It 'saves the profile and the config together on finish' {
        $shell = Get-Content (Join-Path $PSScriptRoot '../src/Slop.ps1') -Raw
        $save = [regex]::Match($shell, 'function Save-SlopOnboardingResult[\s\S]{0,1600}(?=\r?\nfunction )').Value
        $save | Should -Match 'Write-SlopProfile'
        $save | Should -Match 'Write-SlopConfig'
        $save | Should -Match 'Sync-SlopRuntimeIdentity'
    }
    It 'offers the abilities with plain labels' {
        $src = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Onboarding.ps1') -Raw
        $src | Should -Match 'Get-SlopCapabilityToggleMap'
        $src | Should -Match 'Read files in my workspace'
    }
    It 'welcomes with art and ends with the tutorial' {
        $src = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Onboarding.ps1') -Raw
        $src | Should -Match 'x:Name="WelcomeArt"'
        $src | Should -Match 'Start chatting'
    }
    It 'guards DialogResult so a repeat click after close cannot throw' {
        $open = [pscustomobject]@{ IsVisible = $true; DialogResult = $null }
        Set-SlopDialogResult -Dialog $open -Value $true
        $open.DialogResult | Should -BeTrue
        $closed = [pscustomobject]@{ IsVisible = $false; DialogResult = $null }
        { Set-SlopDialogResult -Dialog $closed -Value $true } | Should -Not -Throw
        $closed.DialogResult | Should -BeNullOrEmpty
        { Set-SlopDialogResult -Dialog $null -Value $true } | Should -Not -Throw
    }
    It 'never assigns DialogResult outside the guard' {
        $onb = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Onboarding.ps1') -Raw
        $shell = Get-Content (Join-Path $PSScriptRoot '../src/Slop.ps1') -Raw
        $dialogs = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Dialogs.ps1') -Raw
        ([regex]::Matches($onb, '\.DialogResult\s*=')).Count | Should -Be 0
        ([regex]::Matches($shell, '\.DialogResult\s*=')).Count | Should -Be 0
        ([regex]::Matches($dialogs, '\.DialogResult\s*=')).Count | Should -Be 1
    }
    It 'offers timezone and language choices as dropdowns, not free text' {
        $src = Get-Content (Join-Path $PSScriptRoot '../src/Slop.Onboarding.ps1') -Raw
        $src | Should -Match '<ComboBox x:Name="ProfileTimezoneBox"'
        $src | Should -Match '<ComboBox x:Name="ProfileLanguagesBox"'
        $src | Should -Match 'Get-SlopProfileLanguageChoices'
        $src | Should -Match 'GetSystemTimeZones'
    }
}
