# Pure pane geometry and pet visibility. No WPF, no registry, no network.
$ErrorActionPreference = 'Stop'

function Get-SlopFullPaneRect {
    param([Parameter(Mandatory)][hashtable]$WorkArea)
    return @{
        Left = [int]$WorkArea.X; Top = [int]$WorkArea.Y
        Width = [int]$WorkArea.Width; Height = [int]$WorkArea.Height
    }
}

function Get-SlopMovedPaneRect {
    param(
        [Parameter(Mandatory)][hashtable]$Rect,
        [int]$DeltaX = 0,
        [int]$DeltaY = 0,
        [Parameter(Mandatory)][hashtable]$WorkArea
    )
    $left = [int]$Rect.Left + $DeltaX
    $top = [int]$Rect.Top + $DeltaY
    $right = $left + [int]$Rect.Width
    $bottom = $top + [int]$Rect.Height
    if ($left -lt [int]$WorkArea.X) { $left = [int]$WorkArea.X }
    if ($top -lt [int]$WorkArea.Y) { $top = [int]$WorkArea.Y }
    if ($right -gt ([int]$WorkArea.X + [int]$WorkArea.Width)) {
        $left = [int]$WorkArea.X + [int]$WorkArea.Width - [int]$Rect.Width
    }
    if ($bottom -gt ([int]$WorkArea.Y + [int]$WorkArea.Height)) {
        $top = [int]$WorkArea.Y + [int]$WorkArea.Height - [int]$Rect.Height
    }
    return @{
        Left = $left; Top = $top
        Width = [int]$Rect.Width; Height = [int]$Rect.Height
    }
}

function Get-SlopPinnedAwareChatRect {
    param(
        [Parameter(Mandatory)][hashtable]$PetRect,
        [Parameter(Mandatory)][hashtable]$RequestedRect,
        [Parameter(Mandatory)][hashtable]$WorkArea,
        [int]$Gap = 16
    )
    $petLeft = [int]$PetRect.Left
    $petTop = [int]$PetRect.Top
    $petRight = $petLeft + [int]$PetRect.Width
    $petBottom = $petTop + [int]$PetRect.Height
    $rqLeft = [int]$RequestedRect.Left
    $rqTop = [int]$RequestedRect.Top
    $rqWidth = [int]$RequestedRect.Width
    $rqHeight = [int]$RequestedRect.Height
    $rqRight = $rqLeft + $rqWidth
    $rqBottom = $rqTop + $rqHeight
    $intersects = -not ($rqRight -le $petLeft -or $rqLeft -ge $petRight -or
                         $rqBottom -le $petTop -or $rqTop -ge $petBottom)
    if (-not $intersects) {
        return Get-SlopMovedPaneRect -Rect $RequestedRect -DeltaX 0 -DeltaY 0 -WorkArea $WorkArea
    }
    $rightSpace = ([int]$WorkArea.X + [int]$WorkArea.Width) - $petRight - $Gap
    $leftSpace = $petLeft - [int]$WorkArea.X - $Gap
    $left = $rqLeft
    if ($rightSpace -ge $rqWidth) {
        $left = $petRight + $Gap
    } elseif ($leftSpace -ge $rqWidth) {
        $left = $petLeft - $Gap - $rqWidth
    }
    $candidate = @{ Left = $left; Top = $rqTop; Width = $rqWidth; Height = $rqHeight }
    return Get-SlopMovedPaneRect -Rect $candidate -DeltaX 0 -DeltaY 0 -WorkArea $WorkArea
}

function Get-SlopPetAnchorRect {
    # The visible part of the pet inside its mostly transparent window: the
    # compact face field around the centre. Placement limits apply to this rect,
    # not the window, so the empty window margin may hang off the screen edge.
    param(
        [Parameter(Mandatory)][hashtable]$WindowRect,
        [double]$AnchorWidth = 120.0,
        [double]$AnchorHeight = 120.0
    )
    $w = [double]$WindowRect.Width
    $h = [double]$WindowRect.Height
    $aw = [Math]::Min([Math]::Max(1.0, $AnchorWidth), $w)
    $ah = [Math]::Min([Math]::Max(1.0, $AnchorHeight), $h)
    return @{
        Left = [double]$WindowRect.Left + ($w - $aw) / 2.0
        Top = [double]$WindowRect.Top + ($h - $ah) / 2.0
        Width = $aw
        Height = $ah
    }
}

