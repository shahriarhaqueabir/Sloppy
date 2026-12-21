#requires -Version 7.6
# S.L.O.P. — WPF desktop companion for the local OpenCode service.
# Launch: pwsh -STA -NoProfile -File src/Slop.ps1
$ErrorActionPreference = 'Stop'

try {
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms
}
catch {
    # Launched from a shortcut the console is hidden: a missing .NET Desktop
    # Runtime must still be visible. WScript.Shell is COM, so the message works
    # without WPF or WinForms.
    $dotnetMajor = [Environment]::Version.Major
    $bootMessage = "Sloppy needs the .NET Desktop Runtime (WPF) to draw its window.`n`n" +
        "Install it, then try again:`n  winget install Microsoft.DotNet.DesktopRuntime.$dotnetMajor`n`n" +
        "Or install PowerShell 7.6+ from https://aka.ms/powershell"
    try { (New-Object -ComObject WScript.Shell).Popup($bootMessage, 0, 'Sloppy', 16) | Out-Null }
    catch { Write-Error $bootMessage }
    exit 1
}
. (Join-Path $PSScriptRoot 'Slop.Motion.ps1')
. (Join-Path $PSScriptRoot 'Slop.States.ps1')
Initialize-SlopPerformanceStates -Durations $script:SlopTrickDurations -OrbPhases $script:SlopTrickOrbPhases
. (Join-Path $PSScriptRoot 'Slop.Sense.ps1')
. (Join-Path $PSScriptRoot 'Slop.Companion.ps1')
. (Join-Path $PSScriptRoot 'Slop.Frame.ps1')
. (Join-Path $PSScriptRoot 'Slop.Face.ps1')
. (Join-Path $PSScriptRoot 'Slop.ChatWindow.ps1')
. (Join-Path $PSScriptRoot 'Slop.ControlDeck.ps1')
. (Join-Path $PSScriptRoot 'Slop.PaneMovement.ps1')
. (Join-Path $PSScriptRoot 'Slop.QuickReply.ps1')
. (Join-Path $PSScriptRoot 'Slop.Lifecycle.ps1')
. (Join-Path $PSScriptRoot 'Slop.OpenCode.ps1')
# Sloppy companion modules. Order matters: Provider/Onboarding/Route depend on
# Config; Route also needs OpenCodeProfile, LocalModel and the OpenCode bridge.
# Config owns paths and identity; AgentPack resolves the tracked persona pack.
. (Join-Path $PSScriptRoot 'Slop.Config.ps1')
. (Join-Path $PSScriptRoot 'Slop.Personas.ps1')
. (Join-Path $PSScriptRoot 'Slop.Profile.ps1')
. (Join-Path $PSScriptRoot 'Slop.ModelCatalog.ps1')
# The control deck reports the live Tier 1 tool set the moment the chat window
# opens, before any request has been routed. Load the pure tool module here so
# that first-open path never depends on a route having run.
. (Join-Path $PSScriptRoot 'Slop.Tools.ps1')
. (Join-Path $PSScriptRoot 'Slop.AgentPack.ps1')
. (Join-Path $PSScriptRoot 'Slop.Audio.ps1')
. (Join-Path $PSScriptRoot 'Slop.Speech.ps1')
. (Join-Path $PSScriptRoot 'Slop.Reminders.ps1')
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'tools/slop-preflight.ps1')
. (Join-Path $PSScriptRoot 'Slop.LocalModel.ps1')
. (Join-Path $PSScriptRoot 'Slop.OpenCodeProfile.ps1')
. (Join-Path $PSScriptRoot 'Slop.Provider.ps1')
. (Join-Path $PSScriptRoot 'Slop.Onboarding.ps1')
. (Join-Path $PSScriptRoot 'Slop.Route.ps1')
. (Join-Path $PSScriptRoot 'Slop.Disclosure.ps1')
. (Join-Path $PSScriptRoot 'Slop.Surfaces.ps1')
. (Join-Path $PSScriptRoot 'Slop.Dialogs.ps1')
. (Join-Path $PSScriptRoot 'Slop.Shutdown.ps1')
# Disclosure acceptance is per app lifetime; never persisted.
$script:SlopDisclosureAccepted = $false
$script:SlopShutdownState = New-SlopShutdownConfirmation
$script:VoiceInstallRoot = Get-SlopVoiceInstallRoot -InstallRoot (Split-Path $PSScriptRoot -Parent)

$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Sloppy"
        MinWidth="484" MinHeight="330" Width="550" Height="500"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="True" ResizeMode="CanResize" ShowInTaskbar="False"
        WindowStartupLocation="Manual" UseLayoutRounding="True">
  <Window.Resources>
    <!-- Flat buttons still need hover / pressed / keyboard-focus affordances. -->
    <Style x:Key="SlopButton" TargetType="Button">
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="BorderBrush" Value="Transparent"/>
      <Style.Triggers>
        <Trigger Property="IsMouseOver" Value="True">
          <Setter Property="BorderBrush" Value="#77FFFFFF"/>
          <Setter Property="Opacity" Value="0.92"/>
        </Trigger>
        <Trigger Property="IsPressed" Value="True">
          <Setter Property="BorderBrush" Value="#DDFFFFFF"/>
          <Setter Property="Opacity" Value="0.72"/>
        </Trigger>
        <!-- Last so keyboard focus wins over hover and press on the border. -->
        <Trigger Property="IsKeyboardFocused" Value="True">
          <Setter Property="BorderBrush" Value="#3B82F6"/>
        </Trigger>
      </Style.Triggers>
    </Style>
    <!-- Header dots: the resting border lives here, not on each button, so
         the SlopButton triggers above can still change it on hover and focus. -->
    <Style x:Key="SlopDotButton" TargetType="Button" BasedOn="{StaticResource SlopButton}">
      <Setter Property="BorderBrush" Value="#55FFFFFF"/>
    </Style>
    <!-- Composer actions share one look and hit area; width comes from
         content plus MinWidth, never a fixed number. -->
    <Style x:Key="SlopComposerButton" TargetType="Button" BasedOn="{StaticResource SlopButton}">
      <Setter Property="Height" Value="28"/>
      <Setter Property="MinWidth" Value="34"/>
      <Setter Property="Padding" Value="8,0"/>
      <Setter Property="Background" Value="#F2263348"/>
      <Setter Property="Foreground" Value="#EAEAEA"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FontSize" Value="13"/>
    </Style>
  </Window.Resources>
  <Canvas x:Name="Stage">
    <!-- Expanded frame (hidden until click) -->
    <!-- Organic body: path coordinates are WINDOW space, so the Path sits at Canvas origin.
         Round line joins/caps keep the outline smooth; no Aliased EdgeMode on curves. -->
    <Path x:Name="BodyPath"
          Fill="#D81E293B" Stroke="Transparent" StrokeThickness="0"
          StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"
          IsHitTestVisible="False" Opacity="0" Visibility="Collapsed"/>
    <!-- Glossy rim highlight along the upper-left arc, inset from the outline -->
    <Path x:Name="HeadHighlight"
          Stroke="#553B82F6" StrokeThickness="2" StrokeLineJoin="Round"
          StrokeStartLineCap="Round" StrokeEndLineCap="Round" IsHitTestVisible="False"
          Opacity="0" Visibility="Collapsed"/>

    <!-- Stable content layer: rounded clip keeps rectangular rows off the curve -->
    <Grid x:Name="Frame" Width="530" Height="480" Canvas.Left="10" Canvas.Top="10"
          Opacity="0" Visibility="Collapsed">
      <Grid.Clip>
        <!-- Inset from the tightened frame; SizeChanged rebuilds this for resized windows. -->
        <RectangleGeometry Rect="8,8,514,464" RadiusX="42.8" RadiusY="42.8"/>
      </Grid.Clip>
      <Grid.RowDefinitions>
        <RowDefinition Height="36"/>
        <RowDefinition Height="*"/>
        <RowDefinition Height="Auto"/>
      </Grid.RowDefinitions>
      <Border x:Name="DragHandle" Grid.Row="0" Background="Transparent" Cursor="SizeAll"/>
      <Canvas x:Name="ShapeGlyph" Width="8" Height="8" HorizontalAlignment="Left"
              VerticalAlignment="Center" Margin="16,0,0,0" IsHitTestVisible="False">
        <Ellipse x:Name="GlyphCircle" Width="8" Height="8" Fill="#3B82F6" Stroke="#CCFFFFFF" StrokeThickness="0.75" Visibility="Visible"/>
        <Rectangle x:Name="GlyphSquare" Width="8" Height="8" Fill="#3B82F6" Stroke="#CCFFFFFF" StrokeThickness="0.75" Visibility="Collapsed"/>
        <Polygon x:Name="GlyphTri" Points="4,0 8,8 0,8" Fill="#3B82F6" Stroke="#CCFFFFFF" StrokeThickness="0.75" Visibility="Collapsed"/>
        <Rectangle x:Name="GlyphRect" Width="8" Height="6" Canvas.Top="1" Fill="#3B82F6" Stroke="#CCFFFFFF" StrokeThickness="0.75" Visibility="Collapsed"/>
      </Canvas>
      <Rectangle x:Name="StatusDot" Width="8" Height="8" Fill="#3B82F6"
                 HorizontalAlignment="Left" VerticalAlignment="Center" Margin="28,0,0,0"
                 IsHitTestVisible="False"/>
      <TextBlock Text="Sloppy" Foreground="#EAEAEA" FontWeight="Bold" FontSize="13"
                 VerticalAlignment="Center" Margin="98,0,0,0" IsHitTestVisible="False"/>
      <!-- Always-visible disclosure: the real route, never just a tier label.
           Right margin keeps the ellipsis clear of the dot tray at MinWidth. -->
      <TextBlock x:Name="RouteBadge" Grid.Row="0" HorizontalAlignment="Left"
                 VerticalAlignment="Center" Margin="162,0,112,0" MaxWidth="206"
                 TextTrimming="CharacterEllipsis" FontSize="9" Foreground="#B8B8C0"
                 Text="Local · bundled · Gemma-4-E2B Q4_0"
                 AutomationProperties.Name="Local · bundled · Gemma-4-E2B Q4_0" IsHitTestVisible="False"/>
      <!-- Three faint embedded dots near the wide head shelf; revealed on hover -->
      <Border x:Name="ControlDots" Grid.Row="0" HorizontalAlignment="Right"
              VerticalAlignment="Center" Margin="0,0,14,0" Padding="3"
              Background="#221E293B" BorderBrush="#44FFFFFF" BorderThickness="1"
              CornerRadius="10" Opacity="0.6" SnapsToDevicePixels="True">
        <StackPanel Orientation="Horizontal">
          <Button x:Name="ControlDeckButton" Width="18" Height="18" Margin="0,0,4,0"
                  Style="{StaticResource SlopDotButton}" Background="#33BFDBFE"
                  Cursor="Hand" FontSize="9" FontWeight="Bold"
                  Content="☰" ToolTip="Open control deck" AutomationProperties.Name="Open control deck"/>
          <Button x:Name="SettingsDot" Width="18" Height="18" Margin="0,0,4,0"
                  Style="{StaticResource SlopDotButton}" Background="#33BFDBFE"
                  Cursor="Hand" FontSize="9" FontWeight="Bold"
                  Content="□" ToolTip="Open chat window" AutomationProperties.Name="Open chat window"/>
          <Button x:Name="PinDot" Width="18" Height="18" Margin="0,0,4,0"
                  Style="{StaticResource SlopDotButton}" Background="#33BFDBFE"
                  Cursor="Hand" FontSize="9" FontWeight="Bold"
                  Content="_" ToolTip="Minimize to blob" AutomationProperties.Name="Collapse to compact Sloppy"/>
          <Button x:Name="CloseDot" Width="18" Height="18"
                  Style="{StaticResource SlopDotButton}" Background="#33BFDBFE"
                  Cursor="Hand" FontSize="9" FontWeight="Bold"
                  Content="X" ToolTip="Exit Sloppy" AutomationProperties.Name="Exit Sloppy"/>
        </StackPanel>
      </Border>
      <Border Grid.Row="1" Margin="24,12,24,8" CornerRadius="14" Background="#1AFFFFFF" BorderBrush="#33FFFFFF" BorderThickness="1">
        <Grid>
          <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
          </Grid.RowDefinitions>
          <!-- Chat fills the middle cell of the body; only one view is visible. -->
          <Grid Grid.Row="1">
            <ScrollViewer x:Name="ChatScroll" VerticalScrollBarVisibility="Auto" Margin="12">
              <StackPanel x:Name="ChatStack"/>
            </ScrollViewer>
          </Grid>
        </Grid>
      </Border>
      <Border x:Name="InputTile" Grid.Row="2" Background="#1EFFFFFF"
              BorderBrush="#33FFFFFF" BorderThickness="1" Padding="12"
              Margin="24,8,24,20" CornerRadius="14" SnapsToDevicePixels="True">
        <Grid>
          <Grid.ColumnDefinitions>
            <ColumnDefinition Width="*"/>
            <ColumnDefinition Width="Auto"/>
            <ColumnDefinition Width="Auto"/>
            <ColumnDefinition Width="Auto"/>
            <ColumnDefinition Width="Auto"/>
          </Grid.ColumnDefinitions>
          <Grid Grid.Column="0">
            <TextBox x:Name="InputBox" Height="34" FontSize="12"
                     Background="#18FFFFFF" Foreground="#EAEAEA" BorderBrush="#33FFFFFF"
                     CaretBrush="#EAEAEA" Padding="6,4" AcceptsReturn="False"
                     VerticalContentAlignment="Center"
                     AutomationProperties.Name="Message"
                     ToolTip="Type a message, then press Enter to send"/>
            <TextBlock x:Name="InputPlaceholder" Text="Ask something…" FontSize="12"
                       Foreground="#77EAEAEA" VerticalAlignment="Center" Margin="7,0,0,0"
                       IsHitTestVisible="False"/>
          </Grid>
          <Button x:Name="MicBtn" Grid.Column="1" Content="🎤" Style="{StaticResource SlopComposerButton}"
                  MinWidth="34" Margin="6,0,0,0" Background="Transparent" Foreground="#AAA"
                  AutomationProperties.Name="Voice input"
                  ToolTip="Record a short voice note (click to start/stop)"/>
          <Button x:Name="StopBtn" Grid.Column="2" Content="■" Style="{StaticResource SlopComposerButton}"
                  MinWidth="40" Margin="6,0,0,0" Background="#7F1D1D" Foreground="White"
                  FontSize="11" Visibility="Collapsed"
                  AutomationProperties.Name="Stop request"/>
          <Button x:Name="SendBtn" Grid.Column="3" Content="Send" Style="{StaticResource SlopComposerButton}"
                  MinWidth="56" Margin="6,0,0,0" Background="#3B82F6" Foreground="White"
                  FontWeight="SemiBold" FontSize="12"
                  AutomationProperties.Name="Send message"/>
          <Button x:Name="HushBtn" Grid.Column="4" Content="🔇" Style="{StaticResource SlopComposerButton}"
                  MinWidth="34" Margin="6,0,0,0"
                  AutomationProperties.Name="Stop speaking"
                  ToolTip="Stop speaking"/>
        </Grid>
      </Border>
    </Grid>

    <!-- Outline is the outermost layer: transparent fill, visible stroke. -->
    <Path x:Name="OutlinePath"
          Fill="Transparent" Stroke="#CC3B82F6" StrokeThickness="3"
          StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"
          IsHitTestVisible="False" Opacity="0" Visibility="Collapsed"/>

    <!-- Bottom-right resize grip for growing the conversation workspace -->
    <Border x:Name="ResizeGrip" Width="16" Height="16" Canvas.Right="0" Canvas.Bottom="0"
            Background="Transparent" Cursor="SizeNWSE" ToolTip="Resize"/>


    <!-- Idle Sloppy shapes (only one visible) -->
    <Canvas x:Name="PeaCanvas" Width="26" Height="26" Canvas.Left="262" Canvas.Top="237" Cursor="Hand">
      <Rectangle x:Name="ShapeSquare" Width="26" Height="26" Fill="#3B82F6" Visibility="Visible" RenderTransformOrigin="0.5,0.5">
        <Rectangle.RenderTransform><ScaleTransform ScaleX="1" ScaleY="1"/></Rectangle.RenderTransform>
        <Rectangle.Effect><DropShadowEffect Color="#000" BlurRadius="4" ShadowDepth="2" Opacity="0.5"/></Rectangle.Effect>
      </Rectangle>
      <Ellipse x:Name="ShapeCircle" Width="26" Height="26" Fill="#3B82F6" Visibility="Collapsed" RenderTransformOrigin="0.5,0.5">
        <Ellipse.RenderTransform><ScaleTransform ScaleX="1" ScaleY="1"/></Ellipse.RenderTransform>
        <Ellipse.Effect><DropShadowEffect Color="#000" BlurRadius="4" ShadowDepth="2" Opacity="0.5"/></Ellipse.Effect>
      </Ellipse>
      <Polygon x:Name="ShapeTri" Points="13,0 26,26 0,26" Fill="#3B82F6" Visibility="Collapsed" RenderTransformOrigin="0.5,0.5">
        <Polygon.RenderTransform><ScaleTransform ScaleX="1" ScaleY="1"/></Polygon.RenderTransform>
        <Polygon.Effect><DropShadowEffect Color="#000" BlurRadius="4" ShadowDepth="2" Opacity="0.5"/></Polygon.Effect>
      </Polygon>
      <Rectangle x:Name="ShapeRect" Width="26" Height="18" Canvas.Left="0" Canvas.Top="4" Fill="#3B82F6" Visibility="Collapsed" RenderTransformOrigin="0.5,0.5">
        <Rectangle.RenderTransform><ScaleTransform ScaleX="1" ScaleY="1"/></Rectangle.RenderTransform>
        <Rectangle.Effect><DropShadowEffect Color="#000" BlurRadius="4" ShadowDepth="2" Opacity="0.5"/></Rectangle.Effect>
      </Rectangle>
      <!-- Semantic overlay: same geometry as the glyphs, above them. One shared
           gradient brush carries the state tint; the identity base is untouched. -->
      <Ellipse x:Name="OverlayCircle" Width="26" Height="26" IsHitTestVisible="False" Visibility="Collapsed"/>
      <Rectangle x:Name="OverlaySquare" Width="26" Height="26" IsHitTestVisible="False" Visibility="Collapsed"/>
      <Polygon x:Name="OverlayTri" Points="13,0 26,26 0,26" IsHitTestVisible="False" Visibility="Collapsed"/>
      <Rectangle x:Name="OverlayRect" Width="26" Height="18" Canvas.Left="0" Canvas.Top="4" IsHitTestVisible="False" Visibility="Collapsed"/>
      <Rectangle Width="5" Height="4" Canvas.Left="5" Canvas.Top="4" Fill="#BFDBFE" Opacity="0.7" IsHitTestVisible="False"/>
      <Rectangle Width="3" Height="2" Canvas.Left="18" Canvas.Top="18" Fill="#1E3A8A" Opacity="0.5" IsHitTestVisible="False"/>
    </Canvas>

    <Ellipse x:Name="GroundShadow" Width="30" Height="8" Canvas.Left="260" Canvas.Top="261" Fill="#000" Opacity="0.4" IsHitTestVisible="False">
      <Ellipse.Effect><BlurEffect Radius="4"/></Ellipse.Effect>
    </Ellipse>
  </Canvas>
</Window>
'@

$window = [System.Windows.Markup.XamlReader]::Parse($xaml)
$window.Dispatcher.Add_UnhandledException({
    param($s, $e)
    # Keep the app alive on a stray UI exception, but leave a trace: a silent
    # swallow made a broken click handler indistinguishable from a dead click.
    $detail = if ($e.Exception.InnerException) { $e.Exception.InnerException.Message } else { $e.Exception.Message }
    # A script stack trace names the failing handler and line; the CLR stack is
    # the fallback when the exception came from outside PowerShell code.
    $stack = if ($e.Exception.ScriptStackTrace) { $e.Exception.ScriptStackTrace } else { $e.Exception.StackTrace }
    Update-SlopDiagnosticLog -Message ("{0}: {1} | at {2}" -f $e.Exception.GetType().Name, $detail, $stack)
    Write-Warning $detail
    $e.Handled = $true
})

$Frame = $window.FindName('Frame')
$StatusDot = $window.FindName('StatusDot')
$RouteBadge = $window.FindName('RouteBadge')
$DragHandle = $window.FindName('DragHandle')
$BodyPath = $window.FindName('BodyPath')
$OutlinePath = $window.FindName('OutlinePath')
$HeadHighlight = $window.FindName('HeadHighlight')
$ControlDeckButton = $window.FindName('ControlDeckButton')
$SettingsDot = $window.FindName('SettingsDot')
$PinDot = $window.FindName('PinDot')
$CloseDot = $window.FindName('CloseDot')
$ControlDots = $window.FindName('ControlDots')
$ResizeGrip = $window.FindName('ResizeGrip')
$ChatScroll = $window.FindName('ChatScroll')
$ChatStack = $window.FindName('ChatStack')
# Four quiet destinations. All are collapsed except the active one (or chat).
# BrainLocalityCombo and BrainTierCombo removed; tier is encoded in the brain choice.
$InputBox = $window.FindName('InputBox')
$InputPlaceholder = $window.FindName('InputPlaceholder')
$MicBtn = $window.FindName('MicBtn')
$SendBtn = $window.FindName('SendBtn')
$StopBtn = $window.FindName('StopBtn')
$PeaCanvas = $window.FindName('PeaCanvas')
$GroundShadow = $window.FindName('GroundShadow')

function Get-SlopWindowIconPath {
    # The app root owns the one icon; there is no src\assets copy.
    return (Join-Path $PSScriptRoot '..\assets\sloppy.ico')
}

function Set-SlopWindowIcon {
    # The process is pwsh, so Windows would show the PowerShell icon in the
    # taskbar and Alt-Tab. Every Sloppy window carries the app icon instead.
    param([Parameter(Mandatory)]$Target)
    try {
        $iconPath = Get-SlopWindowIconPath
        if (-not (Test-Path -LiteralPath $iconPath)) { return }
        $icon = [System.Drawing.Icon]::new($iconPath)
        try {
            $Target.Icon = [System.Windows.Interop.Imaging]::CreateBitmapSourceFromHIcon(
                $icon.Handle,
                [System.Windows.Int32Rect]::Empty,
                [System.Windows.Media.Imaging.BitmapSizeOptions]::FromEmptyOptions())
        } finally {
            $icon.Dispose()
        }
    } catch {
        Write-Warning ("window icon could not be set: {0}" -f $_.Exception.Message)
    }
}
Set-SlopWindowIcon -Target $window

$GlyphCircle = $window.FindName('GlyphCircle')
$GlyphSquare = $window.FindName('GlyphSquare')
$GlyphTri = $window.FindName('GlyphTri')
$GlyphRect = $window.FindName('GlyphRect')
$script:GlyphShapes = @($GlyphCircle, $GlyphSquare, $GlyphTri, $GlyphRect)

$ShapeSquare = $window.FindName('ShapeSquare')
$ShapeCircle = $window.FindName('ShapeCircle')
$ShapeTri = $window.FindName('ShapeTri')
$ShapeRect = $window.FindName('ShapeRect')
# Same order as $script:Shapes (circle, square, tri, rect) so visibility can
# mirror the glyph index directly.
$script:OverlayShapes = @(
    $window.FindName('OverlayCircle'),
    $window.FindName('OverlaySquare'),
    $window.FindName('OverlayTri'),
    $window.FindName('OverlayRect')
)

# park on the primary monitor, top-left area so it is always visible
$script:WorkArea = [System.Windows.SystemParameters]::WorkArea
# Placement limits apply to the visible pet anchor, not the transparent window:
# the creature keeps a taskbar-sized gap from every work-area edge while the
# empty window margin may overhang the screen.
$script:SlopPetAnchorSize = 120.0
$script:SlopEdgeGap = 48.0
$window.Left = 100
$window.Top = 100

function Get-SlopPetPlacementLimit {
    param([double]$Left, [double]$Top)
    $wa = [System.Windows.SystemParameters]::WorkArea
    return Get-SlopAnchorLimitedRect -Left $Left -Top $Top `
        -Width $window.ActualWidth -Height $window.ActualHeight `
        -WorkArea @{ X = $wa.X; Y = $wa.Y; Width = $wa.Width; Height = $wa.Height } `
        -Gap $script:SlopEdgeGap `
        -AnchorWidth $script:SlopPetAnchorSize -AnchorHeight $script:SlopPetAnchorSize
}

function Set-SlopPetRectInWorkArea {
    $r = Get-SlopPetPlacementLimit -Left $window.Left -Top $window.Top
    if (Test-SlopPaneClampNeeded -Value ([double]$window.Left) -Minimum ([double]$r.Left) -Maximum ([double]$r.Left) -Tolerance 4) {
        $window.Left = $r.Left
    }
    if (Test-SlopPaneClampNeeded -Value ([double]$window.Top) -Minimum ([double]$r.Top) -Maximum ([double]$r.Top) -Tolerance 4) {
        $window.Top = $r.Top
    }
}
$window.Add_LocationChanged({ Set-SlopPetRectInWorkArea })

$DragHandle.Add_MouseLeftButtonDown({ $window.DragMove() })

$script:resizeOrigin = $null
$ResizeGrip.Add_MouseLeftButtonDown({
    param($s, $e)
    $p = $e.GetPosition($window)
    $script:resizeOrigin = @($p.X, $p.Y, $window.ActualWidth, $window.ActualHeight)
    $ResizeGrip.CaptureMouse()
    $e.Handled = $true
})
$ResizeGrip.Add_MouseMove({
    param($s, $e)
    if (-not $script:resizeOrigin) { return }
    $p = $e.GetPosition($window)
    $wa = [System.Windows.SystemParameters]::WorkArea
    $maxW = [Math]::Min(1280.0, [double]$wa.Width)
    $maxH = [Math]::Min(1840.0, [double]$wa.Height)
    $window.Width  = [Math]::Max(468.0, [Math]::Min($maxW, $script:resizeOrigin[2] + ($p.X - $script:resizeOrigin[0])))
    $window.Height = [Math]::Max(314.0, [Math]::Min($maxH, $script:resizeOrigin[3] + ($p.Y - $script:resizeOrigin[1])))
})
$ResizeGrip.Add_MouseLeftButtonUp({
    param($s, $e)
    $script:resizeOrigin = $null
    $ResizeGrip.ReleaseMouseCapture()
    Set-SlopPetRectInWorkArea
})

function Update-SlopFrameClip {
    $Frame.Width = [Math]::Max(300.0, $window.ActualWidth - 20)
    $Frame.Height = [Math]::Max(200.0, $window.ActualHeight - 20)
    # Keep rectangular content inside the organic rounded body. The body radius
    # tracks 0.11*min(W,H); asymmetry and dents can push the edge inward, so we
    # inset a bit more and shrink the clip radius to avoid top/bottom corner cuts.
    $clipInset = 8.0
    $clipRadius = [Math]::Max(24.0, 0.11 * [Math]::Min($Frame.Width, $Frame.Height) - 10.0)
    $clipRect = [System.Windows.Rect]::new($clipInset, $clipInset,
        [Math]::Max(10.0, $Frame.Width - 2*$clipInset), [Math]::Max(10.0, $Frame.Height - 2*$clipInset))
    $Frame.Clip = [System.Windows.Media.RectangleGeometry]::new($clipRect, $clipRadius, $clipRadius)
    if ($script:Membrane) { $script:Membrane.SetFrame([float]$Frame.Width, [float]$Frame.Height) }
}

# The idle Sloppy and its shadow must stay inside the window at every size.
# Hardcoded coordinates were left behind when the window was shrunk, which
# clipped the only visible collapsed element entirely.
function Update-PeaAnchor {
    $w = [Math]::Max(26.0, $window.ActualWidth)
    $h = [Math]::Max(26.0, $window.ActualHeight)
    [System.Windows.Controls.Canvas]::SetLeft($PeaCanvas, ($w - 26.0) / 2.0)
    [System.Windows.Controls.Canvas]::SetTop($PeaCanvas, ($h - 26.0) / 2.0)
    [System.Windows.Controls.Canvas]::SetLeft($GroundShadow, ($w - 30.0) / 2.0)
    [System.Windows.Controls.Canvas]::SetTop($GroundShadow, [Math]::Max(0.0, ($h - 26.0) / 2.0 + 24.0))
}

