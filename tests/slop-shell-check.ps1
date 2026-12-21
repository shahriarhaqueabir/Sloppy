# tests/slop-shell-check.ps1
$ErrorActionPreference = 'Stop'
Import-Module Pester -MinimumVersion 6.0
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml
$script:SlopChecks = [System.Collections.Generic.List[object]]::new()
function Assert-True {
    param([bool]$Condition, [string]$Message)
    $script:SlopChecks.Add([pscustomobject]@{ Name = $Message; Passed = [bool]$Condition })
}
function Find-AncestorByName {
    param([System.Windows.DependencyObject]$Element, [string]$Name)
    $current = $Element
    while ($null -ne $current) {
        if ($current -is [System.Windows.FrameworkElement] -and $current.Name -eq $Name) { return $current }
        $current = [System.Windows.LogicalTreeHelper]::GetParent($current)
    }
    return $null
}

$src = Get-Content (Join-Path $PSScriptRoot '../src/Slop.ps1') -Raw
$m = [regex]::Match($src, '\$xaml = @''\r?\n(?<xaml>.*?)\r?\n''@', 'Singleline')
Assert-True $m.Success 'XAML here-string found'
if ($m.Success) {
    $w = [System.Windows.Markup.XamlReader]::Parse($m.Groups['xaml'].Value)
    foreach ($name in @('BodyPath','HeadHighlight','Frame','SettingsDot','PinDot','CloseDot','ControlDots','ChatScroll','ChatStack','InputBox','MicBtn','HushBtn','StatusDot','ResizeGrip','PeaCanvas','GroundShadow','RouteBadge')) {
        Assert-True ($null -ne $w.FindName($name)) "XAML element $name exists"
    }
    # Four quiet destinations: each panel and its read-only views must exist.
    . (Join-Path $PSScriptRoot '../src/Slop.ChatWindow.ps1')
    $cw = [System.Windows.Markup.XamlReader]::Parse((Get-SlopChatWindowXaml))
    Assert-True ($null -eq $w.FindName('SettingsPanel')) 'pet XAML no longer hosts the destination panels'
    foreach ($name in @('SettingsPanel','CustomizePanel','PrivacyPanel','BrainCard',
                        'PrivacyRouteText','PrivacyTermsLink','PrivacyConversationCopy','PrivacySessionCopy','PrivacyLocalDataCopy',
                        'VoiceEnabledCheck','SpeakRepliesCheck','VoiceLanguageCombo','VoiceMaxSecondsBox','VoiceRepairButton','VoiceReadyText')) {
        Assert-True ($null -ne $cw.FindName($name)) "chat XAML element $name exists"
    }
    foreach ($name in @(
        'SettingsStatusText','CustomizeStatusText','BrainStatusText','PrivacyStatusText',
        'CustomizeNameBox','CustomizeColourCombo','PersonaListBox','CustomizePersonaBox','CustomizeSaveButton',
        'CustomizeProfileNameBox','CustomizeGenderCombo','CustomizePronounsBox','CustomizeBioBox','CustomizeOccupationBox',
        'CustomizeTimezoneCombo','CustomizeLanguagesCombo','CustomizeInterestsBox','CustomizeNotesBox',
        'BrainTypeCombo','BrainProviderBox','BrainEndpointBox','BrainModelBox','BrainAgentIdBox','BrainProfileCombo','BrainSaveButton'
    )) {
        Assert-True ($null -ne $cw.FindName($name)) "chat XAML element $name exists"
    }
    # Customize splits into a section about the user and one about Sloppy,
    # each with its own icon (person / ball).
    $customizeXaml = [regex]::Match((Get-SlopChatWindowXaml), 'x:Name="CustomizePanel"[\s\S]*?x:Name="PrivacyPanel"').Value
    Assert-True ($customizeXaml -match '&#xE77B;[\s\S]{0,200}Who are you\?') 'Customize has a Who are you? section with the person icon'
    Assert-True ($customizeXaml -match '&#xE91F;[\s\S]{0,200}Who am I\?') 'Customize has a Who am I? section with the ball icon'
    $langCombo = $cw.FindName('CustomizeLanguagesCombo')
    Assert-True ($langCombo -is [System.Windows.Controls.ComboBox] -and $langCombo.IsEditable) 'languages is an editable picker'
    if ($langCombo) {
        $langCombo.Text = 'English, Bangla'
        Assert-True ($langCombo.Text -eq 'English, Bangla') 'the languages picker keeps free text'
    }
    Assert-True ($cw.FindName('CustomizeTimezoneCombo') -is [System.Windows.Controls.ComboBox]) 'time zone is a picker'
    foreach ($id in @('DeleteConversationButton','DeleteSessionButton','DeleteLocalDataButton')) {
        $el = $cw.FindName($id)
        Assert-True ($null -ne $el) "deletion button $id exists"
        if ($el) {
            Assert-True ($null -ne (Find-AncestorByName $el 'PrivacyPanel')) "$id is owned by Privacy"
            Assert-True ($null -eq (Find-AncestorByName $el 'SettingsPanel')) "$id is not owned by Settings"
        }
    }
    # Guard against bindings orphaned by a XAML move: every literal FindName
    # target in the shell must resolve in one of the two surfaces.
    $literalNames = @([regex]::Matches($src, 'FindName\(''([^'']+)''\)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
    foreach ($name in $literalNames) {
        Assert-True (($null -ne $w.FindName($name)) -or ($null -ne $cw.FindName($name))) "FindName('$name') resolves in a XAML surface"
    }
    Assert-True ($src -match 'function Set-SlopDestinationStatus') 'visible per-page status helper exists'
    Assert-True ($src -match "Brain\s*=\s*'SettingsPanel'") 'the Brain deck section opens the Settings page'
    Assert-True ($src -match 'Get-SlopDestinationContract -Name \$Name') 'status helper resolves IDs from the contract map'
    Assert-True ($src -match 'Set-SlopDestinationStatus -Name \$Name -Text') 'opening a destination clears its status'
    # Voice output hooks: speak only completed sentences, and stop on send/exit.
    Assert-True ($src -match 'function Start-Stream[\s\S]{0,800}?Stop-SlopSpeech') 'Start-Stream stops running speech'
    Assert-True ($src -match 'try \{\s*foreach \(\$sentence in Add-SlopSpeechChunk') 'streaming speech is failure-isolated'
    Assert-True ($src -match 'try \{\s*if \(\$script:SlopConfigResult\.Config\.speakReplies\) \{\s*\$tail = Complete-SlopSpeechStream') 'speech tail is failure-isolated'
    Assert-True ($src -match 'function Invoke-SlopExit\s*\{\r?\n\s*Close-SlopSpeech') 'exit closes speech'
    # Reminders: text command intercepted before the brain, due-check on a timer.
    Assert-True ($src -match 'Slop\.Reminders\.ps1') 'reminders module is loaded'
    Assert-True ($src -match 'Resolve-SlopReminderRequest -Text \$text') 'send path intercepts reminder requests'
    Assert-True ($src -match '\$script:ReminderTimer\.Start\(\)') 'reminder due-check timer starts'
    # Activity log: the local event trail that lets a debugging session see
    # what the app did instead of guessing from bubbles.
    foreach ($event in @('send','mic-start','mic-stop','voice-transcript','reply-done','settings-saved','brain-saved','reminder-set','reminder-due')) {
        Assert-True ($src -match ('Update-SlopActivityLog -Event ''' + $event + '''')) "activity event '$event' is logged"
    }
    Assert-True ($src -match "DebugLoggingCheck") 'the debug logging toggle is wired'
    Assert-True ($src -match '\$script:SlopDebugLogging = \[bool\]\$cfg\.debugLogging') 'the debug logging flag follows config'
    Assert-True ($null -ne $w.FindName('HushBtn')) 'pet composer has a hush button'
    Assert-True ($null -ne $cw.FindName('HushBtn')) 'chat composer has a hush button'
    Assert-True ($src -match 'HushBtn''\)\.Add_Click\(\$script:SlopHushAction') 'hush button is wired'
    Assert-True ($src -match '\$script:SlopHushAction = \{\s*Stop-SlopSpeech -Hold\s*\}') 'hush stops speech and holds the silence'
    Assert-True ($src -match 'function Update-SlopIdentityFromConfig') 'identity refresh has a reusable helper'
    Assert-True ($src -match 'Get-SlopEffectiveOpenCodeBaseUrl[\s\S]{0,400}Update-SlopIdentityFromConfig') 'identity refresh is called at startup'
    Assert-True ($src -match 'function Save-SlopCustomize') 'Customize has a save handler'
    Assert-True ($src -match 'function Save-SlopBrain') 'Brain has a save handler'
    Assert-True ($src -match 'Set-SlopConfigIdentity[\s\S]{0,80}\$script:SlopConfigResult\.Config') 'Customize validates through the pure identity helper'
    Assert-True ($src -match 'Write-SlopProfile -Profile \$profile') 'Customize saves the user profile with its own save'
    Assert-True ($src -match 'Set-SlopConfigBrain[\s\S]{0,80}\$script:SlopConfigResult\.Config') 'Brain validates through the pure brain helper'
    Assert-True ($src -match 'function Find-SlopModelItem') 'model matching tolerates provider prefixes'
    Assert-True ($src -match 'BrainModelBox\.Add_SelectionChanged') 'the model field mirrors the model dropdown'
    $previewFn = [regex]::Match($src, 'function Update-SlopBrainTierPreview[\s\S]*?(?m)^\}').Value
    Assert-True ($previewFn -notmatch 'SettingsModelBox') 'the tier preview never overwrites the model field'
    Assert-True ($src -match 'function Save-SlopSettings[\s\S]{0,2400}Set-SlopDestinationStatus -Name Settings -Text ''Settings saved\.''') 'Settings reports success on its own page'
    Assert-True ($src -notmatch "Add-SlopThoughtBubble -Text 'Settings saved\.'") 'Settings no longer reports into hidden chat'
    Assert-True ($src -match 'function Invoke-SlopDeletion[\s\S]{0,900}Set-SlopDestinationStatus -Name Privacy') 'deletion reports on the Privacy page'
    Assert-True ($w.FindName('RouteBadge').Text -match 'Gemma-4-E2B Q4_0') 'route badge discloses the bundled model from first frame'
    Assert-True ($src -notmatch 'Set-SlopRouteBadge\s+-Kind\s') 'config badge updater does not call the removed Kind signature'
    Assert-True ($src -match 'Set-SlopRouteBadge -StreamPlan \$badgePlan') 'config badge updater passes a stream plan'
    Assert-True ($src -match 'Badge=\(Get-SlopRouteBadge -Kind \$kind -Provider \$provider -Model \$effective\)') 'config badge plan resolves the honest route label'
    Assert-True ($src -match '\$MicBtn = \$window\.FindName\(''MicBtn''\)') 'mic button is bound from XAML before handlers are registered'
    Assert-True ($src -notmatch 'AttachBtn') 'text-only composer has no attach affordance'
    # BrushConverter returns a Brush; SolidColorBrush::new needs a Color. A missed
    # `.Color` crashed ShowDialog in the live verifier, so guard it statically too.
    Assert-True ($src -match 'IdentityBrush = \[System\.Windows\.Media\.SolidColorBrush\]::new\(\s*\[System\.Windows\.Media\.BrushConverter\]::new\(\)\.ConvertFromString\([\s\S]*?\)\.Color\)') 'identity brush converts to Color before constructing SolidColorBrush'
    # Live verification caught a real wiring gap: the route plan reported that the
    # bundled brain needed starting, but no worker ever started it, so the first
    # send was refused by port 18080. Guard all three links in that chain.
    Assert-True ($src -match 'Get-SlopStreamPlan[\s\S]{0,240}-LocalModelProcess \$script:LocalModelProcess') 'stream plan receives the already-owned local model process'
    Assert-True ($src -match 'Start-ThreadJob[\s\S]{0,1400}Start-SlopLocalModel -Paths \$Plan\.LocalModelPaths -ContextSize \(\[int\]\$Plan\.LocalModelContextSize\)') 'adapter worker wakes the bundled brain with configured context size'
    Assert-True ($src -match "tok\.StartsWith\('__SLOPMODEL__'\)") 'UI thread records the worker-started model process for clean shutdown'
    $verifier = Get-Content (Join-Path $PSScriptRoot '../tools/verify-motion.ps1') -Raw
    Assert-True ($verifier -match 'function Wait-DotBlue') 'live verifier waits for the header dot fade after expand'
    Assert-True ($verifier -match 'if \(Get-ChatWin\) \{ \$expanded = \$true') 'chat opening is detected by window presence'
    Assert-True ($verifier -notmatch 'Wait-DotBlue -TimeoutMs 45000') 'chat opening no longer samples a hidden pet status dot'
    Assert-True ($verifier -match 'for \(\$i=0; \$i -lt 400; \$i\+\+\)[\s\S]{0,200}\$chatAfter = Get-ChatText') 'send poll waits for rendered chat text through slow local brain startup'
    Assert-True ($verifier -match 'function Set-UiaCombo') 'live verifier can select ComboBox items'
    Assert-True ($verifier -match 'Set-UiaValue ''VoiceMaxSecondsBox'' ''45''') 'live verifier edits the voice value Settings owns'
    Assert-True ($verifier -match 'Set-UiaCombo ''CustomizeColourCombo'' ''plum''') 'live verifier edits Customize'
    Assert-True ($verifier -match 'Set-UiaCombo ''BrainTypeCombo'' ''opencode''') 'live verifier edits Brain'
    Assert-True ($verifier -match 'Get-UiaText ''PrivacyRouteText''') 'live verifier reads the Privacy route after a Brain save'
    Assert-True ($verifier -match 'function Grab \{[\s\S]{0,900}\$script:LastGrabRect = \$r') 'capture stores one window rect per grab'
    Assert-True ($verifier -match 'function Pixel\(\$b,\$lx,\$ly\) \{[\s\S]{0,300}\$script:LastGrabRect') 'pixel lookup uses the same rect as its bitmap'
    Assert-True ($verifier -match 'function Grab \{[\s\S]{0,300}Get-Win \$proc\.Id') 'capture re-queries the top-level window before reading its rect'
    Assert-True ($verifier -match 'function Get-AppWindows') 'live verifier enumerates every top-level window in the app process'
    Assert-True ($verifier -match 'function Get-ChatWin') 'live verifier resolves the separate chat window by title'
    Assert-True ($verifier -match 'function Find-UiaIn') 'live verifier can scope an automation search to one window'
    Assert-True ($verifier -match "Invoke-UiaIn \(Get-ChatWin\) 'ViewFullButton'") 'live verifier enters Full through the view cluster'
    Assert-True ($verifier -match 'CHAT Extended size=') 'live verifier checks the Extended chat geometry'
    Assert-True ($verifier -match 'CHAT Full size=') 'live verifier checks the Full work-area chat geometry'
    Assert-True ($verifier -match 'CHAT closed pet=') 'live verifier proves the pet keeps its size after chat closes'
    Assert-True ($verifier -notmatch 'Invoke-Uia ''SettingsDot''') 'live verifier no longer pseudo-maximizes the pet window'
    Assert-True ($verifier -notmatch 'expanded size is not 760x540') 'live verifier no longer expects the pet to expand into chat'
    $controls = $w.FindName('ControlDots')
    Assert-True ($controls -is [System.Windows.Controls.Border]) 'control actions are grouped in a separate glass tile'
    if ($controls -is [System.Windows.Controls.Border]) {
        Assert-True ($controls.HorizontalAlignment -eq [System.Windows.HorizontalAlignment]::Right) 'control tile sits at the right edge of the header'
        Assert-True ($controls.CornerRadius.TopLeft -ge 8) 'control tile uses the shared rounded surface language'
        Assert-True ($controls.BorderThickness.Left -gt 0) 'control tile has a visible rim'
    }
    foreach ($action in @(
        @{ Id = 'SettingsDot'; Name = 'Open chat window' },
        @{ Id = 'PinDot'; Name = 'Collapse to compact Sloppy' },
        @{ Id = 'CloseDot'; Name = 'Exit Sloppy' }
    )) {
        $button = $w.FindName($action.Id)
        Assert-True ($button -is [System.Windows.Controls.Button]) "$($action.Id) remains a button"
        if ($button) {
            Assert-True ([System.Windows.Automation.AutomationProperties]::GetName($button) -eq $action.Name) "$($action.Id) has an accessible action name"
        }
    }
    $inputTile = $w.FindName('InputTile')
    Assert-True ($inputTile -is [System.Windows.Controls.Border]) 'message composer has its own glass tile'
    if ($inputTile -is [System.Windows.Controls.Border]) {
        Assert-True ($inputTile.BorderThickness.Left -gt 0) 'message composer tile has a visible rim'
        Assert-True ($inputTile.CornerRadius.TopLeft -eq 14) 'message composer uses the shared 14px tile radius'
    }
    $pea = $w.FindName('PeaCanvas')
    $shadow = $w.FindName('GroundShadow')
    if ($pea -and $shadow) {
        Assert-True ([System.Windows.Controls.Canvas]::GetLeft($pea) + $pea.Width -le $w.Width) 'idle Sloppy fits inside the window horizontally'
        Assert-True ([System.Windows.Controls.Canvas]::GetTop($pea) + $pea.Height -le $w.Height) 'idle Sloppy fits inside the window vertically'
        Assert-True ([System.Windows.Controls.Canvas]::GetLeft($shadow) + $shadow.Width -le $w.Width) 'ground shadow fits inside the window horizontally'
        Assert-True ([System.Windows.Controls.Canvas]::GetTop($shadow) + $shadow.Height -le $w.Height) 'ground shadow fits inside the window vertically'
        Assert-True ($w.Width -eq 550 -and $w.Height -eq 500) 'the companion window opens at 550 x 500'
        Assert-True ([Math]::Abs(([System.Windows.Controls.Canvas]::GetLeft($pea) + $pea.Width / 2) - ($w.Width / 2)) -le 1) 'idle Sloppy is centred horizontally in the window'
        Assert-True ([Math]::Abs(([System.Windows.Controls.Canvas]::GetTop($pea) + $pea.Height / 2) - ($w.Height / 2)) -le 1) 'idle Sloppy is centred vertically in the window'
        $peaBottom = [System.Windows.Controls.Canvas]::GetTop($pea) + $pea.Height
        $shadowTop = [System.Windows.Controls.Canvas]::GetTop($shadow)
        Assert-True ($shadowTop -ge ($peaBottom - 4) -and $shadowTop -le ($peaBottom + 8)) 'ground shadow sits just under the centred Sloppy'
    }
    $bodyPath = $w.FindName('BodyPath')
    if ($bodyPath) {
        Assert-True ([double]::IsNaN([System.Windows.Controls.Canvas]::GetLeft($bodyPath))) 'body path uses window-space coordinates'
        Assert-True ([double]::IsNaN([System.Windows.Controls.Canvas]::GetTop($bodyPath))) 'body path has no top offset'
    }
}
Assert-True ($src -notmatch '\$Frame\.RenderTransform\s*=') 'content frame is never transformed by motion'
Assert-True ($src -match "\. \(Join-Path \`$PSScriptRoot 'Slop\.Tools\.ps1'\)") 'the launcher loads the Tier 1 tool module before the deck reads the enabled-tool list'
Assert-True ($src -match 'Update-SlopDiagnosticLog') 'unhandled UI exceptions leave a diagnostic trace'
Assert-True (Test-Path (Join-Path $PSScriptRoot '../src/Slop.Tools.ps1')) 'Tier 1 tool module exists next to the launcher'
Assert-True ($src -match 'Get-SlopBodyAmplitude') 'the draw call applies the body amplitude gain'
Assert-True ($src -match '\[Math\]::Max\(0\.0, \(Get-SlopBodyAmplitude') 'the amplitude gain cannot drive the rendered scale negative'
Assert-True ($src -match 'Slop\.Frame\.ps1') 'membrane engine module is dot-sourced'
Assert-True ($src -match '\[SlopFrame\]::new') 'membrane engine is instantiated by the shell'
Assert-True ($src -notmatch '\$script:Frame\s*=') 'engine variable does not shadow the XAML Frame grid'
Assert-True ($src -match '\$script:Membrane\.Update') 'membrane physics runs on the motion clock'
Assert-True ($src -match '\$BodyPath\.Data\s*=') 'body path data is written each tick'
Assert-True ($src -match '\$HeadHighlight\.Data\s*=') 'rim highlight follows the outline'
Assert-True ($src -match '\$Frame\.Clip\s*=') 'content clip is rebuilt on resize'
Assert-True ($src -match 'Add_SizeChanged(?s:.*?)Update-SlopFrameClip') 'clip/layout rebuild lives in the SizeChanged handler'
Assert-True ($src -notmatch 'MaxHeight="235"') 'chat scroll is not height-capped'
Assert-True ($src -match 'function Open-SlopChatWindow') 'chat opens in its own window'
Assert-True ($src -match 'Set-SlopPetChatInteraction -ChatOpen \$false') 'pet interaction is restored after chat closes'
Assert-True ($src -match '\$script:ChatWindow\.Activate\(\)') 'an existing chat window is brought to front'
Assert-True ($src -match '\$script:ChatWindow\.Add_Closed') 'chat close restores the pet surface'
Assert-True ($src -match 'SetMotionScale') 'reduced motion is forwarded to the membrane'
Assert-True ($src -notmatch 'EdgeMode="Aliased"') 'smooth vector curves are not aliased'
Assert-True ($src -match 'StrokeLineJoin="Round"') 'body outline uses round joins'
Assert-True ($src -match 'Add_SizeChanged') 'window size changes relayout the organic body'
Assert-True ($src -match '\$script:Membrane\.SetFrame') 'window resizes are forwarded to the membrane'
Assert-True ($src -match 'function Update-PeaAnchor') 'Sloppy anchor has a dedicated layout function'
Assert-True ($src -match 'Update-PeaAnchor\s*\r?\n') 'Sloppy anchor is called to set the initial position'
Assert-True ($src -match 'Add_SizeChanged(?s:.*?)Update-PeaAnchor') 'Sloppy anchor follows window resizes'
Assert-True ($src -match '\$ResizeGrip\.Add_MouseMove') 'resize grip has a live drag handler'
Assert-True ($src -notmatch 'Insert-SlopShortcut') 'developer shortcut chips are gone'
Assert-True ($src -notmatch "startslop.*stopslop.*slopstatus") 'profile helper shortcuts are removed'
Assert-True ($src -match "Add-Bubble|function Add-Bubble") 'bubble renderer exists'
Assert-True ($src -match 'AllowEmptyString\(\)\]\[string\]\$Text') 'streaming placeholder can start with empty bubble text'
Assert-True ($src -match '(?m)^#requires -Version 7\.6') 'entry point declares the PowerShell floor'
Assert-True ($src -match '\$clipRadius = \[Math\]::Max\(24\.0, 0\.11') 'content clip radius tracks the body corner radius with safety margin'
Assert-True ($src -match 'function Update-SlopFrameClip') 'frame clip/layout updates through a dedicated function'
Assert-True ($src -match '\$this\.IsEnabled = \$false') 'approval buttons ignore a rapid second click'
Assert-True ($src -notmatch 'llama\.cpp Pal') 'stale llama.cpp product description is gone'

Assert-True ($src -notmatch "Did you know: honey never spoils") 'canned trivia is removed'
Assert-True ($src -match '\$fontSize = 8') 'bubbles use the compact 8px font on the pet surface'
Assert-True ($src -match "TextWrapping = 'Wrap'") 'bubble text wraps instead of clipping'

Assert-True ($src -match 'Slop\.Sense\.ps1') 'System Sense module is dot-sourced'
Assert-True ($src -match 'System Sense: On') 'tray toggle is wired'
Assert-True ($src -match "Restart onboarding") 'tray offers a full onboarding restart'
Assert-True (([regex]::Matches($src, 'Invoke-SlopTrayOnboarding -StartScreen')).Count -eq 3) 'all tray onboarding entries share one saving path'
Assert-True ($src -match 'function Initialize-SlopTrayIcon') 'tray menu is created by a named helper'
Assert-True ($src -match '(?m)^Initialize-SlopTrayIcon\r?$') 'tray menu is created at startup'
Assert-True ($src -match 'function Set-SlopWindowIcon') 'window icon helper exists'
Assert-True ($src -match 'Set-SlopWindowIcon -Target \$window') 'pet window gets the Sloppy icon'
Assert-True ($src -match 'Set-SlopWindowIcon -Target \$chat') 'chat window gets the Sloppy icon'
Assert-True ($src -notmatch 'GetCurrentProcess\(\)\.Kill') 'tray exit never hard-kills the process'
Assert-True ($src -notmatch "CommandLine -like '\*Slop\.ps1\*'") 'tray exit never targets processes by command-line substring'
Assert-True ($src -match '(?s)\$exit\.Add_Click\(\{.*?Request-SlopExit') 'tray exit goes through the confirmed clean exit'
Assert-True ($src -match 'SenseAccumulator -ge 60\.0') 'sense runs once a minute'
Assert-True ($src -match 'MotionIntervalMs = 33') 'adaptive motion interval starts at the full 33 ms rate'
Assert-True ($src -match 'Get-SlopMotionIntervalMs') 'timer selects cadence through the pure helper'
Assert-True ($src -match 'MotionTimer\.Interval = \[TimeSpan\]::FromMilliseconds\(\$wantMs\)') 'timer interval is reassigned only when cadence changes'
Assert-True (([regex]::Matches($src, '\$PeaCanvas\.RenderTransform\s*=')).Count -eq 1) 'Sloppy transform is assigned once at initialization'
Assert-True (([regex]::Matches($src, '\$GroundShadow\.RenderTransform\s*=')).Count -eq 1) 'shadow transform is assigned once at initialization'
Assert-True ($src -match '\$script:PeaTranslate\.X\s*=') 'Sloppy transform X updates in place'
Assert-True ($src -match 'RadialGradientBrush') 'the ball fill is a radial gradient'
Assert-True ($src -match 'foreach \(\$shape in \$script:Shapes\) \{ \$shape\.Fill = \$ballBrush \}') 'the ball shapes share the radial brush'
Assert-True ($src -match 'Update-SlopBallTakeover -Dt \$Dt') 'the ball takeover advances with the frame clock'
Assert-True ($src -match 'Set-SlopBallSignal -Hex \$rawHex -Idle:\(\$Signal\.Color -eq ''idle''\)') 'a signal recolours the ball core'
Assert-True ($src -match 'Update-SlopBallColour -Hex \$ballHex -Active \$ballActive') 'tricks and feels also take the ball neon'
Assert-True ($src -match '\$ballHex = if \(\$sig\.Color -ne ''idle''\) \{ \[string\]\$SlopColors\[\$sig\.Color\] \} else \{ Get-SlopStateHueColor') 'the hue variant only colours the state hue, never a signal colour'
Assert-True ($src -match "\`$script:BallTakeoverTarget = if \(\`$Signal\.Color -eq 'idle'\) \{ 0\.0 \} else \{ 1\.0 \}") 'idle releases the takeover'
Assert-True ($src -match '\$script:ShadowScaleTransform\.ScaleX\s*=') 'shadow scale updates in place'
Assert-True ($src -match '\$bodyClosed = \$script:Membrane\.IsClosed') 'collapsed state is sampled once per tick'
Assert-True ($src -match 'if \(-not \$script:Membrane\.IsClosed\) \{\s*\$script:Membrane\.Update') 'membrane physics is skipped while collapsed'
Assert-True ($src -match '\$script:Membrane\.Update\(\[float\]\$Dt\) \}\s*\r?\n\s*\$bodyClosed = \$script:Membrane\.IsClosed') 'collapsed state is sampled after the physics update'
Assert-True ($src -match 'if \(-not \$bodyClosed\) \{\s*\$BodyPath\.Data') 'outline geometry is not rebuilt while collapsed'
Assert-True ($src -match "ChatMode -eq 'Full'") 'full chat mode is tracked separately from the pet'
Assert-True ($src -match '\[System\.Windows\.SystemParameters\]::WorkArea') 'chat window sizes to the work area'
Assert-True ($src -match 'Screen\]::FromHandle') 'Full uses the display the window is on'
Assert-True ($src -match 'if \(-not \$Target\.FindName\(''SettingsPanel''\)\) \{ return \}') 'destination wiring is chat-only'
Assert-True ($src -match '(?s)if \(-not \$Target\.FindName\(''SettingsPanel''\)\) \{ return \}[\s\S]{0,3500}AutostartButton') 'autostart handler still wires after the chat-only guard'
Assert-True ($src -match '(?s)if \(-not \$Target\.FindName\(''SettingsPanel''\)\) \{ return \}[\s\S]{0,3500}DeleteConversationButton''\)\.Add_Click') 'deletion handlers still wire after the chat-only guard'
# A click closure outlives the function that wired it: locals like $Target are
# gone by the time the event fires (it crashed the voice setup button). Closures
# may only use script-scope state.
$closureParts = $src -split 'Add_Click\(\{'
$targetUses = 0
for ($ci = 1; $ci -lt $closureParts.Count; $ci++) {
    $end = $closureParts[$ci].IndexOf('})')
    if ($end -lt 0) { $end = [Math]::Min(600, $closureParts[$ci].Length) }
    if ($closureParts[$ci].Substring(0, $end) -match '\$Target\.') { $targetUses++ }
}
Assert-True ($targetUses -eq 0) 'click closures never capture the wiring function local $Target'
Assert-True ($src -notmatch "WindowState\s*=\s*'Maximized'") 'shell no longer toggles true maximize'
Assert-True ($src -match 'Get-SlopChatWindowRect') 'chat geometry is computed by the pure contract'
Assert-True ($src -match '\$window\.Add_LocationChanged') 'pet window location changes are clamped'
Assert-True ($src -match 'Test-SlopPaneClampNeeded') 'location clamp tolerates tiny corrections'
Assert-True ($src -match '\$state = Resolve-SlopState -Signal \$sig') 'face tick resolves the state catalog before drawing'
Assert-True ($src -match '\$sig = Get-SlopSignal -State \$script:Motion') 'face tick resolves the effective signal explicitly'
Assert-True ($src -notmatch '\$sig\.Kind -in @\(''approval'',''stalled'',''warning'',''thinking'',''error'',''critical''\)') 'attention states are not frozen - the face always moves'
Assert-True ($src -match 'if \(\$script:ReducedMotion\) \{ \$frozen = \$true') 'reduced motion is the only thing that freezes the face'
Assert-True ($src -match '0\.3 \+ 1\.7 \* \$script:Motion\.MoodPulse\.Value') 'success face speed follows the mood pulse'
Assert-True ($src -notmatch 'Update-SlopFaceLayer[^\r\n]*-Pattern \$script:Motion\.FaceExpression') 'face pattern is chosen, not passed straight from the idle action'
Assert-True ($src -notmatch 'ThoughtAccumulator') 'old random thought timer is gone'
Assert-True ($src -match 'function Update-SlopFaceRegion') 'face region has a dedicated layout function'
Assert-True ($src -match '\$Stage\.Children\.Insert\(\$idx, \$layer\)') 'face layer is inserted before the Frame in z-order'
Assert-True ($src -match '\$layer\.OpacityMask = \$script:FaceOpacityMask') 'compact face region fades through a radial opacity mask'
Assert-True ($src -notmatch '\$layer\.Clip\s*=') 'face layer has no hard clip that can slice orbs'
Assert-True ($src -notmatch '\$layer\.Clip = \$BodyPath\.Data') 'pet face never clips to an expanded membrane path'
Assert-True ($src -match '\$script:FaceRegion\.Width') 'motion tick uses the computed face region size'
Assert-True ($src -match 'face\.region\.compact') 'face region size comes from the design token'
Assert-True ($src -match 'face\.inset\.compact') 'motion tick passes the configured inset'

Assert-True ($src -match '\$x = if \(\$script:ReducedMotion\) \{ 0\.0 \}') 'reduced motion zeroes the Sloppy sway'
Assert-True ($src -match 'if \(\$script:ReducedMotion\) \{\s*\$frozen = \$true;\s*\$speed = 0\.0\s*\}') 'reduced motion freezes the particle field'

Assert-True ($src -match '\$BodyPath\.StrokeThickness = 0\.0') 'body path is fill-only so the top outline is the single stroke layer'
Assert-True ($src -match '\$OutlinePath\.StrokeThickness = 3\.0 \+ 6\.0 \* \$m\.OpenPulse\.Value') 'OpenPulse drives the top outline thickness'
Assert-True ($src -match '\$HeadHighlight\.Opacity = \[Math\]::Min\(1\.0, 0\.55 \+ 0\.10 \* \$m\.OpenPulse\.Value\)') 'OpenPulse modulates the rim highlight opacity'
Assert-True (([regex]::Matches($src, '\$HeadHighlight\.Opacity\s*=')).Count -eq 1) 'highlight opacity has a single writer'

Assert-True ($src -match 'Stroke="#553B82F6"') 'highlight initial stroke uses the idle palette with 0x55 alpha'
Assert-True ($src -match '\$script:HighlightBrush = \[System\.Windows\.Media\.SolidColorBrush\]::new\(\$highlightColor\)') 'highlight brush is tracked separately from ColorBrushes'
Assert-True ($src -match 'Animate-BrushTo -Brush \$script:HighlightBrush') 'highlight colour follows the effective signal'

Assert-True ($src -match '\$script:WorkArea = \[System\.Windows\.SystemParameters\]::WorkArea') 'work area is cached in script scope'
Assert-True ($src -match '\$nextLeft = \$window\.Left \+ \(\$script:Motion\.WanderDx / 4\.0\) \* \$dt') 'wander computes the next left position'
Assert-True ($src -match '\$window\.Left = \(Get-SlopPetPlacementLimit -Left \$nextLeft -Top \$window\.Top\)\.Left') 'wander clamps the visible anchor against the work area'

Assert-True ($src -match 'Slop\.Audio\.ps1') 'headless audio module is dot-sourced by the shell'
Assert-True ($src -match 'slop-preflight\.ps1') 'preflight tool is dot-sourced by the shell'
Assert-True ($src -match '\$VoiceEnabledCheck\.IsChecked = \[bool\]\$cfg\.voiceEnabled') 'Settings loads voiceEnabled from config'
Assert-True ($src -match '\$VoiceLanguageCombo\.Text = \[string\]\$cfg\.whisperLanguage') 'Settings loads whisperLanguage from config'
Assert-True ($src -match '\$VoiceMaxSecondsBox\.Text = \[string\]\$cfg\.voiceMaxSeconds') 'Settings loads voiceMaxSeconds from config'
Assert-True ($src -match '\$cfg\.voiceEnabled = \[bool\]\$VoiceEnabledCheck\.IsChecked') 'Settings saves voiceEnabled'
Assert-True ($src -match '\$cfg\.whisperLanguage = \(\[string\]\$VoiceLanguageCombo\.Text\)\.Trim\(\)\.ToLowerInvariant\(\)') 'Settings saves a normalized whisperLanguage'
Assert-True ($src -match '\[int\]::TryParse\(\[string\]\$VoiceMaxSecondsBox\.Text') 'Settings saves a validated voiceMaxSeconds'
Assert-True ($src -match 'Invoke-SlopPreflight -InstallRoot \$script:VoiceInstallRoot') 'Repair voice runs the report-only preflight'
Assert-True ($src -match 'Get-SlopVoiceReadinessText -Config \$cfg') 'Settings shows exact Whisper readiness'
Assert-True ($src -match 'Get-SlopVoiceInstallRoot -InstallRoot') 'voice install root follows the actual app root'
$iss = Get-Content (Join-Path $PSScriptRoot '../installer/Sloppy.iss') -Raw
Assert-True ($iss -match 'Filename: "\{sys\}\\wscript\.exe"') 'installed shortcut uses wscript.exe'
Assert-True ($iss -match 'Parameters: """\{app\}\\run\.vbs"""') 'installed shortcut uses the headless VBS launcher'
Assert-True ($iss -notmatch 'Filename: "\{sys\}\\pwsh\.exe"') 'installed shortcut does not launch pwsh directly'

Assert-True ($src -match 'function Start-SlopVoiceTranscription') 'voice transcription has a named worker starter'
Assert-True ($src -match 'Invoke-SlopWhisperTranscription -Paths \$Paths -WavPath \$Wav') 'voice worker invokes the local Whisper wrapper'
Assert-True ($src -match 'Start-ThreadJob -ScriptBlock \{[\s\S]{0,900}__VOICE__') 'voice job enqueues transcript markers'
Assert-True ($src -match 'Start-Stream -UserText \$voiceText') 'transcript uses the existing text send path'
Assert-True ($src -notmatch '\$MicBtn[\s\S]{0,2400}New-SlopAttachmentFromFile -Path \$script:MicRecorderPath') 'Mic stop no longer attaches the WAV'
Assert-True ($src -match '\$script:VoiceQueue = \[System\.Collections\.Concurrent\.ConcurrentQueue\[string\]\]::new\(\)') 'voice uses a dedicated dispatcher queue'
Assert-True ($src -match '\$script:MicCapTimer\.Interval = \[TimeSpan\]::FromSeconds\(\$script:VoiceMaxSeconds\)') 'hard recording cap is configured from voiceMaxSeconds'
Assert-True ($src -match 'Remove-Item -LiteralPath \$Wav -Force -ErrorAction SilentlyContinue') 'temporary WAV is deleted in the worker finally block'
Assert-True ($src -match '\$SendBtn\.IsEnabled = -not \[bool\]\$script:IsStreaming') 'voice idle state never re-enables Send during a stream'
Assert-True ($src -match "tok\.StartsWith\('__VOICE__'\)") 'voice success marker is handled before plain text'
Assert-True ($src -match 'tok -eq ''__VOICEDONE__''\) \{ \$script:VoiceBusy = \$false; Set-SlopMicUiState -State idle \}') 'voice busy flag is released when the worker finishes'

Assert-True ($src -match 'Get-SlopBrainOrder') 'Brain combo uses the ordered tier list'
Assert-True ($src -match 'Get-SlopBrainModelOptions -Brain') 'model options come from the shared catalog'
Assert-True ($src -notmatch '\$BrainModelBox\.Text = if \(\[string\]::IsNullOrWhiteSpace') 'Brain model box no longer accepts an off-tier saved model'
Assert-True ($src -notmatch 'Tier \(1=built-in, 2=OpenCode, 3=custom\)') 'no tier-3 label remains'
Assert-True ($src -match 'Join-Path \(Split-Path \$PSScriptRoot -Parent\) ''run\.vbs''') 'autostart targets the VBS launcher'
Assert-True ($src -match '(?s)function Remove-SlopLocalData.*?Sync-SlopAutostart -Enabled \$false') 'clearing local data removes the autostart entry'
Assert-True ($src -match "(?s)function Remove-SlopLocalData.*?'profile\.json'") 'clearing local data removes your profile'
Assert-True ($src -notmatch 'Tier 1: local capability toggles') 'tier status never claims inert toggles are active'
Assert-True ($src -match 'OpenCode owns active permissions') 'saved toggles are labelled as a profile preview'

$gitattributes = Get-Content (Join-Path $PSScriptRoot '../.gitattributes') -Raw
$noticesPath = Join-Path $PSScriptRoot '../docs/third-party-notices.md'
$readme = Get-Content (Join-Path $PSScriptRoot '../README.md') -Raw
$architecture = Get-Content (Join-Path $PSScriptRoot '../docs/architecture.md') -Raw
Assert-True ($gitattributes -match 'runtime/whisper/\*\* filter=lfs') 'Whisper runtime is tracked with Git LFS'
Assert-True ($gitattributes -match '\*\.bin filter=lfs') 'Whisper model .bin files are tracked with Git LFS'
Assert-True (Test-Path $noticesPath) 'third-party notices file exists'
if (Test-Path $noticesPath) {
    $notices = Get-Content $noticesPath -Raw
    Assert-True ($notices -match 'whisper\.cpp') 'notices name whisper.cpp'
    Assert-True ($notices -match 'MIT') 'notices record the MIT license'
    Assert-True ($notices -match '55356645c2b361a969dfd0ef2c5a50d530afd8d5') 'notices pin the small model SHA-1'
}
Assert-True ($readme -match 'opt-in push-to-talk audio is transcribed locally') 'README documents shipped local voice transcription'
Assert-True ($architecture -match 'bundled Whisper small') 'architecture documents local voice input'
Assert-True ($readme -match 'Gemma-4-E2B Q4_0') 'README names the Gemma Tier 1 brain'
Assert-True ($architecture -match 'Gemma-4-E2B Q4_0') 'architecture names the Gemma Tier 1 brain'
Assert-True ($gitattributes -match 'runtime/\*\*/\*\.gguf filter=lfs') 'GGUF artifacts are tracked with Git LFS'

Assert-True ($src -match 'Canvas\.Left="10" Canvas\.Top="10"') 'frame sits 10px from the window edge'
Assert-True ($src -match 'clipInset = 8\.0') 'content clip inset follows the tighter margin'
Assert-True ($src -match 'x:Name="OutlinePath"[^>]*Fill="Transparent"') 'outline is a transparent top layer'
Assert-True ($src -match '\$OutlinePath\.Data = \$BodyPath\.Data') 'outline tracks the membrane path each tick'

Assert-True ($src -match 'x:Name="ControlDeckButton"') 'control deck button is wired in the shell'
Assert-True ($src -match '\$script:ChatDeckOpen') 'control deck open state is owned by the shell'
Assert-True ($src -match '\$script:DeckStatusText') 'control deck status is wired in the shell'

Assert-True ($src -match 'function Request-SlopExit') 'exit confirmation has a named entry point'
Assert-True ($src -match '\[System\.Windows\.MessageBox\]::Show\(''Exit Sloppy\?'',\s*''Sloppy'',\s*''YesNo''') 'exit asks a second confirmation'
Assert-True ($src -notmatch '\$script:ChatDeckOpen = \(\$Mode -eq ''Full''\)') 'entering Full does not force the deck over the conversation'
Assert-True ($src -match 'if \(\$result\.ShouldShutdown\) \{\s*Invoke-SlopExit') 'the shutdown phrase uses the shared exit'
Assert-True ($src -notmatch 'ChatModeButton') 'no stale header-button references remain'
Assert-True ($src -notmatch 'Add-SlopDestinationButtons') 'the composer strip no longer duplicates the deck tabs'
Assert-True ($src -match '''DeckCustomizeButton''[\s\S]{0,600}Set-SlopControlDeckSection') 'deck buttons select deck sections'
Assert-True ($src -match 'Resolve-SlopOrbCommand') 'the orb preview commands are wired'
Assert-True ($src -match 'function Set-SlopToolsStatus') 'tool switch status has its own writer'
Assert-True ($src -match "DeckToolsStatusText") 'the Tools section shows a status line'
Assert-True ($src -match 'Enabled now: ') 'the Tools section reports what is actually enabled'
$toggleSave = [regex]::Match($src, 'function Save-SlopControlDeckToggles[\s\S]{0,4000}?(?=\r?\n\$|\r?\nfunction )').Value
Assert-True ($toggleSave -match 'Write-SlopConfig') 'the switch save writes the configuration directly'
Assert-True ($toggleSave -notmatch 'Save-SlopSettings\s*[\|\)]') 'the switch save does not depend on the voice settings path'
Assert-True ($src -match 'FaceOverridePattern\s*=\s*\$orb') 'the orb preview drives the face override'
Assert-True ($src.IndexOf('Resolve-SlopTrickCommand -Text $text') -lt $src.IndexOf('Resolve-SlopOrbCommand -Text $text')) 'tricks take priority over same-named orb patterns'
Assert-True ($src -match 'Motion\.FaceSpeed') 'the face tick reads the per-phase orb speed'
Assert-True ($src -match 'if \(\(\$script:Motion\.Trick -or \$script:Motion\.Feel\) -and \$sig\.Kind -notin @\(''error'',''critical'',''approval''\)\)') 'a trick or feel owns the orb pattern except for urgent states'
Assert-True ($src -match 'if \(\$trick\) \{[\s\S]{0,300}FaceOverrideUntil\s*=\s*\[DateTime\]::MinValue') 'starting a trick clears an orb preview override'
Assert-True ($src -match 'if \(\$text -imatch') 'the unknown-orb guard is case-insensitive'
Assert-True ($src -match 'ReducedMotion[\s\S]{0,300}motion is reduced') 'reduced motion is announced instead of a silent trick'

Assert-True ($src -match '\[System\.Windows\.Controls\.TextBox\]::new\(\)') 'bubbles use read-only TextBox'
Assert-True ($src -match 'IsReadOnly\s*=\s*\$true') 'bubble text cannot be edited'
Assert-True ($src -match 'IsReadOnlyCaretVisible\s*=\s*\$true') 'bubble text is selectable'
Assert-True ($src -notmatch 'CopyButton|ReadAloud|Clipboard') 'no copy or read-aloud affordance'
Assert-True ($src -notmatch 'AssistantBubbleText\.Focus\(\)') 'bubble creation does not steal focus'

Assert-True ($src -match 'deckShutdown\.Add_Click') 'deck exit routes through the shutdown resolver'
Assert-True ($src -match '\$script:SlopShutdownState') 'shutdown confirmation state is owned by the shell'

Assert-True ($readme -match 'belong to \*\*Tier 1\*\*' -and $readme -match 'hidden on Tier 2') 'README scopes switches to Tier 1 only'
Assert-True ($architecture -match 'selectable only') 'architecture documents selectable-only conversation text'
Assert-True ($readme -match 'Sloppy, shutdown') 'README documents the shutdown phrase'
Assert-True ($architecture -match 'fills the work area') 'architecture describes Full as filling the work area'
Assert-True ($readme -match '<img src="assets/sloppy\.png"[^>]*width="400"') 'README hero includes the still PNG'
Assert-True ($readme -match '<img src="assets/Sloppy\.gif"[^>]*width="400"') 'README hero keeps the animated GIF'
Assert-True ($readme -match 'sloppy\.png[\s\S]{0,200}Sloppy\.gif') 'README hero stacks the PNG above the GIF'

# Full mode hides the pet window. A modal ShowDialog main loop returns as soon
# as that window is hidden, ending the script and killing the whole app.
Assert-True ($src -notmatch '\$window\.ShowDialog\(\)') 'main pet window is not a modal dialog'
Assert-True ($src -match '\[System\.Windows\.Threading\.Dispatcher\]::Run\(\)') 'main loop stays alive while the pet window is hidden'
Assert-True ($src -match '\$window\.Add_Closed\(\{[\s\S]{0,2400}BeginInvokeShutdown\(\[System\.Windows\.Threading\.DispatcherPriority\]') 'closing the pet window shuts down the dispatcher with a valid priority'
Assert-True ($src -match '(?s)if \(\$script:OpenCodeSessionId -and \$closeAuth\).*?Wait-Job -Timeout') 'session deletion is awaited before the dispatcher shuts down'
Assert-True ($src -match 'if \(\$null -ne \[System\.Windows\.Application\]::Current\)[\s\S]{0,160}\.Shutdown\(\)') 'application shutdown is guarded when no WPF Application exists'

Assert-True ($src -match '\. \(Join-Path \$PSScriptRoot ''Slop\.AgentPack\.ps1''\)') 'agent pack module is dot-sourced by the shell'
Assert-True ($src -match 'Test-SlopAgentOverlay -Text \$personaText') 'Customize validates persona overlay length before saving'
Assert-True ($src -match 'PersonaListBox\.Add_SelectionChanged') 'persona selection updates the preview'
Assert-True ($src -match 'Get-SlopPersonalityVoice') 'preview uses the shared personality voice'
Assert-True ($src -match 'SLOP_DEBUG_SIGNALS') 'the dev signal command is behind an env guard'
Assert-True ($src -match 'Customize invalid: " \+ \(\$overlay\.Errors -join ''; ''\)') 'Customize reports an overlong overlay with a specific message'
Assert-True ($src -match 'Get-SlopResolvedAgentPack -AppRoot \(Split-Path \$PSScriptRoot -Parent\)') 'shell resolves the app-root identity pack before a request'
Assert-True ($src -match '-Identity \$config -PersonaText \(Read-SlopUserPersona\)') 'resolver receives config identity and the user overlay'
Assert-True ($src -match 'if \(-not \$agentPack\.Ok\)') 'shell fails closed on an unresolved identity'
Assert-True ($src -match 'Sloppy identity could not be resolved') 'resolver failure produces a plain-language bubble'
Assert-True ($src -match '-PersonaText \$agentPack\.Text') 'stream plan receives the resolved system prompt'

Assert-True ($architecture -match 'agent/SLOPPY\.md') 'architecture documents the tracked identity pack'

Assert-True ($src -match '\$script:IdleSeconds\s*=\s*0\.0') 'idle sequence clock is initialised'
Assert-True ($src -match 'Get-SlopIdleFacePattern -Seconds \$script:IdleSeconds') 'idle face follows the idle sequence'
Assert-True ($src -match 'if \(\$idleMood\) \{ \$script:IdleSeconds \+= \$dt \} else \{ \$script:IdleSeconds = 0\.0 \}') 'idle clock runs on wall time while idle'
Assert-True ($src -match 'if \(\$null -eq \$pattern\) \{ \$pattern = Get-SlopIdleFacePattern -Seconds \$script:IdleSeconds \}') 'idle repertoire is the fallback when a state has no orbs'
Assert-True ($src -match "BrainTypeCombo'\)\.Add_SelectionChanged\(\{[\s\S]{0,1200}Update-SlopBrainTierPreview") 'selecting a tier refreshes the Brain card preview'
Assert-True ($src -match '\(\$script:Motion\.Trick -or \$script:Motion\.Feel\)') 'a feel owns the face like a trick'
Assert-True ($src -match 'elseif \(\$script:Motion\.Feel\) \{ Get-SlopFacePatternSpeed') 'a feel picks its orb speed'
# Orb patterns moved into the state catalog; tests/slop-states-check.ps1 owns
# the per-state behaviour. thinking and working intentionally collapse into
# `busy`, and cancelled is a transition back to `ready` by design.
$statesSrc = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '../src/Slop.States.ps1')
Assert-True ($statesSrc -match "'spiro-draw','spiro-helix'") 'busy draws then helixes a rosette'
Assert-True ($statesSrc -match "'spiro-rose'") 'approval pulses a rose'
Assert-True ($statesSrc -match "'spiro-bloom','burst'") 'success blooms first, then bursts'
Assert-True ($statesSrc -match "'cross'") 'a failure keeps the cross face'
Assert-True ($src -match 'Get-SlopStateOrbPattern -State \$state') 'the shell renders the catalog orb pattern'
Assert-True ($src -match "Set-SlopConfigIdentity[\s\S]{0,200}-Color \`$swatch") 'the /color command saves the identity swatch'
Assert-True ($src -match 'Update-SlopIdentityFromConfig') 'the /color command repaints the identity live'
Assert-True ($src -match "Unknown colour '\`$swatch'") 'the /color command rejects unknown swatches'
Assert-True ($src -match 'if \(\$state\.Id -ne \$script:StateId\) \{ \$script:StateId = \$state\.Id; \$script:StateSeconds = 0\.0 \}') 'the state clock restarts when the resolved state changes'
Assert-True ($src -match '-MaxBlendSeconds \$blendCap') 'the face blend is capped to the state orb slice'
Assert-True ($src -match 'if \(\(\$script:Motion\.Trick -or \$script:Motion\.Feel\) -and \$sig\.Kind -notin @\(''error'',''critical'',''approval''\)\) \{\s*\$pattern = \$script:Motion\.FaceExpression') 'an error or approval state keeps its face over a trick'
Assert-True ($src -match 'Get-SlopSenseFacePattern -Kind') 'sense alerts drive the face'
Assert-True ($src -match 'function Initialize-SlopStateOverlay') 'state overlay is initialised'
Assert-True ($src -match 'function Update-SlopStateOverlay') 'state overlay has an update path'
Assert-True ($src -match 'OverlayCircle') 'overlay mirrors the circle glyph'
Assert-True ($src -match 'Get-SlopStateOverlayAlpha') 'overlay opacity comes from the lane alpha'
Assert-True ($src -match 'Get-SlopStateHasBacking') 'attention overlay applies a neutral backing'
Assert-True ($src -match 'Get-SlopTopPressureKind') 'pressure severity uses the top alert kind'
$overlayFn = [regex]::Match($src, 'function Update-SlopStateOverlay[\s\S]*?(?m)^\}').Value
Assert-True ($overlayFn -notmatch 'ColorBrushes') 'the overlay never touches the identity brushes'
Assert-True ($src -match 'Confirm-SlopProblem -State \$script:Motion') 'clicking Sloppy acknowledges a sticky problem'
Assert-True ($src -match '-Kind error `[\s\S]{0,120}-Sticky') 'request failures leave a sticky problem until acknowledged'
Assert-True ($src -match "-notin @\('error','critical','approval'\)") 'transient override never masks an urgent state'

Assert-True ($src -match '\$SlopColors\[''idle''\]\s*=\s*\$identity') 'identity colour feeds the idle signal colour'
Assert-True ($src -match '\$sig = Get-SlopSignal -State \$script:Motion[\s\S]{0,120}Set-SlopVisualFromSignal -Signal \$sig') 'saving a colour re-applies the idle visual'

# Launcher resilience: the console is hidden, so a missing prerequisite must
# surface as a message box, never as a silent exit.
$vbs = Get-Content (Join-Path $PSScriptRoot '../run.vbs') -Raw
Assert-True ($vbs -match 'On Error Resume Next') 'headless launcher survives a missing pwsh'
Assert-True ($vbs -match 'MsgBox') 'headless launcher shows a visible message when pwsh is missing'
Assert-True ($src -match '(?s)try \{\s*Add-Type -AssemblyName PresentationFramework[\s\S]{0,1500}?catch \{[\s\S]{0,1500}?WScript\.Shell[\s\S]{0,600}?exit 1') 'a missing WPF/.NET Desktop Runtime fails with a visible message'
Assert-True ($src -match 'Microsoft\.DotNet\.DesktopRuntime\.\$dotnetMajor') 'the boot message names the Desktop Runtime matching pwsh'
Assert-True ($src -match '__SLOPNOTE__') 'a CPU fallback note is surfaced in chat'

Assert-True ($src -match '\$e\.Exception\.ScriptStackTrace') 'dispatcher handler captures the script stack trace'
Assert-True ($src -match 'Update-SlopDiagnosticLog[^\n]*\$stack') 'stack trace reaches the diagnostic log'
Assert-True ((Get-Content (Join-Path $PSScriptRoot '../src/Slop.Onboarding.ps1') -Raw) -match 'Set-SlopWindowIcon') 'the onboarding dialog carries the app icon'
Assert-True ($src -match 'Initialize-SlopTrayIcon[\s\S]{0,700}Update-SlopDiagnosticLog') 'a failed tray icon load is logged, not silent'
Assert-True ($src -notmatch "PSScriptRoot 'assets") 'the icon path never probes src\assets'

Describe 'Slop shell / XAML static checks' {
    foreach ($check in $script:SlopChecks) {
        $name = $check.Name
        $sb = { $check.Passed | Should -BeTrue }.GetNewClosure()
        It $name $sb
    }
}

Assert-True ($src -match 'Get-SlopInstalledVersion') 'about text shows the installed version'
Assert-True ($src -match 'CheckUpdatesButton') 'update check button is wired'
Assert-True ($src -match 'api\.github\.com/repos/shahriarhaqueabir/Sloppy/releases/latest') 'update check reads the latest release'
Assert-True ($src -match 'OpenReleasesButton') 'releases button is wired'
Assert-True ($src -match 'Resolve-SlopQuickReply -Text \$text') 'static quick replies run before the model'