function Get-SlopAnchorLimitedRect {
    # Clamp a desired pet window position so the visible anchor stays inside the
    # work area with a taskbar-sized gap on every side. The transparent window
    # may overhang the screen edge; the creature never does.
    param(
        [Parameter(Mandatory)][double]$Left,
        [Parameter(Mandatory)][double]$Top,
        [Parameter(Mandatory)][double]$Width,
        [Parameter(Mandatory)][double]$Height,
        [Parameter(Mandatory)][hashtable]$WorkArea,
        [double]$Gap = 48.0,
        [double]$AnchorWidth = 120.0,
        [double]$AnchorHeight = 120.0
    )
    $waX = [double]$WorkArea.X
    $waY = [double]$WorkArea.Y
    $waW = [double]$WorkArea.Width
    $waH = [double]$WorkArea.Height
    $gapX = [Math]::Max(0.0, [Math]::Min($Gap, ($waW - 1.0) / 2.0))
    $gapY = [Math]::Max(0.0, [Math]::Min($Gap, ($waH - 1.0) / 2.0))
    # The anchor can never be larger than the gapped work area; shrink it first
    # so the min/max bounds below cannot cross on a tiny screen.
    $aw = [Math]::Min($AnchorWidth, [Math]::Max(1.0, $waW - 2.0 * $gapX))
    $ah = [Math]::Min($AnchorHeight, [Math]::Max(1.0, $waH - 2.0 * $gapY))
    $anchor = Get-SlopPetAnchorRect -WindowRect @{
        Left = $Left; Top = $Top; Width = $Width; Height = $Height
    } -AnchorWidth $aw -AnchorHeight $ah
    $anchorLeft = [Math]::Max($waX + $gapX, [Math]::Min($anchor.Left, $waX + $waW - $gapX - $anchor.Width))
    $anchorTop = [Math]::Max($waY + $gapY, [Math]::Min($anchor.Top, $waY + $waH - $gapY - $anchor.Height))
    return @{
        Left = $Left + ($anchorLeft - $anchor.Left)
        Top = $Top + ($anchorTop - $anchor.Top)
        Width = $Width
        Height = $Height
    }
}

function Test-SlopPaneClampNeeded {
    param(
        [int]$Value,
        [int]$Minimum,
        [int]$Maximum,
        [int]$Tolerance = 4
    )
    if ($Value -lt $Minimum -and ($Minimum - $Value) -gt $Tolerance) { return $true }
    if ($Value -gt $Maximum -and ($Value - $Maximum) -gt $Tolerance) { return $true }
    return $false
}

function Get-SlopPetRectDuringChat {
    param(
        [Parameter(Mandatory)][hashtable]$PetRect,
        [Parameter(Mandatory)][ValidateSet('Extended','Full')][string]$ChatMode
    )
    # The pet rect is never derived from the chat pane; return the stored rect
    # unchanged so hide/restore cannot drift.
    return Get-SlopRestoredPetRect -StoredRect $PetRect
}

function Get-SlopPanePetState {
    param(
        [Parameter(Mandatory)][ValidateSet('Extended','Full')][string]$ChatMode,
        [bool]$ChatOpen = $false
    )
    if ($ChatOpen -and $ChatMode -eq 'Full') {
        return @{ Visible = $false; Interactive = $false; Topmost = $false }
    }
    return @{ Visible = $true; Interactive = $true; Topmost = $true }
}

function Get-SlopViewState {
    param([Parameter(Mandatory)][ValidateSet('Ball','Chat','Full')][string]$View)
    if ($View -eq 'Ball') { return @{ View = 'Ball'; ChatOpen = $false; ChatMode = 'Extended' } }
    if ($View -eq 'Full') { return @{ View = 'Full'; ChatOpen = $true; ChatMode = 'Full' } }
    return @{ View = 'Chat'; ChatOpen = $true; ChatMode = 'Extended' }
}

function Get-SlopRestoredPetRect {
    param([Parameter(Mandatory)][hashtable]$StoredRect)
    return @{
        Left = [int]$StoredRect.Left; Top = [int]$StoredRect.Top
        Width = [int]$StoredRect.Width; Height = [int]$StoredRect.Height
    }
}

function Get-SlopChatDragGripRect {
    param([int]$Width = 760, [int]$Height = 540)
    return @{ Left = 0; Top = 0; Width = [int]$Width; Height = 32 }
}