# Growth origin used by the membrane: Sloppy's centre in window coordinates.
# Sloppy sits at the window centre, so the body unfurls from the middle.
function Get-SlopPeaOrigin {
    $w = [Math]::Max(26.0, $window.ActualWidth)
    $h = [Math]::Max(26.0, $window.ActualHeight)
    return @(([float](($w - 26.0) / 2.0 + 13.0)), ([float](($h - 26.0) / 2.0 + 13.0)))
}

# The particle layer follows the compact Sloppy: a small aura square centred on
# it. Called from mode/size hooks and once per tick so the region tracks the
# Sloppy as it moves.
function Update-SlopFaceRegion {
    if (-not $script:FaceLayer) { return }
    $layer = $script:FaceLayer
    if (-not $layer.Parent) {
        $idx = $Stage.Children.IndexOf($Frame)
        if ($idx -lt 0) { $idx = 0 }
        $Stage.Children.Insert($idx, $layer)
    }
    # Sloppy is the pet's only face surface now; chat has its own window, so
    # the particle field always uses the compact aura around Sloppy.
    $w = [double](Get-SlopDesignToken -Name 'face.region.compact')
    $h = $w
    $px = [System.Windows.Controls.Canvas]::GetLeft($PeaCanvas)
    $py = [System.Windows.Controls.Canvas]::GetTop($PeaCanvas)
    if ([double]::IsNaN($px)) { $px = ([Math]::Max(26.0, $window.ActualWidth) - 26.0) / 2.0 }
    if ([double]::IsNaN($py)) { $py = ([Math]::Max(26.0, $window.ActualHeight) - 26.0) / 2.0 }
    $layer.Width = $w
    $layer.Height = $h
    [System.Windows.Controls.Canvas]::SetLeft($layer, $px + 13.0 - $w / 2.0)
    [System.Windows.Controls.Canvas]::SetTop($layer, $py + 13.0 - $h / 2.0)
    # Soft radial edge instead of a hard Clip. Dot positions are normalized to
    # the layer, so a fixed rounded-rect clip slices the outermost orbs into
    # crescents and fragments. A relative-bounds gradient mask fades them out
    # before any boundary and never needs rebuilding on resize.
    if (-not $script:FaceOpacityMask) {
        $mask = [System.Windows.Media.RadialGradientBrush]::new()
        $mask.Center = [System.Windows.Point]::new(0.5, 0.5)
        $mask.GradientOrigin = [System.Windows.Point]::new(0.5, 0.5)
        $mask.RadiusX = 0.72
        $mask.RadiusY = 0.72
        $mask.GradientStops.Add([System.Windows.Media.GradientStop]::new(
            [System.Windows.Media.Color]::FromArgb(255, 255, 255, 255), 0.0))
        $mask.GradientStops.Add([System.Windows.Media.GradientStop]::new(
            [System.Windows.Media.Color]::FromArgb(255, 255, 255, 255), 0.55))
        $mask.GradientStops.Add([System.Windows.Media.GradientStop]::new(
            [System.Windows.Media.Color]::FromArgb(0, 255, 255, 255), 1.0))
        $mask.Freeze()
        $script:FaceOpacityMask = $mask
    }
    $layer.OpacityMask = $script:FaceOpacityMask
    $script:FaceRegion = @{ Width = $w; Height = $h }
}

$window.Add_SizeChanged({
    param($s, $e)
    $script:WorkArea = [System.Windows.SystemParameters]::WorkArea
    # 10 px of goo room on every side, matching the frame engine's margin.
    Update-SlopFrameClip
    Update-PeaAnchor
    Update-SlopFaceRegion
})
# Chat lives in its own transparent window. The pet keeps its compact surface
# and position; these variables are the only owners of chat-window state.
$script:ChatWindow = $null
$script:ChatMode = 'Extended'
$script:ChatStoredPetRect = $null
$script:ChatDragLast = $null
$script:ChatDeckOpen = $false
$script:ChatDeckSection = 'Settings'
# Only {Id, Name} pairs are cached here. Raw catalog payloads and auth headers
# never leave the model catalog module.
$script:DeckModelUiUpdating = $false
# Tier 2 model list cache: the live catalog is throttled and shared by the
# panel initializer and the tier switch, so neither hits the network per open.
$script:Tier2ModelCache = @{ Models = @(); FetchedAt = $null }
# Tier 1 conversation memory: the last turns resent to the builtin brain.
# Errors, cancellations and empty bubbles never enter it; conversation
# deletion clears it. Capped at 24 entries to match New-SlopChatRequestBody.
$script:ConversationLog = [Collections.Generic.List[object]]::new()

function Add-SlopConversationTurn {
    param(
        [Parameter(Mandatory)][ValidateSet('user', 'assistant')][string]$Role,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text
    )
    if ([string]::IsNullOrWhiteSpace($Text)) { return }
    $content = $Text
    # The request builder rejects history over its limit; trim before storing.
    if ($content.Length -gt 7800) { $content = $content.Substring(0, 7800) }
    $script:ConversationLog.Add(@{ role = $Role; content = $content }) | Out-Null
    $excess = $script:ConversationLog.Count - 24
    if ($excess -gt 0) { $script:ConversationLog.RemoveRange(0, $excess) }
}
$script:DeckExpandedHeight = $null
$script:DeckExpandedMode = $null
$script:PetControls = @{}

function Get-SlopCurrentPetRect {
    return @{
        Left = $window.Left; Top = $window.Top
        Width = $window.ActualWidth; Height = $window.ActualHeight
    }
}

function Restore-SlopPetRect {
    param([Parameter(Mandatory)][hashtable]$Rect)
    $r = Get-SlopRestoredPetRect -StoredRect $Rect
    $window.Left = $r.Left
    $window.Top = $r.Top
    $window.Width = $r.Width
    $window.Height = $r.Height
}

function Set-SlopPetChatInteraction {
    param([bool]$ChatOpen)
    $state = Get-SlopPanePetState -ChatMode $script:ChatMode -ChatOpen $ChatOpen
    $PeaCanvas.IsHitTestVisible = [bool]$state.Interactive
    $window.Topmost = [bool]$state.Topmost
    $DragHandle.Cursor = if ($state.Interactive) { 'Hand' } else { 'Arrow' }
    $ControlDots.IsHitTestVisible = [bool]$state.Interactive
    if ($state.Visible) {
        if (-not $window.IsVisible) { $window.Show() }
    } elseif ($window.IsVisible) {
        $window.Hide()
    }
}

function Save-SlopMainChatControls {
    $script:PetControls = @{
        ChatScroll = $ChatScroll; ChatStack = $ChatStack
        InputBox = $InputBox
        InputPlaceholder = $InputPlaceholder; MicBtn = $MicBtn
        SendBtn = $SendBtn; StopBtn = $StopBtn
    }
}
Save-SlopMainChatControls

function Move-SlopChatBubbles {
    param([Parameter(Mandatory)]$From, [Parameter(Mandatory)]$To)
    if ($From -eq $To) { return }
    foreach ($child in @($From.Children)) {
        $From.Children.Remove($child) | Out-Null
        $To.Children.Add($child) | Out-Null
    }
}

function Use-SlopChatControls {
    param([Parameter(Mandatory)]$Target)
    $script:ChatScroll = $Target.FindName('ChatScroll')
    $script:ChatStack = $Target.FindName('ChatStack')
    $script:InputBox = $Target.FindName('InputBox')
    $script:InputPlaceholder = $Target.FindName('InputPlaceholder')
    $script:MicBtn = $Target.FindName('MicBtn')
    $script:SendBtn = $Target.FindName('SendBtn')
    $script:StopBtn = $Target.FindName('StopBtn')
    $script:ChatDeckPanel = $Target.FindName('ChatDeckPanel')
    $script:DeckStatusText = $Target.FindName('DeckStatusText')
    $script:DeckUnderHoodText = $Target.FindName('DeckUnderHoodText')
    $script:DeckBody = $Target.FindName('DeckBody')
    $script:DeckDataPathText = $Target.FindName('DeckDataPathText')
    # These are initialized before any use: the population loops below would
    # otherwise call methods on $null on the first open of the chat window.
    $script:VoiceLanguageCombo = $Target.FindName('VoiceLanguageCombo')
    foreach ($language in Get-SlopWhisperLanguages) {
        $script:VoiceLanguageCombo.Items.Add($language) | Out-Null
    }
    Move-SlopChatBubbles -From $script:PetControls.ChatStack -To $script:ChatStack
    $script:AutostartButton = $Target.FindName('AutostartButton')
    $script:SettingsRouteText = $Target.FindName('SettingsRouteText')
    $script:SettingsModelBox = $Target.FindName('SettingsModelBox')
    $script:SettingsBaseUrlBox = $Target.FindName('SettingsBaseUrlBox')
    $script:SettingsAgentIdBox = $Target.FindName('SettingsAgentIdBox')
    $script:VoiceEnabledCheck = $Target.FindName('VoiceEnabledCheck')
    $script:SpeakRepliesCheck = $Target.FindName('SpeakRepliesCheck')
    $script:SpeechVoiceCombo = $Target.FindName('SpeechVoiceCombo')
    $script:SpeechRateBox = $Target.FindName('SpeechRateBox')
    $script:VoiceLanguageCombo = $Target.FindName('VoiceLanguageCombo')
    $script:VoiceMaxSecondsBox = $Target.FindName('VoiceMaxSecondsBox')
    $script:VoiceReadyText = $Target.FindName('VoiceReadyText')
    $script:NaturalVoiceStatusText = $Target.FindName('NaturalVoiceStatusText')
    $script:SetupVoicesButton = $Target.FindName('SetupVoicesButton')
    $script:CustomizeNameBox = $Target.FindName('CustomizeNameBox')
    $script:CustomizeColourCombo = $Target.FindName('CustomizeColourCombo')
    $script:CustomizeProfileNameBox = $Target.FindName('CustomizeProfileNameBox')
    $script:CustomizeGenderCombo = $Target.FindName('CustomizeGenderCombo')
    $script:CustomizePronounsBox = $Target.FindName('CustomizePronounsBox')
    $script:CustomizeBioBox = $Target.FindName('CustomizeBioBox')
    $script:CustomizeOccupationBox = $Target.FindName('CustomizeOccupationBox')
    $script:CustomizeTimezoneCombo = $Target.FindName('CustomizeTimezoneCombo')
    $script:CustomizeLanguagesCombo = $Target.FindName('CustomizeLanguagesCombo')
    $script:CustomizeInterestsBox = $Target.FindName('CustomizeInterestsBox')
    $script:CustomizeNotesBox = $Target.FindName('CustomizeNotesBox')
    $script:PersonaListBox = $Target.FindName('PersonaListBox')
    $script:PersonaPreviewVoiceText = $Target.FindName('PersonaPreviewVoiceText')
    $script:PersonaPreviewSampleText = $Target.FindName('PersonaPreviewSampleText')
    $script:PersonaNewButton = $Target.FindName('PersonaNewButton')
    $script:PersonaDuplicateButton = $Target.FindName('PersonaDuplicateButton')
    $script:PersonaEditButton = $Target.FindName('PersonaEditButton')
    $script:PersonaDeleteButton = $Target.FindName('PersonaDeleteButton')
    $script:PersonaEditorPanel = $Target.FindName('PersonaEditorPanel')
    $script:PersonaLabelBox = $Target.FindName('PersonaLabelBox')
    $script:PersonaTaglineBox = $Target.FindName('PersonaTaglineBox')
    $script:PersonaVoiceBox = $Target.FindName('PersonaVoiceBox')
    $script:PersonaVoiceCountText = $Target.FindName('PersonaVoiceCountText')
    $script:PersonaSampleBox = $Target.FindName('PersonaSampleBox')
    $script:PersonaEditorSaveButton = $Target.FindName('PersonaEditorSaveButton')
    $script:PersonaEditorCancelButton = $Target.FindName('PersonaEditorCancelButton')
    $script:PersonaOverlayCountText = $Target.FindName('PersonaOverlayCountText')
    $script:CustomizePersonaBox = $Target.FindName('CustomizePersonaBox')
    $script:BrainTypeCombo = $Target.FindName('BrainTypeCombo')
    $script:BrainProviderBox = $Target.FindName('BrainProviderBox')
    $script:BrainEndpointBox = $Target.FindName('BrainEndpointBox')
    $script:BrainModelBox = $Target.FindName('BrainModelBox')
    $script:BrainAgentIdBox = $Target.FindName('BrainAgentIdBox')
    $script:BrainProfileCombo = $Target.FindName('BrainProfileCombo')
    $script:PrivacyRouteText = $Target.FindName('PrivacyRouteText')
    $script:PrivacyTermsLink = $Target.FindName('PrivacyTermsLink')
    $script:PrivacyConversationCopy = $Target.FindName('PrivacyConversationCopy')
    $script:PrivacySessionCopy = $Target.FindName('PrivacySessionCopy')
    $script:PrivacyLocalDataCopy = $Target.FindName('PrivacyLocalDataCopy')
    $script:ChatTransparencySlider = $Target.FindName('ChatTransparencySlider')
    $script:ChatTransparencyValueText = $Target.FindName('ChatTransparencyValueText')
    $script:AboutText = $Target.FindName('AboutText')
}

function Restore-SlopMainChatControls {
    $previousStack = $script:ChatStack
    $script:ChatScroll = $script:PetControls.ChatScroll
    $script:ChatStack = $script:PetControls.ChatStack
    $script:InputBox = $script:PetControls.InputBox
    $script:InputPlaceholder = $script:PetControls.InputPlaceholder
    $script:MicBtn = $script:PetControls.MicBtn
    $script:SendBtn = $script:PetControls.SendBtn
    $script:StopBtn = $script:PetControls.StopBtn
    $script:ChatDeckPanel = $null
    $script:DeckStatusText = $null
    $script:DeckUnderHoodText = $null
    $script:DeckBody = $null
    $script:DeckDataPathText = $null
    $script:AutostartButton = $null
    $script:SettingsRouteText = $null
    $script:SettingsModelBox = $null
    $script:SettingsBaseUrlBox = $null
    $script:SettingsAgentIdBox = $null
    $script:VoiceEnabledCheck = $null
    $script:SpeakRepliesCheck = $null
    $script:SpeechVoiceCombo = $null
    $script:SpeechRateBox = $null
    $script:VoiceLanguageCombo = $null
    $script:VoiceMaxSecondsBox = $null
    $script:VoiceReadyText = $null
    $script:NaturalVoiceStatusText = $null
    $script:SetupVoicesButton = $null
    $script:CustomizeNameBox = $null
    $script:CustomizeColourCombo = $null
    $script:CustomizeProfileNameBox = $null
    $script:CustomizeGenderCombo = $null
    $script:CustomizePronounsBox = $null
    $script:CustomizeBioBox = $null
    $script:CustomizeOccupationBox = $null
    $script:CustomizeTimezoneCombo = $null
    $script:CustomizeLanguagesCombo = $null
    $script:CustomizeInterestsBox = $null
    $script:CustomizeNotesBox = $null
    $script:PersonaListBox = $null
    $script:PersonaPreviewVoiceText = $null
    $script:PersonaPreviewSampleText = $null
    $script:PersonaNewButton = $null
    $script:PersonaDuplicateButton = $null
    $script:PersonaEditButton = $null
    $script:PersonaDeleteButton = $null
    $script:PersonaEditorPanel = $null
    $script:PersonaLabelBox = $null
    $script:PersonaTaglineBox = $null
    $script:PersonaVoiceBox = $null
    $script:PersonaVoiceCountText = $null
    $script:PersonaSampleBox = $null
    $script:PersonaEditorSaveButton = $null
    $script:PersonaEditorCancelButton = $null
    $script:PersonaOverlayCountText = $null
    $script:CustomizePersonaBox = $null
    $script:BrainTypeCombo = $null
    $script:BrainProviderBox = $null
    $script:BrainEndpointBox = $null
    $script:BrainModelBox = $null
    $script:BrainAgentIdBox = $null
    $script:BrainProfileCombo = $null
    $script:PrivacyRouteText = $null
    $script:PrivacyTermsLink = $null
    $script:PrivacyConversationCopy = $null
    $script:PrivacySessionCopy = $null
    $script:PrivacyLocalDataCopy = $null
    $script:ChatTransparencySlider = $null
    $script:ChatTransparencyValueText = $null
    $script:AboutText = $null
    Move-SlopChatBubbles -From $previousStack -To $script:ChatStack
}

function Update-SlopControlDeckState {
    if (-not $script:ChatDeckPanel -or -not $script:ChatWindow) { return }
    $cfg = $script:SlopConfigResult.Config
    $route = Resolve-SlopRouteKind -Config $cfg
    if ($script:DeckUnderHoodText) {
        $baseUrl = Get-SlopEffectiveOpenCodeBaseUrl -Config $cfg
        $agent = [string]$cfg.agentId
        if ([string]::IsNullOrWhiteSpace($agent)) { $agent = 'sloppy' }
        $script:DeckUnderHoodText.Text =
            "Route: $route`nEndpoint: $baseUrl`nAgent: $agent`nMotion: $($script:Motion.Signal.State)`nStreaming: $($script:IsStreaming)"
    }
}

function Update-SlopDeckSettingsUi {
    $cfg = $script:SlopConfigResult.Config
    $route = if ($cfg) { Resolve-SlopRouteKind -Config $cfg } else { '' }
    $ready = if ($cfg) { Get-SlopVoiceReadinessText -Config $cfg -InstallRoot $script:VoiceInstallRoot } else { '' }
    $configPath = Get-SlopConfigPath
    if ($cfg -and (Resolve-SlopTierFromConfig -Config $cfg) -ceq 'tier-2') {
        $ocPath = Resolve-SlopOpenCodeServiceConfigPath -Config $cfg
        if (-not [string]::IsNullOrWhiteSpace($ocPath)) { $configPath = $ocPath }
    }
    $snapshot = Get-SlopDeckSettingsSnapshot -Config $cfg -ConfigPath $configPath `
        -Route $route -Readiness $ready
    if ($script:DeckDataPathText) { $script:DeckDataPathText.Text = $snapshot.DataPath }
    if ($script:ChatTransparencySlider) {
        $transparency = if ($cfg) { [double]$cfg.chatTransparency } else { 0.0 }
        $script:ChatTransparencySlider.Value = $transparency
        if ($script:ChatTransparencyValueText) { $script:ChatTransparencyValueText.Text = '{0:0}%' -f ($transparency * 100) }
    }
    if ($script:AboutText) {
        $installed = Get-SlopInstalledVersion
        $script:AboutText.Text = if ($installed.Source -eq 'installer') {
            "About and version - Sloppy v$($installed.Version)"
        } else {
            'About and version - Sloppy development build'
        }
    }
}


function Set-SlopDeckStatus {
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    if ($script:DeckStatusText) { $script:DeckStatusText.Text = $Text }
}

function Save-SlopChatAppearance {
    if (-not $script:ChatTransparencySlider) { return $false }
    $value = [Math]::Min(0.45, [Math]::Max(0.0, [double]$script:ChatTransparencySlider.Value))
    $cfg = $script:SlopConfigResult.Config
    if ($null -eq $cfg) { return $false }
    $cfg.chatTransparency = $value
    $check = Test-SlopConfig -Config $cfg
    if (-not $check.Ok) {
        Set-SlopDestinationStatus -Name Settings -Text ("Appearance invalid: " + ($check.Errors -join '; ')) -Tone 'error'
        return $false
    }
    try { Write-SlopConfig -Config $cfg }
    catch {
        Set-SlopDestinationStatus -Name Settings -Text "Could not save the appearance: $($_.Exception.Message) Try again." -Tone 'error'
        return $false
    }
    $script:SlopConfigResult.Config = $cfg
    $script:SlopConfigResult.Ok = $true
    $script:SlopConfigResult.Exists = $true
    if ($script:ChatWindow) { Set-SlopChatSurfaceTransparency -Target $script:ChatWindow -Transparency $value }
    Sync-SlopRuntimeIdentity
    Set-SlopDestinationStatus -Name Customize -Text 'Chat appearance saved.' -Tone 'success'
    return $true
}


function Set-SlopControlDeckSection {
    param([Parameter(Mandatory)][string]$Name)
    if (-not $script:ChatWindow) { return }
    $script:ChatDeckSection = $Name
    # One surface: the destination panels now live inside the deck too.
    $map = @{
        Settings     = 'SettingsPanel'
        Brain        = 'SettingsPanel'
        Customize    = 'CustomizePanel'
        Privacy      = 'PrivacyPanel'
        Data         = 'PrivacyPanel'
        Tools        = 'DeckToolsSection'
        Control      = 'DeckControlSection'
        UnderTheHood = 'SettingsPanel'
        Exit         = 'DeckExitSection'
    }
    if (-not $map.ContainsKey($Name)) { return }
    # Several names can share one panel now (Brain and Under the hood are folded
    # into Settings, Data into Privacy). Show the target panel once, hide the rest.
    $targetPanel = $map[$Name]
    foreach ($panelName in @($map.Values | Select-Object -Unique)) {
        $panel = $script:ChatWindow.FindName($panelName)
        if ($null -ne $panel) { $panel.Visibility = if ($panelName -eq $targetPanel) { 'Visible' } else { 'Collapsed' } }
    }
    $buttonMap = @{
        Settings     = 'DeckSettingsButton'
        Brain        = 'DeckSettingsButton'
        Customize    = 'DeckCustomizeButton'
        Privacy      = 'DeckPrivacyButton'
        Data         = 'DeckPrivacyButton'
        Tools        = 'DeckToolsButton'
        Control      = 'DeckControlButton'
        UnderTheHood = 'DeckSettingsButton'
        Exit         = 'DeckExitButton'
    }
    # Tab state comes from the chat window's style layer, never from a second
    # palette in code.
    $selectedBrush = $script:ChatWindow.FindResource('SlopBrushTabSelected')
    $idleBrush = $script:ChatWindow.FindResource('SlopBrushRaised')
    $activeAccent = $script:ChatWindow.FindResource('SlopBrushTextAccent')
    $idleAccent = $script:ChatWindow.FindResource('SlopBrushBorderControl')
    # A shared button is active when any of its names is the current section.
    $buttonActive = @{}
    foreach ($entry in $buttonMap.GetEnumerator()) {
        if ($entry.Key -eq $Name) { $buttonActive[$entry.Value] = $true }
        elseif (-not $buttonActive.ContainsKey($entry.Value)) { $buttonActive[$entry.Value] = $false }
    }
    foreach ($buttonName in $buttonActive.Keys) {
        $button = $script:ChatWindow.FindName($buttonName)
        if ($null -eq $button) { continue }
        $active = [bool]$buttonActive[$buttonName]
        $button.Background = if ($active) { $selectedBrush } else { $idleBrush }
        $button.BorderBrush = if ($active) { $activeAccent } else { $idleAccent }
        $button.BorderThickness = if ($active) { [System.Windows.Thickness]::new(1, 1, 1, 2) } else { [System.Windows.Thickness]::new(1) }
    }
    Update-SlopControlDeckState
    if ($Name -in @('Settings', 'Customize', 'Brain', 'Privacy')) { Initialize-SlopDestinationPanels }
    # The switch panel depends on the active tier, which can change while the
    # window is open (Brain save), so re-evaluate on every visit.
    if ($Name -eq 'Tools') { Initialize-SlopControlDeckToggles }
    # The Control tab renders the same full catalog as /control in chat.
    if ($Name -eq 'Control') {
        $controlText = $script:ChatWindow.FindName('DeckControlText')
        if ($controlText) { $controlText.Text = Get-SlopCommandCatalogText -Scope control }
    }
}

function Update-SlopControlDeckVisibility {
    if (-not $script:ChatDeckPanel) { return }
    # The whole deck - strip and body - stays hidden until the header toggle
    # opens it. The toggle button lives in the always-visible chrome.
    $script:ChatDeckPanel.Visibility = if ($script:ChatDeckOpen) { 'Visible' } else { 'Collapsed' }
    $heightSource = if ($script:ChatWindow -and $script:ChatWindow.ActualHeight -gt 0) {
        [double]$script:ChatWindow.ActualHeight
    } else {
        [double]$script:ChatWindow.Height
    }
    $bodyHeight = Get-SlopDeckBodyHeight -WindowHeight $heightSource -DeckOpen ([bool]$script:ChatDeckOpen)
    if ($script:DeckBody) {
        $script:DeckBody.Height = $bodyHeight
        $script:DeckBody.Visibility = if ($bodyHeight -gt 0) { 'Visible' } else { 'Collapsed' }
    }
    if ($script:ChatWindow) {
        $ChatScroll = $script:ChatWindow.FindName('ChatScroll')
        $ChatInputChrome = $script:ChatWindow.FindName('ChatInputChrome')
        if ($ChatScroll) { $ChatScroll.Visibility = if ($bodyHeight -gt 0) { 'Collapsed' } else { 'Visible' } }
        if ($ChatInputChrome) { $ChatInputChrome.Visibility = if ($bodyHeight -gt 0) { 'Collapsed' } else { 'Visible' } }
    }
    if ($script:ChatDeckOpen) {
        # Visibility changes (open, resize, tier) must not retrigger the
        # synchronous catalog fetch; only an explicit section click does.
        Set-SlopControlDeckSection -Name $script:ChatDeckSection
        Update-SlopDeckSettingsUi
    }
}

function Set-SlopDeckExpandedState {
    param([Parameter(Mandatory)][bool]$Open)
    if (-not $script:ChatWindow) { return }
    if ($Open) {
        if ($script:ChatDeckOpen) {
            Update-SlopControlDeckVisibility
            return
        }
        $script:DeckExpandedHeight = $script:ChatWindow.Height
        $script:DeckExpandedMode = $script:ChatMode
        $workAreaHeight = [double][System.Windows.SystemParameters]::WorkArea.Height
        $expandedHeight = Get-SlopDeckExpandedWindowHeight -WorkAreaHeight $workAreaHeight `
            -CurrentHeight ([double]$script:ChatWindow.Height)
        $script:ChatWindow.Height = $expandedHeight
        $script:ChatDeckOpen = $true
    } else {
        if (-not $script:ChatDeckOpen) {
            Update-SlopControlDeckVisibility
            return
        }
        $restoreHeight = $script:DeckExpandedHeight
        $restoreMode = $script:DeckExpandedMode
        if (-not [string]::IsNullOrWhiteSpace($restoreMode) -and $restoreMode -cne $script:ChatMode) {
            Set-SlopChatWindowRect -Mode $restoreMode
        }
        if ($null -ne $restoreHeight) { $script:ChatWindow.Height = $restoreHeight }
        $script:ChatDeckOpen = $false
        $script:DeckExpandedHeight = $null
        $script:DeckExpandedMode = $null
    }
    Update-SlopControlDeckVisibility
}

