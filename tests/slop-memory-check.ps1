#requires -Version 7.6
Describe 'Sloppy long-term memory' {
    BeforeAll {
        . (Join-Path $PSScriptRoot '../src/Slop.Tools.ps1')
        $script:Root = Join-Path ([IO.Path]::GetTempPath()) ('slop-memory-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path (Join-Path $script:Root 'topics') -Force | Out-Null
    }
    AfterAll { Remove-Item -LiteralPath $script:Root -Recurse -Force -ErrorAction SilentlyContinue }
    It 'is empty for a missing folder' {
        Get-SlopMemoryDigest -MemoryRoot (Join-Path $script:Root 'nope') -MaxLength 200 | Should -Be ''
    }
    It 'reads state and the topic index, capped' {
        Set-Content -LiteralPath (Join-Path $script:Root 'state.md') -Value ('state ' * 100)
        Set-Content -LiteralPath (Join-Path $script:Root 'index.md') -Value '- topics/journal.md: things I learned'
        Set-Content -LiteralPath (Join-Path $script:Root 'topics/journal.md') -Value 'secret detail'
        $digest = Get-SlopMemoryDigest -MemoryRoot $script:Root -MaxLength 120
        $digest.Length | Should -BeLessOrEqual 120
        $digest | Should -Match 'state'
        $digest | Should -Not -Match 'secret detail'
    }
    It 'resolves a remember command and rejects empty or huge text' {
        (Resolve-SlopRememberCommand -Text '/remember Abir likes tea').Ok | Should -BeTrue
        (Resolve-SlopRememberCommand -Text '/remember Abir likes tea').Text | Should -Be 'Abir likes tea'
        (Resolve-SlopRememberCommand -Text '/remember').Ok | Should -BeFalse
        (Resolve-SlopRememberCommand -Text ('/remember ' + ('x' * 501))).Ok | Should -BeFalse
    }
    It 'appends a dated entry and refreshes the index' {
        $now = [datetime]'2026-12-21T10:00:00'
        $path = Add-SlopMemoryEntry -MemoryRoot $script:Root -Text 'Abir likes tea' -Now $now
        (Get-Content -LiteralPath $path -Raw) | Should -Match '2026-12-21: Abir likes tea'
        (Get-Content -LiteralPath (Join-Path $script:Root 'index.md') -Raw) | Should -Match 'journal'
    }
    It 'wires /remember into the chat command path and the catalogs' {
        $src = Get-Content (Join-Path $PSScriptRoot '../src/Slop.ps1') -Raw
        $src | Should -Match 'Resolve-SlopRememberCommand'
        $src | Should -Match 'Add-SlopMemoryEntry'
        $catalog = Get-Content (Join-Path $PSScriptRoot '../src/Slop.QuickReply.ps1') -Raw
        $catalog | Should -Match '/remember'
    }
}
