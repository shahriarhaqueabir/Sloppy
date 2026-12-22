#requires -Version 7.6
Describe 'Slop installer contracts' {
    BeforeAll {
        $root = Split-Path $PSScriptRoot -Parent
    }

    It 'pins both large assets with a destination and SHA-256' {
        $manifest = Get-Content (Join-Path $root 'tools/slop-assets.json') -Raw | ConvertFrom-Json
        $manifest.version | Should -Be 1
        $manifest.PSObject.Properties.Name | Should -Not -Contain 'release'
        $manifest.PSObject.Properties.Name | Should -Not -Contain 'baseUrl'
        @($manifest.assets).Count | Should -Be 2
        foreach ($a in $manifest.assets) {
            $a.sha256 | Should -Match '^[0-9A-F]{64}$'
            $a.destination | Should -Not -Match '^\.'
            $a.url | Should -Match '^https://'
        }
        ($manifest.assets | Where-Object { $_.name -eq 'gemma-4-E2B_q4_0-it.gguf' }).url |
            Should -Match '^https://huggingface\.co/google/gemma-4-E2B-it-qat-q4_0-gguf/'
        @($manifest.assets.name) | Should -Be @('gemma-4-E2B_q4_0-it.gguf','ggml-small.bin')
    }

    It 'hashes the actual bundled asset sizes' {
        $manifest = Get-Content (Join-Path $root 'tools/slop-assets.json') -Raw | ConvertFrom-Json
        $model = $manifest.assets | Where-Object { $_.name -eq 'gemma-4-E2B_q4_0-it.gguf' }
        $model.bytes | Should -Be 3349516256
        $model.sha256 | Should -Be 'FA401B55B07EE70A54C6DAE3903C783A6E65064312529EA57175CB5F8DEC6634'
        $whisper = $manifest.assets | Where-Object { $_.name -eq 'ggml-small.bin' }
        $whisper.bytes | Should -Be 487601967
        $whisper.sha256 | Should -Be '1BE3A9B2063867B937E64E2EC7483364A79917E157FA98C5D94B5C1FFFEA987B'
    }

    It 'fetches assets headlessly with checksum verification' {
        $src = Get-Content (Join-Path $root 'tools/slop-fetch-assets.ps1') -Raw
        $src | Should -Match 'Invoke-WebRequest'
        $src | Should -Match 'Get-FileHash .* -Algorithm SHA256'
        $src | Should -Match 'SLOP_TEST_ASSET_FIXTURES'
        $src | Should -Match '\.part'
        $src | Should -Match 'exit 1'
    }

    It 'uses Inno Setup with a user-chosen folder and an unchecked desktop task' {
        $iss = Get-Content (Join-Path $root 'installer/Sloppy.iss') -Raw
        $iss | Should -Match 'DefaultDirName=\{autopf\}\\Sloppy'
        $iss | Should -Match 'PrivilegesRequired=lowest'
        $iss | Should -Match 'Name: desktopicon;.*Flags: unchecked'
        $iss | Should -Match '\{autodesktop\}\\Sloppy'
        $iss | Should -Match '\{group\}\\Sloppy'
        $iss | Should -Match '/DIR=' # documented in the installer comment header
    }

    It 'ships the hardened OpenCode agent fallback config' {
        $iss = Get-Content (Join-Path $root 'installer/Sloppy.iss') -Raw
        $iss | Should -Match '\.opencode\\\*"; DestDir: "\{app\}\\\.opencode"'
        Test-Path -LiteralPath (Join-Path $root '.opencode/opencode.jsonc') | Should -BeTrue
    }

    It 'bundles the tracked identity pack in the app root' {
        $iss = Get-Content (Join-Path $root 'installer/Sloppy.iss') -Raw
        $iss | Should -Match 'Source: "\.\.\\agent\\\*"; DestDir: "\{app\}\\agent"; Flags: ignoreversion recursesubdirs createallsubdirs'
        foreach ($rel in @('agent/SLOPPY.md', 'agent/BRAND.md', 'agent/abilities/companion-voice.md')) {
            Test-Path -LiteralPath (Join-Path $root $rel) | Should -BeTrue
        }
    }

    It 'uses the Sloppy icon for setup, shortcuts and uninstall' {
        $iss = Get-Content (Join-Path $root 'installer/Sloppy.iss') -Raw
        $iss | Should -Match 'SetupIconFile=.*sloppy\.ico'
        $iss | Should -Match 'UninstallDisplayIcon=.*sloppy\.ico'
        ([regex]::Matches($iss, 'IconFilename: "\{app\}\\assets\\sloppy\.ico"')).Count | Should -Be 2
        Test-Path -LiteralPath (Join-Path $root 'assets/sloppy.ico') | Should -BeTrue
    }

    It 'launches headlessly and protects user data on uninstall' {
        $iss = Get-Content (Join-Path $root 'installer/Sloppy.iss') -Raw
        $iss | Should -Match '\{sys\}\\wscript\.exe'
        $iss | Should -Match 'run\.vbs'
        $iss | Should -Match 'Name: "?\{app\}\\data"?; Flags: uninsneveruninstall'
        $iss | Should -Match 'CurStepChanged'
        $iss | Should -Match 'SW_HIDE'
        $iss | Should -Not -Match 'pwsh\.exe""' # no direct PowerShell shortcut
    }

    It 'boots PowerShell before the post-install helper' {
        $iss = Get-Content (Join-Path $root 'installer/Sloppy.iss') -Raw
        $iss | Should -Match 'EnsureSlopPowerShell'
        $iss | Should -Match 'Microsoft\.PowerShell'
        $iss | Should -Match 'slop-fetch-assets\.ps1'
        $iss | Should -Match 'GetPreviousSlopInstallRoot'
        $iss | Should -Match '\.sloppy-install\.json'
        $iss | Should -Match 'Key := ExpandConstant'
        $iss | Should -Match "FileSearch\('pwsh\.exe'"
        $iss | Should -Match 'GetVersionNumbers'
        $iss | Should -Match 'SlopPowerShellVersionOk'
        $iss | Should -Not -Match 'FileOrCmdExists|ACS_Quote'
    }

    It 'bundles only runtime source directories that exist in the repo' {
        $iss = Get-Content (Join-Path $root 'installer/Sloppy.iss') -Raw
        $missing = @()
        foreach ($m in [regex]::Matches($iss, '(?m)^Source: "\.\.\\([^"*]+)\\\*"')) {
            $rel = $m.Groups[1].Value
            if (-not (Test-Path -LiteralPath (Join-Path $root $rel))) { $missing += $rel }
        }
        @($missing).Count | Should -Be 0
    }

    It 'maps the documented one-liner parameters to Inno switches with a git bootstrap fallback' {
        $src = Get-Content (Join-Path $root 'install.ps1') -Raw
        $src | Should -Match 'param\('
        $src | Should -Match '\[string\]\$InstallDir'
        $src | Should -Match '\[switch\]\$DesktopShortcut'
        $src | Should -Match '/DIR='
        $src | Should -Match '/TASKS=desktopicon'
        $src | Should -Match '/VERYSILENT'
        $src | Should -Match 'SloppySetup\.exe'
        # No release ships a setup exe today, so the bootstrap must exist.
        $src | Should -Match 'function Install-SlopFromGit'
        $src | Should -Match 'git clone'
        $src | Should -Match 'lfs pull'
        $src | Should -Match 'slop-fetch-assets\.ps1'
        $src | Should -Match 'slop-assets\.json'
    }

    It 'launches from the script folder with no console window' {
        $vbs = Get-Content (Join-Path $root 'run.vbs') -Raw
        $vbs | Should -Match 'WScript\.ScriptFullName'
        $vbs | Should -Match '-WindowStyle Hidden'
        $vbs | Should -Match ', 0, False'
        $cmd = Get-Content (Join-Path $root 'run.cmd') -Raw
        $cmd | Should -Match 'wscript "%~dp0run\.vbs"'
    }

    It 'ships the Windows Script Host fallback launcher' {
        $iss = Get-Content (Join-Path $root 'installer/Sloppy.iss') -Raw
        $iss | Should -Match 'Source: "\.\.\\run-ps\.cmd"; DestDir: "\{app\}"'
        $runPs = Get-Content (Join-Path $root 'run-ps.cmd') -Raw
        $runPs | Should -Match 'pwsh'
        $runPs | Should -Match 'src\\Slop\.ps1'
        $runPs | Should -Match 'ExecutionPolicy Bypass'
    }

    It 'bootstraps with Windows PowerShell when pwsh is absent' {
        $cmd = Get-Content (Join-Path $root 'install.cmd') -Raw
        $cmd | Should -Match 'where pwsh'
        $cmd | Should -Match 'set "SLOP_PS=powershell"'
        $cmd | Should -Match '%SLOP_PS% -NoProfile'
        $cmd | Should -Match 'scriptblock\]::Create'
    }

    It 'builds and publishes the installer from a tag' {
        $wf = Get-Content (Join-Path $root '.github/workflows/release.yml') -Raw
        $wf | Should -Match 'on:'
        $wf | Should -Match 'tags:'
        $wf | Should -Match 'InnoSetup'
        $wf | Should -Match '--version 6\.5\.4'
        $wf | Should -Match 'ISCC\.exe'
        $wf | Should -Match 'slop-fetch-assets\.ps1'
        $wf | Should -Match 'SLOP_TEST_ASSET_FIXTURES'
        $wf | Should -Match 'gh release view'
        $wf | Should -Match 'gh release create'
        $wf | Should -Match 'gh release upload'
        $wf | Should -Match 'SHA256SUMS\.txt'
        $wf | Should -Match 'lfs: true'
    }

    It 'confines asset destinations to the install root' {
        $src = Get-Content (Join-Path $root 'tools/slop-fetch-assets.ps1') -Raw
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
        $fn = $ast.Find({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                $node.Name -eq 'Resolve-SlopAssetDestination'
        }, $true)
        $fn | Should -Not -BeNullOrEmpty
        . ([scriptblock]::Create($fn.Extent.Text))
        $installRoot = Join-Path $TestDrive 'install-root'
        New-Item -ItemType Directory -Path $installRoot -Force | Out-Null
        Resolve-SlopAssetDestination -Root $installRoot -Destination 'runtime\models\brain.gguf' |
            Should -Not -BeNullOrEmpty
        Resolve-SlopAssetDestination -Root $installRoot -Destination '..\escape.bin' |
            Should -BeNullOrEmpty
        Resolve-SlopAssetDestination -Root $installRoot -Destination 'runtime\..\..\escape.bin' |
            Should -BeNullOrEmpty
    }

    It 'records the compiled installer hash in the release checksums' {
        $wf = Get-Content (Join-Path $root '.github/workflows/release.yml') -Raw
        $wf | Should -Match 'Get-FileHash[^\r\n]*SloppySetup\.exe'
        $wf | Should -Match 'Add-Content SHA256SUMS\.txt'
    }

    It 'verifies SloppySetup.exe against the published SHA-256 before running it' {
        $src = Get-Content (Join-Path $root 'install.ps1') -Raw
        $src | Should -Match 'SHA256SUMS\.txt'
        $verifyAt = $src.IndexOf('Test-SlopSetupChecksum -SetupPath $setup')
        $runAt = $src.IndexOf('Start-Process -FilePath $setup')
        $verifyAt | Should -BeGreaterThan -1
        $runAt | Should -BeGreaterThan $verifyAt
    }

    It 'rejects a setup exe whose hash does not match the sums file' {
        $src = Get-Content (Join-Path $root 'install.ps1') -Raw
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
        $fn = $ast.Find({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                $node.Name -eq 'Test-SlopSetupChecksum'
        }, $true)
        $fn | Should -Not -BeNullOrEmpty
        . ([scriptblock]::Create($fn.Extent.Text))

        $file = Join-Path $TestDrive 'SloppySetup.exe'
        Set-Content -LiteralPath $file -Value 'setup payload'
        $good = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash

        Test-SlopSetupChecksum -SetupPath $file -SumsText "$good  SloppySetup.exe" | Should -BeTrue
        Test-SlopSetupChecksum -SetupPath $file -SumsText "$good *SloppySetup.exe" | Should -BeTrue
        Test-SlopSetupChecksum -SetupPath $file -SumsText (('0' * 64) + "  SloppySetup.exe") | Should -BeFalse
        Test-SlopSetupChecksum -SetupPath $file -SumsText "$good  other.exe" | Should -BeFalse
        Test-SlopSetupChecksum -SetupPath $file -SumsText '' | Should -BeFalse
        Test-SlopSetupChecksum -SetupPath (Join-Path $TestDrive 'missing.exe') -SumsText "$good  SloppySetup.exe" | Should -BeFalse
    }
    It 'keeps the site copies of the icon assets identical to the app root' {
        foreach ($asset in 'sloppy.ico', 'sloppy.png', 'sloppy-green.png', 'sloppy-plum.png', 'sloppy-jump.png', 'sloppy-demo-1.gif', 'sloppy-demo-2.gif') {
            (Get-FileHash (Join-Path $root "assets/$asset")).Hash |
                Should -Be (Get-FileHash (Join-Path $root "site/assets/$asset")).Hash
        }
    }
    It 'serves the whisper model from the official whisper.cpp repository' {
        $manifest = Get-Content (Join-Path $root 'tools/slop-assets.json') -Raw | ConvertFrom-Json
        ($manifest.assets | Where-Object name -eq 'ggml-small.bin').url |
            Should -Match '^https://huggingface\.co/ggerganov/whisper\.cpp/'
    }
    It 'detects a Store-installed pwsh by running it, not only by file version' {
        $iss = Get-Content (Join-Path $root 'installer/Sloppy.iss') -Raw
        $iss | Should -Match 'PSVersionTable\.PSVersion'
    }
}