function Initialize-SlopControlDeckToggles {
    if (-not $script:ChatWindow -or -not $script:SlopConfigResult.Config.ContainsKey('capabilityToggles')) { return }
    $cfg = $script:SlopConfigResult.Config
    $tierId = Resolve-SlopTierFromConfig -Config $cfg
    $tier2 = ($tierId -ceq 'tier-2')
    $visible = @(Get-SlopVisibleToggleIds -TierId $tierId)
    $toggles = $script:SlopConfigResult.Config.capabilityToggles
    foreach ($entry in (Get-SlopCapabilityToggleMap).GetEnumerator()) {
        $controlName = Get-SlopCapabilityToggleControlName -Key $entry.Key
        $control = if ($controlName) { $script:ChatWindow.FindName($controlName) } else { $null }
        if ($null -ne $control) {
            $control.IsChecked = [bool]$toggles[$entry.Key]
            $control.Visibility = if ($visible -contains $controlName) { 'Visible' } else { 'Collapsed' }
        }
    }
    foreach ($entry in (Get-SlopCapabilityToggleMap).GetEnumerator()) {
        $controlName = Get-SlopCapabilityToggleControlName -Key $entry.Key
        $control = if ($controlName) { $script:ChatWindow.FindName($controlName) } else { $null }
        if ($null -ne $control) { $control.IsEnabled = -not $tier2 }
    }
    if ($script:DeckStatusText) {
        if ($tier2) { $script:DeckStatusText.Text = 'Tier 2: OpenCode owns the harness and its permissions. Sloppy switches do not apply.' }
        else { $script:DeckStatusText.Text = 'Tier 1: switches gate the built-in brain file tools. It has no web, shell or subagent tools.' }
    }
    $disclosures = Get-SlopCapabilityDisclosure
    $web = $script:ChatWindow.FindName('WebAccessDisclosureText')
    if ($null -ne $web) {
        $web.Text = $disclosures.webAccess
        $web.Visibility = if ($visible -contains 'WebAccessToggle') { 'Visible' } else { 'Collapsed' }
    }
    $shell = $script:ChatWindow.FindName('ShellCommandsDisclosureText')
    if ($null -ne $shell) {
        $shell.Text = $disclosures.shellCommands
        $shell.Visibility = if ($visible -contains 'ShellCommandsToggle') { 'Visible' } else { 'Collapsed' }
    }
    # Tier 2: no Sloppy switches - show what OpenCode owns, read-only.
    $readOnly = $script:ChatWindow.FindName('DeckToolsReadOnlyText')
    if ($null -ne $readOnly) {
        if ($tier2) {
            $summary = Get-SlopOpenCodeToolSummary `
                -GlobalConfigPath (Join-Path $env:USERPROFILE '.config\opencode\opencode.jsonc') `
                -ProjectConfigPath (Join-Path (Split-Path $PSScriptRoot -Parent) '.opencode\opencode.jsonc')
            $readOnly.Text = [string]$summary.Text
            $readOnly.Visibility = 'Visible'
        }
        else { $readOnly.Visibility = 'Collapsed' }
    }
    # Show the truth: what the app would actually offer this turn.
    if ($tier2) {
        Set-SlopToolsStatus -Text 'OpenCode owns the tools on this tier.'
    } else {
        $enabled = @(Get-SlopTier1EnabledTools -Toggles $toggles)
        Set-SlopToolsStatus -Text ('Enabled now: ' + $(if ($enabled.Count -gt 0) { $enabled -join ', ' } else { 'none - flip a switch' }))
    }
}

function Set-SlopToolsStatus {
    # The Tools section owns its own status line: the Settings status text is
    # not visible here, which made a failed save look like nothing happened.
    param([AllowEmptyString()][string]$Text, [ValidateSet('info','success','error')][string]$Tone = 'info')
    if (-not $script:ChatWindow) { return }
    $label = $script:ChatWindow.FindName('DeckToolsStatusText')
    if ($null -eq $label) { return }
    $label.Text = $Text
    $color = switch ($Tone) { 'success' { '#86EFAC' } 'error' { '#FCA5A5' } default { '#93A4BD' } }
    $label.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString($color)
}

function Save-SlopControlDeckToggles {
    if (-not $script:ChatWindow -or -not $script:SlopConfigResult.Config.ContainsKey('capabilityToggles')) {
        return $false
    }
    $toggles = @{}
    foreach ($entry in (Get-SlopCapabilityToggleMap).GetEnumerator()) {
        $controlName = Get-SlopCapabilityToggleControlName -Key $entry.Key
        $control = if ($controlName) { $script:ChatWindow.FindName($controlName) } else { $null }
        $toggles[$entry.Key] = if ($null -ne $control) { [bool]$control.IsChecked } else { $false }
    }
    $check = Test-SlopCapabilityToggles -Toggles $toggles
    if (-not $check.Ok) {
        Set-SlopToolsStatus -Text ('Capability settings invalid: ' + ($check.Errors -join '; ')) -Tone 'error'
        return $false
    }
    # Verify the generated deny-first contract before writing: a bad profile
    # must never replace a working configuration.
    $profile = Get-SlopCapabilityProfile -Toggles $toggles
    $agentId = [string]$script:SlopConfigResult.Config.agentId
    if ([string]::IsNullOrWhiteSpace($agentId)) { $agentId = 'sloppy' }
    $model = [string]$script:SlopConfigResult.Config.model
    if ([string]::IsNullOrWhiteSpace($model)) { $model = 'unset' }
    $generated = New-SlopControlledConfig -Profile $profile -AgentId $agentId -Model $model -CapabilityToggles $toggles
    $permissions = @($generated.permissions)
    $denyFirst = $permissions.Count -gt 0 -and $permissions[0].action -eq '*' -and $permissions[0].effect -eq 'deny'
    $hardDeny = @($permissions | Where-Object { $_.effect -eq 'deny' -and $_.resource -ne '*' }).Count -gt 0
    if (-not $denyFirst -or -not $hardDeny) {
        Set-SlopToolsStatus -Text 'Capability verification failed; previous settings kept.' -Tone 'error'
        return $false
    }

    $previous = $script:SlopConfigResult.Config.capabilityToggles
    $previousProfile = $script:SlopConfigResult.Config.capabilityProfile
    $script:SlopConfigResult.Config.capabilityToggles = $toggles
    $script:SlopConfigResult.Config.capabilityProfile = $profile
    # Save the switches directly. Save-SlopSettings re-reads and re-validates
    # the unrelated voice controls, so any voice-field problem used to roll the
    # switches back with no visible error in this section.
    try { Write-SlopConfig -Config $script:SlopConfigResult.Config }
    catch {
        $script:SlopConfigResult.Config.capabilityToggles = $previous
        $script:SlopConfigResult.Config.capabilityProfile = $previousProfile
        Set-SlopToolsStatus -Text ("Capability changes were not saved: " + $_.Exception.Message) -Tone 'error'
        return $false
    }
    Set-SlopToolsStatus -Text 'Saved. OpenCode owns active permissions; this is a profile preview.' -Tone 'success'
    Update-SlopControlDeckState
    return $true
}

$SettingsDot.Add_Click({ Open-SlopChatWindow })
$ControlDeckButton.Add_Click({
    if (-not $script:ChatWindow -or -not $script:ChatWindow.IsLoaded) {
        Open-SlopChatWindow
    }
    Set-SlopDeckExpandedState -Open $true
})
$PinDot.Add_Click({ Collapse-Chat })
$CloseDot.Add_Click({ Request-SlopExit })
$ControlDots.Add_MouseEnter({ $ControlDots.Opacity = 0.95 })
$ControlDots.Add_MouseLeave({ $ControlDots.Opacity = 0.6 })

# --- State ---
$script:IsStreaming = $false
$script:Failed = $false
$script:CurrentAssistantText = ''
$script:CurrentAssistantBlock = $null
$script:Timer = $null
$script:CurrentJob = $null
$script:Cts = $null
$script:RequestState = New-SlopRequestState
$script:RequestTimeoutSeconds = 300
if ($env:SLOP_REQUEST_TIMEOUT_SECONDS) {
    [int]$parsedTimeout = 0
    if ([int]::TryParse($env:SLOP_REQUEST_TIMEOUT_SECONDS, [ref]$parsedTimeout) -and $parsedTimeout -gt 0) {
        $script:RequestTimeoutSeconds = $parsedTimeout
    }
}
$script:Pinned = $false
# canonical order matches $SlopShapeIndex: circle, square, triangle, rect
$script:Shapes = @($ShapeCircle,$ShapeSquare,$ShapeTri,$ShapeRect)

# OpenCode bridge state. The password is read from the environment only when a
# request starts; it is never stored in a URL, a job argument string, or a log.
$script:OpenCodeSessionId = $null
$script:OpenCodePending = @{}          # requestID -> generation, for the in-chat approval cards
$script:OpenCodeBaseUrl = $(if ($env:OPENCODE_BASE_URL) { $env:OPENCODE_BASE_URL } else { 'http://127.0.0.1:28894' })
$script:OpenCodeSideJobs = [Collections.Generic.List[object]]::new()

function Remove-SlopCompletedSideJobs {
    foreach ($j in @($script:OpenCodeSideJobs)) {
        if ($j.State -eq 'Completed' -or $j.State -eq 'Failed') {
            Remove-Job $j -Force -ErrorAction SilentlyContinue
            $script:OpenCodeSideJobs.Remove($j) | Out-Null
        }
    }
}

function Animate-BrushTo {
    param(
        [Parameter(Mandatory)][System.Windows.Media.SolidColorBrush]$Brush,
        [Parameter(Mandatory)][System.Windows.Media.Color]$Color
    )
    $anim = [System.Windows.Media.Animation.ColorAnimation]::new($Color, [TimeSpan]::FromMilliseconds(160))
    $anim.EasingFunction = [System.Windows.Media.Animation.CubicEase]::new()
    $Brush.BeginAnimation([System.Windows.Media.SolidColorBrush]::ColorProperty, $anim)
}

function Set-SlopVisualFromSignal {
    param([Parameter(Mandatory)][hashtable]$Signal)
    # States are neon; only the identity base keeps its matte value.
    $rawHex = [string]$SlopColors[$Signal.Color]
    $hex = if ($Signal.Color -eq 'idle') { $rawHex } else { Get-SlopNeonColor -Hex $rawHex }
    $new = [System.Windows.Media.BrushConverter]::new().ConvertFromString($hex).Color
    foreach ($b in $script:ColorBrushes) { Animate-BrushTo -Brush $b -Color $new }
    # The ball: the neon signal grows from the centre over the matte base. Idle
    # means no signal, so the base holds the whole ball.
    Set-SlopBallSignal -Hex $rawHex -Idle:($Signal.Color -eq 'idle')
    $script:BallTakeoverTarget = if ($Signal.Color -eq 'idle') { 0.0 } else { 1.0 }
    if ($script:HighlightBrush) {
        $highlightColor = [System.Windows.Media.Color]::FromArgb(0x55, $new.R, $new.G, $new.B)
        Animate-BrushTo -Brush $script:HighlightBrush -Color $highlightColor
    }
    $StatusDot.ToolTip = $Signal.Status
    $idx = $SlopShapeIndex[$Signal.Shape]
    for ($i = 0; $i -lt 4; $i++) {
        $script:GlyphShapes[$i].Visibility = if ($i -eq $idx) { 'Visible' } else { 'Collapsed' }
    }
    # keep the existing success/error motion pulse, now driven by the signal color.
    # 'working' reuses the thinking motion feel.
    $mood = if ($Signal.Color -eq 'working') { 'thinking' } else { $Signal.Color }
    Set-SlopMotionMood -State $script:Motion -Mood $mood
    # Automatic pet reactions: let Sloppy react to real events, but never
    # interrupt an explicit user-command trick.
    if ($script:Motion -and -not $script:ReducedMotion -and -not $script:Motion.Trick) {
        switch ($Signal.Color) {
            'success' { Invoke-SlopTrick -State $script:Motion -Trick 'celebrate' }
            'error'   { Invoke-SlopTrick -State $script:Motion -Trick 'no' }
        }
    }
}

function Get-ShapeTransform {
    param($shape)
    $g = $shape.RenderTransform -as [System.Windows.Media.TransformGroup]
    if (-not $g) {
        $g = [System.Windows.Media.TransformGroup]::new()
        $g.Children.Add([System.Windows.Media.ScaleTransform]::new(1,1)) | Out-Null
        $g.Children.Add([System.Windows.Media.RotateTransform]::new(0)) | Out-Null
        $shape.RenderTransform = $g
        $shape.RenderTransformOrigin = [System.Windows.Point]::new(0.5,0.5)
    }
    return $g
}

# --- Ball colour takeover ---------------------------------------------------
# The ball's fill is one shared radial gradient. The neon signal colour grows
# from the centre while the matte base is pushed out ahead of it; idle holds the
# base alone and a full takeover leaves the ball entirely signal-coloured.
$script:BallTakeover = 0.0
$script:BallTakeoverTarget = 0.0
$script:BallTakeoverInSeconds = 0.35
$script:BallTakeoverOutSeconds = 0.6
$script:BallBrush = $null

function Initialize-SlopBallBrush {
    $brush = [System.Windows.Media.RadialGradientBrush]::new()
    # Four stops: neon core, neon edge, base at the takeover radius, base rim.
    foreach ($offset in @(0.0, 0.0, 0.0, 1.0)) {
        $brush.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Colors]::Transparent, $offset))
    }
    $script:BallBrush = $brush
    return $brush
}

function Set-SlopBallBase {
    param([Parameter(Mandatory)][string]$Hex)
    if (-not $script:BallBrush) { return }
    $matte = Get-SlopMatteColor -Hex $Hex
    $stops = $script:BallBrush.GradientStops
    $stops[2].Color = [System.Windows.Media.BrushConverter]::new().ConvertFromString($matte).Color
    $stops[3].Color = $stops[2].Color
}

function Set-SlopBallSignal {
    param([Parameter(Mandatory)][string]$Hex, [switch]$Idle)
    if (-not $script:BallBrush) { return }
    $neon = Get-SlopNeonColor -Hex $Hex
    $stops = $script:BallBrush.GradientStops
    $stops[0].Color = [System.Windows.Media.BrushConverter]::new().ConvertFromString($neon).Color
    $stops[1].Color = $stops[0].Color
    # The gradient's last stop paints the corners of the square/triangle/rect
    # shapes. While a signal owns the ball that must be the signal colour too,
    # or the corners show a clashing base (blue box around a yellow ball).
    # Idle hands the rim back to the base.
    $stops[3].Color = if ($Idle) { $stops[2].Color } else { $stops[0].Color }
}

function Update-SlopBallTakeover {
    param([double]$Dt)
    if (-not $script:BallBrush) { return }
    $target = [double]$script:BallTakeoverTarget
    $cur = [double]$script:BallTakeover
    if ($script:ReducedMotion) {
        $cur = $target
    } elseif ($target -gt $cur) {
        $cur = [Math]::Min($target, $cur + $Dt / $script:BallTakeoverInSeconds)
    } elseif ($target -lt $cur) {
        $cur = [Math]::Max($target, $cur - $Dt / $script:BallTakeoverOutSeconds)
    }
    $script:BallTakeover = $cur
    $stops = $script:BallBrush.GradientStops
    # Hard radial edge: the neon signal owns everything inside the takeover
    # radius and the base is pushed ahead of it. At full takeover there is no
    # base left on the ball, so no clashing two-colour mix.
    $stops[1].Offset = $cur
    $stops[2].Offset = $cur
}

$script:BallLastHex = ''
$script:BallLastActive = $null
function Update-SlopBallColour {
    # One solid neon colour whenever anything is happening (signal, trick, feel,
    # attention state); the matte identity base is only for true idle.
    param([Parameter(Mandatory)][string]$Hex, [bool]$Active)
    if (-not $script:BallBrush) { return }
    if ($Hex -eq $script:BallLastHex -and $Active -eq $script:BallLastActive) { return }
    $script:BallLastHex = $Hex
    $script:BallLastActive = $Active
    Set-SlopBallSignal -Hex $Hex -Idle:(-not $Active)
    $script:BallTakeoverTarget = if ($Active) { 1.0 } else { 0.0 }
}

function Initialize-MotionVisuals {
    $GroundShadow.RenderTransformOrigin = [System.Windows.Point]::new(0.5,0.5)
    $GroundShadow.RenderTransform = [System.Windows.Media.ScaleTransform]::new(1,1)
    $PeaCanvas.RenderTransform = [System.Windows.Media.TranslateTransform]::new(0,0)
    $script:PeaTranslate = $PeaCanvas.RenderTransform -as [System.Windows.Media.TranslateTransform]
    $script:ShadowScaleTransform = $GroundShadow.RenderTransform -as [System.Windows.Media.ScaleTransform]
    if (-not $script:PeaTranslate -or -not $script:ShadowScaleTransform) {
        throw 'motion transforms were not initialized'
    }

    $initial = [System.Windows.Media.BrushConverter]::new().ConvertFromString($SlopColors['idle']).Color
    $script:ColorBrushes = @()
    # The ball owns its own radial brush (base rim, neon core); everything else
    # keeps the flat solid brushes the signal animation recolours.
    $ballBrush = Initialize-SlopBallBrush
    Set-SlopBallBase -Hex $SlopColors['idle']
    Set-SlopBallSignal -Hex $SlopColors['idle'] -Idle
    foreach ($shape in $script:Shapes) { $shape.Fill = $ballBrush }
    $StatusDot.Fill = [System.Windows.Media.SolidColorBrush]::new($initial)
    $script:ColorBrushes += $StatusDot.Fill
    $BodyPath.Stroke = [System.Windows.Media.SolidColorBrush]::new($initial)
    $script:ColorBrushes += $BodyPath.Stroke
    # Keep the translucent rim highlight in the same palette without putting a
    # 0x55-alpha brush into the full-opacity animation group.
    $highlightColor = [System.Windows.Media.BrushConverter]::new().ConvertFromString('#553B82F6').Color
    $script:HighlightBrush = [System.Windows.Media.SolidColorBrush]::new($highlightColor)
    $HeadHighlight.Stroke = $script:HighlightBrush
    foreach ($g in $script:GlyphShapes) {
        $g.Fill = [System.Windows.Media.SolidColorBrush]::new($initial)
        $script:ColorBrushes += $g.Fill
    }
    Initialize-SlopStateOverlay
}

# --- Semantic state overlay ---------------------------------------------
# The identity base brushes are never recoloured by signals. One gradient
# brush tints four overlay shapes that mirror the glyphs; the lane decides
# the alpha (ambient blends at 0.35, attention overrides at 0.90).
function Initialize-SlopStateOverlay {
    $brush = [System.Windows.Media.LinearGradientBrush]::new()
    $brush.StartPoint = [System.Windows.Point]::new(0.5, 0.0)
    $brush.EndPoint = [System.Windows.Point]::new(0.5, 1.0)
    foreach ($offset in @(0.0, 0.35, 0.65, 1.0)) {
        $brush.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Colors]::Transparent, $offset))
    }
    $rotation = [System.Windows.Media.RotateTransform]::new(0.0, 0.5, 0.5)
    $brush.RelativeTransform = $rotation
    $script:StateOverlayBrush = $brush
    $script:StateOverlayRotation = $rotation
    foreach ($s in $script:OverlayShapes) {
        $s.Fill = $brush
        $s.Opacity = 0.0
        $s.RenderTransformOrigin = [System.Windows.Point]::new(0.5, 0.5)
    }
}

function Update-SlopStateOverlay {
    param(
        [AllowNull()][hashtable]$State = $null,
        [double]$Seconds = 0.0,
        [double]$Level = 0.0,
        [bool]$ReducedMotion = $false
    )
    if (-not $State -or -not $script:StateOverlayBrush) { return }
    $alpha = Get-SlopStateOverlayAlpha -State $State
    $driver = if ($ReducedMotion) { 0.5 } else { Get-SlopStateFill -State $State -Seconds $Seconds -Level $Level }
    $hue = if ($State.Hue -eq 'self') { $SlopColors['idle'] } else { Get-SlopDesignToken -Name "hue.$($State.Hue)" }
    $hue = Get-SlopStateHueColor -Hue $hue -Variant $State.HueVariant
    $color = [System.Windows.Media.BrushConverter]::new().ConvertFromString($hue).Color
    $stops = $script:StateOverlayBrush.GradientStops
    # Attention overlays get a thin neutral backing under the tint so the
    # user's base colour cannot shift the state hue; ambient ones stay clear.
    $backing = if (Get-SlopStateHasBacking -State $State) { [System.Windows.Media.Color]::FromArgb(64, 0, 0, 0) } else { [System.Windows.Media.Colors]::Transparent }
    $stops[0].Color = $backing
    $stops[3].Color = $backing
    $angle = 0.0
    switch ([string]$State.Fill) {
        'pulse' {
            $stops[0].Offset = 0.0; $stops[1].Offset = 0.35; $stops[2].Offset = 0.65; $stops[3].Offset = 1.0
            $stops[1].Color = $color; $stops[2].Color = $color
            $alpha = $alpha * (0.55 + 0.45 * $driver)
        }
        'flicker' {
            $stops[0].Offset = 0.0; $stops[1].Offset = 0.35; $stops[2].Offset = 0.65; $stops[3].Offset = 1.0
            $stops[1].Color = $color; $stops[2].Color = $color
            $alpha = $alpha * (0.45 + 0.55 * $driver)
        }
        'sweep' {
            $stops[0].Offset = 0.0; $stops[1].Offset = 0.35; $stops[2].Offset = 0.65; $stops[3].Offset = 1.0
            $stops[1].Color = $color; $stops[2].Color = $color
            $angle = 360.0 * $driver
        }
        default {
            $edge = 1.0 - $driver
            $stops[0].Offset = 0.0; $stops[1].Offset = $edge; $stops[2].Offset = $edge; $stops[3].Offset = 1.0
            $stops[1].Color = $color; $stops[2].Color = $color
        }
    }
    $script:StateOverlayRotation.Angle = $angle
    for ($i = 0; $i -lt $script:OverlayShapes.Count; $i++) {
        $glyph = $script:Shapes[$i]
        $script:OverlayShapes[$i].Opacity = [double]$glyph.Opacity * $alpha
        $script:OverlayShapes[$i].Visibility = $glyph.Visibility
    }
}

function Apply-SlopMotion {
    param([double]$Dt = 0.033)
    $m = $script:Motion
    $changed = Sync-SlopSignal -State $script:Motion
    if ($changed) { Set-SlopVisualFromSignal -Signal $changed }
    Update-SlopBallTakeover -Dt $Dt
    # The gain multiplies a deviation from rest, so an authored 0 (the /pop
    # vanish) would land at a negative scale and mirror the shape instead of
    # hiding it. Floor the rendered scale at 0.
    # 0.3 is the floor: it caps the horizontal stretch at ~3.3x (the /pop burst
    # reaches 0.35 and must still render), while a runaway squash can never
    # divide by zero.
    $sx = 1.0 / [Math]::Max(0.3, (Get-SlopBodyAmplitude -Value $m.Squash.Value -Rest 1.0))
    $sy = [Math]::Max(0.0, (Get-SlopBodyAmplitude -Value $m.Squash.Value -Rest 1.0) + (Get-SlopBodyAmplitude -Value $m.Wobble.Value))
    $angle = Get-SlopBodyAmplitude -Value $m.Lean.Value
    $puff = [Math]::Max(0.0, (Get-SlopBodyAmplitude -Value $m.Puff.Value -Rest 1.0))

    for ($i = 0; $i -lt 4; $i++) {
        $shape = $script:Shapes[$i]
        $w = [Math]::Min(1.0, [Math]::Max(0.0, $m.Weights[$i].Value))
        $shape.Opacity = $w
        $shape.Visibility = if ($w -gt 0.01) { 'Visible' } else { 'Collapsed' }
        $g = Get-ShapeTransform $shape
        # fade and shrink together: outgoing shape collapses as it disappears
        $g.Children[0].ScaleX = $sx * $puff * $w
        $g.Children[0].ScaleY = $sy * $puff * $w
        $g.Children[1].Angle = $angle
        if ($script:OverlayShapes) {
            $og = Get-ShapeTransform $script:OverlayShapes[$i]
            $og.Children[0].ScaleX = $g.Children[0].ScaleX
            $og.Children[0].ScaleY = $g.Children[0].ScaleY
            $og.Children[1].Angle = $angle
        }
    }

    $x = if ($script:ReducedMotion) { 0.0 } else { Get-SlopBodyAmplitude -Value (1.6 * [Math]::Sin([DateTime]::UtcNow.Ticks / 10000000.0 * 0.9)) }
    $script:PeaTranslate.X = $x
    # The active timeline owns the vertical position: a trick's own hop while it
    # runs, the ambient hop otherwise.
    $script:PeaTranslate.Y = Get-SlopRenderY -State $m

    $script:ShadowScaleTransform.ScaleX = Get-SlopBodyAmplitude -Value $m.ShadowScale.Value -Rest 1.0
    $script:ShadowScaleTransform.ScaleY = 1.0
    $shadowAlpha = Get-SlopBodyAmplitude -Value $m.ShadowAlpha.Value -Rest 0.40
    $GroundShadow.Opacity = [Math]::Min(1.0, [Math]::Max(0.0, $shadowAlpha))

    # OpenPulse is already stepped in Update-SlopMotionState; render it here
    # instead of adding a new membrane/C# pulse API.
    $BodyPath.StrokeThickness = 0.0
    $OutlinePath.StrokeThickness = 3.0 + 6.0 * $m.OpenPulse.Value

    # The membrane owns its physics and emits window-space path data. The signal
    # stack only selects a mood; it never transforms the content layer.
    # While fully collapsed the outline is invisible, so neither the C# physics
    # nor the WPF Geometry.Parse round trip needs to run.
    # Sample after Move/Update so the gate below matches this frame's physics.
    $script:Membrane.Move([float]$window.Left, [float]$window.Top)
    if (-not $script:Membrane.IsClosed) { $script:Membrane.Update([float]$Dt) }
    $bodyClosed = $script:Membrane.IsClosed
    $frameMood = [SlopFrame]::Idle
    if     ($m.Mood -eq 'thinking') { $frameMood = [SlopFrame]::Thinking }
    elseif ($m.Mood -eq 'success')  { $frameMood = [SlopFrame]::Happy }
    elseif ($m.Mood -eq 'error')    { $frameMood = [SlopFrame]::Alert }
    $script:Membrane.SetMood($frameMood)

    if ($bodyClosed -and $script:Frame.Opacity -lt 0.02) {
        $BodyPath.Visibility = 'Collapsed'
        $OutlinePath.Visibility = 'Collapsed'
        $HeadHighlight.Visibility = 'Collapsed'
        $Frame.Visibility = 'Collapsed'
        $PeaCanvas.Visibility = 'Visible'
    }
    else {
        if (-not $bodyClosed) {
            $BodyPath.Data = [System.Windows.Media.Geometry]::Parse($script:Membrane.Path)
            $BodyPath.Opacity = 1.0
            $BodyPath.Visibility = 'Visible'
            $OutlinePath.Data = $BodyPath.Data
            # BodyPath is fill-only, so the outline keeps its own XAML stroke brush.
            $OutlinePath.Opacity = 1.0
            $OutlinePath.Visibility = 'Visible'
            $hl = $script:Membrane.Highlight
            if ($hl) {
                $HeadHighlight.Data = [System.Windows.Media.Geometry]::Parse($hl)
                $HeadHighlight.Opacity = [Math]::Min(1.0, 0.55 + 0.10 * $m.OpenPulse.Value)
                $HeadHighlight.Visibility = 'Visible'
            }
            else { $HeadHighlight.Visibility = 'Collapsed' }
        }
        # Clip is rebuilt on resize (see SizeChanged); opacity follows the opening.
        $Frame.Opacity = [double]$script:Membrane.ContentOpacity
        $Frame.Visibility = 'Visible'
        $PeaCanvas.Visibility = 'Collapsed'
    }

    foreach ($child in $ChatStack.Children) {
        $tag = $child.Tag
        if ($tag -is [hashtable] -and $tag.ContainsKey('SlopEntrance')) {
            $child.Opacity = [Math]::Min(1.0, [Math]::Max(0.0, $tag.SlopEntrance.Value))
            $tag.SlopTransform.Y = $tag.SlopLift.Value
        }
    }
    if ($script:StreamTextSpring) {
        $script:CurrentAssistantBlock.Child.Opacity = [Math]::Min(1.0, [Math]::Max(0.0, $script:StreamTextSpring.Value))
    }
}

function Get-SlopWindowWorkArea {
    # Work area of the display the window is on; primary display as fallback.
    param($Window)
    try {
        if ($Window) {
            $helper = [System.Windows.Interop.WindowInteropHelper]::new($Window)
            if ($helper.Handle -ne [IntPtr]::Zero) {
                $screen = [System.Windows.Forms.Screen]::FromHandle($helper.Handle)
                if ($screen) {
                    $r = $screen.WorkingArea
                    return @{ X = $r.X; Y = $r.Y; Width = $r.Width; Height = $r.Height }
                }
            }
        }
    } catch { }
    $wa = [System.Windows.SystemParameters]::WorkArea
    return @{ X = [int]$wa.X; Y = [int]$wa.Y; Width = [int]$wa.Width; Height = [int]$wa.Height }
}

