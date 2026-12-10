#requires -Version 7.6
Describe 'Slop.OpenCodeProfile' {
    BeforeAll {
        . (Join-Path $PSScriptRoot '../src/Slop.OpenCodeProfile.ps1')
    }
    It 'generates a deny-first companion profile' {
        $cfg = New-SlopControlledConfig -Profile 'companion' -AgentId 'sloppy' -Model 'beam-free'
        $cfg.permissions[0].effect | Should -Be 'deny'
        $cfg.agents.sloppy.permissions | Should -Not -BeNullOrEmpty
    }
    It 'includes hard-deny policies' {
        $cfg = New-SlopControlledConfig -Profile 'power' -AgentId 'sloppy' -Model 'beam-free'
        # @(...) is required: a lone hashtable's .Count is its key count, not 1.
        @($cfg.policies | Where-Object { $_.action -eq 'tool.use' -and $_.effect -eq 'deny' }).Count |
            Should -BeGreaterThan 0
        $json = $cfg | ConvertTo-Json -Depth 8 -Compress
        $json | Should -Match '169\.254\.169\.254'
        $json | Should -Match 'service\.json'
    }
    It 'fails closed when a broad allow survives in live rules' {
        $generated = New-SlopControlledConfig -Profile 'companion' -AgentId 'sloppy' -Model 'beam-free'
        $live = @(@{ action='*'; resource='*'; effect='allow' })
        $result = Test-SlopEffectivePermissions -GeneratedConfig $generated -LiveRules $live -SavedGrants @() -EffectivePolicies @()
        $result.Ok | Should -BeFalse
        $result.Reasons -join ' ' | Should -Match 'unbounded allow'
    }
    It 'fails closed on a saved edit-all grant' {
        $generated = New-SlopControlledConfig -Profile 'companion' -AgentId 'sloppy' -Model 'beam-free'
        $grants = @(@{ action='edit'; resource='*'; effect='allow' })
        $result = Test-SlopEffectivePermissions -GeneratedConfig $generated -LiveRules @() -SavedGrants $grants -EffectivePolicies @()
        $result.Ok | Should -BeFalse
        $result.Reasons -join ' ' | Should -Match 'saved grant'
    }
    It 'fails closed when hard-deny policies are missing' {
        $generated = New-SlopControlledConfig -Profile 'companion' -AgentId 'sloppy' -Model 'beam-free'
        $generated.policies = @()
        $result = Test-SlopEffectivePermissions -GeneratedConfig $generated -LiveRules @() -SavedGrants @() -EffectivePolicies @()
        $result.Ok | Should -BeFalse
        $result.Reasons -join ' ' | Should -Match 'hard-deny'
    }
    It 'gives Workspace only the chosen read-only folders' {
        $cfg = New-SlopControlledConfig -Profile 'workspace' -AgentId 'sloppy' -Model 'beam-free' -WorkspaceFolders @('D:/notes/*')
        @($cfg.permissions | Where-Object { $_.action -eq 'external_directory' -and $_.resource -eq 'D:/notes/*' }).Count |
            Should -Be 1
        @($cfg.permissions | Where-Object { $_.action -eq 'shell' -and $_.effect -eq 'allow' }).Count |
            Should -Be 0
    }
    It 'hard-denies every private fetch target and known credential store' {
        $cfg = New-SlopControlledConfig -Profile 'companion' -AgentId 'sloppy' -Model 'beam-free'
        $rules = @($cfg.permissions)
        foreach ($p in @('*127.0.0.1*','*localhost*','*169.254.169.254*','*file://*',
                         '*[::1]*','*://127.*','*metadata.google.internal*','*100.100.100.200*','*0.0.0.0*')) {
            @($rules | Where-Object { $_.action -eq 'webfetch' -and $_.resource -ceq $p -and $_.effect -eq 'deny' }).Count |
                Should -Be 1 -Because $p
        }
        foreach ($p in @('**/.ssh/*','**/.aws/*','**/.kube/*','**/.netrc','**/.git-credentials',
                         '**/.docker/config.json','**/.config/gh/hosts.yml','**/*.pem','**/.password-store/*')) {
            @($rules | Where-Object { $_.action -eq 'read' -and $_.resource -ceq $p -and $_.effect -eq 'deny' }).Count |
                Should -Be 1 -Because $p
        }
        # Deny-all stays first; the credential denies stay last so they win.
        $rules[0].action | Should -Be '*'
        $rules[0].resource | Should -Be '*'
        $rules[$rules.Count - 1].effect | Should -Be 'deny'
    }
    It 'never proposes an Allow always grant' {
        (Get-SlopProfileApprovalModes) -join ',' | Should -Be 'once,reject'
    }
    It 'generates capability-specific allows without broad grants' {
        $t = @{
            workspaceFiles = $false; webAccess = $false; shellCommands = $false
            skillsPlugins = $false; subagentsTasks = $false; externalFolders = $true
        }
        $cfg = New-SlopControlledConfig -CapabilityToggles $t -AgentId 'sloppy' -Model 'beam-free'
        @($cfg.permissions | Where-Object { $_.action -eq 'external_directory' -and $_.resource -eq '*' }).Count |
            Should -Be 0
        $json = $cfg | ConvertTo-Json -Depth 8 -Compress
        $json | Should -Match 'service\.json'
        $json | Should -Match '169\.254\.169\.254'
    }
}
