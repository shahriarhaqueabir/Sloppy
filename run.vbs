' Headless launcher for Sloppy (no PowerShell console window).
Set Fso = CreateObject("Scripting.FileSystemObject")
AppRoot = Fso.GetParentFolderName(WScript.ScriptFullName)
Set WshShell = CreateObject("WScript.Shell")
On Error Resume Next
WshShell.Run "pwsh -WindowStyle Hidden -STA -NoProfile -File """ & AppRoot & "\src\Slop.ps1""", 0, False
If Err.Number <> 0 Then
    ' Nothing else in this path can show an error: the console would be hidden.
    MsgBox "Sloppy needs PowerShell 7.6 or newer." & vbCrLf & vbCrLf & _
           "Install it from https://aka.ms/powershell or with:" & vbCrLf & _
           "  winget install Microsoft.PowerShell", 16, "Sloppy"
    WScript.Quit 1
End If
On Error GoTo 0
Set WshShell = Nothing
Set Fso = Nothing