function Set-SlopChatWindowRect {
    param([ValidateSet('Extended','Full')][string]$Mode)
    if (-not $script:ChatWindow) { return }
    $wa = Get-SlopWindowWorkArea -Window $script:ChatWindow

    if ($Mode -eq 'Full' -and -not $script:ChatStoredPetRect) {
        # Store once on the way in; the pet rect is never derived from chat.
        $script:ChatStoredPetRect = Get-SlopPetRectDuringChat -PetRect (Get-SlopCurrentPetRect) -ChatMode Full
    }
    if ($Mode -eq 'Extended' -and $script:ChatStoredPetRect) {
        Restore-SlopPetRect -Rect $script:ChatStoredPetRect
        $script:ChatStoredPetRect = $null
    }

    $requested = Get-SlopChatWindowRect -PetLeft $window.Left -PetTop $window.Top -PetWidth $window.Width `
        -PetHeight $window.Height -WorkArea $wa -Mode $Mode
    if ($Mode -eq 'Extended') {
        # Pin-aware only at open/mode-switch invariants; deliberate drags may overlap.
        $r = Get-SlopPinnedAwareChatRect -PetRect (Get-SlopCurrentPetRect) `
            -RequestedRect $requested -WorkArea @{
                X = [int]$wa.X; Y = [int]$wa.Y
                Width = [int]$wa.Width; Height = [int]$wa.Height
            }
    } else {
        $r = $requested
    }
    $script:ChatWindow.Left = $r.Left
    $script:ChatWindow.Top = $r.Top
    $script:ChatWindow.Width = $r.Width
    $script:ChatWindow.Height = $r.Height
    $script:ChatMode = $Mode
    # An explicit mode change becomes the new owner of window geometry.
    $script:DeckExpandedHeight = $null
    $script:DeckExpandedMode = $null
    # A view change returns the conversation to the foreground; the deck
    # button owns the deck toggle.
    $script:ChatDeckOpen = $false
    $script:ChatWindow.FindName('ViewFullButton').Content = if ($Mode -eq 'Full') { '❐' } else { '□' }
    Update-SlopControlDeckVisibility
    Set-SlopPetChatInteraction -ChatOpen $true
}

function Convert-SlopDevicePointToWpf {
    param([double]$X, [double]$Y, [Parameter(Mandatory)]$Visual)
    $source = [System.Windows.PresentationSource]::FromVisual($Visual)
    if ($null -eq $source) { return [System.Windows.Point]::new($X, $Y) }
    return $source.CompositionTarget.TransformFromDevice.Transform([System.Windows.Point]::new($X, $Y))
}

function Open-SlopChatWindow {
    if ($script:ChatWindow -and $script:ChatWindow.IsLoaded) {
        $script:ChatWindow.Activate()
        return
    }
    try {
        $chat = [System.Windows.Markup.XamlReader]::Parse((Get-SlopChatWindowXaml))
    } catch {
        Update-SlopDiagnosticLog -Message ("chat window could not open: {0}" -f $_.Exception.Message)
        Add-Bubble -Text "[error: I couldn't open the chat window - $($_.Exception.Message). Restart Sloppy and try again.]" -IsUser $false
        return
    }
    $script:ChatWindow = $chat
    $script:ChatMode = 'Extended'
    Set-SlopWindowIcon -Target $chat
    $transparency = if ($script:SlopConfigResult -and $script:SlopConfigResult.Config) { [double]$script:SlopConfigResult.Config.chatTransparency } else { 0.0 }
    Set-SlopChatSurfaceTransparency -Target $chat -Transparency $transparency
    Use-SlopChatControls -Target $chat
    # Destination pages are opened from the deck strip buttons.
    Initialize-SlopControlDeckToggles
    Initialize-SlopChatControlHandlers -Target $chat
    if (-not $script:SlopSessionGreeted) {
        $script:SlopSessionGreeted = $true
        Add-SlopGreeting
    }
    $chatRoot = $chat.FindName('ChatRoot')
    $chatScroll = $chat.FindName('ChatScroll')
    $chatRoot.Add_PreviewMouseWheel({
        param($s,$e)
        $step = [Math]::Sign($e.Delta) * 48.0
        if ($chatScroll.IsMouseOver) {
            $chatScroll.ScrollToVerticalOffset($chatScroll.VerticalOffset - $step)
            $e.Handled = $true
            return
        }
        # Wheel over deck content (or any pane) scrolls the nearest scrollable
        # ancestor. TextBox and ComboBox templates own a ScrollViewer that would
        # otherwise swallow the event, so skip any that cannot scroll.
        $node = $e.OriginalSource
        while ($null -ne $node) {
            if ($node -is [System.Windows.Controls.ScrollViewer] -and $node.ScrollableHeight -gt 0) {
                $node.ScrollToVerticalOffset($node.VerticalOffset - $step)
                $e.Handled = $true
                return
            }
            $node = if ($node -is [System.Windows.Media.Visual] -or $node -is [System.Windows.Media.Media3D.Visual3D]) {
                [System.Windows.Media.VisualTreeHelper]::GetParent($node)
            } else { $null }
        }
    })
    Set-SlopChatWindowRect -Mode 'Extended'
    $chat.FindName('ViewBallButton').Add_Click({
        $state = Get-SlopViewState -View 'Ball'
        if (-not $state.ChatOpen) { Collapse-Chat }
    })
    $chat.FindName('ViewChatButton').Add_Click({
        $state = Get-SlopViewState -View 'Chat'
        Set-SlopChatWindowRect -Mode $state.ChatMode
    })
    $chat.FindName('ViewFullButton').Add_Click({
        $state = Get-SlopViewState -View 'Full'
        Set-SlopChatWindowRect -Mode $state.ChatMode
    })
    $chat.FindName('ExitButton').Add_Click({ Request-SlopExit })
    $chat.FindName('ChatDeckButton').Add_Click({
        Set-SlopDeckExpandedState -Open (-not $script:ChatDeckOpen)
    })
    foreach ($name in @('DeckSettingsButton','DeckPrivacyButton','DeckToolsButton','DeckControlButton','DeckExitButton')) {
        $button = $chat.FindName($name)
        if ($null -eq $button) { continue }
        $button.Add_Click({
            param($s, $e)
            Set-SlopControlDeckSection -Name ([string]$s.Tag)
        })
    }
    foreach ($name in @('DeckCustomizeButton')) {
        $button = $chat.FindName($name)
        if ($null -eq $button) { continue }
        $button.Add_Click({
            param($s, $e)
            Set-SlopControlDeckSection -Name ([string]$s.Tag)
        })
    }
    $transparencySlider = $chat.FindName('ChatTransparencySlider')
    if ($transparencySlider) {
        $transparencySlider.Add_ValueChanged({
            param($s, $e)
            if ($script:ChatTransparencyValueText) { $script:ChatTransparencyValueText.Text = '{0:0}%' -f ([double]$s.Value * 100) }
        })
    }
    $transparencySave = $chat.FindName('ChatTransparencySaveButton')
    if ($transparencySave) { $transparencySave.Add_Click({ Save-SlopChatAppearance | Out-Null }) }
    foreach ($name in @('WorkspaceFilesToggle','WebAccessToggle','ShellCommandsToggle','SkillsPluginsToggle','SubagentsTasksToggle','ExternalFoldersToggle','SystemToolsToggle')) {
        $toggle = $chat.FindName($name)
        if ($null -ne $toggle) { $toggle.Add_Click({ Save-SlopControlDeckToggles | Out-Null }) }
    }
    $deckShutdown = $chat.FindName('DeckShutdownButton')
    if ($null -ne $deckShutdown) {
        $deckShutdown.Add_Click({ Request-SlopExit })
    }
    # The grip is a transparent top strip over the chrome. Drag moves only the
    # chat pane through the pure clamped helper; the pet is never moved/resized.
    $chatGrip = $chat.FindName('ChatDragGrip')
    if ($chatGrip) {
        $chatGrip.Add_MouseLeftButtonDown({
            param($s, $e)
            $p = $s.PointToScreen($e.GetPosition($s))
            $script:ChatDragLast = @{
                X = $p.X; Y = $p.Y
                Left = $script:ChatWindow.Left; Top = $script:ChatWindow.Top
            }
            $s.CaptureMouse() | Out-Null
        })
        $chatGrip.Add_MouseMove({
            param($s, $e)
            if (-not $script:ChatDragLast -or -not $s.IsMouseCaptured) { return }
            $p = $s.PointToScreen($e.GetPosition($s))
            $dx = [int][Math]::Round($p.X - $script:ChatDragLast.X)
            $dy = [int][Math]::Round($p.Y - $script:ChatDragLast.Y)
            $wa = [System.Windows.SystemParameters]::WorkArea
            $r = Get-SlopMovedPaneRect -Rect @{
                Left = $script:ChatDragLast.Left; Top = $script:ChatDragLast.Top
                Width = $script:ChatWindow.ActualWidth; Height = $script:ChatWindow.ActualHeight
            } -DeltaX $dx -DeltaY $dy -WorkArea @{
                X = [int]$wa.X; Y = [int]$wa.Y
                Width = [int]$wa.Width; Height = [int]$wa.Height
            }
            $script:ChatWindow.Left = $r.Left
            $script:ChatWindow.Top = $r.Top
        })
        $chatGrip.Add_MouseLeftButtonUp({
            param($s, $e)
            if ($s.IsMouseCaptured) { $s.ReleaseMouseCapture() }
            $script:ChatDragLast = $null
        })
    }
    $script:ChatWindow.Add_Closed({
        $script:ChatWindow = $null
        $script:ChatDragLast = $null
        $script:ChatDeckOpen = $false
        $script:ChatDeckSection = 'Settings'
        Restore-SlopMainChatControls
        if ($script:ChatStoredPetRect) {
            # Closing from Full restores the pet at its exact stored rect.
            Restore-SlopPetRect -Rect $script:ChatStoredPetRect
            $script:ChatStoredPetRect = $null
        }
        Set-SlopPetChatInteraction -ChatOpen $false
        Set-SlopBaseCondition -State $script:Motion -Streaming $false -ChatOpen $false -Stalled $false
    })
    $chat.Add_SizeChanged({
        param($s, $e)
        Update-SlopControlDeckVisibility
    })
    Set-SlopPetChatInteraction -ChatOpen $true
    Set-SlopBaseCondition -State $script:Motion -Streaming $script:IsStreaming -ChatOpen $true -Stalled $false
    $chat.Show()
    $chat.FindName('InputBox').Focus() | Out-Null
}

function Expand-Chat { Open-SlopChatWindow }

function Request-StopStream {
    $gen = $script:RequestState.Generation
    if (-not $script:Cts -or $script:RequestState.Phase -in @('completed', 'finalized')) { return }
    $script:Cts.Cancel()
    Reject-SlopPendingApprovals -Generation $gen
    if ($script:OpenCodeSessionId) {
        $session = [uri]::EscapeDataString($script:OpenCodeSessionId)
        $url = "$($script:OpenCodeBaseUrl)/api/session/$session/interrupt"
        $job = Start-ThreadJob -ScriptBlock {
            param($Url, $Auth)
            try {
                $client = New-Object System.Net.Http.HttpClient
                $req = [Net.Http.HttpRequestMessage]::new('POST', $Url)
                foreach ($h in $Auth.GetEnumerator()) { $req.Headers.TryAddWithoutValidation($h.Key, $h.Value) | Out-Null }
                $client.SendAsync($req).GetAwaiter().GetResult() | Out-Null
            } catch { } finally { if ($client) { $client.Dispose() } }
        } -ArgumentList $url, (New-SlopOpenCodeAuthHeader)
        $script:OpenCodeSideJobs.Add($job)
    }
    # Drive the UI to a stable state on the next dispatcher tick instead of
    # waiting for the worker to notice cancellation. Late worker events are
    # ignored by the terminal-phase guard once Finish-Stream runs.
    if ($script:StreamQueue) {
        $script:StreamQueue.Enqueue('__ERR__Cancelled')
        $script:StreamQueue.Enqueue('__DONE__')
    }
}

function Collapse-Chat {
    Request-StopStream
    if ($script:ChatWindow) {
        $chat = $script:ChatWindow
        $script:ChatWindow = $null
        $chat.Close()
    }
    Restore-SlopMainChatControls
    Set-SlopPetChatInteraction -ChatOpen $false
    Set-SlopFrameTarget -State $script:Motion -Target 'closed'
    Set-SlopBaseCondition -State $script:Motion -Streaming $false -ChatOpen $false -Stalled $false
}

function Invoke-SlopTrayOnboarding {
    # Tray wizard entries share one path: run the wizard, persist what it returns,
    # then refresh the surfaces that read config. A cancelled wizard saves nothing.
    param([ValidateRange(1,4)][int]$StartScreen = 1)
    $result = Show-SlopOnboarding -Config $script:SlopConfigResult.Config -StartScreen $StartScreen
    if (-not $result) { return }
    $saved = Save-SlopOnboardingResult -Result $result
    Sync-SlopAutostart -Enabled ([bool]$saved.autostart)
    $script:SlopConfigResult = @{ Ok = $true; Exists = $true; Config = $saved; Reason = $null }
    $script:OpenCodeBaseUrl = Get-SlopEffectiveOpenCodeBaseUrl -Config $saved
    Update-SlopIdentityFromConfig
    Update-SlopRouteBadgeFromConfig
    if ($script:ChatWindow) { Initialize-SlopDestinationPanels }
}

function Initialize-SlopTrayIcon {
    if ($script:TrayIcon) { return }
    $script:TrayIcon = New-Object System.Windows.Forms.NotifyIcon
    $script:TrayIcon.Text = 'Sloppy'
    $iconPath = Get-SlopWindowIconPath
    try {
        if (Test-Path -LiteralPath $iconPath) {
            $script:TrayIcon.Icon = [System.Drawing.Icon]::new($iconPath)
        } else {
            Update-SlopDiagnosticLog -Message ("tray icon missing: {0}" -f $iconPath) -Level 'warn'
            $script:TrayIcon.Icon = [System.Drawing.SystemIcons]::Application
        }
    } catch {
        Update-SlopDiagnosticLog -Message ("tray icon load failed: {0}" -f $_.Exception.Message) -Level 'warn'
        $script:TrayIcon.Icon = [System.Drawing.SystemIcons]::Application
    }
    $menu = New-Object System.Windows.Forms.ContextMenuStrip
    $restore = $menu.Items.Add('Restore')
    $restore.Add_Click({ $window.Show(); $window.WindowState = 'Normal'; $window.Activate(); Update-SlopFaceRegion })
    $senseLabel = if ($script:SenseEnabled) { 'System Sense: On' } else { 'System Sense: Off' }
    $script:TraySenseItem = $menu.Items.Add($senseLabel)
    $script:TraySenseItem.Add_Click({
        # Publish to script scope first: a WinForms Add_Click scriptblock does
        # not close over function locals in PowerShell.
        $script:SenseEnabled = -not $script:SenseEnabled
        Set-SlopSenseEnabled -Enabled $script:SenseEnabled
        $script:SenseAccumulator = 0.0
        if ($script:SenseEnabled) {
            $script:TraySenseItem.Text = 'System Sense: On'
            Add-SlopThoughtBubble -Text 'System Sense online — watching thresholds and listeners.'
        } else {
            $script:TraySenseItem.Text = 'System Sense: Off'
        }
    })
    $script:CompanionEnabled = [bool](Get-SlopSenseSetting -Name 'Companion' -Default $false)
    $companionLabel = if ($script:CompanionEnabled) { 'Companion: On' } else { 'Companion: Off' }
    $script:TrayCompanionItem = $menu.Items.Add($companionLabel)
    $script:TrayCompanionItem.Add_Click({
        $script:CompanionEnabled = -not $script:CompanionEnabled
        Set-SlopSenseSetting -Name 'Companion' -Value $script:CompanionEnabled
        $script:CompanionAccumulator = 0.0
        if ($script:CompanionEnabled) {
            $script:TrayCompanionItem.Text = 'Companion: On'
            Add-SlopThoughtBubble -Text 'Companion online - I will check in now and then.'
        } else {
            $script:TrayCompanionItem.Text = 'Companion: Off'
        }
    })
    $editItem = $menu.Items.Add('Edit personality')
    $editItem.Add_Click({ Invoke-SlopTrayOnboarding -StartScreen 3 })

    $brainItem = $menu.Items.Add('Change brain')
    $brainItem.Add_Click({ Invoke-SlopTrayOnboarding -StartScreen 4 })

    $restartItem = $menu.Items.Add('Restart onboarding')
    $restartItem.Add_Click({ Invoke-SlopTrayOnboarding -StartScreen 1 })

    $script:TrayAutostartItem = $menu.Items.Add("Autostart: $(if ($script:SlopConfigResult.Config.autostart) { 'On' } else { 'Off' })")
    $script:TrayAutostartItem.Add_Click({
        $script:SlopConfigResult.Config.autostart = -not $script:SlopConfigResult.Config.autostart
        Write-SlopConfig -Config $script:SlopConfigResult.Config
        Sync-SlopAutostart -Enabled ([bool]$script:SlopConfigResult.Config.autostart)
        $script:TrayAutostartItem.Text = "Autostart: $(if ($script:SlopConfigResult.Config.autostart) { 'On' } else { 'Off' })"
    })

    $script:TrayModelItem = $menu.Items.Add('Sleep model')
    $script:TrayModelItem.Add_Click({
        if ($script:LocalModelProcess) {
            Stop-SlopLocalModel -Process $script:LocalModelProcess
            $script:LocalModelProcess = $null
            $script:TrayModelItem.Text = 'Wake model'
            Add-SlopThoughtBubble -Text 'The built-in brain is asleep. Send a message to wake it.'
        }
        else {
            $script:TrayModelItem.Text = 'Sleep model'
        }
    })

    $exit = $menu.Items.Add('Exit')
    $exit.Add_Click({
        # Same confirmed clean exit as the close button and the shutdown phrase:
        # the window's Closed handler owns teardown (approvals, session, brain).
        Request-SlopExit
    })
    $script:TrayIcon.ContextMenuStrip = $menu
    $script:TrayIcon.Visible = $true
    $script:TrayIcon.Add_DoubleClick({ $window.Show(); $window.WindowState = 'Normal'; $window.Activate(); Update-SlopFaceRegion })
    Update-SlopFaceRegion
}

Initialize-SlopTrayIcon

function Finish-Stream {
    param([Parameter(Mandatory)][int]$Generation)
    Clear-SlopSignalEvent -State $script:Motion -Id "request:${Generation}:phase" | Out-Null
    # The per-tool cue is sticky; without this it outlives the reply.
    Clear-SlopSignalEvent -State $script:Motion -Id "request:${Generation}:tool" | Out-Null
    if ($script:Failed) { Reject-SlopPendingApprovals -Generation $Generation }
    else { Clear-SlopPendingApprovalCards -Generation $Generation }
    Remove-SlopCompletedSideJobs
    Set-SlopRequestFinalized -State $script:RequestState -Generation $Generation | Out-Null
    if ($script:Timer) { $script:Timer.Stop(); $script:Timer = $null }
    if ($script:CurrentJob) { Remove-Job $script:CurrentJob -Force -ErrorAction SilentlyContinue; $script:CurrentJob = $null }
    if ($script:Cts) { $script:Cts.Dispose(); $script:Cts = $null }
    $script:IsStreaming = $false
    $script:StreamTextSpring = $null
    $script:Offline = [bool]$script:Failed
    Set-SlopBaseCondition -State $script:Motion -Streaming $false -ChatOpen ([bool]$script:ChatWindow) -Stalled $false
    $SendBtn.Visibility = 'Visible'
    $StopBtn.Visibility = 'Collapsed'
    $SendBtn.IsEnabled = $true
    Set-SlopMicUiState -State idle
    $InputBox.IsEnabled = $true
    # Do not pull focus back into a chat the user has already collapsed.
    if ($script:ChatWindow) { $InputBox.Focus() | Out-Null }
}

# Minimize to tray: hide the window and keep a NotifyIcon for restore.

$window.Add_KeyDown({ param($s,$e) if ($e.Key -eq [System.Windows.Input.Key]::Escape) { Collapse-Chat } })

# blob drag vs click
$script:blobPressPos = $null
$script:blobDragged = $false
$PeaCanvas.Add_MouseLeftButtonDown({
    $script:blobPressPos = [System.Windows.Input.Mouse]::GetPosition($window)
    $script:blobDragged = $false
    $PeaCanvas.CaptureMouse() | Out-Null
})
$PeaCanvas.Add_MouseMove({
    if ($PeaCanvas.IsMouseCaptured -and $script:blobPressPos -and -not $script:blobDragged) {
        $pos = [System.Windows.Input.Mouse]::GetPosition($window)
        if ([Math]::Abs($pos.X - $script:blobPressPos.X) -gt 4 -or [Math]::Abs($pos.Y - $script:blobPressPos.Y) -gt 4) {
            $script:blobDragged = $true
            $PeaCanvas.ReleaseMouseCapture()
            $window.DragMove()
        }
    }
})
$PeaCanvas.Add_MouseLeftButtonUp({
    $PeaCanvas.ReleaseMouseCapture()
    if (-not $script:blobDragged) {
        $null = Confirm-SlopProblem -State $script:Motion
        Expand-Chat
    }
    $script:blobPressPos = $null
})

# The badge is the honest route disclosure in the header. It follows the plan
# even when a remote send is cancelled, so the user always sees what was chosen.
function Set-SlopRouteBadge {
    param([Parameter(Mandatory)][hashtable]$StreamPlan)
    if (-not $StreamPlan.Badge) { return }
    $RouteBadge.Text = [string]$StreamPlan.Badge
    # UIA name follows the visible text, so screen readers and live probes read
    # the same honest route instead of a stale generic label.
    [System.Windows.Automation.AutomationProperties]::SetName($RouteBadge, $RouteBadge.Text)
    $RouteBadge.ToolTip = if ($StreamPlan.RequiresDisclosure) {
        'This route sends data to a remote model provider. Open Privacy for the exact path.'
    } else {
        'Model requests stay on this PC.'
    }
}

# Thought bubbles are reserved for System Sense alerts only. No canned trivia.
function Add-SlopThoughtBubble {
    param([Parameter(Mandatory)][string]$Text)
    $maxWidth = 190.0
    $fontSize = 8

    $b = New-Object System.Windows.Controls.Border
    $b.CornerRadius = [System.Windows.CornerRadius]::new(10)
    $b.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString('#2A1E293B')
    $b.BorderBrush = [System.Windows.Media.BrushConverter]::new().ConvertFromString('#55F59E0B')
    $b.BorderThickness = [System.Windows.Thickness]::new(1)
    $b.Padding = [System.Windows.Thickness]::new(12,8,12,8)
    $b.IsHitTestVisible = $false
    $tb = New-Object System.Windows.Controls.TextBlock
    $tb.Text = "⚠️ $Text"
    $tb.Foreground = [System.Windows.Media.Brushes]::White
    $tb.FontSize = $fontSize
    $tb.FontStyle = 'Italic'
    $tb.TextWrapping = 'Wrap'
    $tb.MaxWidth = $maxWidth
    $b.Child = $tb
    $b.Opacity = 0
    $Stage.Children.Add($b) | Out-Null

    $b.Measure([System.Windows.Size]::new($maxWidth, 400.0))
    $bw = $b.DesiredSize.Width
    $bh = $b.DesiredSize.Height
    $pea = Get-SlopPeaOrigin
    $x = $pea[0] - ($bw / 2.0)
    $y = $pea[1] - $bh - 18.0
    $x = [Math]::Max(8.0, [Math]::Min($x, $window.ActualWidth - $bw - 8.0))
    $y = [Math]::Max(8.0, $y)
    [System.Windows.Controls.Canvas]::SetLeft($b, $x)
    [System.Windows.Controls.Canvas]::SetTop($b, $y)
    $b.Tag = @{ Born = [DateTime]::UtcNow }
}

# --- Four quiet destinations -------------------------------------------------
# Fill every panel from the live config so the views cannot drift from the route.
function Get-SlopEffectiveOpenCodeBaseUrl {
    param([hashtable]$Config)
    $url = if ($env:OPENCODE_BASE_URL) { [string]$env:OPENCODE_BASE_URL } else { 'http://127.0.0.1:28894' }
    if ($Config -and -not [string]::IsNullOrWhiteSpace([string]$Config.openCodeBaseUrl)) {
        $url = [string]$Config.openCodeBaseUrl
    }
    return $url.Trim().TrimEnd('/')
}

function Update-SlopVoiceReadinessUi {
    $cfg = $script:SlopConfigResult.Config
    if ($null -eq $cfg) { return }
    $VoiceEnabledCheck.IsChecked = [bool]$cfg.voiceEnabled
    $SpeakRepliesCheck.IsChecked = [bool]$cfg.speakReplies
    $SpeechVoiceCombo.Items.Clear()
    $SpeechVoiceCombo.Items.Add('(system default)') | Out-Null
    foreach ($voiceName in Get-SlopInstalledSpeechVoices) { $SpeechVoiceCombo.Items.Add($voiceName) | Out-Null }
    $wantedVoice = if ([string]::IsNullOrWhiteSpace([string]$cfg.speechVoice)) { '(system default)' } else { [string]$cfg.speechVoice }
    $savedVoiceMissing = $false
    if ($wantedVoice -ne '(system default)' -and -not $SpeechVoiceCombo.Items.Contains($wantedVoice)) {
        # Never silently drop a saved voice: keep it in the list so a Save
        # round-trips it, and say it is not available right now.
        $SpeechVoiceCombo.Items.Add($wantedVoice) | Out-Null
        $savedVoiceMissing = $true
    }
    $SpeechVoiceCombo.SelectedItem = $wantedVoice
    if ($null -eq $SpeechVoiceCombo.SelectedItem) { $SpeechVoiceCombo.SelectedIndex = 0 }
    $SpeechRateBox.Text = [string]$cfg.speechRate
    $VoiceLanguageCombo.Text = [string]$cfg.whisperLanguage
    $VoiceMaxSecondsBox.Text = [string]$cfg.voiceMaxSeconds
    $VoiceReadyText.Text = 'Whisper readiness: ' + (Get-SlopVoiceReadinessText -Config $cfg -InstallRoot $script:VoiceInstallRoot)
    if ($savedVoiceMissing) { $VoiceReadyText.Text += " (saved voice '$wantedVoice' is not available right now)" }
    Set-SlopMicUiState -State idle
}

function Load-SlopSettings {
    if (-not $script:ChatWindow) { return }
    $cfg = $script:SlopConfigResult.Config
    if ($null -eq $cfg) { return }
    $defaults = New-SlopDefaultConfig
    $kind = Resolve-SlopRouteKind -Config $cfg
    $SettingsRouteText.Text = if ($kind -like 'opencode*') { Get-SlopCopy -Key 'route.opencode' } else { Get-SlopCopy -Key 'route.local' }
    $model = if ([string]$cfg.brain -eq 'builtin') { [string]$defaults.localModelName } else { [string]$cfg.model }
    if ([string]::IsNullOrWhiteSpace($model)) { $model = [string]$cfg.modelName }
    if ([string]::IsNullOrWhiteSpace($model)) { $model = [string]$defaults.model }
    $SettingsModelBox.Text = $model
    $SettingsBaseUrlBox.Text = Get-SlopEffectiveOpenCodeBaseUrl -Config $cfg
    if ([string]::IsNullOrWhiteSpace([string]$cfg.agentId)) { $cfg.agentId = 'sloppy' }
    $SettingsAgentIdBox.Text = [string]$cfg.agentId
    Update-SlopVoiceReadinessUi
}

