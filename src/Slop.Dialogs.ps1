# Shared dialog helpers for Sloppy's WPF windows. No window construction here.
$ErrorActionPreference = 'Stop'

function Set-SlopDialogResult {
    # A click or a held Enter can arrive after the modal already closed;
    # assigning DialogResult then throws. Only a visible dialog may resolve.
    param($Dialog, [bool]$Value)
    if ($null -eq $Dialog -or -not $Dialog.IsVisible) { return }
    $Dialog.DialogResult = $Value
}
