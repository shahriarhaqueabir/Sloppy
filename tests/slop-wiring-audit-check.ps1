#requires -Version 7.6
Describe 'Slop wiring audit' {
    BeforeAll {
        Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml
        $script:Root = Split-Path $PSScriptRoot -Parent
        . (Join-Path $script:Root 'src/Slop.Config.ps1')
        . (Join-Path $script:Root 'src/Slop.ChatWindow.ps1')
        . (Join-Path $script:Root 'src/Slop.Onboarding.ps1')

        $script:ShellSrc = Get-Content (Join-Path $script:Root 'src/Slop.ps1') -Raw
        $script:PetXaml = [regex]::Match($script:ShellSrc, '\$xaml = @''\r?\n(?<xaml>.*?)\r?\n''@', 'Singleline').Groups['xaml'].Value
        $script:ChatXaml = Get-SlopChatWindowXaml
        $script:OnboardXaml = [regex]::Match((Get-Content (Join-Path $script:Root 'src/Slop.Onboarding.ps1') -Raw), '<Window[\s\S]*?</Window>').Value
        $script:AllXaml = $script:PetXaml + $script:ChatXaml + $script:OnboardXaml
        $script:AllNames = @([regex]::Matches($script:AllXaml, 'x:Name="(?<n>\w+)"') | ForEach-Object { $_.Groups['n'].Value } | Sort-Object -Unique)
        $script:AllSource = $script:ShellSrc + "`n" + (@(Get-ChildItem (Join-Path $script:Root 'src') -Filter *.ps1 | Where-Object Name -ne 'Slop.ps1' | ForEach-Object { Get-Content $_.FullName -Raw }) -join "`n")
    }

    It 'resolves every FindName target in one of the XAML surfaces' {
        $orphans = @([regex]::Matches($script:AllSource, "FindName\('(?<n>\w+)'\)") |
            ForEach-Object { $_.Groups['n'].Value } | Sort-Object -Unique |
            Where-Object { $script:AllNames -notcontains $_ })
        $orphans | Should -BeNullOrEmpty
    }

    It 'defines every handler action it wires' {
        $referenced = @([regex]::Matches($script:ShellSrc, '\$script:(?<a>\w+Action)\b') | ForEach-Object { $_.Groups['a'].Value } | Sort-Object -Unique)
        $defined = @([regex]::Matches($script:ShellSrc, '\$script:(?<a>\w+Action)\s*=\s*\{') | ForEach-Object { $_.Groups['a'].Value } | Sort-Object -Unique)
        @($referenced | Where-Object { $defined -notcontains $_ }) | Should -BeNullOrEmpty
    }

    It 'never wires the same control event twice' {
        $twice = @([regex]::Matches($script:ShellSrc, "FindName\('(?<n>\w+)'\)\.Add_(?<e>\w+)") |
            ForEach-Object { $_.Groups['n'].Value + '.' + $_.Groups['e'].Value } |
            Group-Object | Where-Object Count -gt 1)
        $twice | Should -BeNullOrEmpty
    }

    It 'resolves every dynamically wired control name' {
        $dynamic = @()
        $dynamic += [regex]::Matches($script:ShellSrc, 'foreach \(\$name in @\((?<list>[^)]+)\)\)') | ForEach-Object {
            $_.Groups['list'].Value -split ',' | ForEach-Object { $_.Trim().Trim("'") } | Where-Object { $_ -match '^\w+$' }
        }
        $dynamic += @('WorkspaceFilesToggle','WebAccessToggle','ShellCommandsToggle','SkillsPluginsToggle','SubagentsTasksToggle','ExternalFoldersToggle','SystemToolsToggle')
        $dynamic += [regex]::Matches((Get-Content (Join-Path $script:Root 'src/Slop.ControlDeck.ps1') -Raw), 'Deck\w+Button') | ForEach-Object { $_.Value }
        $dynamic += [regex]::Matches((Get-Content (Join-Path $script:Root 'src/Slop.Surfaces.ps1') -Raw), "'(?<n>\w+(?:Back|Button))'") | ForEach-Object { $_.Groups['n'].Value }
        @($dynamic | Sort-Object -Unique | Where-Object { $script:AllNames -notcontains $_ }) | Should -BeNullOrEmpty
    }

    It 'keeps every captured control variable live' {
        # A capture that is never read again is dead weight: drop the variable,
        # not the control. Uses are counted by bare name too because functions
        # run in script scope and read $Name, not $script:Name.
        $captures = @{}
        foreach ($m in [regex]::Matches($script:ShellSrc, '\$script:(?<v>\w+) = (?:\$Target|\$window|\[)?.*?FindName\(''(?<n>\w+)''\)')) {
            $captures[$m.Groups['v'].Value] = $m.Groups['n'].Value
        }
        foreach ($m in [regex]::Matches($script:ShellSrc, '\$script:(?<v>\w+) = \$script:PetControls\.(?<n>\w+)')) {
            $captures[$m.Groups['v'].Value] = $m.Groups['n'].Value
        }
        $dead = @()
        foreach ($v in ($captures.Keys | Sort-Object)) {
            $uses = ([regex]::Matches($script:AllSource, '\$(?:script:)?' + [regex]::Escape($v) + '\b')).Count
            $nulls = ([regex]::Matches($script:AllSource, '\$(?:script:)?' + [regex]::Escape($v) + '\s*=\s*\$null')).Count
            if (($uses - $nulls - 1) -le 0) { $dead += $v }
        }
        $dead | Should -BeNullOrEmpty
    }
}