function Get-SlopTier2ModelList {
    # Every free and Go model the running service advertises, with Big Pickle
    # always first as the default. The network fetch is throttled and cached;
    # callers (panel open, tier switch) only ever read the cache.
    param([switch]$Refresh)
    if ($Refresh -or @($script:Tier2ModelCache.Models).Count -eq 0) {
        if (Test-SlopCatalogRefreshDue -LastAttemptAt $script:Tier2ModelCache.FetchedAt -Now ([DateTime]::UtcNow)) {
            $script:Tier2ModelCache.FetchedAt = [DateTime]::UtcNow
            try {
                $cfg = $script:SlopConfigResult.Config
                $result = Get-SlopModelCatalogResult -BaseUrl (Get-SlopEffectiveOpenCodeBaseUrl -Config $cfg) `
                    -Headers (New-SlopOpenCodeAuthHeader)
                if ($result.Ok -and @($result.Models).Count -gt 0) { $script:Tier2ModelCache.Models = @($result.Models) }
            } catch { }
        }
    }
    $models = @($script:Tier2ModelCache.Models)
    if ($models.Count -gt 0) { return @($models | ForEach-Object { [string]$_.Canonical }) }
    return @(Get-SlopBrainModelOptions -Brain 'opencode')
}

function Find-SlopModelItem {
    # The dropdown may hold canonical ids ('opencode/big-pickle') while the
    # saved config holds a bare id ('big-pickle'), or the other way round.
    # Match exactly first, then by the last path segment so a saved model is
    # not silently replaced by the first item.
    param([object[]]$Items, [AllowEmptyString()][string]$Wanted)
    if ([string]::IsNullOrWhiteSpace($Wanted)) { return $null }
    $exact = @($Items | Where-Object { [string]$_ -eq $Wanted })
    if ($exact.Count) { return [string]$exact[0] }
    $tail = $Wanted.Split('/')[-1]
    $fuzzy = @($Items | Where-Object { ([string]$_).Split('/')[-1] -eq $tail })
    if ($fuzzy.Count) { return [string]$fuzzy[0] }
    return $null
}

function Update-SlopBrainCardFromConfig {
    # After a save the card must show what was saved, not a tier preview.
    if (-not $script:ChatWindow) { return }
    $cfg = $script:SlopConfigResult.Config
    if ($null -eq $cfg) { return }
    $defaults = New-SlopDefaultConfig
    $model = if ([string]$cfg.brain -eq 'builtin') { [string]$defaults.localModelName }
        elseif (-not [string]::IsNullOrWhiteSpace([string]$cfg.model)) { [string]$cfg.model }
        else { [string]$cfg.modelName }
    if ($script:SettingsModelBox) { $script:SettingsModelBox.Text = $model }
    if ($script:SettingsBaseUrlBox) { $script:SettingsBaseUrlBox.Text = Get-SlopEffectiveOpenCodeBaseUrl -Config $cfg }
    if ($script:SettingsRouteText) {
        $kind = Resolve-SlopRouteKind -Config $cfg
        $script:SettingsRouteText.Text = if ($kind -like 'opencode*') { Get-SlopCopy -Key 'route.opencode' } else { Get-SlopCopy -Key 'route.local' }
    }
}

function Update-SlopBrainTierPreview {
    # The Brain card must describe the tier that is selected, not the last
    # saved one. These values are a preview; Save-SlopBrain persists them.
    if (-not $script:ChatWindow) { return }
    $brain = [string]$script:BrainTypeCombo.SelectedItem
    $preview = Get-SlopBrainTierPreview -Brain $brain -Config $script:SlopConfigResult.Config
    if ($script:BrainProviderBox) { $script:BrainProviderBox.Text = $preview.Provider }
    if ($script:BrainEndpointBox) { $script:BrainEndpointBox.Text = $preview.Endpoint }
    if ($script:BrainAgentIdBox) { $script:BrainAgentIdBox.Text = $preview.AgentId }
    if ($script:BrainProfileCombo) { $script:BrainProfileCombo.SelectedItem = $preview.Profile }
    if ($script:SettingsRouteText) {
        $script:SettingsRouteText.Text = if ($preview.Brain -eq 'opencode') { Get-SlopCopy -Key 'route.opencode' } else { Get-SlopCopy -Key 'route.local' }
    }
}

function Save-SlopSettings {
    $cfg = @{}
    foreach ($key in $script:SlopConfigResult.Config.Keys) { $cfg[$key] = $script:SlopConfigResult.Config[$key] }

    # Tier, provider, endpoint, model and agent belong to Brain. Settings owns
    # only the voice opt-in and its local transcription settings.
    $cfg.voiceEnabled = [bool]$VoiceEnabledCheck.IsChecked
    $cfg.speakReplies = [bool]$SpeakRepliesCheck.IsChecked
    $cfg.debugLogging = [bool]$script:ChatWindow.FindName('DebugLoggingCheck').IsChecked
    $selectedVoice = [string]$SpeechVoiceCombo.SelectedItem
    $cfg.speechVoice = if ($selectedVoice -eq '(system default)') { '' } else { $selectedVoice }
    $speechRate = 0
    if (-not [int]::TryParse([string]$SpeechRateBox.Text, [ref]$speechRate) -or $speechRate -lt -10 -or $speechRate -gt 10) {
        Set-SlopDestinationStatus -Name Settings -Text 'Speech speed must be an integer between -10 and 10.' -Tone 'error'
        return $false
    }
    $cfg.speechRate = $speechRate
    $cfg.whisperLanguage = ([string]$VoiceLanguageCombo.Text).Trim().ToLowerInvariant()
    $seconds = 0
    if (-not [int]::TryParse([string]$VoiceMaxSecondsBox.Text, [ref]$seconds)) {
        Set-SlopDestinationStatus -Name Settings -Text 'Max seconds must be an integer between 10 and 120.' -Tone 'error'
        return $false
    }
    $cfg.voiceMaxSeconds = $seconds

    $check = Test-SlopConfig -Config $cfg
    if (-not $check.Ok) {
        Set-SlopDestinationStatus -Name Settings -Text ("Settings invalid: " + ($check.Errors -join '; ')) -Tone 'error'
        return $false
    }

    try { Write-SlopConfig -Config $cfg }
    catch {
        Set-SlopDestinationStatus -Name Settings -Text "Could not save settings: $($_.Exception.Message) Try again." -Tone 'error'
        return $false
    }
    Update-SlopActivityLog -Event 'settings-saved' -Detail @{ speakReplies = [bool]$cfg.speakReplies; speechVoice = [string]$cfg.speechVoice }
    $script:SlopDebugLogging = [bool]$cfg.debugLogging

    $script:SlopConfigResult.Config = $cfg
    $script:SlopConfigResult.Ok = $true
    $script:SlopConfigResult.Exists = $true
    $script:OpenCodeBaseUrl = Get-SlopEffectiveOpenCodeBaseUrl -Config $cfg
    Load-SlopSettings
    Update-SlopRouteBadgeFromConfig
    Set-SlopDestinationStatus -Name Settings -Text 'Settings saved.' -Tone 'success'
    return $true
}

function Update-SlopPersonaVoiceCount {
    if (-not $script:PersonaVoiceCountText -or -not $script:PersonaVoiceBox) { return }
    $script:PersonaVoiceCountText.Text = "$(([string]$script:PersonaVoiceBox.Text).Length)/1200"
}

function Update-SlopPersonaPreview {
    if (-not $script:PersonaListBox) { return }
    $item = $script:PersonaListBox.SelectedItem
    if ($null -eq $item) { return }
    if ($script:PersonaPreviewVoiceText) { $script:PersonaPreviewVoiceText.Text = Get-SlopPersonalityVoice -Personality ([string]$item.Id) }
    if ($script:PersonaPreviewSampleText) { $script:PersonaPreviewSampleText.Text = [string]$item.Sample }
    $isUser = -not [bool]$item.BuiltIn
    if ($script:PersonaEditButton) { $script:PersonaEditButton.IsEnabled = $isUser }
    if ($script:PersonaDeleteButton) { $script:PersonaDeleteButton.IsEnabled = $isUser }
}

function Update-SlopPersonaSurface {
    # One refresh path for the persona list, its preview, the editor gates and
    # the two live counters. Selecting a row previews only; config.personality
    # is written by Save-SlopCustomize.
    param([AllowEmptyString()][string]$SelectId = '')
    if (-not $script:PersonaListBox) { return }
    $savedId = [string]$script:SlopConfigResult.Config.personality
    $library = @(Get-SlopPersonaLibrary)
    $wanted = if (-not [string]::IsNullOrWhiteSpace($SelectId)) { $SelectId } else { $savedId }
    $match = @($library | Where-Object { $_.Id -eq $wanted }) | Select-Object -First 1
    if ($null -eq $match) { $match = Find-SlopPersona -Id $wanted }
    if ($savedId -and $match.Id -ne $savedId -and [string]::IsNullOrWhiteSpace($SelectId)) {
        Set-SlopDestinationStatus -Name Customize -Text "Saved persona '$savedId' was not found; showing $($match.Label)." -Tone 'info'
    }
    $script:PersonaListBox.Items.Clear()
    foreach ($persona in $library) {
        $mark = if ($persona.BuiltIn) { '' } else { ' *' }
        [void]$script:PersonaListBox.Items.Add([pscustomobject]@{
            Id      = [string]$persona.Id
            Label   = [string]$persona.Label
            Tagline = [string]$persona.Tagline
            Voice   = [string]$persona.Voice
            Sample  = [string]$persona.Sample
            BuiltIn = [bool]$persona.BuiltIn
            Display = "$($persona.Label)$mark - $($persona.Tagline)"
        })
    }
    $script:PersonaListBox.SelectedItem = @($script:PersonaListBox.Items | Where-Object { $_.Id -eq $match.Id }) | Select-Object -First 1
    Update-SlopPersonaPreview
    if ($script:PersonaOverlayCountText -and $script:CustomizePersonaBox) {
        $script:PersonaOverlayCountText.Text = "$(([string]$script:CustomizePersonaBox.Text).Length)/1200"
    }
}

function Open-SlopPersonaEditor {
    param([Parameter(Mandatory)][ValidateSet('New', 'Duplicate', 'Edit')][string]$Mode)
    if (-not $script:PersonaEditorPanel) { return }
    $item = $script:PersonaListBox.SelectedItem
    if ($Mode -eq 'Edit' -and ($null -eq $item -or $item.BuiltIn)) { return }
    $source = if ($item) { $item } else { Find-SlopPersona -Id 'calm' }
    $script:PersonaEditorMode = $Mode
    $script:PersonaEditorId = if ($Mode -eq 'Edit') { [string]$source.Id } else { '' }
    $script:PersonaLabelBox.Text = [string]$source.Label
    $script:PersonaTaglineBox.Text = [string]$source.Tagline
    $script:PersonaVoiceBox.Text = [string]$source.Voice
    $script:PersonaSampleBox.Text = [string]$source.Sample
    Update-SlopPersonaVoiceCount
    $script:PersonaEditorPanel.Visibility = 'Visible'
}

function Save-SlopPersonaEdit {
    if (-not $script:PersonaEditorPanel) { return }
    $label = ([string]$script:PersonaLabelBox.Text).Trim()
    $id = if ($script:PersonaEditorMode -eq 'Edit' -and $script:PersonaEditorId) {
        [string]$script:PersonaEditorId
    } else {
        New-SlopPersonaId -Label $label -Existing @(Get-SlopPersonaLibrary | Where-Object { -not $_.BuiltIn } | ForEach-Object { $_.Id })
    }
    $result = Save-SlopUserPersona -Persona @{
        Id      = $id
        Label   = $label
        Tagline = [string]$script:PersonaTaglineBox.Text
        Voice   = [string]$script:PersonaVoiceBox.Text
        Sample  = [string]$script:PersonaSampleBox.Text
    } -CreateOnly:($script:PersonaEditorMode -ne 'Edit')
    if (-not $result.Ok) {
        Set-SlopDestinationStatus -Name Customize -Text ("Persona invalid: " + ($result.Errors -join '; ')) -Tone 'error'
        return
    }
    $script:PersonaEditorPanel.Visibility = 'Collapsed'
    Set-SlopDestinationStatus -Name Customize -Text "Persona '$($result.Persona.Label)' saved." -Tone 'success'
    if ($id -eq [string]$script:SlopConfigResult.Config.personality) { Sync-SlopRuntimeIdentity }
    Update-SlopPersonaSurface -SelectId $id
}

function Remove-SlopPersonaSelection {
    $item = $script:PersonaListBox.SelectedItem
    if ($null -eq $item -or $item.BuiltIn) { return }
    if (-not (Show-SlopConfirm -Text "Delete persona '$($item.Label)'? This cannot be undone.")) { return }
    $result = Remove-SlopUserPersona -Id ([string]$item.Id)
    if (-not $result.Ok) {
        Set-SlopDestinationStatus -Name Customize -Text ("Persona not deleted: " + ($result.Errors -join '; ')) -Tone 'error'
        return
    }
    $next = Resolve-SlopPersonaAfterDelete -ConfigId ([string]$script:SlopConfigResult.Config.personality) -DeletedId ([string]$item.Id)
    if ($next -ne [string]$script:SlopConfigResult.Config.personality) {
        $script:SlopConfigResult.Config.personality = $next
        Write-SlopConfig -Config $script:SlopConfigResult.Config
        Sync-SlopRuntimeIdentity
    }
    Set-SlopDestinationStatus -Name Customize -Text "Persona '$($item.Label)' deleted." -Tone 'success'
    Update-SlopPersonaSurface
}

function Save-SlopCustomize {
    $selectedPersona = $script:PersonaListBox.SelectedItem
    $personalityId = if ($selectedPersona) { [string]$selectedPersona.Id } else { [string]$script:SlopConfigResult.Config.personality }
    $result = Set-SlopConfigIdentity `
        -Config $script:SlopConfigResult.Config `
        -Name ([string]$CustomizeNameBox.Text) `
        -Color ([string]$CustomizeColourCombo.Text) `
        -Personality $personalityId
    if (-not $result.Ok) {
        Set-SlopDestinationStatus -Name Customize -Text ("Customize invalid: " + ($result.Errors -join '; ')) -Tone 'error'
        return $false
    }

    $personaText = [string]$CustomizePersonaBox.Text
    $overlay = Test-SlopAgentOverlay -Text $personaText
    if (-not $overlay.Ok) {
        Set-SlopDestinationStatus -Name Customize -Text ("Customize invalid: " + ($overlay.Errors -join '; ')) -Tone 'error'
        return $false
    }
    # Your profile rides along with the same save. An empty name means "not
    # set up yet" - skip the write rather than fail the whole save.
    $profile = Read-SlopProfile
    $profileFields = @(
        @($script:CustomizeProfileNameBox, 'displayName'), @($script:CustomizePronounsBox, 'pronouns'),
        @($script:CustomizeBioBox, 'bio'), @($script:CustomizeOccupationBox, 'occupation'),
        @($script:CustomizeInterestsBox, 'interests'), @($script:CustomizeNotesBox, 'notes')
    )
    foreach ($pair in $profileFields) {
        if ($pair[0]) { $profile[$pair[1]] = ([string]$pair[0].Text).Trim() }
    }
    if ($script:CustomizeGenderCombo -and -not [string]::IsNullOrWhiteSpace([string]$script:CustomizeGenderCombo.Text)) {
        $profile.gender = [string]$script:CustomizeGenderCombo.Text
    }
    if ($script:CustomizeTimezoneCombo -and -not [string]::IsNullOrWhiteSpace([string]$script:CustomizeTimezoneCombo.Text)) {
        $profile.timezone = ([string]$script:CustomizeTimezoneCombo.Text).Trim()
    }
    if ($script:CustomizeLanguagesCombo) {
        $profile.languages = ([string]$script:CustomizeLanguagesCombo.Text).Trim()
    }
    $writeProfile = -not [string]::IsNullOrWhiteSpace([string]$profile.displayName)
    if ($writeProfile) {
        $profileCheck = Test-SlopProfile -Profile $profile
        if (-not $profileCheck.Ok) {
            Set-SlopDestinationStatus -Name Customize -Text ("Customize invalid: " + ($profileCheck.Errors -join '; ')) -Tone 'error'
            return $false
        }
    }
    try {
        Write-SlopPersona -Text $personaText
        Write-SlopConfig -Config $result.Config
        if ($writeProfile) { Write-SlopProfile -Profile $profile }
    }
    catch {
        Set-SlopDestinationStatus -Name Customize -Text "Could not save your changes: $($_.Exception.Message) Try again." -Tone 'error'
        return $false
    }

    $script:SlopConfigResult.Config = $result.Config
    $script:SlopConfigResult.Ok = $true
    $script:SlopConfigResult.Exists = $true
    Sync-SlopRuntimeIdentity
    Update-SlopIdentityFromConfig
    Update-SlopPersonaSurface
    Update-SlopRouteBadgeFromConfig
    Set-SlopDestinationStatus -Name Customize -Text 'Customize saved.' -Tone 'success'
    return $true
}

function Save-SlopBrain {
    $result = Set-SlopConfigBrain `
        -Config $script:SlopConfigResult.Config `
        -Brain ([string]$BrainTypeCombo.Text) `
        -Provider ([string]$BrainProviderBox.Text) `
        -ProviderLocality 'remote' `
        -EndpointUrl ([string]$BrainEndpointBox.Text) `
        -Model ([string]$BrainModelBox.Text) `
        -AgentId ([string]$BrainAgentIdBox.Text) `
        -CapabilityProfile ([string]$BrainProfileCombo.Text)
    if (-not $result.Ok) {
        Set-SlopDestinationStatus -Name Brain -Text ("Brain invalid: " + ($result.Errors -join '; ')) -Tone 'error'
        return $false
    }
    # A saved agent id the service does not know about would break every
    # Tier 2 request; resolve it against the live list before persisting.
    $null = Sync-SlopAgentId -Config $result.Config

    try { Write-SlopConfig -Config $result.Config }
    catch {
        Set-SlopDestinationStatus -Name Brain -Text "Could not save the brain settings: $($_.Exception.Message) Try again." -Tone 'error'
        return $false
    }
    Update-SlopActivityLog -Event 'brain-saved' -Detail @{ brain = [string]$result.Config.brain }

    $script:SlopConfigResult.Config = $result.Config
    $script:SlopConfigResult.Ok = $true
    $script:SlopConfigResult.Exists = $true
    $script:OpenCodeBaseUrl = Get-SlopEffectiveOpenCodeBaseUrl -Config $result.Config
    Update-SlopBrainCardFromConfig
    Initialize-SlopControlDeckToggles
    Update-SlopRouteBadgeFromConfig
    Set-SlopDestinationStatus -Name Brain -Text 'Brain saved.' -Tone 'success'
    return $true
}

function Update-SlopRouteBadgeFromConfig {
    $cfg = $script:SlopConfigResult.Config
    $kind = Resolve-SlopRouteKind -Config $cfg
    $agent = if ($cfg.agent) { $cfg.agent } else { @{} }
    $effective = Resolve-SlopEffectiveModel -Agent $agent -Config $cfg
    if ([string]::IsNullOrWhiteSpace($effective)) {
        $bundled = if (Get-Command Get-SlopBundledModelName -ErrorAction SilentlyContinue) { Get-SlopBundledModelName } else { 'Gemma-4-E2B Q4_0' }
        $effective = if ($kind -eq 'local-bundled') { $bundled } else { 'unknown' }
    }
    $provider = if ($cfg.provider) { [string]$cfg.provider } else { 'bundled' }
    $catalog = Get-SlopRouteCatalog
    $badgePlan = @{
        Badge=(Get-SlopRouteBadge -Kind $kind -Provider $provider -Model $effective)
        RequiresDisclosure=[bool]$catalog[$kind].TermsRequired
    }
    Set-SlopRouteBadge -StreamPlan $badgePlan
}

function Get-SlopAvailableAgentIds {
    # The shared OpenCode service owns agent discovery; ask it what exists
    # instead of assuming the bundled config is what is loaded. A thread job
    # bounds the call: a wedged CLI must never freeze the UI thread.
    $job = $null
    try {
        $job = Start-ThreadJob -ScriptBlock { & opencode service get env OPENCODE_CONFIG_CONTENT 2>$null | Out-String }
        if (-not ($job | Wait-Job -Timeout 5)) { return @() }
        return @(Get-SlopAgentIdsFromConfigContent -Content ((Receive-Job $job | Out-String)))
    } catch {
        return @()
    } finally {
        if ($job) { Remove-Job $job -Force -ErrorAction SilentlyContinue }
    }
}

function Sync-SlopAgentId {
    # Tier 2 must talk through the `sloppy` agent. Resolve the configured id
    # against the service's live agent list before any request, and again on
    # Brain save, so a stale id never leaves the app unroutable.
    param(
        [hashtable]$Config = $script:SlopConfigResult.Config
    )
    if (-not $Config) { return 'sloppy' }
    $available = @(Get-SlopAvailableAgentIds)
    $configured = ([string]$Config.agentId).Trim()
    $resolved = Resolve-SlopAgentId -Configured $configured -Available $available
    $changed = $resolved -ne $configured
    if ($changed) { $Config.agentId = $resolved }
    if ($changed -or ($available.Count -gt 0 -and $available -notcontains 'sloppy')) {
        if ($available.Count -gt 0 -and $available -notcontains 'sloppy') {
            Add-SlopThoughtBubble -Text "The OpenCode service has no 'sloppy' agent - run tools/slop-control.ps1 -Action Start to refresh its config."
        } elseif ($configured) {
            Add-SlopThoughtBubble -Text "Agent '$configured' is not available; using 'sloppy'."
        } else {
            Add-SlopThoughtBubble -Text "No agent configured; using 'sloppy'."
        }
    }
    return $resolved
}

function Update-SlopIdentityFromConfig {
    $cfg = $script:SlopConfigResult.Config
    if (-not $cfg) { return }
    $identity = Get-SlopIdentityColor -ColorKey ([string]$cfg.color)
    $script:IdentityBrush = [System.Windows.Media.SolidColorBrush]::new(
        [System.Windows.Media.BrushConverter]::new().ConvertFromString($identity).Color)
    # The identity swatch IS the pet's default colour: the idle signal reads
    # from this palette entry, so a saved swatch shows immediately. Active
    # signals (thinking, working, error) still override it until they clear.
    $SlopColors['idle'] = $identity
    Set-SlopBallBase -Hex $identity
    if ($script:ColorBrushes) {
        $sig = Get-SlopSignal -State $script:Motion
        if ($sig.Color -eq 'idle') { Set-SlopVisualFromSignal -Signal $sig }
    }
}

function Sync-SlopRuntimeIdentity {
    # Keep the file the OpenCode agent loads in step with config and persona.
    # A failure here must never take down the app or a save.
    try {
        Write-SlopRuntimeIdentityFile -Identity $script:SlopConfigResult.Config `
            -PersonaText (Read-SlopUserPersona) | Out-Null
    } catch {
        Update-SlopDiagnosticLog -Message ("runtime identity file: {0}" -f $_.Exception.Message) -Level 'warn'
    }
}

function Set-SlopComboItems {
    param(
        [Parameter(Mandatory)][System.Windows.Controls.ComboBox]$Combo,
        [Parameter(Mandatory)][object[]]$Items,
        [AllowEmptyString()][string]$Selected
    )
    $Combo.Items.Clear()
    foreach ($item in $Items) { $Combo.Items.Add($item) | Out-Null }
    $Combo.SelectedItem = $Selected
}

function Set-SlopDestinationStatus {
    param(
        [Parameter(Mandatory)][ValidateSet('Settings','Customize','Brain','Privacy')][string]$Name,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
        [ValidateSet('info','success','error')][string]$Tone = 'info'
    )
    $contract = Get-SlopDestinationContract -Name $Name
    $status = if ($script:ChatWindow) { $script:ChatWindow.FindName($contract.Status) } else { $null }
    if (-not $status) { return }
    $key = switch ($Tone) {
        'success' { 'SlopBrushStatusSuccess' }
        'error'   { 'SlopBrushStatusError' }
        default   { 'SlopBrushStatusInfo' }
    }
    $status.Text = $Text
    $brush = $script:ChatWindow.TryFindResource($key)
    if ($brush) { $status.Foreground = $brush }
}

function Initialize-SlopDestinationPanels {
    if (-not $script:ChatWindow) { return }
    $cfg = $script:SlopConfigResult.Config
    $kind = Resolve-SlopRouteKind -Config $cfg
    $agent = if ($cfg.agent) { $cfg.agent } else { @{} }
    $effective = Resolve-SlopEffectiveModel -Agent $agent -Config $cfg
    $locality = if ($cfg.providerLocality) { [string]$cfg.providerLocality } else { '' }
    $provider = if ($cfg.provider) { [string]$cfg.provider } else { 'bundled' }

    Load-SlopSettings

    Set-SlopComboItems -Combo $CustomizeColourCombo -Items @( (Get-SlopIdentityColors).Keys | Sort-Object ) -Selected ([string]$cfg.color)
    $CustomizeNameBox.Text = [string]$cfg.name
    $userProfile = Read-SlopProfile
    if ($script:CustomizeGenderCombo) {
        Set-SlopComboItems -Combo $script:CustomizeGenderCombo -Items @($script:SlopProfileGenders) -Selected ([string]$userProfile.gender)
    }
    if ($script:CustomizeTimezoneCombo) {
        $zones = @([TimeZoneInfo]::GetSystemTimeZones() | ForEach-Object { [string]$_.Id } | Sort-Object)
        $savedTz = [string]$userProfile.timezone
        if ([string]::IsNullOrWhiteSpace($savedTz)) { $savedTz = [TimeZoneInfo]::Local.Id }
        elseif ($zones -notcontains $savedTz) { $zones = @($savedTz) + $zones }
        Set-SlopComboItems -Combo $script:CustomizeTimezoneCombo -Items $zones -Selected $savedTz
    }
    if ($script:CustomizeLanguagesCombo) {
        Set-SlopComboItems -Combo $script:CustomizeLanguagesCombo -Items @(Get-SlopProfileLanguageChoices) -Selected ([string]$userProfile.languages)
    }
    $profileFields = @(
        @($script:CustomizeProfileNameBox, 'displayName'), @($script:CustomizePronounsBox, 'pronouns'),
        @($script:CustomizeBioBox, 'bio'), @($script:CustomizeOccupationBox, 'occupation'),
        @($script:CustomizeInterestsBox, 'interests'), @($script:CustomizeNotesBox, 'notes')
    )
    foreach ($pair in $profileFields) {
        if ($pair[0]) { $pair[0].Text = [string]$userProfile[$pair[1]] }
    }
    $CustomizePersonaBox.Text = Read-SlopUserPersona
    Update-SlopPersonaSurface

    Set-SlopComboItems -Combo $BrainTypeCombo -Items @( Get-SlopBrainOrder ) -Selected ([string]$cfg.brain)
    Set-SlopComboItems -Combo $BrainProfileCombo -Items @( Get-SlopCapabilityProfiles ) -Selected ([string]$cfg.capabilityProfile)
    # Populate model choices for the selected tier. Tier 2 advertises the live
    # catalog (all free and Go models) with Big Pickle pinned first.
    $BrainModelBox.Items.Clear()
    $brainModels = if ([string]$cfg.brain -eq 'opencode') { @(Get-SlopTier2ModelList) } else { @(Get-SlopBrainModelOptions -Brain ([string]$cfg.brain)) }
    foreach ($m in $brainModels) {
        [void]$BrainModelBox.Items.Add($m)
    }
    $BrainProviderBox.Text = [string]$cfg.provider
    $BrainEndpointBox.Text = [string]$cfg.endpointUrl
    $modelItems = @($BrainModelBox.Items)
    $selectedModel = Find-SlopModelItem -Items $modelItems -Wanted ([string]$cfg.model)
    if (-not $selectedModel) { $selectedModel = Find-SlopModelItem -Items $modelItems -Wanted ([string]$cfg.modelName) }
    if ($selectedModel) { $BrainModelBox.Text = $selectedModel }
    elseif ($modelItems.Count -gt 0) { $BrainModelBox.SelectedIndex = 0 }
    # The read-only field mirrors the dropdown, never a tier default.
    if ($script:SettingsModelBox) { $script:SettingsModelBox.Text = [string]$BrainModelBox.Text }
    $BrainAgentIdBox.Text = [string]$cfg.agentId

    $terms = if ($cfg.termsUrl) { [string]$cfg.termsUrl } else { '' }
    $PrivacyRouteText.Text = New-SlopDisclosureText -Route @{
        Kind = $kind; Provider = $provider; Model = $effective
    } -TermsUrl $terms
    $PrivacyTermsLink.Text = $terms
    $PrivacyTermsLink.Visibility = if ($terms) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
    $PrivacyConversationCopy.Text = Get-SlopDeletionCopy -Action 'conversation'
    $PrivacySessionCopy.Text = Get-SlopDeletionCopy -Action 'session'
    $PrivacyLocalDataCopy.Text = Get-SlopDeletionCopy -Action 'local-data'
    $AutostartButton.Content = "Autostart: $(if ($cfg.autostart) { 'On' } else { 'Off' })"
    $debugCheck = if ($script:ChatWindow) { $script:ChatWindow.FindName('DebugLoggingCheck') } else { $null }
    if ($null -ne $debugCheck) { $debugCheck.IsChecked = [bool]$cfg.debugLogging }
}

# Navigate to one destination inside the deck, or '__chat__' to close it and
# return to the conversation. The deck is the single settings surface.
function Show-SlopDestination {
    param([Parameter(Mandatory)][string]$Name)
    $map = Get-SlopDestinationMap
    $deckSections = @('Settings', 'Customize', 'Privacy', 'Tools', 'Exit', 'Brain', 'Data', 'UnderTheHood')
    if ($Name -ne '__chat__' -and -not $map.ContainsKey($Name) -and $Name -notin $deckSections) { throw "unknown destination: $Name" }
    # The panels live in the chat window; nothing to show without it.
    if (-not $script:ChatWindow) { return }
    if ($Name -eq '__chat__') {
        Set-SlopDeckExpandedState -Open $false
        return
    }
    Set-SlopDeckExpandedState -Open $true
    if ($map.ContainsKey($Name)) { Set-SlopDestinationStatus -Name $Name -Text '' -Tone 'info' }
    Set-SlopControlDeckSection -Name $Name
}

# The strip mirrors the deck tabs so both surfaces lead to the same places.
$script:SlopDestinations = @('Settings','Customize','Privacy','Tools','Exit')


# --- Deletion scopes ---------------------------------------------------------
# Each destructive action requires an explicit Yes; copy is owned by the
# disclosure module so the UI can never soften what the deletion actually does.
function Show-SlopConfirm {
    param([Parameter(Mandatory)][string]$Text)
    $result = [System.Windows.MessageBox]::Show($Text, 'Confirm deletion', 'YesNo', 'Warning', 'NoButton')
    return ($result -eq 'Yes')
}

function Remove-SlopOpenCodeSession {
    param([Parameter(Mandatory)][string]$SessionId)
    $auth = New-SlopOpenCodeAuthHeader
    $escaped = [uri]::EscapeDataString($SessionId)
    $url = "$($script:OpenCodeBaseUrl)/api/session/$escaped"
    $client = [System.Net.Http.HttpClient]::new()
    try {
        $req = [Net.Http.HttpRequestMessage]::new('DELETE', $url)
        foreach ($h in $auth.GetEnumerator()) { $req.Headers.TryAddWithoutValidation($h.Key, $h.Value) | Out-Null }
        $resp = $client.SendAsync($req).GetAwaiter().GetResult()
        if (-not $resp.IsSuccessStatusCode) {
            Set-SlopDestinationStatus -Name Privacy -Text "I couldn't delete that OpenCode session ($($resp.StatusCode)) - it may already be gone. Nothing else was touched." -Tone 'error'
            return $false
        }
        $script:OpenCodeSessionId = $null
        $script:SlopConfigResult.Config.openCodeSessionId = $null
        Set-SlopDestinationStatus -Name Privacy -Text 'OpenCode session and its child sessions deleted. Any copy held by a model provider is not affected.' -Tone 'success'
        return $true
    }
    catch {
        Set-SlopDestinationStatus -Name Privacy -Text "I couldn't delete that OpenCode session: $($_.Exception.Message)" -Tone 'error'
        return $false
    }
    finally { if ($client) { $client.Dispose() } }
}

function Remove-SlopLocalData {
    # Clearing local data must also drop the Run-key persistence, or the app
    # keeps starting itself after the user asked it to forget everything.
    Sync-SlopAutostart -Enabled $false
    $dir = Get-SlopUserDataPath
    foreach ($name in @('config.json','persona.md','profile.json')) {
        $path = Join-Path $dir $name
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
    }
    # Show-SlopOnboarding -Config <hashtable> -StartScreen 1..4 (Task 4 contract).
    Show-SlopOnboarding -Config @{} -StartScreen 1 | Out-Null
}

function Invoke-SlopDeletion {
    param([Parameter(Mandatory)][ValidateSet('conversation','session','local-data')][string]$Action)
    $scope = Get-SlopDeletionScope -Action $Action
    if (-not (Show-SlopConfirm -Text $scope.Copy)) {
        Set-SlopDestinationStatus -Name Privacy -Text 'Deletion cancelled.' -Tone 'info'
        return
    }
    switch ($Action) {
        'conversation' {
            $ChatStack.Children.Clear()
            $script:ConversationLog.Clear()
            Set-SlopDestinationStatus -Name Privacy -Text 'Conversation cleared on this device.' -Tone 'success'
        }
        'session' {
            if ($script:OpenCodeSessionId) {
                Remove-SlopOpenCodeSession -SessionId $script:OpenCodeSessionId
            }
            else {
                Set-SlopDestinationStatus -Name Privacy -Text 'No OpenCode session id is stored.' -Tone 'info'
            }
        }
        'local-data' {
            Remove-SlopLocalData
            Set-SlopDestinationStatus -Name Privacy -Text 'Local config and persona removed. Onboarding reopened.' -Tone 'success'
        }
    }
}



function Add-Bubble {
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
        [bool]$IsUser,
        [string]$Emoji
    )
    if (-not $Emoji) { $Emoji = if ($IsUser) { '👤 ' } else { '🧠 ' } }
    $border = New-Object System.Windows.Controls.Border
    $border.CornerRadius = [System.Windows.CornerRadius]::new(10)
    $border.Padding = [System.Windows.Thickness]::new(12)
    $border.Margin = [System.Windows.Thickness]::new(0,0,0,10)
    if ($IsUser) {
        $border.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString('#3B82F6')
        $border.BorderBrush = [System.Windows.Media.BrushConverter]::new().ConvertFromString('#93C5FD')
        $border.HorizontalAlignment = 'Right'
        $border.Margin = [System.Windows.Thickness]::new(48,0,0,10)
    } else {
        $border.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString('#F2263348')
        $border.BorderBrush = [System.Windows.Media.BrushConverter]::new().ConvertFromString('#44FFFFFF')
        $border.HorizontalAlignment = 'Left'
        $border.Margin = [System.Windows.Thickness]::new(0,0,48,10)
    }
    $border.BorderThickness = [System.Windows.Thickness]::new(1)

    # Read-only TextBox so conversation text can be selected with the mouse.
    # Focusable allows caret selection, but Add-Bubble never calls Focus(), so
    # creating a bubble never steals keyboard focus from the composer.
    $tb = [System.Windows.Controls.TextBox]::new()
    $tb.IsReadOnly = $true
    $tb.IsReadOnlyCaretVisible = $true
    $tb.Focusable = $true
    $tb.Text = "$Emoji$Text"
    $tb.Foreground = [System.Windows.Media.Brushes]::White
    $tb.Background = [System.Windows.Media.Brushes]::Transparent
    $tb.BorderThickness = [System.Windows.Thickness]::new(0,0,0,0)
    $tb.Padding = [System.Windows.Thickness]::new(0,0,0,0)
    $tb.TextWrapping = 'Wrap'
    $tb.FontSize = 12
    if ($Text -match '^(>|&|\$)\s') {
        $tb.FontFamily = [System.Windows.Media.FontFamily]::new('Consolas')
    }
    $border.Child = $tb
    $ChatStack.Children.Add($border) | Out-Null
    if (-not $script:ReducedMotion) {
        $tt = [System.Windows.Media.TranslateTransform]::new(0,6)
        $border.Opacity = 0
        $border.RenderTransform = $tt
        $alpha = New-SlopSpring 0.0 220 22
        $lift = New-SlopSpring 6.0 200 22
        $alpha.Target = 1.0
        $lift.Target = 0.0
        $border.Tag = @{ SlopEntrance = $alpha; SlopLift = $lift; SlopTransform = $tt }
    }
    $ChatScroll.ScrollToEnd()
    return $border
}

function Add-SlopGreeting {
    # Once per app run, when the chat first opens: a controls tour the first
    # time ever, then a short reminder of the useful slash commands.
    $firstRunMarker = Join-Path (Get-SlopUserDataPath) '.first-run-done'
    if (-not (Test-Path -LiteralPath $firstRunMarker)) {
        $intro = @(
            'Hi, I am Sloppy. Here is the quick tour:'
            '  Top buttons: the circle shows just me, the chat line opens the chat, the square fills the screen, X exits.'
            '  Drag me or the chat window anywhere. Esc closes the chat.'
            '  The menu button (three lines) opens my control deck: Settings, Customize, Privacy, Tools, Control, Exit.'
            '  The box below: type, or press the mic and talk. Send, Stop and Hush sit beside it.'
            '  Want me gone? Say "Sloppy, shutdown".'
            ''
        ) -join "`n"
        Add-Bubble -Text ($intro + (Get-SlopCommandCatalogText -Scope help)) -IsUser $false
        try { [IO.File]::WriteAllText($firstRunMarker, (Get-Date).ToString('o')) } catch { }
        return
    }
    Add-Bubble -Text ('Welcome back!' + "`n" + (Get-SlopCommandCatalogText -Scope help)) -IsUser $false
}

# Approval cards are the actionable detail for a persistent attention signal.
# Only `once` and `reject` are reachable from the UI.
function Add-SlopApprovalCard {
    param([string]$RequestId, [string]$Action, [string]$Resources, [int]$Generation)
    $border = New-Object System.Windows.Controls.Border
    $border.CornerRadius = [System.Windows.CornerRadius]::new(8)
    $border.Padding = [System.Windows.Thickness]::new(8)
    $border.Margin = [System.Windows.Thickness]::new(0,0,40,6)
    $border.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString('#F2263348')
    $border.HorizontalAlignment = 'Left'

    $stack = New-Object System.Windows.Controls.StackPanel
    $label = New-Object System.Windows.Controls.TextBlock
    $label.Text = "Approve $Action : $Resources"
    $label.Foreground = [System.Windows.Media.Brushes]::White
    $label.TextWrapping = 'Wrap'
    $label.FontSize = 12
    $stack.Children.Add($label) | Out-Null
    $row = New-Object System.Windows.Controls.StackPanel
    $row.Orientation = 'Horizontal'
    $row.Margin = [System.Windows.Thickness]::new(0,6,0,0)
    foreach ($spec in @(@('Allow once','once'), @('Reject','reject'))) {
        $btn = New-Object System.Windows.Controls.Button
        $btn.Content = $spec[0]
        $btn.Style = $window.Resources['SlopButton']
        $btn.Margin = [System.Windows.Thickness]::new(0,0,8,0)
        $btn.Padding = [System.Windows.Thickness]::new(8,4,8,4)
        $btn.Add_Click({
            # Add_Click handlers do not close over function locals — read everything
            # from $this.Tag, which is owned by the control that fired the event.
            $tag = $this.Tag
            # Ignore a rapid second click before the card is removed from the tree.
            $this.IsEnabled = $false
            if ($script:RequestState.Generation -ne $tag.Generation) { return }
            $script:OpenCodePending.Remove($tag.RequestId) | Out-Null
            $ChatStack.Children.Remove($tag.Element) | Out-Null
            $ChatScroll.ScrollToEnd()
            Send-SlopPermissionReply -RequestId $tag.RequestId -Decision $tag.Decision -Generation $tag.Generation
            Clear-SlopSignalEvent -State $script:Motion -Id $tag.SignalId | Out-Null
        })
        # Tag carries the decision, not the raw OpenCode event payload.
        $signalId = "approval:$RequestId"
        $btn.Tag = @{ Decision = $spec[1]; RequestId = $RequestId; Generation = $Generation; Element = $border; SignalId = $signalId }
        $row.Children.Add($btn) | Out-Null
    }
    $stack.Children.Add($row) | Out-Null
    $border.Child = $stack
    $ChatStack.Children.Add($border) | Out-Null
    $ChatScroll.ScrollToEnd()
    $script:OpenCodePending[$RequestId] = @{ Generation = $Generation; Element = $border; SignalId = "approval:$RequestId" }
}

function Send-SlopPermissionReply {
    param([string]$RequestId, [string]$Decision, [int]$Generation)
    if (-not $script:OpenCodeSessionId) { return }
    $body = New-SlopPermissionReply -Decision $Decision
    $session = [uri]::EscapeDataString($script:OpenCodeSessionId)
    $reqId = [uri]::EscapeDataString($RequestId)
    $url = "$($script:OpenCodeBaseUrl)/api/session/$session/permission/$reqId/reply"
    $job = Start-ThreadJob -ScriptBlock {
        param($Url, $Body, $Auth)
        try {
            $client = New-Object System.Net.Http.HttpClient
            $content = New-Object System.Net.Http.StringContent($Body, [Text.Encoding]::UTF8, 'application/json')
            $req = [Net.Http.HttpRequestMessage]::new('POST', $Url)
            $req.Content = $content
            foreach ($h in $Auth.GetEnumerator()) { $req.Headers.TryAddWithoutValidation($h.Key, $h.Value) | Out-Null }
            $client.SendAsync($req).GetAwaiter().GetResult() | Out-Null
        } catch { } finally { if ($client) { $client.Dispose() } }
    } -ArgumentList $url, $body, (New-SlopOpenCodeAuthHeader)
    $script:OpenCodeSideJobs.Add($job)
}

function Clear-SlopPendingApprovalCards {
    param([int]$Generation)
    foreach ($entry in @($script:OpenCodePending.GetEnumerator())) {
        if ($entry.Value.Generation -ne $Generation) { continue }
        $script:OpenCodePending.Remove($entry.Key) | Out-Null
        if ($entry.Value.SignalId) { Clear-SlopSignalEvent -State $script:Motion -Id $entry.Value.SignalId | Out-Null }
        if ($entry.Value.Element) { $ChatStack.Children.Remove($entry.Value.Element) | Out-Null }
    }
}

function Reject-SlopPendingApprovals {
    param([int]$Generation)
    foreach ($entry in @($script:OpenCodePending.GetEnumerator())) {
        if ($entry.Value.Generation -ne $Generation) { continue }
        $script:OpenCodePending.Remove($entry.Key) | Out-Null
        if ($entry.Value.SignalId) { Clear-SlopSignalEvent -State $script:Motion -Id $entry.Value.SignalId | Out-Null }
        if ($entry.Value.Element) { $ChatStack.Children.Remove($entry.Value.Element) | Out-Null }
        Send-SlopPermissionReply -RequestId $entry.Key -Decision 'reject' -Generation $Generation
    }
}

# A separate modal is the consent gate for remote routes. No "allow always"
# option exists, and closing the window leaves DialogResult null (= cancel).
function Show-SlopDisclosure {
    param(
        [Parameter(Mandatory)][hashtable]$Route,
        [string]$TermsUrl = ''
    )
    $script:SlopDisclosureDialog = [System.Windows.Window]::new()
    $dlg = $script:SlopDisclosureDialog
    Set-SlopWindowIcon -Target $dlg
    $dlg.Title = 'Where your message goes'
    if ($window -and $window.IsVisible) {
        $dlg.Owner = $window
        $dlg.WindowStartupLocation = 'CenterOwner'
    } else {
        $dlg.WindowStartupLocation = 'CenterScreen'
    }
    $dlg.SizeToContent = 'WidthAndHeight'
    $dlg.MinWidth = 480
    $dlg.MaxWidth = 640
    $dlg.Padding = [System.Windows.Thickness]::new(18)

    $stack = [System.Windows.Controls.StackPanel]::new()
    $body = [System.Windows.Controls.TextBlock]::new()
    $body.Text = New-SlopDisclosureText -Route $Route -TermsUrl $TermsUrl
    $body.TextWrapping = 'Wrap'
    $body.Margin = [System.Windows.Thickness]::new(0,0,0,12)
    $stack.Children.Add($body) | Out-Null
    if (-not [string]::IsNullOrWhiteSpace($TermsUrl)) {
        $link = [System.Windows.Controls.TextBlock]::new()
        $link.Text = $TermsUrl
        $link.TextWrapping = 'Wrap'
        $link.Foreground = [System.Windows.Media.Brushes]::CornflowerBlue
        $link.Margin = [System.Windows.Thickness]::new(0,0,0,12)
        $stack.Children.Add($link) | Out-Null
    }
    $buttons = [System.Windows.Controls.StackPanel]::new()
    $buttons.Orientation = 'Horizontal'
    $buttons.HorizontalAlignment = 'Right'
    $continueBtn = [System.Windows.Controls.Button]::new()
    $continueBtn.Content = 'Continue'
    $continueBtn.MinWidth = 90
    $continueBtn.Margin = [System.Windows.Thickness]::new(0,0,8,0)
    $continueBtn.Add_Click({ param($s,$e) Set-SlopDialogResult -Dialog $script:SlopDisclosureDialog -Value $true })
    $cancelBtn = [System.Windows.Controls.Button]::new()
    $cancelBtn.Content = 'Cancel'
    $cancelBtn.MinWidth = 90
    $cancelBtn.Add_Click({ param($s,$e) Set-SlopDialogResult -Dialog $script:SlopDisclosureDialog -Value $false })
    $buttons.Children.Add($cancelBtn) | Out-Null
    $buttons.Children.Add($continueBtn) | Out-Null
    $stack.Children.Add($buttons) | Out-Null
    $dlg.Content = $stack
    return [bool]$dlg.ShowDialog()
}

function Start-Stream {
    param(
        [string]$UserText,
        [object[]]$Attachments = @()
    )

    if ($script:IsStreaming) { return }
    # A new message takes the floor: never let the previous reply talk over it.
    Stop-SlopSpeech
    $script:SpeechStream = New-SlopSpeechStream
    # Fail closed before any streaming state or timer exists - otherwise the
    # error bubble would be enqueued with nothing left to drain the queue.
    # The amber reaction is set before any blocking health probe so a cold model
    # wake still feels like the companion thinking. Failures clear it below.
    Set-SlopSignalEvent -State $script:Motion -Id 'request:preflight' -Kind thinking `
        -Status 'Getting ready' -Sticky
    $config = @{} + $script:SlopConfigResult.Config
    $config.openCodeSessionId = [string]$script:OpenCodeSessionId
    # Validate config before using it: tampered or UI-invalid config must not start a request.
    $configCheck = Test-SlopConfig -Config $config
    if (-not $configCheck.Ok) {
        Clear-SlopSignalEvent -State $script:Motion -Id 'request:preflight' | Out-Null
        Add-Bubble -Text "[error: some of my settings are not valid - $($configCheck.Errors -join '; '). Open Settings to fix them.]" -IsUser $false
        return
    }
    # Keep personal-opencode compatibility, but be explicit and fail closed for unsupported brains.
    if ([string]$config.brain -notin @('builtin','custom','opencode')) {
        Clear-SlopSignalEvent -State $script:Motion -Id 'request:preflight' | Out-Null
        Add-Bubble -Text "[error: I don't recognise the brain '$($config.brain)'. Pick one in Settings > Brain.]" -IsUser $false
        return
    }
    if (-not [string]::IsNullOrWhiteSpace([string]$config.openCodeBaseUrl) -and
        -not (Test-SlopLoopbackHttpUrl -Url ([string]$config.openCodeBaseUrl))) {
        Clear-SlopSignalEvent -State $script:Motion -Id 'request:preflight' | Out-Null
        Add-Bubble -Text "[error: the OpenCode address must be a local address, like http://127.0.0.1:28894.]" -IsUser $false
        return
    }
    $agentPack = Get-SlopResolvedAgentPack -AppRoot (Split-Path $PSScriptRoot -Parent) `
        -Identity $config -PersonaText (Read-SlopUserPersona)
    if (-not $agentPack.Ok) {
        Clear-SlopSignalEvent -State $script:Motion -Id 'request:preflight' | Out-Null
        Add-Bubble -Text "[error: Sloppy identity could not be resolved - $(($agentPack.Errors -join '; ')). My identity files may be missing; check the app folder or reinstall.]" -IsUser $false
        return
    }
    $streamPlan = Get-SlopStreamPlan `
        -Config $config -UserText $UserText -PersonaText $agentPack.Text `
        -History $script:ConversationLog `
        -Attachments $Attachments `
        -LocalModelProcess $script:LocalModelProcess `
        -ScriptRootPath $PSScriptRoot -RepoRootPath (Split-Path $PSScriptRoot -Parent)
    if (-not $streamPlan.Ok) {
        Clear-SlopSignalEvent -State $script:Motion -Id 'request:preflight' | Out-Null
        Add-Bubble -Text "[error: $(Format-SlopLocalModelFailure -Reason $streamPlan.Reason)]" -IsUser $false
        return
    }
    if ($streamPlan.Kind -eq 'builtin' -and $null -ne $streamPlan.Process) {
        $script:LocalModelProcess = $streamPlan.Process
    }
    # Badge first: the user sees the real route even if they cancel consent.
    Set-SlopRouteBadge -StreamPlan $streamPlan
    if ($streamPlan.RequiresDisclosure -and -not $script:SlopDisclosureAccepted) {
        $accepted = Show-SlopDisclosure -Route @{
            Kind=$streamPlan.RouteKind; Provider=[string]$config.provider
            Model=([string]$config.model)
        }
        Clear-SlopSignalEvent -State $script:Motion -Id 'request:preflight' | Out-Null
        if (-not $accepted) { return }
        $script:SlopDisclosureAccepted = $true
    }
    if (-not (Start-SlopRequest -State $script:RequestState)) { return }
    $generation = $script:RequestState.Generation
    $script:IsStreaming = $true
    $script:Failed = $false
    $script:CurrentAssistantText = ''
    $script:StreamTextSpring = $null
    $SendBtn.IsEnabled = $false
    $SendBtn.Visibility = 'Collapsed'
    $StopBtn.Visibility = 'Visible'
    Clear-SlopSignalEvents -State $script:Motion -Prefix 'request:'
    Clear-SlopSignalEvents -State $script:Motion -Prefix 'completion:'
    Set-SlopBaseCondition -State $script:Motion -Streaming $true -ChatOpen ([bool]$script:ChatWindow) -Stalled $false
    Set-SlopSignalEvent -State $script:Motion -Id "request:${generation}:phase" -Kind thinking `
        -Status $streamPlan.StatusText -Sticky
    Clear-SlopSignalEvent -State $script:Motion -Id 'request:preflight' | Out-Null
    $script:LastTokenAt = [DateTime]::UtcNow

    Expand-Chat
    Add-Bubble -Text $UserText -IsUser $true
    Add-SlopConversationTurn -Role 'user' -Text $UserText

    $assistantBorder = Add-Bubble -Text '' -IsUser $false
    $script:CurrentAssistantBlock = $assistantBorder

    $queue = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()
    # DispatcherTimer tick scriptblocks do not capture function-local variables.
    # Publish these to script scope so the handler can read the active request.
    $script:StreamGeneration = $generation
    $script:StreamQueue = $queue

    $script:Cts = New-Object System.Threading.CancellationTokenSource
    $adapterArgs = @{} + $streamPlan.AdapterArgs
    # Preserve the existing verifier override instead of hard-coding 300 here.
    $adapterArgs.TimeoutSeconds = $script:RequestTimeoutSeconds
    # The bundled brain is started in the worker, never on the WPF dispatcher:
    # Start-SlopLocalModel can wait up to 90 seconds for the model to become ready.
    $jobPlan = @{
        AdapterPath = $streamPlan.AdapterPath
        AdapterArgs = $adapterArgs
        LocalModelModule = (Join-Path $PSScriptRoot 'Slop.LocalModel.ps1')
        LocalModelPaths = $streamPlan.LocalModelPaths
        NeedsLocalModelStart = [bool]$streamPlan.NeedsLocalModelStart
    }
    $job = Start-ThreadJob -ScriptBlock {
        param($Plan, $Queue, $Cts)
        . $Plan.AdapterPath
        try {
            if ($Plan.NeedsLocalModelStart) {
                . $Plan.LocalModelModule
                $start = Start-SlopLocalModel -Paths $Plan.LocalModelPaths -ContextSize ([int]$Plan.LocalModelContextSize)
                if (-not $start.Ok) { $Queue.Enqueue("__ERR__$($start.Reason)"); return }
                # A GPU-runtime failure that fell back to the CPU build is not
                # silent: tell the user before handing the process over.
                if ($start.Note) { $Queue.Enqueue("__SLOPNOTE__$($start.Note)") }
                # Hand the owned process back to the UI thread for clean shutdown.
                $Queue.Enqueue("__SLOPMODEL__$($start.Process.Id)")
            }
            $invokeArgs = @{} + $Plan.AdapterArgs
            $invokeArgs.Queue = $Queue
            $invokeArgs.Token = $Cts.Token
            Invoke-SlopAdapter @invokeArgs
        }
        catch [System.OperationCanceledException] { $Queue.Enqueue('__ERR__Cancelled') }
        catch { $Queue.Enqueue("__ERR__$($_.Exception.Message)") }
        finally { $Queue.Enqueue('__DONE__') }
    } -ArgumentList $jobPlan, $queue, $script:Cts

    $script:CurrentJob = $job

    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(40)
    $timer.Add_Tick({
        $gen = $script:StreamGeneration
        $q = $script:StreamQueue
        # Late events from a cancelled/finalized request must never overwrite the
        # new request's UI state.
        if ($script:RequestState.Generation -ne $gen -or
            $script:RequestState.Phase -in @('completed', 'finalized')) { return }
        $script:StalledNow = $script:IsStreaming -and `
            ((([DateTime]::UtcNow) - $script:LastTokenAt).TotalSeconds -gt 3)
        Set-SlopBaseCondition -State $script:Motion -Streaming $script:IsStreaming `
            -ChatOpen ([bool]$script:ChatWindow) -Stalled $script:StalledNow
        $tok = $null
        while ($q.TryDequeue([ref]$tok)) {
            if ($script:RequestState.Generation -ne $gen -or
                $script:RequestState.Phase -in @('completed', 'finalized')) { return }
            # Bridge markers must be intercepted before Resolve-SlopStreamToken,
            # which would otherwise treat them as plain assistant text.
            if ($tok.StartsWith('__SLOPNOTE__')) {
                Add-Bubble -Text $tok.Substring(12) -IsUser $false
                continue
            }
            if ($tok.StartsWith('__SLOPMODEL__')) {
                $pidText = $tok.Substring(13)
                $modelProc = Get-Process -Id ([int]$pidText) -ErrorAction SilentlyContinue
                if ($modelProc) { $script:LocalModelProcess = $modelProc }
                continue
            }
            if ($tok.StartsWith('__TOOL__')) {
                $toolName = $tok.Substring(8)
                $cue = switch ($toolName) {
                    'search_files' { 'Searching files' }
                    'read_file' { 'Reading a file' }
                    'list_dir' { 'Looking around' }
                    'grep_text' { 'Searching inside files' }
                    'read_file_range' { 'Reading more of a file' }
                    'list_tree' { 'Mapping the folders' }
                    'get_time' { 'Checking the clock' }
                    'system_info' { 'Checking the machine' }
                    'battery_status' { 'Checking the battery' }
                    'port_listeners' { 'Checking open ports' }
                    'process_list' { 'Checking running apps' }
                    'memory_list' { 'Checking memory' }
                    'memory_read' { 'Remembering' }
                    default { 'Using a tool' }
                }
                Set-SlopSignalEvent -State $script:Motion -Id "request:${gen}:tool" `
                    -Kind thinking -Status $cue -Sticky
                continue
            }
            if ($tok.StartsWith('__OC')) {
                if ($tok.StartsWith('__OCSESSION__')) {
                    $script:OpenCodeSessionId = $tok.Substring(13)
                    $script:SlopConfigResult.Config.openCodeSessionId = $script:OpenCodeSessionId
                }
                elseif ($tok.StartsWith('__OCASK__')) {
                    $parts = $tok.Substring(9) -split '\|', 3
                    if ($parts.Count -eq 3) {
                        Add-SlopApprovalCard -RequestId $parts[0] -Action $parts[1] -Resources $parts[2] -Generation $gen
                        Set-SlopSignalEvent -State $script:Motion -Id "approval:$($parts[0])" `
                            -Kind approval -Status 'Approval needed'
                    }
                }
                elseif ($tok -eq '__OCSUCCESS__') {
                    Set-SlopSignalEvent -State $script:Motion -Id "completion:$gen" -Kind success `
                        -Status 'Request complete' -DurationSeconds 1.5
                }
                # '__OCREPLIED__' needs no UI action.
                continue
            }
            $ev = Resolve-SlopStreamToken -Token $tok
            switch ($ev.Kind) {
                'connected' {
                    Set-SlopRequestConnected -State $script:RequestState -Generation $gen | Out-Null
                    Set-SlopSignalEvent -State $script:Motion -Id "request:${gen}:phase" -Kind thinking `
                        -Status 'Waiting for response' -Sticky
                }
                'warning' {
                    $script:CurrentAssistantText += "`n[$($ev.Reason)]"
                    $script:CurrentAssistantBlock.Child.Text = $script:CurrentAssistantText
                    Set-SlopSignalEvent -State $script:Motion -Id "request:${gen}:warning" -Kind warning `
                        -Status $ev.Reason -DurationSeconds 6.0
                }
                'cancelled' {
                    $script:Failed = $true
                    Set-SlopRequestFailed -State $script:RequestState -Generation $gen -Reason 'Cancelled' | Out-Null
                    $script:CurrentAssistantBlock.Child.Text = Format-SlopStreamFailure -PartialText $script:CurrentAssistantText -Kind 'cancelled' -Reason 'Cancelled'
                    Set-SlopSignalEvent -State $script:Motion -Id "request:$gen" -Kind cancelled `
                        -Status 'Request cancelled' -DurationSeconds 1.5
                }
                'timeout' {
                    $script:Failed = $true
                    Set-SlopRequestFailed -State $script:RequestState -Generation $gen -Reason $ev.Reason | Out-Null
                    $script:CurrentAssistantBlock.Child.Text = Format-SlopStreamFailure -PartialText $script:CurrentAssistantText -Kind 'timeout' -Reason $ev.Reason
                    Set-SlopSignalEvent -State $script:Motion -Id "request:$gen" -Kind error `
                        -Status "Request timed out: $($ev.Reason)" -Sticky
                }
                'http' {
                    $script:Failed = $true
                    Set-SlopRequestFailed -State $script:RequestState -Generation $gen -Reason $ev.Reason | Out-Null
                    $script:CurrentAssistantBlock.Child.Text = Format-SlopStreamFailure -PartialText $script:CurrentAssistantText -Kind 'http' -Reason $ev.Reason
                    Set-SlopSignalEvent -State $script:Motion -Id "request:$gen" -Kind error `
                        -Status "Request failed: $($ev.Reason)" -Sticky
                }
                'error' {
                    $script:Failed = $true
                    Set-SlopRequestFailed -State $script:RequestState -Generation $gen -Reason $ev.Reason | Out-Null
                    $script:CurrentAssistantBlock.Child.Text = Format-SlopStreamFailure -PartialText $script:CurrentAssistantText -Kind 'error' -Reason $ev.Reason
                    Set-SlopSignalEvent -State $script:Motion -Id "request:$gen" -Kind error `
                        -Status "Request failed: $($ev.Reason)" -Sticky
                }
                'done' {
                    if (-not $script:Failed) {
                        $emptyLabel = Format-SlopEmptyResponse -Text $script:CurrentAssistantText
                        if ($emptyLabel) {
                            $script:CurrentAssistantBlock.Child.Text = $emptyLabel
                            $script:CurrentAssistantText = $emptyLabel
                            Set-SlopSignalEvent -State $script:Motion -Id "request:$gen" -Kind error `
                                -Status 'Request returned no response' -Sticky
                        }
                        else {
                            Add-SlopConversationTurn -Role 'assistant' -Text $script:CurrentAssistantText
                            Update-SlopActivityLog -Event 'reply-done' -Detail @{ chars = $script:CurrentAssistantText.Length }
                            # Speech is a side effect: a voice failure must never skip
                            # Finish-Stream below and wedge the send button.
                            try {
                                if ($script:SlopConfigResult.Config.speakReplies) {
                                    $tail = Complete-SlopSpeechStream -State $script:SpeechStream
                                    if (-not [string]::IsNullOrWhiteSpace($tail)) { Start-SlopSpeech -Text $tail -Voice ([string]$script:SlopConfigResult.Config.speechVoice) -Rate ([int]$script:SlopConfigResult.Config.speechRate) | Out-Null }
                                }
                            }
                            catch { Update-SlopDiagnosticLog -Message ("speech output failed: {0}" -f $_.Exception.Message) -Level 'warn' }
                            Set-SlopSignalEvent -State $script:Motion -Id "completion:$gen" -Kind success `
                                -Status 'Request complete' -DurationSeconds 1.5
                        }
                    }
                    Set-SlopRequestCompleted -State $script:RequestState -Generation $gen | Out-Null
                    Finish-Stream -Generation $gen
                    return
                }
                'token' {
                    if ($null -eq $script:RequestState.FirstTokenAt) {
                        Set-SlopRequestFirstToken -State $script:RequestState -Generation $gen | Out-Null
                    }
                    else {
                        Set-SlopRequestToken -State $script:RequestState -Generation $gen | Out-Null
                    }
                    $script:CurrentAssistantText += $ev.Text
                    if ($script:SlopConfigResult.Config.speakReplies) {
                        # Speak whole sentences as they arrive so the first words
                        # play long before the reply finishes. A voice failure
                        # must never break the stream.
                        try {
                            foreach ($sentence in Add-SlopSpeechChunk -State $script:SpeechStream -Text $ev.Text) {
                                Start-SlopSpeech -Text $sentence -Voice ([string]$script:SlopConfigResult.Config.speechVoice) -Rate ([int]$script:SlopConfigResult.Config.speechRate) | Out-Null
                            }
                        }
                        catch { Update-SlopDiagnosticLog -Message ("speech output failed: {0}" -f $_.Exception.Message) -Level 'warn' }
                    }
                    $nowTick = [DateTime]::UtcNow
                    $script:LastTokenAt = $nowTick
                    # Throttled token pokes make the membrane ripple along its bottom edge.
                    if (($nowTick - $script:LastPokeAt).TotalMilliseconds -ge 120) {
                        $script:LastPokeAt = $nowTick
                        $span = [Math]::Max(1, [int]$Frame.Width - 80)
                        $pokeX = [float](18 + 40 + (Get-Random -Maximum $span))
                        $script:Membrane.Poke($pokeX, [float](18 + $Frame.Height), 14.0)
                    }
                    $script:StalledNow = $false
                    Clear-SlopSignalEvent -State $script:Motion -Id "request:${gen}:phase" | Out-Null
                    Set-SlopBaseCondition -State $script:Motion -Streaming $true `
                        -ChatOpen ([bool]$script:ChatWindow) -Stalled $false
                    $tb = $script:CurrentAssistantBlock.Child
                    if (-not $script:StreamTextSpring) {
                        $script:StreamTextSpring = New-SlopSpring 0.70 240 24
                        $script:StreamTextSpring.Target = 1.0
                    }
                    # Only follow the stream while the user is near the bottom;
                    # otherwise reading earlier turns gets yanked back every token.
                    $nearBottom = ($ChatScroll.ScrollableHeight - $ChatScroll.VerticalOffset) -le 48
                    $tb.Text = $script:CurrentAssistantText
                    if ($nearBottom) { $ChatScroll.ScrollToEnd() }
                }
            }
        }
    })
    $script:Timer = $timer
    $timer.Start()
}

