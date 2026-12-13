#requires -Version 7.6
Describe 'Slop pane movement' {
    BeforeAll {
        . (Join-Path $PSScriptRoot '../src/Slop.PaneMovement.ps1')
        . (Join-Path $PSScriptRoot '../src/Slop.ChatWindow.ps1')
    }

    It 'fills the whole work area for Full mode' {
        $wa = @{ X = 0; Y = 0; Width = 1920; Height = 1040 }
        $r = Get-SlopFullPaneRect -WorkArea $wa
        $r.Left | Should -Be 0
        $r.Top | Should -Be 0
        $r.Width | Should -Be 1920
        $r.Height | Should -Be 1040
    }

    It 'keeps a full pane on a second monitor' {
        $wa = @{ X = 1920; Y = 0; Width = 1280; Height = 720 }
        $r = Get-SlopFullPaneRect -WorkArea $wa
        $r.Left | Should -Be 1920
        $r.Top | Should -Be 0
        $r.Width | Should -Be 1280
        $r.Height | Should -Be 720
    }

    It 'moves a pane by a drag delta and clamps it inside the work area' {
        $wa = @{ X = 0; Y = 0; Width = 1920; Height = 1040 }
        $r = Get-SlopMovedPaneRect -Rect @{ Left = 112; Top = 72; Width = 760; Height = 540 } `
            -DeltaX 2000 -DeltaY -500 -WorkArea $wa
        $r.Left | Should -Be 1160
        $r.Top | Should -Be 0
        $r.Width | Should -Be 760
        $r.Height | Should -Be 540
    }

    It 'keeps the pet visible and interactive in Extended but hidden in Full' {
        $extended = Get-SlopPanePetState -ChatMode Extended -ChatOpen $true
        $extended.Visible | Should -BeTrue
        $extended.Interactive | Should -BeTrue
        $extended.Topmost | Should -BeTrue

        $full = Get-SlopPanePetState -ChatMode Full -ChatOpen $true
        $full.Visible | Should -BeFalse
        $full.Interactive | Should -BeFalse
        $full.Topmost | Should -BeFalse
    }

    It 'restores the stored pet rect unchanged when Full closes' {
        $stored = @{ Left = 412; Top = 390; Width = 484; Height = 330 }
        $restored = Get-SlopRestoredPetRect -StoredRect $stored
        $restored.Left | Should -Be 412
        $restored.Top | Should -Be 390
        $restored.Width | Should -Be 484
        $restored.Height | Should -Be 330
    }

    It 'exposes a drag grip helper that preserves pane size' {
        $grip = Get-SlopChatDragGripRect -Width 760 -Height 540
        $grip.Left | Should -Be 0
        $grip.Top | Should -Be 0
        $grip.Width | Should -Be 760
        $grip.Height | Should -Be 32
    }

    It 'offsets the opening chat away from a pinned pet' {
        $wa = @{ X = 0; Y = 0; Width = 1920; Height = 1040 }
        $pet = @{ Left = 412; Top = 390; Width = 484; Height = 330 }
        $r = Get-SlopPinnedAwareChatRect -PetRect $pet `
            -RequestedRect @{ Left = 380; Top = 360; Width = 760; Height = 540 } -WorkArea $wa
        $r.Left | Should -Be 912
        $r.Top | Should -Be 360
        $r.Width | Should -Be 760
        $r.Height | Should -Be 540
        ($r.Left + $r.Width) | Should -BeLessThan ($wa.X + $wa.Width)
    }

    It 'ignores tiny clamp corrections so a topmost pane does not oscillate' {
        Test-SlopPaneClampNeeded -Value 3 -Minimum 0 -Maximum 100 -Tolerance 4 | Should -BeFalse
        Test-SlopPaneClampNeeded -Value -5 -Minimum 0 -Maximum 100 -Tolerance 4 | Should -BeTrue
        Test-SlopPaneClampNeeded -Value 105 -Minimum 0 -Maximum 100 -Tolerance 4 | Should -BeTrue
    }

    It 'never moves or resizes the pet while Extended chat is open' {
        $pet = @{ Left = 412; Top = 390; Width = 484; Height = 330 }
        $r = Get-SlopPetRectDuringChat -PetRect $pet -ChatMode Extended
        $r.Left | Should -Be 412
        $r.Top | Should -Be 390
        $r.Width | Should -Be 484
        $r.Height | Should -Be 330
    }

    It 'maps each view to chat open state and chat mode' {
        $ball = Get-SlopViewState -View Ball
        $ball.ChatOpen | Should -BeFalse
        $ball.ChatMode | Should -Be 'Extended'
        $chat = Get-SlopViewState -View Chat
        $chat.ChatOpen | Should -BeTrue
        $chat.ChatMode | Should -Be 'Extended'
        $full = Get-SlopViewState -View Full
        $full.ChatOpen | Should -BeTrue
        $full.ChatMode | Should -Be 'Full'
    }

    It 'centres the visible pet anchor inside the window' {
        $anchor = Get-SlopPetAnchorRect -WindowRect @{ Left = 100; Top = 50; Width = 550; Height = 500 }
        $anchor.Left | Should -Be 315
        $anchor.Top | Should -Be 240
        $anchor.Width | Should -Be 120
        $anchor.Height | Should -Be 120
    }

    It 'lets the transparent window overhang while the pet keeps a taskbar gap' {
        $wa = @{ X = 0; Y = 0; Width = 1280; Height = 720 }
        $r = Get-SlopAnchorLimitedRect -Left -500 -Top -500 -Width 550 -Height 500 -WorkArea $wa -Gap 48
        $anchor = Get-SlopPetAnchorRect -WindowRect $r
        $anchor.Left | Should -Be 48
        $anchor.Top | Should -Be 48
    }

    It 'reaches the opposite corner without the anchor crossing the gap' {
        $wa = @{ X = 0; Y = 0; Width = 1280; Height = 720 }
        $r = Get-SlopAnchorLimitedRect -Left 5000 -Top 5000 -Width 550 -Height 500 -WorkArea $wa -Gap 48
        $anchor = Get-SlopPetAnchorRect -WindowRect $r
        ($anchor.Left + $anchor.Width) | Should -Be (1280 - 48)
        ($anchor.Top + $anchor.Height) | Should -Be (720 - 48)
    }

    It 'keeps the gap when the taskbar sits on another edge' {
        $wa = @{ X = 0; Y = 0; Width = 1280; Height = 688 }
        $r = Get-SlopAnchorLimitedRect -Left 5000 -Top 5000 -Width 550 -Height 500 -WorkArea $wa -Gap 48
        $anchor = Get-SlopPetAnchorRect -WindowRect $r
        ($anchor.Top + $anchor.Height) | Should -Be (688 - 48)
    }

    It 'shrinks the anchor instead of crossing the gap on a tiny work area' {
        $wa = @{ X = 0; Y = 0; Width = 200; Height = 150 }
        $r = Get-SlopAnchorLimitedRect -Left 5000 -Top 5000 -Width 550 -Height 500 -WorkArea $wa -Gap 48
        $anchor = Get-SlopPetAnchorRect -WindowRect $r
        ($anchor.Left + $anchor.Width / 2) | Should -Be 100
        ($anchor.Top + $anchor.Height / 2) | Should -Be 75
    }
}
