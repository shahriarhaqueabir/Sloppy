# src/Slop.ChatWindow.ps1 -- geometry, interaction state and XAML for the
# separate transparent chat window. Dot-sourcing this file constructs no WPF
# objects; callers parse the XAML when they actually open the window.
$ErrorActionPreference = 'Stop'

# Pure pane geometry is owned by Slop.PaneMovement.ps1. Dot-source it here so
# the chat window module resolves Full preset, pin-aware placement, tolerant
# clamp and drag-grip contracts when it is loaded on its own.
$paneMovementModule = Join-Path $PSScriptRoot 'Slop.PaneMovement.ps1'
if (Test-Path -LiteralPath $paneMovementModule) { . $paneMovementModule }

function Get-SlopChatDragGripGeometry {
    param([int]$Width = 760, [int]$Height = 540)
    # The grip occupies the top strip of the chat chrome; the pure helper owns
    # the size contract so shell handlers cannot invent a second geometry.
    return Get-SlopChatDragGripRect -Width $Width -Height $Height
}

function Test-SlopChatPaneClampNeeded {
    param([double]$Value, [double]$Minimum, [double]$Maximum, [int]$Tolerance = 4)
    return Test-SlopPaneClampNeeded -Value ([int][Math]::Round($Value)) `
        -Minimum ([int][Math]::Round($Minimum)) -Maximum ([int][Math]::Round($Maximum)) `
        -Tolerance $Tolerance
}

function Get-SlopWorkAreaClampedRect {
    param(
        [Parameter(Mandatory)][double]$Left,
        [Parameter(Mandatory)][double]$Top,
        [Parameter(Mandatory)][double]$Width,
        [Parameter(Mandatory)][double]$Height,
        [Parameter(Mandatory)]$WorkArea
    )
    $waX = [double]$WorkArea.X
    $waY = [double]$WorkArea.Y
    $waW = [double]$WorkArea.Width
    $waH = [double]$WorkArea.Height
    $w = [Math]::Min([Math]::Max(1.0, $Width), $waW)
    $h = [Math]::Min([Math]::Max(1.0, $Height), $waH)
    $x = [Math]::Max($waX, [Math]::Min($Left, $waX + $waW - $w))
    $y = [Math]::Max($waY, [Math]::Min($Top, $waY + $waH - $h))
    return @{ Left = $x; Top = $y; Width = $w; Height = $h }
}