# One resolver for every shutdown entry point: chat text, voice text, the deck
# Exit button, and the tray menu. The resolver owns the pending confirmation
# state; the normal send path is only reached when it returns $false.
function Invoke-SlopExit {
    Close-SlopSpeech
    $script:SlopShutdownState = New-SlopShutdownConfirmation
    if ($script:ChatWindow) { $script:ChatWindow.Close() }
    if ($window) { $window.Close() }
    if ($null -ne [System.Windows.Application]::Current) { [System.Windows.Application]::Current.Shutdown() }
}

function Request-SlopExit {
    $answer = [System.Windows.MessageBox]::Show('Exit Sloppy?', 'Sloppy', 'YesNo', 'Question')
    if (Test-SlopExitConfirmed -Answer $answer) { Invoke-SlopExit }
}

function Invoke-SlopShutdownRequest {
    param([AllowEmptyString()][string]$Text)
    $result = Resolve-SlopShutdownInput -State $script:SlopShutdownState -Text $Text
    $script:SlopShutdownState = $result.State
    if ($result.ConfirmationRequired) {
        Add-Bubble -Text (Get-SlopShutdownPrompt) -IsUser $false
        return $true
    }
    if ($result.ShouldShutdown) {
        Invoke-SlopExit
        return $true
    }
    if ($result.Cancelled) {
        $script:SlopShutdownState = New-SlopShutdownConfirmation
        Add-Bubble -Text 'Shutdown cancelled.' -IsUser $false
        if ([string]::IsNullOrWhiteSpace($result.TextForNormalHandling)) { return $true }
    }
    return $false
}

# Chat controls may belong to the pet or to the separate chat window. Handlers
# live at script scope so both surfaces share one implementation.
$script:SlopSendAction = {
    $text = $script:InputBox.Text.Trim()
    if ([string]::IsNullOrWhiteSpace($text)) { return }
    $script:InputBox.Text = ''
    # A new message un-mutes speech: Hush silences the reply it was pressed in.
    $script:SlopSpeechSuppressed = $false
    if (Invoke-SlopShutdownRequest -Text $text) { return }
    # Reminders are a local text command, so they work on both tiers and never
    # reach the brain. Anything unparsed falls through untouched.
    $reminderRequest = Resolve-SlopReminderRequest -Text $text
    if ($reminderRequest.Ok) {
        $entry = New-SlopReminder -Message $reminderRequest.Message -DueUtc $reminderRequest.DueUtc
        $script:SlopReminders = @($script:SlopReminders) + $entry
        Write-SlopReminders -Path $script:SlopRemindersPath -Reminders $script:SlopReminders
        Add-Bubble -Text ('Reminder set: {0} at {1}' -f $reminderRequest.Message, ([DateTime]$reminderRequest.DueUtc).ToLocalTime().ToString('HH:mm')) -IsUser $false
        Update-SlopActivityLog -Event 'reminder-set' -Detail @{ due = ([DateTime]$reminderRequest.DueUtc).ToString('o') }
        return
    }
    # Dev-only: force any signal kind to eyeball its animation. Guarded so it is
    # never part of the normal command surface.
    if ($env:SLOP_DEBUG_SIGNALS -eq '1' -and $text -match '^/signal\s+([a-z-]+)$') {
        $debugKind = $Matches[1]
        if ($debugKind -eq 'approved') { $debugKind = 'approval' }
        $validKinds = @('approval','critical','stalled','warning','thinking','working','tool','success','error','cancelled','idle')
        if ($validKinds -notcontains $debugKind) {
            Add-Bubble -Text ("Unknown signal '$debugKind'. Try: " + ($validKinds -join ', ')) -IsUser $false
            return
        }
        # Forced debug signals are sticky: thinking/working/tool have no default
        # duration, so a non-sticky event would expire the same tick and never
        # show. Replacing the previous debug event keeps one state at a time.
        foreach ($id in @($script:Motion.Signal.Events.Keys | Where-Object { $_ -like 'debug:*' })) {
            Clear-SlopSignalEvent -State $script:Motion -Id $id | Out-Null
        }
        Set-SlopSignalEvent -State $script:Motion -Id "debug:$debugKind" -Kind $debugKind -Sticky
        Add-Bubble -Text "*debug signal: $debugKind*" -IsUser $false
        return
    }
    # /color <swatch> changes the identity accent live and persists it, the same
    # path the Customize card saves through. /colors (or bare /color) lists.
    if ($text -imatch '^/colors?\b') {
        $swatch = ''
        if ($text -imatch '^/color\s+(\S+)\s*$') { $swatch = $Matches[1].ToLowerInvariant() }
        $swatches = @((Get-SlopIdentityColors).Keys | Sort-Object)
        if (-not $swatch) {
            Add-Bubble -Text ('Identity colours: ' + ($swatches -join ', ') + '. Use /color <name>.') -IsUser $false
            return
        }
        if ($swatches -notcontains $swatch) {
            Add-Bubble -Text ("Unknown colour '$swatch'. Try: " + ($swatches -join ', ')) -IsUser $false
            return
        }
        $cfgNow = $script:SlopConfigResult.Config
        $nextCfg = Set-SlopConfigIdentity -Config $cfgNow -Name ([string]$cfgNow.name) -Color $swatch -Personality ([string]$cfgNow.personality)
        if (-not $nextCfg.Ok) {
            Add-Bubble -Text ('Could not change colour: ' + ($nextCfg.Errors -join '; ')) -IsUser $false
            return
        }
        try { Write-SlopConfig -Config $nextCfg.Config }
        catch {
            Add-Bubble -Text "Could not save the colour: $($_.Exception.Message)" -IsUser $false
            return
        }
        $script:SlopConfigResult.Config = $nextCfg.Config
        Sync-SlopRuntimeIdentity
        Update-SlopIdentityFromConfig
        Add-Bubble -Text "*colour: $swatch*" -IsUser $false
        return
    }
    if ($text -imatch '^/(help|control)\s*$') {
        $scope = $Matches[1].ToLowerInvariant()
        Add-Bubble -Text (Get-SlopCommandCatalogText -Scope $scope) -IsUser $false
        return
    }
    $trick = Resolve-SlopTrickCommand -Text $text
    if ($trick) {
        # A trick takes over the field; drop any /orb preview still holding it.
        $script:FaceOverrideUntil = [DateTime]::MinValue
        if ($script:ReducedMotion) {
            Add-Bubble -Text "*$trick* - motion is reduced, so nothing moves" -IsUser $false
            return
        }
        if ($script:Motion) { Invoke-SlopTrick -State $script:Motion -Trick $trick }
        $verb = switch ($trick) {
            'jump'      { 'hops high' }
            'dance'     { 'dances' }
            'spin'      { 'spins around' }
            'wave'      { 'waves' }
            'nod'       { 'nods' }
            'no'        { 'shakes no' }
            'wiggle'    { 'wiggles' }
            'bow'       { 'bows' }
            'startle'   { 'startles' }
            'sleepy'    { 'gets sleepy' }
            'peekaboo'  { 'plays peekaboo' }
            'celebrate' { 'celebrates' }
            'flip'      { 'does a flip' }
            'stretch'   { 'stretches' }
            'squish'    { 'squishes' }
            'beckon'    { 'beckons you over' }
            'pop'       { 'inflates and pops' }
            'heartbeat' { 'does a heartbeat' }
            'saturn'    { 'orbits like Saturn' }
            'tornado'   { 'spins up a tornado' }
            'rosette'   { 'draws a rosette' }
            'lotus'     { 'blooms like a lotus' }
            'weave'     { 'weaves a helix' }
            'bloom'     { 'blooms wide' }
            'comet'     { 'flies like a comet' }
            'strobe'    { 'strobe-lights the orbs' }
            'cascade'   { 'cascades' }
            default     { $trick }
        }
        Add-Bubble -Text "*$verb*" -IsUser $false
        return
    }
    # Orb preview: every pattern is its own command (/heart, /vortex, ...), and
    # /orb <pattern> is the explicit form. Holds the pattern for a few seconds
    # so the field can be inspected without waiting for an agent signal.
    $orb = Resolve-SlopOrbCommand -Text $text
    if ($null -ne $orb) {
        if ($orb -eq '__list__') {
            Add-Bubble -Text (Get-SlopOrbCatalogText) -IsUser $false
            return
        }
        $script:FaceOverridePattern = $orb
        $script:FaceOverrideSpeed = Get-SlopFacePatternSpeed -Pattern $orb
        $script:FaceOverrideUntil = [DateTime]::UtcNow.AddSeconds(8.0)
        Add-Bubble -Text "*orbs: $orb*" -IsUser $false
        return
    }
    if ($text -imatch '^/orbs?\b') {
        Add-Bubble -Text ("Unknown orb pattern '$text'. Try /orbs for the list.") -IsUser $false
        return
    }
    # /feel plays an emotional, cognitive or system identity (orb sequence +
    # bounded body behaviour) so each one can be tested on its own.
    $feel = Resolve-SlopFeelCommand -Text $text
    if ($null -ne $feel) {
        if ($feel -eq '__list__') {
            Add-Bubble -Text ('Feel states: ' + (($script:SlopFeelCatalog.Keys) -join ', ')) -IsUser $false
            return
        }
        if ($script:Motion.Trick) {
            Add-Bubble -Text 'Wait for the current trick to finish first.' -IsUser $false
            return
        }
        Invoke-SlopFeel -State $script:Motion -Name $feel
        Add-Bubble -Text "*feels $feel*" -IsUser $false
        return
    }
    if ($text -imatch '^/feels?\b') {
        Add-Bubble -Text ("Unknown feel state '$text'. Try /feels for the list.") -IsUser $false
        return
    }
    # /remember <text>: the app owns the memory write, so it works in both
    # tiers even when the brain has no write tools.
    if ($text -imatch '^\s*/remember\b') {
        $remember = Resolve-SlopRememberCommand -Text $text
        if (-not $remember.Ok) {
            Add-Bubble -Text $remember.Reason -IsUser $false
            return
        }
        try {
            Add-SlopMemoryEntry -MemoryRoot (Get-SlopToolMemoryRoot) -Text $remember.Text | Out-Null
            Add-Bubble -Text 'Noted - I will remember that.' -IsUser $false
        } catch {
            Add-Bubble -Text "I could not save that memory: $($_.Exception.Message)" -IsUser $false
        }
        return
    }
    # Static quick replies: only facts that cannot change with the user or the
    # machine (identity, capabilities, specs, command pointers). Anything about
    # their files, settings or system must fall through to the real tools.
    $quick = Resolve-SlopQuickReply -Text $text -Config $script:SlopConfigResult.Config
    if ($quick) {
        if ($quick.Kind -eq 'trick') {
            if ($script:ReducedMotion) {
                Add-Bubble -Text "*$($quick.Trick)* - motion is reduced, so nothing moves" -IsUser $false
            } elseif ($script:Motion) {
                Invoke-SlopTrick -State $script:Motion -Trick $quick.Trick
                Add-Bubble -Text "*$($quick.Trick)*" -IsUser $false
            }
        } else {
            Add-Bubble -Text $quick.Text -IsUser $false
        }
        return
    }
    Update-SlopActivityLog -Event 'send' -Detail @{ chars = $text.Length }
    Start-Stream -UserText $text
}
$script:SlopStopAction = { Request-StopStream }
$script:SlopInputChangedAction = {
    $script:InputPlaceholder.Visibility = if ([string]::IsNullOrWhiteSpace($script:InputBox.Text)) { 'Visible' } else { 'Collapsed' }
}
$script:SlopInputKeyDownAction = {
    param($s, $e)
    if ($e.Key -eq [System.Windows.Input.Key]::Enter -and -not $e.KeyboardDevice.Modifiers) {
        & $script:SlopSendAction
        $e.Handled = $true
    }
}