function Get-SlopChatWindowRect {
    param(
        [Parameter(Mandatory)][double]$PetLeft,
        [Parameter(Mandatory)][double]$PetTop,
        [Parameter(Mandatory)][double]$PetWidth,
        [Parameter(Mandatory)][double]$PetHeight,
        [Parameter(Mandatory)]$WorkArea,
        [ValidateSet('Extended','Full')][string]$Mode = 'Extended',
        [double]$ExtendedWidth = 760.0,
        [double]$ExtendedHeight = 540.0
    )
    if ($Mode -eq 'Full') {
        # A large inset preset, never a work-area-filling pseudo-maximize.
        $full = Get-SlopFullPaneRect -WorkArea @{
            X = [int]$WorkArea.X; Y = [int]$WorkArea.Y
            Width = [int]$WorkArea.Width; Height = [int]$WorkArea.Height
        }
        return Get-SlopWorkAreaClampedRect -Left ([double]$full.Left) -Top ([double]$full.Top) `
            -Width ([double]$full.Width) -Height ([double]$full.Height) -WorkArea $WorkArea
    }
    $left = $PetLeft + $PetWidth + 24.0
    $top = $PetTop + ($PetHeight - $ExtendedHeight) / 2.0
    return Get-SlopWorkAreaClampedRect -Left $left -Top $top `
        -Width $ExtendedWidth -Height $ExtendedHeight -WorkArea $WorkArea
}

function Get-SlopPetInteractionState {
    param([bool]$ChatOpen)
    if ($ChatOpen) { return @{ IsHitTestVisible = $false; Topmost = $false; Cursor = 'Arrow' } }
    return @{ IsHitTestVisible = $true; Topmost = $true; Cursor = 'Hand' }
}

function Get-SlopChatSurfaceAlpha {
    # Optional extra transparency on top of the readable near-opaque fill.
    # Floor at 0x8C (140/255): below that, text contrast collapses over a
    # bright wallpaper. 0 returns the shipped 0xF2 exactly.
    param([double]$Transparency = 0.0)
    $t = [Math]::Min(0.45, [Math]::Max(0.0, $Transparency))
    $floor = 0x8C
    return [int][Math]::Max($floor, [Math]::Round(0xF2 * (1.0 - $t)))
}

function Set-SlopChatSurfaceTransparency {
    # Applied after the XAML is parsed, so the declared XAML keeps the readable
    # defaults and the contract tests keep seeing them. 0 restores the default.
    param([Parameter(Mandatory)]$Target, [double]$Transparency = 0.0)
    $alpha = Get-SlopChatSurfaceAlpha -Transparency $Transparency
    foreach ($name in @('ChatBackplate', 'ChatChrome', 'ChatInputChrome')) {
        $element = $Target.FindName($name)
        if ($null -eq $element) { continue }
        $brush = $element.Background
        if ($brush -isnot [System.Windows.Media.SolidColorBrush]) { continue }
        $element.Background = [System.Windows.Media.SolidColorBrush]::new(
            [System.Windows.Media.Color]::FromArgb($alpha, $brush.Color.R, $brush.Color.G, $brush.Color.B))
    }
}

function Get-SlopChatWindowXaml {
    # The window stays transparent. Readability comes from the dark panel fills
    # inside it, never from a system backdrop such as Mica or Acrylic.
    return @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Sloppy chat" MinWidth="468" MinHeight="330" Width="760" Height="540"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="False" ResizeMode="CanResize" ShowInTaskbar="True"
        WindowStartupLocation="Manual" UseLayoutRounding="True">
  <Window.Resources>
    <Style x:Key="SlopInput" TargetType="TextBox">
      <!-- Explicit colours so a light Foreground inherited from a parent
           (expander headers, deck chrome) can never land on a default white box. -->
      <Setter Property="Background" Value="#1E293B"/>
      <Setter Property="Foreground" Value="#EAEAEA"/>
      <Setter Property="BorderBrush" Value="#44FFFFFF"/>
      <Setter Property="CaretBrush" Value="#EAEAEA"/>
      <Setter Property="SelectionBrush" Value="#4F46E5"/>
      <Setter Property="Padding" Value="6,3"/>
    </Style>
    <Style x:Key="SlopChatComboBoxItem" TargetType="ComboBoxItem">
      <Setter Property="Background" Value="#1E293B"/>
      <Setter Property="Foreground" Value="#EAEAEA"/>
      <Setter Property="BorderBrush" Value="#44FFFFFF"/>
    </Style>
    <Style x:Key="SlopChatComboBox" TargetType="ComboBox">
      <Setter Property="Background" Value="#1E293B"/>
      <Setter Property="Foreground" Value="#EAEAEA"/>
      <Setter Property="BorderBrush" Value="#44FFFFFF"/>
      <Setter Property="ItemContainerStyle" Value="{StaticResource SlopChatComboBoxItem}"/>
    </Style>
    <!-- Rounded bento dropdown. Non-editable combos only: an editable combo
         needs a PART_EditableTextBox part this deliberately minimal template
         does not carry, so BrainModelBox keeps the stock template. -->
    <Style x:Key="SlopRoundComboBox" TargetType="ComboBox">
      <Setter Property="Background" Value="#1E293B"/>
      <Setter Property="Foreground" Value="#EAEAEA"/>
      <Setter Property="BorderBrush" Value="#44FFFFFF"/>
      <Setter Property="ItemContainerStyle" Value="{StaticResource SlopChatComboBoxItem}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBox">
            <Grid>
              <ToggleButton x:Name="ToggleButton" Focusable="False" ClickMode="Press"
                            IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
                <ToggleButton.Template>
                  <ControlTemplate TargetType="ToggleButton">
                    <Border x:Name="Bd" CornerRadius="8"
                            Background="{Binding Background, RelativeSource={RelativeSource AncestorType=ComboBox}}"
                            BorderBrush="{Binding BorderBrush, RelativeSource={RelativeSource AncestorType=ComboBox}}"
                            BorderThickness="1">
                      <Grid>
                        <Grid.ColumnDefinitions>
                          <ColumnDefinition Width="*"/>
                          <ColumnDefinition Width="Auto"/>
                        </Grid.ColumnDefinitions>
                        <ContentPresenter Grid.Column="0" Margin="8,0,0,0" VerticalAlignment="Center"
                                          Content="{Binding SelectionBoxItem, RelativeSource={RelativeSource AncestorType=ComboBox}}"
                                          ContentTemplate="{Binding SelectionBoxItemTemplate, RelativeSource={RelativeSource AncestorType=ComboBox}}"
                                          ContentStringFormat="{Binding SelectionBoxItemStringFormat, RelativeSource={RelativeSource AncestorType=ComboBox}}"/>
                        <Path Grid.Column="1" Data="M 0 0 L 4 4 L 8 0" Stroke="#B8B8C0" StrokeThickness="1.5"
                              Margin="8,0,8,0" VerticalAlignment="Center"/>
                      </Grid>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True">
                        <Setter TargetName="Bd" Property="BorderBrush" Value="#77FFFFFF"/>
                      </Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </ToggleButton.Template>
              </ToggleButton>
              <Popup x:Name="PART_Popup" Placement="Bottom" IsOpen="{TemplateBinding IsDropDownOpen}"
                     AllowsTransparency="True" Focusable="False" PopupAnimation="Fade">
                <Border CornerRadius="8" Background="#1E293B" BorderBrush="#55FFFFFF" BorderThickness="1"
                        Margin="0,4,0,0" MinWidth="{TemplateBinding ActualWidth}"
                        MaxHeight="{TemplateBinding MaxDropDownHeight}">
                  <ScrollViewer>
                    <ItemsPresenter/>
                  </ScrollViewer>
                </Border>
              </Popup>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="SlopButton" TargetType="Button">
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="BorderBrush" Value="Transparent"/>
      <Style.Triggers>
        <Trigger Property="IsKeyboardFocused" Value="True">
          <Setter Property="BorderBrush" Value="#3B82F6"/>
        </Trigger>
        <Trigger Property="IsMouseOver" Value="True">
          <Setter Property="BorderBrush" Value="#77FFFFFF"/>
          <Setter Property="Opacity" Value="0.92"/>
        </Trigger>
        <Trigger Property="IsPressed" Value="True">
          <Setter Property="BorderBrush" Value="#DDFFFFFF"/>
          <Setter Property="Opacity" Value="0.72"/>
        </Trigger>
      </Style.Triggers>
    </Style>
    <!-- Bento toolbar tile: rounded segments instead of square buttons. -->
    <Style x:Key="SlopToolbarTile" TargetType="Button">
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Tile" CornerRadius="8" Background="{TemplateBinding Background}"
                    BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Tile" Property="BorderBrush" Value="#99FFFFFF"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="Tile" Property="Opacity" Value="0.72"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <!-- Bento card: the deck's grouping tile for sections, fields and actions. -->
    <Style x:Key="SlopBentoCard" TargetType="Border">
      <Setter Property="CornerRadius" Value="10"/>
      <Setter Property="Background" Value="#F2263348"/>
      <Setter Property="BorderBrush" Value="#44FFFFFF"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="8"/>
      <Setter Property="Margin" Value="0,0,0,6"/>
    </Style>
    <Style x:Key="SlopBentoHeading" TargetType="TextBlock">
      <Setter Property="FontSize" Value="11"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Foreground" Value="#A5B4FC"/>
      <Setter Property="Margin" Value="0,0,0,4"/>
    </Style>
    <Style x:Key="SlopBentoLabel" TargetType="TextBlock">
      <Setter Property="FontSize" Value="10"/>
      <Setter Property="Foreground" Value="#B8B8C0"/>
      <Setter Property="Margin" Value="0,0,0,2"/>
    </Style>
  </Window.Resources>
  <Grid x:Name="ChatRoot">
    <Grid.RowDefinitions>
      <RowDefinition Height="34"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="*"/>
      <RowDefinition Height="Auto"/>
    </Grid.RowDefinitions>
    <!-- Readability comes from a dark backplate inside the transparent window,
         never from a system material that would replace the WPF surface. -->
    <Border x:Name="ChatBackplate" Grid.RowSpan="4" Margin="4" CornerRadius="14"
            Background="#F212141C" BorderBrush="#8893A4BD" BorderThickness="2"
            SnapsToDevicePixels="True" IsHitTestVisible="False"/>
    <!-- Glass pass: a hairline inner highlight with a soft shadow adds depth
         without replacing the readable backplate. -->
    <Border x:Name="ChatGlassHighlight" Grid.RowSpan="4" Margin="6" CornerRadius="12"
            BorderBrush="#22FFFFFF" BorderThickness="1" IsHitTestVisible="False">
      <Border.Effect><DropShadowEffect Color="#000000" BlurRadius="16" ShadowDepth="0" Opacity="0.35"/></Border.Effect>
    </Border>
    <Border x:Name="ChatDragGrip" Grid.Row="0" Margin="0,0,150,0" Background="Transparent"
            Cursor="SizeAll" ToolTip="Drag chat pane" AutomationProperties.Name="Drag chat pane"
            Panel.ZIndex="2"/>
    <Border x:Name="ChatChrome" Grid.Row="0" Background="#F21E293B"
            BorderBrush="#44FFFFFF" BorderThickness="1" CornerRadius="14,14,0,0">
      <Grid>
        <TextBlock Text="Sloppy chat" Foreground="#EAEAEA" FontWeight="SemiBold"
                   FontSize="12" VerticalAlignment="Center" Margin="12,0,0,0"
                   IsHitTestVisible="False"/>
        <!-- Bento toolbar: each control is a rounded tile inside one grouped tray. -->
        <Border x:Name="ChatToolbarBento" HorizontalAlignment="Right" VerticalAlignment="Center"
                Margin="0,0,8,0" CornerRadius="8" Background="#1AFFFFFF" Padding="3">
          <StackPanel Orientation="Horizontal">
            <Button x:Name="ChatDeckButton" Style="{StaticResource SlopToolbarTile}" Width="22" Height="22" Content="☰"
                    ToolTip="Toggle control deck" Background="#F2263348" Foreground="#EAEAEA"
                    BorderBrush="#55FFFFFF" BorderThickness="1" Cursor="Hand" FontSize="11"
                    AutomationProperties.Name="Toggle control deck"/>
            <Border Width="1" Margin="4,2" Background="#22FFFFFF"/>
            <Button x:Name="ViewBallButton" Style="{StaticResource SlopToolbarTile}" Width="22" Height="22" Content="●"
                    ToolTip="Back to the ball" Background="#F2263348" Foreground="#EAEAEA"
                    BorderBrush="#55FFFFFF" BorderThickness="1" Cursor="Hand" FontSize="11"
                    AutomationProperties.Name="Show the ball"/>
            <Button x:Name="ViewChatButton" Style="{StaticResource SlopToolbarTile}" Width="22" Height="22" Content="–"
                    Margin="4,0,0,0" ToolTip="Expanded chat" Background="#F2263348" Foreground="#EAEAEA"
                    BorderBrush="#55FFFFFF" BorderThickness="1" Cursor="Hand" FontSize="11"
                    AutomationProperties.Name="Show expanded chat"/>
            <Button x:Name="ViewFullButton" Style="{StaticResource SlopToolbarTile}" Width="22" Height="22" Content="□"
                    Margin="4,0,0,0" ToolTip="Full screen" Background="#F2263348" Foreground="#EAEAEA"
                    BorderBrush="#55FFFFFF" BorderThickness="1" Cursor="Hand" FontSize="11"
                    AutomationProperties.Name="Show full screen chat"/>
            <Button x:Name="ExitButton" Style="{StaticResource SlopToolbarTile}" Width="22" Height="22" Content="X"
                    Margin="4,0,0,0" ToolTip="Exit Sloppy" Background="#F2263348" Foreground="#EAEAEA"
                    BorderBrush="#55FFFFFF" BorderThickness="1" Cursor="Hand" FontSize="11"
                    AutomationProperties.Name="Exit Sloppy"/>
          </StackPanel>
        </Border>
      </Grid>
    </Border>
    <Border x:Name="ChatDeckPanel" Grid.Row="1" Grid.RowSpan="3" Panel.ZIndex="3" Visibility="Visible" Margin="12,4,12,0" CornerRadius="10"
            Background="#F212141C" BorderBrush="#8893A4BD" BorderThickness="2"
            Padding="8" VerticalAlignment="Top" SnapsToDevicePixels="True">
      <Grid>
        <Grid.RowDefinitions>
          <RowDefinition Height="Auto"/>
          <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>
        <WrapPanel x:Name="DeckStrip" Grid.Row="0" Margin="0,0,0,6">
          <Button x:Name="DeckOverviewButton" Style="{StaticResource SlopToolbarTile}" Content="Overview" Tag="Overview" Width="76" Height="24"
                  Margin="0,0,4,4" FontSize="10" Background="#F2263348" Foreground="#EAEAEA"
                  BorderBrush="#55FFFFFF" BorderThickness="1" Cursor="Hand"
                  AutomationProperties.Name="Control deck overview"/>
          <Button x:Name="DeckSettingsButton" Style="{StaticResource SlopToolbarTile}" Content="Settings" Tag="Settings" Width="76" Height="24"
                  Margin="0,0,4,4" FontSize="10" Background="#F2263348" Foreground="#EAEAEA"
                  BorderBrush="#55FFFFFF" BorderThickness="1" Cursor="Hand"
                  AutomationProperties.Name="Control deck settings"/>
          <Button x:Name="DeckCustomizeButton" Style="{StaticResource SlopToolbarTile}" Content="Customize" Tag="Customize" Width="76" Height="24"
                  Margin="0,0,4,4" FontSize="10" Background="#F2263348" Foreground="#EAEAEA"
                  BorderBrush="#55FFFFFF" BorderThickness="1" Cursor="Hand"
                  AutomationProperties.Name="Control deck customize"/>
          <Button x:Name="DeckPrivacyButton" Style="{StaticResource SlopToolbarTile}" Content="Privacy" Tag="Privacy" Width="76" Height="24"
                  Margin="0,0,4,4" FontSize="10" Background="#F2263348" Foreground="#EAEAEA"
                  BorderBrush="#55FFFFFF" BorderThickness="1" Cursor="Hand"
                  AutomationProperties.Name="Control deck privacy"/>
          <Button x:Name="DeckToolsButton" Style="{StaticResource SlopToolbarTile}" Content="Tools &amp; Skills" Tag="Tools" Width="100" Height="24"
                  Margin="0,0,4,4" FontSize="10" Background="#F2263348" Foreground="#EAEAEA"
                  BorderBrush="#55FFFFFF" BorderThickness="1" Cursor="Hand"
                  AutomationProperties.Name="Control deck tools and skills"/>
          <Button x:Name="DeckExitButton" Style="{StaticResource SlopToolbarTile}" Content="Exit" Tag="Exit" Width="60" Height="24"
                  Margin="0,0,4,4" FontSize="10" Background="#F2263348" Foreground="#EAEAEA"
                  BorderBrush="#55FFFFFF" BorderThickness="1" Cursor="Hand"
                  AutomationProperties.Name="Control deck exit"/>
          <Button x:Name="DeckCollapseButton" Style="{StaticResource SlopToolbarTile}" Content="⌄" Width="24" Height="24"
                  ToolTip="Collapse or expand the deck body"
                  Background="#F2263348" Foreground="#EAEAEA" BorderBrush="#55FFFFFF"
                  BorderThickness="1" Cursor="Hand" FontSize="11"
                  AutomationProperties.Name="Collapse or expand the deck body"/>
        </WrapPanel>
        <Border x:Name="DeckBody" Grid.Row="1" CornerRadius="8"
                Background="#F212141C" BorderBrush="#44FFFFFF" BorderThickness="1" Padding="8">
          <Grid>
            <Grid.RowDefinitions>
              <RowDefinition Height="*"/>
              <RowDefinition Height="Auto"/>
            </Grid.RowDefinitions>
            <ScrollViewer Grid.Row="0" VerticalScrollBarVisibility="Auto">
            <StackPanel x:Name="DeckSectionsStack">
                <StackPanel x:Name="DeckOverviewSection">
                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock Text="Overview" Style="{StaticResource SlopBentoHeading}"/>
                      <TextBlock x:Name="DeckOverviewText" Text="Route, brain, session and signal state appear here."
                                 Foreground="#DADAE2" FontSize="11" TextWrapping="Wrap" Margin="0,0,0,6"
                                 IsHitTestVisible="False"/>
                      <TextBlock x:Name="DeckConversationLengthText" Text="Conversation length: 0 messages"
                                 Foreground="#93A4BD" FontSize="11" IsHitTestVisible="False"/>
                    </StackPanel>
                  </Border>
                </StackPanel>
                <StackPanel x:Name="DeckToolsSection" Visibility="Collapsed">
                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock Text="Tools &amp; Skills" Style="{StaticResource SlopBentoHeading}"/>
                      <CheckBox x:Name="WorkspaceFilesToggle" Content="Workspace files" Foreground="#DADAE2" FontSize="11" Margin="0,0,0,4"/>
                      <CheckBox x:Name="WebAccessToggle" Content="Web access" Foreground="#DADAE2" FontSize="11" Margin="0,0,0,2"/>
                      <TextBlock x:Name="WebAccessDisclosureText"
                                 Text="Can fetch web content; requests can reach beyond this PC."
                                 Foreground="#93A4BD" FontSize="10" TextWrapping="Wrap" Margin="18,0,0,6"
                                 IsHitTestVisible="False"/>
                      <CheckBox x:Name="ShellCommandsToggle" Content="Shell commands" Foreground="#DADAE2" FontSize="11" Margin="0,0,0,2"/>
                      <TextBlock x:Name="ShellCommandsDisclosureText"
                                 Text="Can run shell commands that may change files on this PC."
                                 Foreground="#93A4BD" FontSize="10" TextWrapping="Wrap" Margin="18,0,0,6"
                                 IsHitTestVisible="False"/>
                      <CheckBox x:Name="SkillsPluginsToggle" Content="Skills and plugins" Foreground="#DADAE2" FontSize="11" Margin="0,0,0,4"/>
                      <CheckBox x:Name="SubagentsTasksToggle" Content="Subagents and tasks" Foreground="#DADAE2" FontSize="11" Margin="0,0,0,4"/>
                      <CheckBox x:Name="ExternalFoldersToggle" Content="External folders" Foreground="#DADAE2" FontSize="11" Margin="0,0,0,4"/>
                      <CheckBox x:Name="SystemToolsToggle" Content="System info tools" Foreground="#DADAE2" FontSize="11"
                                ToolTip="Can read local system status: time, CPU, battery, ports, processes."/>
                    </StackPanel>
                  </Border>
                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock x:Name="DeckToolsStatusText" Text="" Foreground="#93A4BD" FontSize="10"
                                 TextWrapping="Wrap" Margin="0,0,0,4" IsHitTestVisible="False"/>
                      <TextBox x:Name="DeckToolsReadOnlyText" Visibility="Collapsed" IsReadOnly="True" IsReadOnlyCaretVisible="True"
                               AcceptsReturn="True" TextWrapping="Wrap" Height="150" FontSize="10"
                               Background="#F2263348" Foreground="#B8B8C0" BorderBrush="#44FFFFFF" Padding="6,4"/>
                    </StackPanel>
                  </Border>
                </StackPanel>
                <StackPanel x:Name="DeckExitSection" Visibility="Collapsed">
                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock Text="Exit" Style="{StaticResource SlopBentoHeading}"/>
                      <TextBlock Text="Say or type 'Sloppy, shutdown' to confirm before leaving."
                                 Foreground="#B8B8C0" FontSize="11" TextWrapping="Wrap" Margin="0,0,0,6"
                                 IsHitTestVisible="False"/>
                      <Button x:Name="DeckShutdownButton" Content="Sloppy, shutdown" Height="26"
                              FontSize="11" Background="#F24F46E5" Foreground="#FFFFFF"
                              BorderBrush="#55FFFFFF" BorderThickness="1" Cursor="Hand"
                              AutomationProperties.Name="Sloppy shutdown"/>
                    </StackPanel>
                  </Border>
                </StackPanel>
            <StackPanel x:Name="SettingsPanel" Visibility="Collapsed" Margin="12" Background="#1AFFFFFF">
              <ScrollViewer VerticalScrollBarVisibility="Auto" MaxHeight="560">
                <StackPanel Margin="0,0,4,0">
                  <TextBlock Text="Settings" FontSize="14" FontWeight="SemiBold" Foreground="#EAEAEA" Margin="6,6,6,10"/>
                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock Text="Model (deck)" Style="{StaticResource SlopBentoHeading}"/>
                      <TextBlock x:Name="DeckModelRouteText" Text="Route: unset" Foreground="#DADAE2"
                                 FontSize="10" TextWrapping="Wrap" Margin="0,0,0,4" IsHitTestVisible="False"/>
                      <TextBlock Text="Brain tier" Foreground="#B8B8C0" FontSize="10" Margin="0,0,0,2"/>
                      <ComboBox x:Name="DeckTierCombo" Style="{StaticResource SlopRoundComboBox}" Height="24" FontSize="11" Width="200"
                                HorizontalAlignment="Left" Margin="0,0,0,4"
                                ItemContainerStyle="{StaticResource SlopChatComboBoxItem}"/>
                      <TextBlock Text="Model" Foreground="#B8B8C0" FontSize="10" Margin="0,0,0,2"/>
                      <ComboBox x:Name="DeckModelCombo" Style="{StaticResource SlopRoundComboBox}" Height="24" FontSize="11" Width="220"
                                HorizontalAlignment="Left" Margin="0,0,0,4"
                                ItemContainerStyle="{StaticResource SlopChatComboBoxItem}"/>
                      <Button x:Name="DeckModelRefreshButton" Content="Refresh models" Width="120" Height="24"
                              FontSize="10" Background="#F2263348" Foreground="#EAEAEA"
                              BorderBrush="#55FFFFFF" BorderThickness="1" Cursor="Hand"
                              AutomationProperties.Name="Refresh model catalog" Margin="0,0,0,4"/>
                      <Button x:Name="DeckModelSaveButton" Content="Save model" Width="100" Height="24"
                              FontSize="10" Background="#F24F46E5" Foreground="#FFFFFF"
                              BorderBrush="#55FFFFFF" BorderThickness="1" Cursor="Hand"
                              AutomationProperties.Name="Save deck model settings"/>
                    </StackPanel>
                  </Border>
                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock Text="Data location" Style="{StaticResource SlopBentoHeading}"/>
                      <TextBlock Text="Config location (read-only)" Foreground="#B8B8C0" FontSize="10" Margin="0,0,0,2"/>
                      <TextBlock x:Name="DeckDataPathText" Text="unavailable" Foreground="#93A4BD"
                                 FontSize="10" TextWrapping="Wrap" IsHitTestVisible="False"/>
                    </StackPanel>
                  </Border>

                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock Text="Companion" Style="{StaticResource SlopBentoHeading}"/>
                      <TextBlock Text="Name, colour and personality are set in Customize." Foreground="#B8B8C0" FontSize="11"
                                 TextWrapping="Wrap"/>
                    </StackPanel>
                  </Border>

                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock Text="Brain" Style="{StaticResource SlopBentoHeading}"/>
                      <TextBlock Text="Effective route" Foreground="#B8B8C0" FontSize="11" Margin="0,0,0,2"/>
                      <TextBlock x:Name="SettingsRouteText" Foreground="#DADAE2" FontSize="11"
                                 TextWrapping="Wrap" Margin="0,0,0,4"/>
                      <TextBlock x:Name="BrainRouteText" Foreground="#DADAE2" FontSize="11" TextWrapping="Wrap" Margin="0,0,0,2"/>
                      <TextBlock x:Name="BrainEffectiveText" Foreground="#93A4BD" FontSize="11" TextWrapping="Wrap" Margin="0,0,0,6"/>
                      <TextBlock Text="Brain tier" Foreground="#B8B8C0" FontSize="10" Margin="0,0,0,2"/>
                      <ComboBox x:Name="BrainTypeCombo" Style="{StaticResource SlopRoundComboBox}" Height="26" FontSize="11" Width="180" HorizontalAlignment="Left" Margin="0,0,0,6"/>
                      <Expander Header="Advanced" Foreground="#B8B8C0" FontSize="11" IsExpanded="False" Margin="0,0,0,4">
                        <StackPanel Margin="8,4,0,0">
                          <TextBlock Text="Raw values for people who need them." Foreground="#93A4BD" FontSize="11"
                                     TextWrapping="Wrap" Margin="0,0,0,6"/>
                          <TextBlock Text="Model (synced to model/modelName)" Foreground="#B8B8C0" FontSize="11" Margin="0,0,0,2"/>
                          <TextBox x:Name="SettingsModelBox" Style="{StaticResource SlopInput}" Height="28" FontSize="11" IsReadOnly="True"
                                   Margin="0,0,0,8" Padding="6,4"/>
                          <TextBlock Text="OpenCode base URL" Foreground="#B8B8C0" FontSize="11" Margin="0,0,0,2"/>
                          <TextBox x:Name="SettingsBaseUrlBox" Style="{StaticResource SlopInput}" Height="28" FontSize="11" IsReadOnly="True"
                                   Margin="0,0,0,8" Padding="6,4"/>
                          <TextBlock Text="OpenCode agent id" Foreground="#B8B8C0" FontSize="11" Margin="0,0,0,2"/>
                          <TextBox x:Name="SettingsAgentIdBox" Style="{StaticResource SlopInput}" Height="28" FontSize="11" IsReadOnly="True"
                                   Margin="0,0,0,8" Padding="6,4"/>
                        </StackPanel>
                      </Expander>
                      <Expander Header="Advanced (brain)" Foreground="#B8B8C0" FontSize="11" IsExpanded="False" Margin="0,0,0,4">
                        <StackPanel Margin="8,4,0,0">
                          <TextBlock Text="Provider" Foreground="#B8B8C0" FontSize="11" Margin="0,0,0,2"/>
                          <TextBox x:Name="BrainProviderBox" Style="{StaticResource SlopInput}" Height="26" FontSize="11" Margin="0,0,0,8" Padding="6,3"/>
                          <TextBlock Text="Endpoint URL (custom, loopback only)" Foreground="#B8B8C0" FontSize="11" Margin="0,0,0,2"/>
                          <TextBox x:Name="BrainEndpointBox" Style="{StaticResource SlopInput}" Height="26" FontSize="11" Margin="0,0,0,8" Padding="6,3"/>
                          <TextBlock Text="Model" Foreground="#B8B8C0" FontSize="11" Margin="0,0,0,2"/>
                          <ComboBox x:Name="BrainModelBox" Style="{StaticResource SlopChatComboBox}" Height="26" FontSize="11" IsEditable="True" Margin="0,0,0,8" Padding="6,3" Width="220" HorizontalAlignment="Left"/>
                          <TextBlock Text="Agent id" Foreground="#B8B8C0" FontSize="11" Margin="0,0,0,2"/>
                          <TextBox x:Name="BrainAgentIdBox" Style="{StaticResource SlopInput}" Height="26" FontSize="11" Margin="0,0,0,8" Padding="6,3"/>
                          <TextBlock Text="Capability profile" Foreground="#B8B8C0" FontSize="11" Margin="0,0,0,2"/>
                          <ComboBox x:Name="BrainProfileCombo" Style="{StaticResource SlopRoundComboBox}" Height="26" FontSize="11" Width="180" HorizontalAlignment="Left"/>
                        </StackPanel>
                      </Expander>
                      <Button x:Name="BrainSaveButton" Content="Save" HorizontalAlignment="Left"
                              Style="{StaticResource SlopButton}" FontSize="11" Margin="0,0,0,6"
                              Background="#4F46E5" Foreground="White" Padding="10,4"/>
                      <TextBlock x:Name="BrainStatusText" Text="" Foreground="#93A4BD" FontSize="10"
                                 TextWrapping="Wrap"/>
                    </StackPanel>
                  </Border>

                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock Text="Voice" Style="{StaticResource SlopBentoHeading}"/>
                      <CheckBox x:Name="VoiceEnabledCheck" Content="Voice input (local transcription, off by default)"
                            Foreground="#B8B8C0" FontSize="11" Margin="6,0,6,6"/>
                      <CheckBox x:Name="SpeakRepliesCheck" Content="Speak replies aloud (local voice, off by default)"
                            Foreground="#B8B8C0" FontSize="11" Margin="6,0,6,6"/>
                      <TextBlock Text="Speech voice" Foreground="#B8B8C0" FontSize="11" Margin="6,0,6,2"/>
                      <ComboBox x:Name="SpeechVoiceCombo" Style="{StaticResource SlopRoundComboBox}" Height="26" FontSize="11" Margin="6,0,6,6" Width="180"
                                HorizontalAlignment="Left"/>
                      <TextBlock Text="Speech speed (-10 to 10)" Foreground="#B8B8C0" FontSize="11" Margin="6,0,6,2"/>
                      <TextBox x:Name="SpeechRateBox" Style="{StaticResource SlopInput}" Height="26" FontSize="11" Width="80" Margin="6,0,6,6"
                               HorizontalAlignment="Left" Padding="6,3" VerticalContentAlignment="Center"/>
                  <TextBlock Text="Language" Foreground="#B8B8C0" FontSize="11" Margin="6,0,6,2"/>
                  <ComboBox x:Name="VoiceLanguageCombo" Style="{StaticResource SlopRoundComboBox}" Height="26" FontSize="11" Margin="6,0,6,6" Width="140"
                            HorizontalAlignment="Left"/>
                  <TextBlock Text="Max seconds" Foreground="#B8B8C0" FontSize="11" Margin="6,0,6,2"/>
                  <TextBox x:Name="VoiceMaxSecondsBox" Style="{StaticResource SlopInput}" Height="26" FontSize="11" Width="80" Margin="6,0,6,6"
                           HorizontalAlignment="Left" Padding="6,3" VerticalContentAlignment="Center"/>
                  <Button x:Name="VoiceRepairButton" Content="Repair voice" HorizontalAlignment="Left"
                          Style="{StaticResource SlopButton}" FontSize="11" Margin="6,0,6,6"
                          Background="#22FFFFFF" Foreground="#EAEAEA" Padding="10,4"/>
                  <TextBlock x:Name="VoiceReadyText" Text="Whisper readiness: unknown" Foreground="#93A4BD"
                             FontSize="11" TextWrapping="Wrap" Margin="0,0,0,4"/>
                    </StackPanel>
                  </Border>

                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <Button x:Name="SettingsSaveButton" Content="Save" HorizontalAlignment="Left"
                              Style="{StaticResource SlopButton}" FontSize="11" Margin="0,0,0,6"
                              Background="#4F46E5" Foreground="White" Padding="10,4"/>
                      <TextBlock x:Name="SettingsStatusText" Text="" Foreground="#93A4BD" FontSize="11"
                                 TextWrapping="Wrap" Margin="0"/>
                    </StackPanel>
                  </Border>

                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock Text="Chat appearance" Style="{StaticResource SlopBentoHeading}"/>
                      <TextBlock Text="Extra transparency for the chat surfaces. 0 keeps the readable default."
                                 Foreground="#93A4BD" FontSize="10" TextWrapping="Wrap" Margin="0,0,0,4"/>
                      <Grid>
                        <Grid.ColumnDefinitions>
                          <ColumnDefinition Width="*"/>
                          <ColumnDefinition Width="Auto"/>
                        </Grid.ColumnDefinitions>
                        <Slider x:Name="ChatTransparencySlider" Grid.Column="0" Minimum="0" Maximum="0.45"
                                TickFrequency="0.05" IsSnapToTickEnabled="True" VerticalAlignment="Center"/>
                        <TextBlock x:Name="ChatTransparencyValueText" Grid.Column="1" Text="0%" Foreground="#DADAE2"
                                   FontSize="10" Width="34" TextAlignment="Right" VerticalAlignment="Center"/>
                      </Grid>
                      <Button x:Name="ChatTransparencySaveButton" Content="Save appearance" HorizontalAlignment="Left"
                              Style="{StaticResource SlopButton}" FontSize="11" Margin="0,6,0,0"
                              Background="#F2263348" Foreground="#EAEAEA" Padding="10,4"/>
                    </StackPanel>
                  </Border>

                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock Text="Startup behaviour" Style="{StaticResource SlopBentoHeading}"/>
                      <Button x:Name="AutostartButton" Content="Autostart: Off" HorizontalAlignment="Left"
                              Style="{StaticResource SlopButton}" FontSize="11" Margin="0,0,0,8"/>
                      <TextBlock Text="Data location: {app}\data (inside the folder you chose during setup)" Foreground="#93A4BD" FontSize="11"
                                 TextWrapping="Wrap" Margin="0,0,0,8"/>
                      <TextBlock x:Name="AboutText" Text="About and version" Foreground="#93A4BD"
                                 FontSize="11" TextWrapping="Wrap" Margin="0"/>
                      <StackPanel Orientation="Horizontal" Margin="0,8,0,0">
                        <Button x:Name="CheckUpdatesButton" Content="Check for updates" HorizontalAlignment="Left"
                                Style="{StaticResource SlopButton}" FontSize="11"
                                Background="#F2263348" Foreground="#EAEAEA" Padding="10,4"/>
                        <Button x:Name="OpenReleasesButton" Content="Releases" HorizontalAlignment="Left" Margin="6,0,0,0"
                                Style="{StaticResource SlopButton}" FontSize="11"
                                Background="#F2263348" Foreground="#EAEAEA" Padding="10,4"/>
                      </StackPanel>
                    </StackPanel>
                  </Border>
                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <Expander Header="Advanced / developer" Foreground="#B8B8C0" FontSize="11" IsExpanded="False">
                        <StackPanel>
                          <StackPanel x:Name="AdvancedStack" Margin="6,4,6,0"/>
                          <TextBox x:Name="DeckUnderHoodText" IsReadOnly="True" IsReadOnlyCaretVisible="True"
                                   AcceptsReturn="True" TextWrapping="Wrap" Height="140" FontSize="10"
                                   Background="#F2263348" Foreground="#B8B8C0" BorderBrush="#44FFFFFF"
                                   Padding="6,4" Margin="6,6,0,0" Text="Effective route and state appear here."/>
                        </StackPanel>
                      </Expander>
                    </StackPanel>
                  </Border>
                  <Button x:Name="SettingsBack" Content="Back to chat" HorizontalAlignment="Left"
                          Style="{StaticResource SlopButton}" FontSize="11" Margin="6,2,6,6"/>
                </StackPanel>
              </ScrollViewer>
            </StackPanel>
            <StackPanel x:Name="CustomizePanel" Visibility="Collapsed" Margin="12" Background="#1AFFFFFF">
              <ScrollViewer VerticalScrollBarVisibility="Auto" MaxHeight="560">
                <StackPanel Margin="0,0,4,0">
                  <TextBlock Text="Customize" FontSize="14" FontWeight="SemiBold" Foreground="#EAEAEA" Margin="6,6,6,10"/>
                  <TextBlock Text="This is the only place your name, colour, personality and persona text are edited."
                             Foreground="#93A4BD" FontSize="11" TextWrapping="Wrap" Margin="6,0,6,8"/>
                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock Text="Who you are" Style="{StaticResource SlopBentoHeading}"/>
                      <TextBlock Text="Name" Style="{StaticResource SlopBentoLabel}"/>
                      <TextBox x:Name="CustomizeNameBox" Style="{StaticResource SlopInput}" Height="28" FontSize="11" Margin="0,0,0,6" Padding="6,4"/>
                      <TextBlock Text="Colour" Style="{StaticResource SlopBentoLabel}"/>
                      <ComboBox x:Name="CustomizeColourCombo" Style="{StaticResource SlopRoundComboBox}" Height="26" FontSize="11" Width="180"
                                HorizontalAlignment="Left"/>
                    </StackPanel>
                  </Border>
                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock Text="Personality" Style="{StaticResource SlopBentoHeading}"/>
                      <ComboBox x:Name="CustomizePersonalityCombo" Style="{StaticResource SlopRoundComboBox}" Height="26" FontSize="11" Width="180"
                                HorizontalAlignment="Left" Margin="0,0,0,6"/>
                      <TextBlock x:Name="CustomizePersonalityPreview" Foreground="#93A4BD" FontSize="10"
                                 TextWrapping="Wrap" Text=""/>
                    </StackPanel>
                  </Border>
                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock Text="Your additions" Style="{StaticResource SlopBentoHeading}"/>
                      <TextBlock Text="Applied on top of the personality." Foreground="#93A4BD" FontSize="10"
                                 TextWrapping="Wrap" Margin="0,0,0,4"/>
                      <TextBox x:Name="CustomizePersonaBox" Style="{StaticResource SlopInput}" Height="110" FontSize="10" AcceptsReturn="True"
                               TextWrapping="Wrap" VerticalScrollBarVisibility="Auto" Padding="6,4"/>
                    </StackPanel>
                  </Border>
                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <Button x:Name="CustomizeSaveButton" Content="Save" HorizontalAlignment="Left"
                              Style="{StaticResource SlopButton}" FontSize="11" Margin="0,0,0,6"
                              Background="#4F46E5" Foreground="White" Padding="10,4"/>
                      <TextBlock x:Name="CustomizeStatusText" Text="" Foreground="#93A4BD" FontSize="10"
                                 TextWrapping="Wrap"/>
                    </StackPanel>
                  </Border>
                  <Button x:Name="CustomizeBack" Content="Back to chat" HorizontalAlignment="Left"
                          Style="{StaticResource SlopButton}" FontSize="10" Margin="6,2,6,6"/>
                </StackPanel>
              </ScrollViewer>
            </StackPanel>
            <StackPanel x:Name="PrivacyPanel" Visibility="Collapsed" Margin="12" Background="#1AFFFFFF">
              <ScrollViewer VerticalScrollBarVisibility="Auto" MaxHeight="560">
                <StackPanel Margin="0,0,4,0">
                  <TextBlock Text="Privacy" FontSize="14" FontWeight="SemiBold" Foreground="#EAEAEA" Margin="6,6,6,10"/>
                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock Text="Active data route" Style="{StaticResource SlopBentoHeading}"/>
                      <TextBlock x:Name="PrivacyRouteText" Foreground="#DADAE2" FontSize="11" TextWrapping="Wrap"
                                 MaxHeight="110" Margin="0,0,0,4"/>
                      <TextBlock x:Name="PrivacyTermsLink" Foreground="#93C5FD" FontSize="11" TextWrapping="Wrap"
                                 Visibility="Collapsed"/>
                    </StackPanel>
                  </Border>
                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock Text="Deletion scopes" Style="{StaticResource SlopBentoHeading}"/>
                      <TextBlock x:Name="PrivacyConversationCopy" Foreground="#93A4BD" FontSize="11" TextWrapping="Wrap" Margin="0,0,0,4"/>
                      <TextBlock x:Name="PrivacySessionCopy" Foreground="#93A4BD" FontSize="11" TextWrapping="Wrap" Margin="0,0,0,4"/>
                      <TextBlock x:Name="PrivacyLocalDataCopy" Foreground="#93A4BD" FontSize="11" TextWrapping="Wrap"/>
                    </StackPanel>
                  </Border>
                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock Text="Deletion actions" Style="{StaticResource SlopBentoHeading}"/>
                      <TextBlock Text="These actions cannot be undone." Foreground="#93A4BD" FontSize="11"
                                 TextWrapping="Wrap" Margin="0,0,0,6"/>
                      <Button x:Name="DeleteConversationButton" Content="Clear conversation" HorizontalAlignment="Left"
                              Style="{StaticResource SlopButton}" FontSize="11" Margin="0,0,0,4"/>
                      <Button x:Name="DeleteSessionButton" Content="Delete OpenCode session" HorizontalAlignment="Left"
                              Style="{StaticResource SlopButton}" FontSize="11" Margin="0,0,0,4"/>
                      <Button x:Name="DeleteLocalDataButton" Content="Clear Sloppy local data" HorizontalAlignment="Left"
                              Style="{StaticResource SlopButton}" FontSize="11"/>
                    </StackPanel>
                  </Border>
                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock x:Name="PrivacyStatusText" Text="" Foreground="#93A4BD" FontSize="11"
                                 TextWrapping="Wrap"/>
                    </StackPanel>
                  </Border>
                  <Button x:Name="PrivacyBack" Content="Back to chat" HorizontalAlignment="Left"
                          Style="{StaticResource SlopButton}" FontSize="11" Margin="6,2,6,6"/>
                </StackPanel>
              </ScrollViewer>
            </StackPanel>
            </StackPanel>
            </ScrollViewer>
            <TextBlock x:Name="DeckStatusText" Grid.Row="1" Text="" Foreground="#93A4BD" FontSize="10"
                       TextWrapping="Wrap" Margin="0,6,0,0" IsHitTestVisible="False"/>
          </Grid>
        </Border>
      </Grid>
    </Border>
    <Grid Grid.Row="2" Margin="12,6,12,6">
      <ScrollViewer x:Name="ChatScroll" VerticalScrollBarVisibility="Auto"
                    HorizontalScrollBarVisibility="Disabled">
        <StackPanel x:Name="ChatStack"/>
      </ScrollViewer>
    </Grid>
    <Border x:Name="ChatInputChrome" Grid.Row="3" Margin="12,0,12,12" Padding="8" CornerRadius="14"
            Background="#F212141C" BorderBrush="#44FFFFFF" BorderThickness="1">
      <StackPanel>
        <Grid>
          <Grid.ColumnDefinitions>
            <ColumnDefinition Width="*"/>
            <ColumnDefinition Width="Auto"/>
            <ColumnDefinition Width="Auto"/>
            <ColumnDefinition Width="Auto"/>
            <ColumnDefinition Width="Auto"/>
          </Grid.ColumnDefinitions>
          <TextBox x:Name="InputBox" Height="28" FontSize="12" Padding="7,4"
                   Background="#F2263348" Foreground="#EAEAEA" BorderBrush="#33FFFFFF"
                   VerticalContentAlignment="Center"/>
          <TextBlock x:Name="InputPlaceholder" Grid.Column="0" Text="Say something..."
                     Foreground="#93A4BD" FontSize="13" Margin="11,0,0,0"
                     VerticalAlignment="Center" IsHitTestVisible="False"/>
          <Button x:Name="MicBtn" Grid.Column="1" Content="🎤" Width="34" Height="28"
                  Margin="6,0,0,0" Background="#F2263348" Foreground="#EAEAEA"
                  BorderBrush="#55FFFFFF" BorderThickness="1" Cursor="Hand"
                  AutomationProperties.Name="Voice input"/>
          <Button x:Name="SendBtn" Grid.Column="2" Content="Send" Width="46" Height="28"
                  Margin="6,0,0,0" Background="#F2263348" Foreground="#EAEAEA"
                  BorderBrush="#55FFFFFF" BorderThickness="1" Cursor="Hand"
                  AutomationProperties.Name="Send message"/>
          <Button x:Name="StopBtn" Grid.Column="3" Content="Stop" Width="46" Height="28"
                  Margin="6,0,0,0" Visibility="Collapsed" Background="#F2263348"
                  Foreground="#EAEAEA" BorderBrush="#55FFFFFF" BorderThickness="1"
                  Cursor="Hand" AutomationProperties.Name="Stop request"/>
          <Button x:Name="HushBtn" Grid.Column="4" Content="🔇" Width="34" Height="28"
                  Margin="6,0,0,0" Background="#F2263348" Foreground="#EAEAEA"
                  BorderBrush="#55FFFFFF" BorderThickness="1" Cursor="Hand"
                  AutomationProperties.Name="Stop speaking"/>
        </Grid>
      </StackPanel>
    </Border>
  </Grid>
</Window>
'@
}