function Initialize-SlopChatControlHandlers {
    param([Parameter(Mandatory)]$Target)
    $Target.FindName('MicBtn').Add_Click($script:SlopMicAction)
    $Target.FindName('HushBtn').Add_Click($script:SlopHushAction)
    $Target.FindName('SendBtn').Add_Click($script:SlopSendAction)
    $Target.FindName('StopBtn').Add_Click($script:SlopStopAction)
    $Target.FindName('InputBox').Add_TextChanged($script:SlopInputChangedAction)
    $Target.FindName('InputBox').Add_KeyDown($script:SlopInputKeyDownAction)
# Wire the back buttons and the three deletion buttons. The destination
# panels exist only in the chat window, so the pet gets no such wiring.
if (-not $Target.FindName('SettingsPanel')) { return }
foreach ($name in $script:SlopDestinations) {
    $back = $Target.FindName(($name + 'Back'))
    if ($null -ne $back) { $back.Add_Click({ param($s,$e) Show-SlopDestination -Name '__chat__' }) }
}
$Target.FindName('AutostartButton').Add_Click({
    param($s,$e)
    $script:SlopConfigResult.Config.autostart = -not $script:SlopConfigResult.Config.autostart
    Write-SlopConfig -Config $script:SlopConfigResult.Config
    Sync-SlopAutostart -Enabled ([bool]$script:SlopConfigResult.Config.autostart)
    $s.Content = "Autostart: $(if ($script:SlopConfigResult.Config.autostart) { 'On' } else { 'Off' })"
})
$Target.FindName('SettingsSaveButton').Add_Click({ param($s,$e) Save-SlopSettings | Out-Null })
$Target.FindName('CustomizeSaveButton').Add_Click({ param($s,$e) Save-SlopCustomize | Out-Null })
$script:PersonaListBox.Add_SelectionChanged({ param($s,$e) Update-SlopPersonaPreview })
$script:PersonaNewButton.Add_Click({ Open-SlopPersonaEditor -Mode 'New' })
$script:PersonaDuplicateButton.Add_Click({ Open-SlopPersonaEditor -Mode 'Duplicate' })
$script:PersonaEditButton.Add_Click({ Open-SlopPersonaEditor -Mode 'Edit' })
$script:PersonaDeleteButton.Add_Click({ Remove-SlopPersonaSelection })
$script:PersonaEditorSaveButton.Add_Click({ Save-SlopPersonaEdit })
$script:PersonaEditorCancelButton.Add_Click({ $script:PersonaEditorPanel.Visibility = 'Collapsed' })
$script:PersonaVoiceBox.Add_TextChanged({ Update-SlopPersonaVoiceCount })
$script:CustomizePersonaBox.Add_TextChanged({
    if ($script:PersonaOverlayCountText) {
        $script:PersonaOverlayCountText.Text = "$($script:CustomizePersonaBox.Text.Length)/1200"
    }
})
$Target.FindName('BrainSaveButton').Add_Click({ param($s,$e) Save-SlopBrain | Out-Null })
$script:BrainModelBox.Add_SelectionChanged({
    param($s,$e)
    # The "Model (synced to model/modelName)" field is a mirror of the pick,
    # so it must never show a tier default while a different model is selected.
    if ($script:SettingsModelBox -and $null -ne $script:BrainModelBox.SelectedItem) {
        $script:SettingsModelBox.Text = [string]$script:BrainModelBox.SelectedItem
    }
})
$Target.FindName('BrainTypeCombo').Add_SelectionChanged({
    param($s,$e)
    $brain = [string]$script:BrainTypeCombo.SelectedItem
    $models = if ($brain -eq 'opencode') { @(Get-SlopTier2ModelList) } else { @(Get-SlopBrainModelOptions -Brain $brain) }
    $script:BrainModelBox.Items.Clear()
    foreach ($m in $models) {
        [void]$script:BrainModelBox.Items.Add($m)
    }
    if ($script:BrainModelBox.Items.Count -gt 0) { $script:BrainModelBox.SelectedIndex = 0 }
    Update-SlopBrainTierPreview
})
$Target.FindName('VoiceRepairButton').Add_Click({
    try {
        $report = Invoke-SlopPreflight -InstallRoot $script:VoiceInstallRoot -ConfigPath (Get-SlopConfigPath)
        Add-SlopThoughtBubble -Text ($report.Lines -join "`n")
        Update-SlopVoiceReadinessUi
    }
    catch { Add-SlopThoughtBubble -Text "Voice repair did not finish: $($_.Exception.Message)" }
})
$Target.FindName('DeleteConversationButton').Add_Click({ param($s,$e) Invoke-SlopDeletion -Action 'conversation' })
$Target.FindName('DeleteSessionButton').Add_Click({ param($s,$e) Invoke-SlopDeletion -Action 'session' })
$Target.FindName('DeleteLocalDataButton').Add_Click({ param($s,$e) Invoke-SlopDeletion -Action 'local-data' })
$Target.FindName('SetupVoicesButton').Add_Click({
    # Script-scope state only: a click closure outlives this function, so a
    # local like $Target is already gone when the event fires.
    $script:SetupVoicesButton.IsEnabled = $false
    try {
        $state = Get-SlopNaturalVoiceSetupState
        $step = Get-SlopNaturalVoiceNextStep -State $state
        if ($step -eq 'install-adapter') {
            if ($script:NaturalVoiceStatusText) { $script:NaturalVoiceStatusText.Text = 'Downloading the voice adapter (one admin prompt for registration)...' }
            Install-SlopNaturalVoiceAdapter | Out-Null
            $state = Get-SlopNaturalVoiceSetupState
            $step = Get-SlopNaturalVoiceNextStep -State $state
        }
        Update-SlopVoiceReadinessUi
        if ($step -eq 'restart-app') {
            if ($script:NaturalVoiceStatusText) { $script:NaturalVoiceStatusText.Text = 'The adapter is registered, but Sloppy reads the voice list at startup. Restart Sloppy, then pick Ava in the list.' }
            return
        }
        if ($step -eq 'install-ava') {
            Start-Process 'ms-settings:easeofaccess-narrator'
            if ($script:NaturalVoiceStatusText) { $script:NaturalVoiceStatusText.Text = 'Add a natural voice in Narrator settings (Ava), then press Set up natural voices again.' }
            return
        }
        if ($script:SpeechVoiceCombo -and $state.AvaVoice) { $script:SpeechVoiceCombo.SelectedItem = $state.AvaVoice }
        if ($script:NaturalVoiceStatusText) { $script:NaturalVoiceStatusText.Text = "Ava is ready. Press Save to keep it as your voice." }
    }
    catch { if ($script:NaturalVoiceStatusText) { $script:NaturalVoiceStatusText.Text = "Voice setup did not finish: $($_.Exception.Message)" } }
    finally { $script:SetupVoicesButton.IsEnabled = $true }
})
$Target.FindName('OpenReleasesButton').Add_Click({
    Start-Process 'https://github.com/shahriarhaqueabir/Sloppy/releases'
})
$Target.FindName('CheckUpdatesButton').Add_Click({
    param($s,$e)
    $s.IsEnabled = $false
    if ($script:AboutText) { $script:AboutText.Text = 'Checking GitHub...' }
    try {
        $latest = ''
        try {
            # Explicit click only: Sloppy stays local-first and never checks on its
            # own. Up to 6 s on the UI thread is the price of not adding a worker.
            $resp = Invoke-RestMethod -Uri 'https://api.github.com/repos/shahriarhaqueabir/Sloppy/releases/latest' `
                -Headers @{ 'User-Agent' = 'Sloppy-companion'; 'Accept' = 'application/vnd.github+json' } -TimeoutSec 6
            $latest = [string]$resp.tag_name
        } catch { $latest = '' }
        $installed = Get-SlopInstalledVersion
        $result = Get-SlopUpdateCheckResult -LocalVersion $installed.Version -LatestTag $latest
        if ($script:AboutText) { $script:AboutText.Text = 'About and version - ' + $result.Text }
    } finally {
        $s.IsEnabled = $true
    }
})
}

$script:MicRecording = $false
$script:MicRecorderPath = $null
$script:MicCapTimer = $null
$script:VoiceBusy = $false
$script:VoiceMaxSeconds = 30
$script:VoiceQueue = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()
$script:SpeechStream = $null
$script:SlopRemindersPath = Join-Path (Get-SlopUserDataPath) 'reminders.json'
$script:SlopReminders = @(Read-SlopReminders -Path $script:SlopRemindersPath)

$script:ReminderTimer = [System.Windows.Threading.DispatcherTimer]::new()
$script:ReminderTimer.Interval = [TimeSpan]::FromSeconds(30)
$script:ReminderTimer.Add_Tick({
    $due = @(Get-SlopDueReminders -Reminders $script:SlopReminders)
    if ($due.Count -eq 0) { return }
    $dueIds = @($due | ForEach-Object { $_.Id })
    $script:SlopReminders = @($script:SlopReminders | Where-Object { $dueIds -notcontains $_.Id })
    Write-SlopReminders -Path $script:SlopRemindersPath -Reminders $script:SlopReminders
    foreach ($reminder in $due) {
        $line = Format-SlopReminder -Reminder $reminder
        Add-Bubble -Text $line -IsUser $false
        Update-SlopActivityLog -Event 'reminder-due'
        try { $script:TrayIcon.ShowBalloonTip(5000, 'Sloppy', $line, [System.Windows.Forms.ToolTipIcon]::Info) } catch { }
    }
})
$script:ReminderTimer.Start()

function Set-SlopMicUiState {
    param([ValidateSet('idle','recording','transcribing')][string]$State)
    if ($State -eq 'recording') {
        $MicBtn.Content = '■'
        $MicBtn.ToolTip = 'Recording... click to stop'
        $MicBtn.IsEnabled = $true
        $SendBtn.IsEnabled = $false
    }
    elseif ($State -eq 'transcribing') {
        $MicBtn.Content = '⏳'
        $MicBtn.ToolTip = 'Transcribing locally...'
        $MicBtn.IsEnabled = $false
        $SendBtn.IsEnabled = $false
    }
    else {
        $MicBtn.Content = '🎤'
        $MicBtn.ToolTip = if ($script:SlopConfigResult.Config.voiceEnabled) { 'Voice note to text (click to start/stop)' } else { 'Enable voice input in Settings' }
        $MicBtn.IsEnabled = [bool]$script:SlopConfigResult.Config.voiceEnabled
        $SendBtn.IsEnabled = -not [bool]$script:IsStreaming
    }
}

function Start-SlopVoiceTranscription {
    param([Parameter(Mandatory)][string]$WavPath)
    $cfg = $script:SlopConfigResult.Config
    $paths = Get-SlopWhisperPaths -InstallRoot $script:VoiceInstallRoot `
        -CliFile ([string]$cfg.whisperRuntimeFile) -ModelFile ([string]$cfg.whisperModelFile)
    $ready = Test-SlopWhisperReady -Paths $paths
    if (-not $ready.Ok) {
        Add-Bubble -Text "[error: I can't use the microphone - $($ready.Errors -join '; '). Check Settings > Voice.]" -IsUser $false
        Set-SlopMicUiState -State idle
        return
    }
    $script:VoiceBusy = $true
    Set-SlopMicUiState -State transcribing
    Start-ThreadJob -ScriptBlock {
        param($AudioModule, $Paths, $Wav, $Language, $Queue)
        try {
            . $AudioModule
            $result = Invoke-SlopWhisperTranscription -Paths $Paths -WavPath $Wav -Language $Language -TimeoutSeconds 90
            if (-not $result.Ok) { $Queue.Enqueue("__VOICEERR__$($result.Reason)"); return }
            if ([string]::IsNullOrWhiteSpace($result.Text)) { $Queue.Enqueue('__VOICEERR__I did not catch that.'); return }
            $Queue.Enqueue("__VOICE__$($result.Text)")
        }
        catch { $Queue.Enqueue("__VOICEERR__$($_.Exception.Message)") }
        finally {
            if (Test-Path -LiteralPath $Wav) { Remove-Item -LiteralPath $Wav -Force -ErrorAction SilentlyContinue }
            $Queue.Enqueue('__VOICEDONE__')
        }
    } -ArgumentList (Join-Path $PSScriptRoot 'Slop.Audio.ps1'), $paths, $WavPath, ([string]$cfg.whisperLanguage), $script:VoiceQueue
}

function Stop-SlopMicAndTranscribe {
    if (-not $script:MicRecording) { return }
    $script:MicRecording = $false
    if ($script:MicCapTimer) { $script:MicCapTimer.Stop() }
    [SlopWinMM]::mciSendString('stop slopmic', $null, 0, [IntPtr]::Zero) | Out-Null
    [SlopWinMM]::mciSendString(('save slopmic "' + $script:MicRecorderPath + '"'), $null, 0, [IntPtr]::Zero) | Out-Null
    [SlopWinMM]::mciSendString('close slopmic', $null, 0, [IntPtr]::Zero) | Out-Null
    $wav = $script:MicRecorderPath
    $script:MicRecorderPath = $null
    if (-not $wav -or -not (Test-Path -LiteralPath $wav -PathType Leaf)) {
        Add-Bubble -Text "[error: I couldn't save that recording, so nothing was transcribed. Try again.]" -IsUser $false
        Set-SlopMicUiState -State idle
        return
    }
    if ((Get-Item -LiteralPath $wav).Length -le 44) {
        Remove-Item -LiteralPath $wav -Force -ErrorAction SilentlyContinue
        Add-Bubble -Text "[error: I didn't hear anything in that recording. Try again, a little closer to the mic.]" -IsUser $false
        Set-SlopMicUiState -State idle
        return
    }
    Update-SlopActivityLog -Event 'mic-stop' -Detail @{ bytes = (Get-Item -LiteralPath $wav).Length }
    Start-SlopVoiceTranscription -WavPath $wav
}

$script:VoiceTimer = [System.Windows.Threading.DispatcherTimer]::new()
$script:VoiceTimer.Interval = [TimeSpan]::FromMilliseconds(40)
$script:VoiceTimer.Add_Tick({
    $q = $script:VoiceQueue
    if ($null -eq $q) { return }
    $tok = $null
    while ($q.TryDequeue([ref]$tok)) {
        if ($tok.StartsWith('__VOICE__')) {
            # Voice text is plain text before it reaches the shared resolver.
            # Start-Stream already adds the user bubble; do not add it twice.
            $voiceText = $tok.Substring(9)
            Update-SlopActivityLog -Event 'voice-transcript' -Detail @{ chars = $voiceText.Length }
            if (-not (Invoke-SlopShutdownRequest -Text $voiceText)) {
                Start-Stream -UserText $voiceText
            }
        }
        elseif ($tok.StartsWith('__VOICEERR__')) {
            Add-Bubble -Text "[error: $($tok.Substring(12))]" -IsUser $false
            Set-SlopMicUiState -State idle
        }
        elseif ($tok -eq '__VOICEDONE__') { $script:VoiceBusy = $false; Set-SlopMicUiState -State idle }
    }
})
$script:VoiceTimer.Start()

$script:MicCapTimer = [System.Windows.Threading.DispatcherTimer]::new()
$script:MicCapTimer.Add_Tick({
    if ($script:MicRecording) {
        Stop-SlopMicAndTranscribe
        Add-Bubble -Text "Recording stopped at the $($script:VoiceMaxSeconds)s limit." -IsUser $false
    }
})

$script:SlopHushAction = {
    Stop-SlopSpeech -Hold
}

$script:SlopMicAction = {
    try {
        if ($script:VoiceBusy) { return }
        if ($script:IsStreaming) {
            Add-Bubble -Text 'Wait for the current reply before starting a voice note.' -IsUser $false
            return
        }
        $cfg = $script:SlopConfigResult.Config
        if (-not $cfg.voiceEnabled) {
            Add-Bubble -Text 'Enable voice input in Settings.' -IsUser $false
            return
        }
        if ($script:MicRecording) { Stop-SlopMicAndTranscribe; return }
        if (-not ('SlopWinMM' -as [type])) {
            Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class SlopWinMM {
  [DllImport("winmm.dll", CharSet=CharSet.Auto)] public static extern int mciSendString(string command, StringBuilder buffer, int bufferSize, IntPtr hwndCallback);
}
"@
        }
        $tmp = Join-Path ([IO.Path]::GetTempPath()) ("slop-mic-" + [guid]::NewGuid().ToString('N') + '.wav')
        $script:MicRecorderPath = $tmp
        [SlopWinMM]::mciSendString('open new type waveaudio alias slopmic', $null, 0, [IntPtr]::Zero) | Out-Null
        $result = [SlopWinMM]::mciSendString('record slopmic', $null, 0, [IntPtr]::Zero)
        if ($result -ne 0) { throw "winmm record failed (code $result)" }
        $script:MicRecording = $true
        $script:VoiceMaxSeconds = [int]$cfg.voiceMaxSeconds
        $script:MicCapTimer.Interval = [TimeSpan]::FromSeconds($script:VoiceMaxSeconds)
        $script:MicCapTimer.Start()
        Set-SlopMicUiState -State recording
        Update-SlopActivityLog -Event 'mic-start'
    }
    catch {
        $script:MicRecording = $false
        if ($script:MicCapTimer) { $script:MicCapTimer.Stop() }
        try { [SlopWinMM]::mciSendString('close slopmic', $null, 0, [IntPtr]::Zero) | Out-Null } catch {}
        if ($script:MicRecorderPath -and (Test-Path -LiteralPath $script:MicRecorderPath)) {
            Remove-Item -LiteralPath $script:MicRecorderPath -Force -ErrorAction SilentlyContinue
        }
        $script:MicRecorderPath = $null
        Set-SlopMicUiState -State idle
        Add-Bubble -Text "[error: I can't start recording - $($_.Exception.Message). Check your microphone.]" -IsUser $false
    }
}

Initialize-SlopChatControlHandlers -Target $window

# single dispatcher-owned motion clock: ~30 fps render, fixed 1/120 s physics substeps
$script:Motion = New-SlopMotionState
$script:ReducedMotion = -not (Test-SlopClientAreaAnimation)
$script:MotionAccumulator = 0.0
$script:LastMotionTick = [DateTime]::UtcNow
$script:IdleSeconds = 0.0
$script:StateSeconds = 0.0
$script:StateId = ''
$script:AmbientHint = ''
$script:PressureLevel = 0.0
$script:Offline = $false
$script:PrivacyChannel = ''
$script:SenseAlertUntil = [DateTime]::MinValue
$script:FaceOverridePattern = $null
$script:FaceOverrideUntil = [DateTime]::MinValue
$script:FaceOverrideSpeed = 1.0
Set-SlopFrameTarget -State $script:Motion -Target 'closed'
Set-SlopBaseCondition -State $script:Motion -Streaming $false -ChatOpen $false -Stalled $false
Initialize-MotionVisuals
Update-PeaAnchor
$script:Membrane = [SlopFrame]::new([float]$Frame.Width, [float]$Frame.Height, 10.0, [Environment]::TickCount)
$script:Membrane.SetMotionScale($(if ($script:ReducedMotion) { 0.0 } else { 1.0 }))
$Stage = $window.FindName('Stage')
$script:FaceLayer = New-SlopFaceLayer -Seed ([Environment]::TickCount)
$script:FaceRegion = @{ Width = 48.0; Height = 48.0 }
Update-SlopFaceRegion
$script:LastPokeAt = [DateTime]::UtcNow

# --- Portable config and first-run onboarding ---
function Save-SlopOnboardingResult {
    param([Parameter(Mandatory)][hashtable]$Result)
    # personaText is returned by the wizard but belongs in persona.md, not config.json.
    $cfg = @{}
    foreach ($key in (New-SlopDefaultConfig).Keys) {
        if ($Result.ContainsKey($key)) { $cfg[$key] = $Result[$key] }
    }
    $check = Test-SlopConfig -Config $cfg
    if (-not $check.Ok) { throw "refusing to save onboarding: $($check.Errors -join '; ')" }
    $profile = $null
    if ($Result.ContainsKey('profile') -and $Result['profile']) {
        $profile = $Result['profile']
        $profileCheck = Test-SlopProfile -Profile $profile
        if (-not $profileCheck.Ok) { throw "refusing to save onboarding: $($profileCheck.Errors -join '; ')" }
    }
    if ($profile) { Write-SlopProfile -Profile $profile }
    Write-SlopConfig -Config $cfg
    Write-SlopPersona -Text ([string]$Result.personaText)
    Sync-SlopRuntimeIdentity
    return $cfg
}

function Sync-SlopAutostart {
    param([Parameter(Mandatory)][bool]$Enabled)
    $launcher = Join-Path (Split-Path $PSScriptRoot -Parent) 'run.vbs'
    if (-not (Test-Path -LiteralPath $launcher)) { return }  # developer run, not installed
    $runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
    if ($Enabled) {
        New-ItemProperty -Path $runKey -Name 'Sloppy' `
            -Value (Get-SlopAutostartValue -ExecutablePath $launcher) `
            -PropertyType String -Force | Out-Null
    }
    else { Remove-ItemProperty -Path $runKey -Name 'Sloppy' -ErrorAction SilentlyContinue }
}

$script:SlopConfigResult = Read-SlopConfig
$script:SlopDebugLogging = [bool]$script:SlopConfigResult.Config.debugLogging
if ($script:SlopConfigResult.Ok -and -not $script:SlopConfigResult.Exists) {
    $onboarded = Show-SlopOnboarding -Config $script:SlopConfigResult.Config
    if ($null -eq $onboarded) {
        # A dismissed first run still gets a usable default persona.
        $onboarded = New-SlopFallbackOnboardingResult -Config $script:SlopConfigResult.Config
    }
    $saved = Save-SlopOnboardingResult -Result $onboarded
    Sync-SlopAutostart -Enabled ([bool]$saved.autostart)
    $script:SlopConfigResult.Config = $saved
}
elseif (-not $script:SlopConfigResult.Ok) {
    Add-SlopThoughtBubble -Text "Settings need attention: $($script:SlopConfigResult.Reason). Onboarding will open."
    $onboarded = Show-SlopOnboarding -Config $script:SlopConfigResult.Config
    if ($onboarded) {
        $saved = Save-SlopOnboardingResult -Result $onboarded
        Sync-SlopAutostart -Enabled ([bool]$saved.autostart)
        $script:SlopConfigResult = @{ Ok = $true; Exists = $true; Config = $saved; Reason = $null }
    }
}
Set-SlopMicUiState -State idle
$script:LocalModelProcess = $null
$script:OpenCodeBaseUrl = Get-SlopEffectiveOpenCodeBaseUrl -Config $script:SlopConfigResult.Config
Update-SlopIdentityFromConfig
Sync-SlopRuntimeIdentity
# Tier 2 talks through `sloppy`; a stale configured id is corrected before
# the first request and reported in one line.
$null = Sync-SlopAgentId

# Show the configured route from the very first frame, not just after a send.
Update-SlopRouteBadgeFromConfig

$script:SenseEnabled = Get-SlopSenseEnabled
$script:SenseAccumulator = 0.0
$script:CompanionAccumulator = 0.0
$script:CompanionState = New-SlopCompanionState -Now ([DateTime]::Now)
$script:CompanionSettings = @{
    QuietStart   = [int](Get-SlopSenseSetting -Name 'QuietStart' -Default 23)
    QuietEnd     = [int](Get-SlopSenseSetting -Name 'QuietEnd' -Default 7)
    WaterMinutes = [int](Get-SlopSenseSetting -Name 'WaterMinutes' -Default 60)
    BreakMinutes = [int](Get-SlopSenseSetting -Name 'BreakMinutes' -Default 90)
}
$script:MotionIntervalMs = 33
$script:LastWindowLeft = $window.Left
$script:LastWindowTop = $window.Top
$script:MotionTimer = [System.Windows.Threading.DispatcherTimer]::new()
$script:MotionTimer.Interval = [TimeSpan]::FromMilliseconds($script:MotionIntervalMs)
$script:MotionTimer.Add_Tick({
    # cadence: full rate during transitions and active motion, slower at rest.
    $left = $window.Left
    $top = $window.Top
    $moving = ($left -ne $script:LastWindowLeft) -or ($top -ne $script:LastWindowTop)
    $script:LastWindowLeft = $left
    $script:LastWindowTop = $top
    $wantMs = Get-SlopMotionIntervalMs -State $script:Motion -WindowMoving:$moving -Large:($script:ChatMode -eq 'Full')
    if ($wantMs -ne $script:MotionIntervalMs) {
        $script:MotionIntervalMs = $wantMs
        $script:MotionTimer.Interval = [TimeSpan]::FromMilliseconds($wantMs)
    }
    $now = [DateTime]::UtcNow
    $dt = ($now - $script:LastMotionTick).TotalSeconds
    $script:LastMotionTick = $now
    if ($dt -gt 0.25) { $dt = 0.25 }
    $script:MotionAccumulator += $dt
    $step = 1.0 / 120.0
    while ($script:MotionAccumulator -ge $step) {
        Update-SlopMotionState -State $script:Motion -Dt $step -ReducedMotion:$script:ReducedMotion
        foreach ($child in $ChatStack.Children) {
            $tag = $child.Tag
            if ($tag -is [hashtable] -and $tag.ContainsKey('SlopEntrance')) {
                $tag.SlopEntrance.Step($step)
                $tag.SlopLift.Step($step)
            }
        }
        if ($script:StreamTextSpring) { $script:StreamTextSpring.Step($step) }
        $script:MotionAccumulator -= $step
    }
    Apply-SlopMotion -Dt $dt
    # idle wander: nudge horizontally, but never off the visible work area
    if ($script:Motion.Phase -eq 'wander' -and -not $script:ChatWindow) {
        $nextLeft = $window.Left + ($script:Motion.WanderDx / 4.0) * $dt
        $window.Left = (Get-SlopPetPlacementLimit -Left $nextLeft -Top $window.Top).Left
    }
    # System Sense: one cached evaluation per minute when opted in.
    if ($script:SenseEnabled) {
        $script:SenseAccumulator += $dt
        if ($script:SenseAccumulator -ge 60.0) {
            $script:SenseAccumulator = 0.0
            foreach ($alert in @(Invoke-SlopSenseScan)) {
                if ([string]::IsNullOrWhiteSpace($alert)) { continue }
                Add-SlopThoughtBubble -Text $alert
                $script:SenseAlertUntil = [DateTime]::UtcNow.AddMinutes(5)
                $senseKind = Get-SlopTopPressureKind -Kinds $script:SlopSenseFreshKinds
                if (-not $senseKind) { $senseKind = $script:SlopSenseLastKind }
                $senseFace = Get-SlopSenseFacePattern -Kind $senseKind
                if ($senseFace) {
                    $script:FaceOverridePattern = $senseFace
                    $script:FaceOverrideUntil = [DateTime]::UtcNow.AddSeconds(6.0)
                    $script:FaceOverrideSpeed = 0.6
                }
                $script:IdleSeconds = 0.0
            }
        }
    } else {
        $script:SenseAccumulator = 0.0
    }
    # Companion: one warm check every 30 s while enabled and not mid-reply.
    if ($script:CompanionEnabled) {
        if (-not $script:IsStreaming) {
            $script:CompanionAccumulator += $dt
            if ($script:CompanionAccumulator -ge 30.0) {
                $script:CompanionAccumulator = 0.0
                $nudge = Get-SlopCompanionNudge -State $script:CompanionState -Now ([DateTime]::Now) `
                    -IdleMinutes (Get-SlopIdleMinutes) -Settings $script:CompanionSettings
                if (-not [string]::IsNullOrWhiteSpace($nudge)) {
                    Add-SlopThoughtBubble -Text $nudge
                    $script:IdleSeconds = 0.0
                }
            }
        }
    } else {
        $script:CompanionAccumulator = 0.0
    }
    # Ambient meaning: OS pressure, connectivity, scheduled activity and (once
    # OS detection exists) privacy channels. One winner, ranked by the catalog.
    $senseFresh = ([DateTime]::UtcNow -lt $script:SenseAlertUntil)
    $dueReminders = @()
    try { $dueReminders = @(Get-SlopDueReminders -Reminders $script:SlopReminders) } catch { }
    $script:AmbientHint = Get-SlopAmbientHint -SenseKind $(if ($senseFresh) { $script:SlopSenseLastKind } else { '' }) -ReminderActive ($dueReminders.Count -gt 0) -Offline $script:Offline -PrivacyChannel $script:PrivacyChannel
    $script:PressureLevel = if ($script:AmbientHint -eq 'pressure') { Get-SlopPressureLevel -SenseKind (Get-SlopTopPressureKind -Kinds $script:SlopSenseFreshKinds) } else { 0.0 }
    # fade/remove old thought bubbles
    $now = [DateTime]::UtcNow
    foreach ($child in @($Stage.Children)) {
        if ($child -is [System.Windows.Controls.Border] -and $child.Tag -is [hashtable] -and $child.Tag.ContainsKey('Born')) {
            $age = ($now - $child.Tag.Born).TotalSeconds
            if ($age -ge 6.0) { $Stage.Children.Remove($child) | Out-Null }
            elseif ($age -lt 0.5) { $child.Opacity = $age / 0.5 }
            elseif ($age -gt 5.0) { $child.Opacity = (6.0 - $age) / 1.0 }
            else { $child.Opacity = 1.0 }
        }
    }
    Update-SlopFaceRegion
    $sig = Get-SlopSignal -State $script:Motion
    $nowTs = [DateTime]::UtcNow
    # Idle clock: a settled, untricked, override-free field advances the
    # pattern sequence on wall time, so each pattern holds its full 10 s even
    # while an ambient idle action plays. Only a non-idle signal, an override
    # or a trick restarts it.
    $idleMood = ($sig.Kind -in @('idle','chat-open')) -and ($nowTs -ge $script:FaceOverrideUntil) -and (-not $script:Motion.Trick) -and (-not $script:Motion.Feel)
    if ($idleMood) { $script:IdleSeconds += $dt } else { $script:IdleSeconds = 0.0 }
    $script:StateSeconds += $dt
    $overrideActive = ($nowTs -lt $script:FaceOverrideUntil) -and ($sig.Kind -notin @('error','critical','approval'))
    $state = Resolve-SlopState -Signal $sig -ActiveTrick $(if ($script:Motion.Trick) { "trick:$($script:Motion.Trick)" } else { '' }) -AmbientHint $script:AmbientHint
    # Each state owns its clock: entering a state restarts its fill, its orb
    # slices and the one-shot attention fill instead of inheriting uptime.
    if ($state.Id -ne $script:StateId) { $script:StateId = $state.Id; $script:StateSeconds = 0.0 }
    # The ball is one solid neon colour whenever anything is happening - a
    # signal, a trick, a feel or an attention state - and the matte identity
    # base only when nothing is. The state hue is the colour of a performance.
    $ballActive = ($sig.Color -ne 'idle') -or [bool]$script:Motion.Trick -or [bool]$script:Motion.Feel -or ($state.Lane -eq 'attention')
    $ballHex = if ($sig.Color -ne 'idle') { [string]$SlopColors[$sig.Color] } else { Get-SlopStateHueColor -Hue ([string](Get-SlopDesignToken -Name "hue.$($state.Hue)")) -Variant $state.HueVariant }
    Update-SlopBallColour -Hex $ballHex -Active $ballActive
    $statePattern = Get-SlopStateOrbPattern -State $state -Seconds $script:StateSeconds
    $pattern = $statePattern
    if ($null -eq $pattern) { $pattern = Get-SlopIdleFacePattern -Seconds $script:IdleSeconds }
    $blendCap = 0.0
    if ($null -ne $statePattern -and @($state.Orbs).Count -gt 1) {
        # A sliced orb list swaps every SlopStateOrbSliceSeconds, so the blend
        # must settle inside the slice instead of restarting half-way through.
        $blendCap = $script:SlopStateOrbSliceSeconds * 0.6
    }
    Update-SlopStateOverlay -State $state -Seconds $script:StateSeconds -Level $script:PressureLevel -ReducedMotion $script:ReducedMotion
    # A user-invoked trick or feel owns the orb story unless the agent is in an
    # error/approval state that must stay visible.
    if (($script:Motion.Trick -or $script:Motion.Feel) -and $sig.Kind -notin @('error','critical','approval')) {
        $pattern = $script:Motion.FaceExpression
        $blendCap = 0.0
    }
    if ($overrideActive) { $pattern = $script:FaceOverridePattern; $blendCap = 0.0 }
    $speed = if ($overrideActive) { $script:FaceOverrideSpeed } else {
        if ($script:Motion.Trick) { [double]$script:Motion.FaceSpeed }
        elseif ($script:Motion.Feel) { Get-SlopFacePatternSpeed -Pattern $pattern }
        elseif ($pattern -eq 'burst') { 0.3 + 1.7 * $script:Motion.MoodPulse.Value }
        elseif ($sig.Kind -eq 'approval') { 0.6 }
        elseif ($sig.Kind -eq 'stalled') { 0.4 }
        elseif ($sig.Kind -eq 'thinking') { 0.6 }
        elseif ($sig.Kind -eq 'working') { 1.0 }
        elseif ($sig.Kind -eq 'tool') { 1.2 }
        else { Get-SlopFacePatternSpeed -Pattern $pattern }
    }
    $frozen = $false
    if ($script:ReducedMotion) { $frozen = $true; $speed = 0.0 }
    Update-SlopFaceLayer -Target $script:FaceLayer -Time ([DateTime]::UtcNow.Ticks / 1e7) -Speed $speed -Width $script:FaceRegion.Width -Height $script:FaceRegion.Height -Frozen:$frozen -Pattern $pattern -Inset ([double](Get-SlopDesignToken -Name 'face.inset.compact')) -MaxBlendSeconds $blendCap
})
$script:MotionTimer.Start()
# Friendly greeting on startup.
if ($script:Motion -and -not $script:ReducedMotion) {
    Invoke-SlopTrick -State $script:Motion -Trick 'wave'
}

$window.Add_Closed({
    if ($script:ChatWindow) { $script:ChatWindow.Close() }
    if ($script:Timer) { $script:Timer.Stop() }
    if ($script:MotionTimer) { $script:MotionTimer.Stop() }
    if ($script:Cts) { $script:Cts.Cancel() }
    Reject-SlopPendingApprovals -Generation $script:RequestState.Generation
    try { $closeAuth = New-SlopOpenCodeAuthHeader } catch { $closeAuth = $null }
    if ($script:OpenCodeSessionId -and $closeAuth) {
        $session = [uri]::EscapeDataString($script:OpenCodeSessionId)
        $url = "$($script:OpenCodeBaseUrl)/api/session/$session"
        $job = Start-ThreadJob -ScriptBlock {
            param($Url, $Auth)
            try {
                $client = New-Object System.Net.Http.HttpClient
                $req = [Net.Http.HttpRequestMessage]::new('DELETE', $Url)
                foreach ($h in $Auth.GetEnumerator()) { $req.Headers.TryAddWithoutValidation($h.Key, $h.Value) | Out-Null }
                $client.SendAsync($req).GetAwaiter().GetResult() | Out-Null
            } catch { } finally { if ($client) { $client.Dispose() } }
        } -ArgumentList $url, $closeAuth
        # Shutdown follows immediately, so give the delete a bounded chance to
        # finish instead of racing process exit and leaving the session on disk.
        try { $job | Wait-Job -Timeout 3 | Out-Null } catch { }
        $script:OpenCodeSideJobs.Add($job)
    }
    Remove-SlopCompletedSideJobs
    $script:OpenCodeSessionId = $null
    if ($script:LocalModelProcess) {
        # Stop only the brain this app started or adopted on its own loopback
        # port. Revalidate it at shutdown so a reused PID can never be killed,
        # and leave the shared OpenCode service untouched.
        try {
            $shutdownPaths = Get-SlopRuntimePaths `
                -InstallRoot (Split-Path $PSScriptRoot -Parent) `
                -ModelFile ([string]$script:SlopConfigResult.Config.localModelFile)
            if (Test-SlopOwnedModelProcess -Paths $shutdownPaths -Process $script:LocalModelProcess) {
                Stop-SlopLocalModel -Process $script:LocalModelProcess
            }
        } catch { }
        $script:LocalModelProcess = $null
    }
    [System.Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvokeShutdown([System.Windows.Threading.DispatcherPriority]::Normal)
})

# Full mode hides the pet while the chat window stays open. A modal ShowDialog
# returns on Hide(), which would end this script and kill the whole app. Run
# the dispatcher explicitly; only a real close or shutdown ends the loop.
$window.Show()
[System.Windows.Threading.Dispatcher]::Run()
