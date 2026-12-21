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
    <!-- Sloppy UI system: one vocabulary of colour, type, spacing and control
         roles for the chat surface. Values shared with the pure design layer
         mirror src/Slop.Design.ps1 tokens; component roles carry their own
         documented rule. -->
    <!-- Surfaces: the plate sits under everything, panels sit on it. -->
    <SolidColorBrush x:Key="SlopBrushPlate" Color="#F212141C"/>
    <SolidColorBrush x:Key="SlopBrushChrome" Color="#F21E293B"/>
    <SolidColorBrush x:Key="SlopBrushPanel" Color="#1E293B"/>
    <SolidColorBrush x:Key="SlopBrushRaised" Color="#F2263348"/>
    <SolidColorBrush x:Key="SlopBrushQuiet" Color="#22FFFFFF"/>
    <SolidColorBrush x:Key="SlopBrushTray" Color="#1AFFFFFF"/>
    <SolidColorBrush x:Key="SlopBrushPrimary" Color="#4F46E5"/>
    <SolidColorBrush x:Key="SlopBrushDanger" Color="#7F1D1D"/>
    <SolidColorBrush x:Key="SlopBrushTabSelected" Color="#334155"/>

    <!-- Text roles: primary for labels and values, secondary for support,
         subtle for status and read-only copy, accent for headings. -->
    <SolidColorBrush x:Key="SlopBrushTextPrimary" Color="#EAEAEA"/>
    <SolidColorBrush x:Key="SlopBrushTextSecondary" Color="#B8B8C0"/>
    <SolidColorBrush x:Key="SlopBrushTextSubtle" Color="#93A4BD"/>
    <SolidColorBrush x:Key="SlopBrushTextAccent" Color="#A5B4FC"/>
    <SolidColorBrush x:Key="SlopBrushTextOnFill" Color="#FFFFFF"/>
    <SolidColorBrush x:Key="SlopBrushTextFocus" Color="#93C5FD"/>
    <SolidColorBrush x:Key="SlopBrushStatusSuccess" Color="#86EFAC"/>
    <SolidColorBrush x:Key="SlopBrushStatusError" Color="#FCA5A5"/>
    <SolidColorBrush x:Key="SlopBrushStatusInfo" Color="#93A4BD"/>

    <!-- Border ladder: alpha rises with interaction intensity:
         hairline < subtle < control < hover < strong < pressed. -->
    <SolidColorBrush x:Key="SlopBrushHairline" Color="#22FFFFFF"/>
    <SolidColorBrush x:Key="SlopBrushBorderSubtle" Color="#44FFFFFF"/>
    <SolidColorBrush x:Key="SlopBrushBorderControl" Color="#55FFFFFF"/>
    <SolidColorBrush x:Key="SlopBrushBorderHover" Color="#77FFFFFF"/>
    <SolidColorBrush x:Key="SlopBrushBorderStrong" Color="#99FFFFFF"/>
    <SolidColorBrush x:Key="SlopBrushBorderPressed" Color="#DDFFFFFF"/>
    <SolidColorBrush x:Key="SlopBrushBorderFocus" Color="#3B82F6"/>
    <SolidColorBrush x:Key="SlopBrushBorderAccent" Color="#A5B4FC"/>
    <SolidColorBrush x:Key="SlopBrushPlateEdge" Color="#8893A4BD"/>

    <!-- Spacing: a 4px rhythm; every margin is a named role. -->
    <Thickness x:Key="SlopPadControl">10,4</Thickness>
    <Thickness x:Key="SlopPadInput">6,3</Thickness>
    <Thickness x:Key="SlopMarginWindow">4</Thickness>
    <Thickness x:Key="SlopMarginGlass">8</Thickness>
    <Thickness x:Key="SlopMarginSection">12</Thickness>
    <Thickness x:Key="SlopMarginPage">0,0,4,0</Thickness>
    <Thickness x:Key="SlopMarginLabel">0,0,0,4</Thickness>
    <Thickness x:Key="SlopMarginStack">0,0,0,8</Thickness>
    <Thickness x:Key="SlopMarginChip">0,0,4,4</Thickness>
    <Thickness x:Key="SlopMarginInline">4,0,4,8</Thickness>
    <Thickness x:Key="SlopMarginGap">4,0,0,0</Thickness>
    <Thickness x:Key="SlopMarginHeader">12,0,0,0</Thickness>
    <Thickness x:Key="SlopMarginDeck">12,4,12,0</Thickness>
    <Thickness x:Key="SlopMarginDisclosure">18,0,0,8</Thickness>
    <Thickness x:Key="SlopMarginComposer">12,0,12,12</Thickness>
    <Thickness x:Key="SlopMarginExpander">8,4,0,0</Thickness>
    <Thickness x:Key="SlopMarginInset">4,4,4,0</Thickness>
    <Thickness x:Key="SlopMarginTop">0,8,0,0</Thickness>

    <!-- Radius scale: window > inner window > card > control > list item. -->
    <CornerRadius x:Key="SlopRadiusWindow">14</CornerRadius>
    <CornerRadius x:Key="SlopRadiusWindowInner">12</CornerRadius>
    <CornerRadius x:Key="SlopRadiusChrome">14,14,0,0</CornerRadius>
    <CornerRadius x:Key="SlopRadiusCard">10</CornerRadius>
    <CornerRadius x:Key="SlopRadiusControl">8</CornerRadius>
    <CornerRadius x:Key="SlopRadiusItem">4</CornerRadius>

    <!-- Icon font: Fluent Icons on Windows 11, MDL2 Assets on Windows 10. -->
    <FontFamily x:Key="SlopIconFont">Segoe Fluent Icons, Segoe MDL2 Assets</FontFamily>
    <Style x:Key="SlopGlyph" TargetType="TextBlock">
      <Setter Property="FontFamily" Value="{StaticResource SlopIconFont}"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
    </Style>

    <!-- Type scale: 11 floor, 12 label, 14 page title. -->
    <Style x:Key="SlopTextPageTitle" TargetType="TextBlock">
      <Setter Property="FontSize" Value="16"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Foreground" Value="{StaticResource SlopBrushTextPrimary}"/>
      <Setter Property="Margin" Value="6,6,6,10"/>
    </Style>
    <Style x:Key="SlopTextWindowTitle" TargetType="TextBlock">
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Foreground" Value="{StaticResource SlopBrushTextPrimary}"/>
      <Setter Property="Margin" Value="{StaticResource SlopMarginHeader}"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
      <Setter Property="IsHitTestVisible" Value="False"/>
    </Style>
    <Style x:Key="SlopTextHeading" TargetType="TextBlock">
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Foreground" Value="{StaticResource SlopBrushTextAccent}"/>
      <Setter Property="Margin" Value="{StaticResource SlopMarginLabel}"/>
    </Style>
    <Style x:Key="SlopTextHeadingDanger" TargetType="TextBlock" BasedOn="{StaticResource SlopTextHeading}">
      <Setter Property="Foreground" Value="{StaticResource SlopBrushStatusError}"/>
    </Style>
    <Style x:Key="SlopTextLabel" TargetType="TextBlock">
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Foreground" Value="{StaticResource SlopBrushTextSecondary}"/>
      <Setter Property="Margin" Value="{StaticResource SlopMarginLabel}"/>
    </Style>
    <Style x:Key="SlopTextBody" TargetType="TextBlock">
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Foreground" Value="{StaticResource SlopBrushTextPrimary}"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
    </Style>
    <Style x:Key="SlopTextCaption" TargetType="TextBlock">
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Foreground" Value="{StaticResource SlopBrushTextSubtle}"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
    </Style>
    <Style x:Key="SlopTextValue" TargetType="TextBlock">
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Foreground" Value="{StaticResource SlopBrushTextSecondary}"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
    </Style>
    <Style x:Key="SlopTextLink" TargetType="TextBlock">
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Foreground" Value="{StaticResource SlopBrushTextFocus}"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
    </Style>
    <Style x:Key="SlopTextPlaceholder" TargetType="TextBlock">
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="Foreground" Value="{StaticResource SlopBrushTextSubtle}"/>
      <Setter Property="Margin" Value="8,0,0,0"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
      <Setter Property="IsHitTestVisible" Value="False"/>
    </Style>

    <!-- Inputs: one dark field everywhere; read-only views share the field. -->
    <Style x:Key="SlopInput" TargetType="TextBox">
      <!-- Explicit colours so a light Foreground inherited from a parent
           (expander headers, deck chrome) can never land on a default white box. -->
      <Setter Property="Background" Value="{StaticResource SlopBrushPanel}"/>
      <Setter Property="Foreground" Value="{StaticResource SlopBrushTextPrimary}"/>
      <Setter Property="BorderBrush" Value="{StaticResource SlopBrushBorderSubtle}"/>
      <Setter Property="CaretBrush" Value="{StaticResource SlopBrushTextPrimary}"/>
      <Setter Property="SelectionBrush" Value="{StaticResource SlopBrushPrimary}"/>
      <Setter Property="Padding" Value="{StaticResource SlopPadInput}"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Height" Value="28"/>
      <Setter Property="VerticalContentAlignment" Value="Center"/>
    </Style>
    <Style x:Key="SlopInputReadOnly" TargetType="TextBox" BasedOn="{StaticResource SlopInput}">
      <Setter Property="IsReadOnly" Value="True"/>
      <Setter Property="IsReadOnlyCaretVisible" Value="True"/>
      <Setter Property="AcceptsReturn" Value="True"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
      <Setter Property="Background" Value="{StaticResource SlopBrushRaised}"/>
      <Setter Property="Foreground" Value="{StaticResource SlopBrushTextSecondary}"/>
      <Setter Property="Padding" Value="6,4"/>
      <!-- Multi-line views grow with their content unless a caller pins a height. -->
      <Setter Property="Height" Value="Auto"/>
    </Style>
    <Style x:Key="SlopInputComposer" TargetType="TextBox" BasedOn="{StaticResource SlopInput}">
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="Height" Value="30"/>
    </Style>

    <Style x:Key="SlopChatComboBoxItem" TargetType="ComboBoxItem">
      <!-- Explicit template: the stock item template swaps in system highlight
           brushes, which is what made the selected text unreadable. -->
      <Setter Property="Foreground" Value="{StaticResource SlopBrushTextPrimary}"/>
      <Setter Property="Padding" Value="8,3"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBoxItem">
            <Border x:Name="Bd" Background="Transparent" CornerRadius="{StaticResource SlopRadiusItem}" Padding="{TemplateBinding Padding}">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsHighlighted" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="{StaticResource SlopBrushTabSelected}"/>
                <Setter Property="Foreground" Value="{StaticResource SlopBrushTextOnFill}"/>
              </Trigger>
              <Trigger Property="IsSelected" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="{StaticResource SlopBrushPrimary}"/>
                <Setter Property="Foreground" Value="{StaticResource SlopBrushTextOnFill}"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <!-- One dropdown for the whole app: rounded dark field, light text, dark
         list. Handles editable combos too (BrainModelBox) through the required
         PART_EditableTextBox part. -->
    <Style x:Key="SlopRoundComboBox" TargetType="ComboBox">
      <Setter Property="Background" Value="{StaticResource SlopBrushPanel}"/>
      <Setter Property="Foreground" Value="{StaticResource SlopBrushTextPrimary}"/>
      <Setter Property="BorderBrush" Value="{StaticResource SlopBrushBorderSubtle}"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Height" Value="28"/>
      <Setter Property="ItemContainerStyle" Value="{StaticResource SlopChatComboBoxItem}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBox">
            <Grid>
              <Border x:Name="Bd" CornerRadius="{StaticResource SlopRadiusControl}" Background="{TemplateBinding Background}"
                      BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1"/>
              <!-- Full-area toggle sits under the content so an editable text box
                   can still take clicks; the chevron area stays clickable. -->
              <ToggleButton x:Name="ToggleButton" Focusable="False" ClickMode="Press"
                            IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
                <ToggleButton.Template>
                  <ControlTemplate TargetType="ToggleButton">
                    <Border Background="Transparent"/>
                  </ControlTemplate>
                </ToggleButton.Template>
              </ToggleButton>
              <Grid Margin="8,0,0,0">
                <Grid.ColumnDefinitions>
                  <ColumnDefinition Width="*"/>
                  <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <ContentPresenter x:Name="SelectionContent" Grid.Column="0" VerticalAlignment="Center"
                                  IsHitTestVisible="False"
                                  Content="{TemplateBinding SelectionBoxItem}"
                                  ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}"
                                  ContentStringFormat="{TemplateBinding SelectionBoxItemStringFormat}"/>
                <TextBox x:Name="PART_EditableTextBox" Grid.Column="0" Visibility="Collapsed"
                         Background="Transparent" BorderThickness="0" Padding="0"
                         VerticalAlignment="Center" VerticalContentAlignment="Center"
                         Foreground="{TemplateBinding Foreground}"
                         CaretBrush="{TemplateBinding Foreground}"
                         IsReadOnly="{TemplateBinding IsReadOnly}"/>
                <Path Grid.Column="1" Data="M 0 0 L 4 4 L 8 0" Stroke="{StaticResource SlopBrushTextSecondary}" StrokeThickness="1.5"
                      Margin="8,0,8,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
              </Grid>
              <Popup x:Name="PART_Popup" Placement="Bottom" IsOpen="{TemplateBinding IsDropDownOpen}"
                     AllowsTransparency="True" Focusable="False" PopupAnimation="Fade">
                <Border CornerRadius="{StaticResource SlopRadiusControl}" Background="{StaticResource SlopBrushPanel}" BorderBrush="{StaticResource SlopBrushBorderControl}" BorderThickness="1"
                        Margin="0,4,0,0" MinWidth="{TemplateBinding ActualWidth}"
                        MaxHeight="{TemplateBinding MaxDropDownHeight}">
                  <ScrollViewer>
                    <ItemsPresenter/>
                  </ScrollViewer>
                </Border>
              </Popup>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsEditable" Value="True">
                <Setter TargetName="PART_EditableTextBox" Property="Visibility" Value="Visible"/>
                <Setter TargetName="SelectionContent" Property="Visibility" Value="Collapsed"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter Property="Opacity" Value="0.5"/>
              </Trigger>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="BorderBrush" Value="{StaticResource SlopBrushBorderHover}"/>
              </Trigger>
              <Trigger Property="IsDropDownOpen" Value="True">
                <Setter TargetName="Bd" Property="BorderBrush" Value="{StaticResource SlopBrushBorderAccent}"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <!-- Buttons: one base plus three roles; tiles share the same vocabulary. -->
    <Style x:Key="SlopButton" TargetType="Button">
      <!-- Dark defaults: a Button that forgets its colours must never fall
           back to the light system chrome on this surface. -->
      <Setter Property="Background" Value="{StaticResource SlopBrushRaised}"/>
      <Setter Property="Foreground" Value="{StaticResource SlopBrushTextPrimary}"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="BorderBrush" Value="Transparent"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Padding" Value="{StaticResource SlopPadControl}"/>
      <Style.Triggers>
        <Trigger Property="IsMouseOver" Value="True">
          <Setter Property="BorderBrush" Value="{StaticResource SlopBrushBorderHover}"/>
          <Setter Property="Opacity" Value="0.92"/>
        </Trigger>
        <Trigger Property="IsPressed" Value="True">
          <Setter Property="BorderBrush" Value="{StaticResource SlopBrushBorderPressed}"/>
          <Setter Property="Opacity" Value="0.72"/>
        </Trigger>
        <!-- Last so keyboard focus wins over hover and press on the border. -->
        <Trigger Property="IsKeyboardFocused" Value="True">
          <Setter Property="BorderBrush" Value="{StaticResource SlopBrushBorderFocus}"/>
        </Trigger>
      </Style.Triggers>
    </Style>
    <Style x:Key="SlopButtonPrimary" TargetType="Button" BasedOn="{StaticResource SlopButton}">
      <Setter Property="Background" Value="{StaticResource SlopBrushPrimary}"/>
      <Setter Property="Foreground" Value="{StaticResource SlopBrushTextOnFill}"/>
    </Style>
    <Style x:Key="SlopButtonQuiet" TargetType="Button" BasedOn="{StaticResource SlopButton}">
      <Setter Property="Background" Value="{StaticResource SlopBrushQuiet}"/>
      <Setter Property="BorderBrush" Value="{StaticResource SlopBrushBorderSubtle}"/>
    </Style>
    <Style x:Key="SlopButtonDanger" TargetType="Button" BasedOn="{StaticResource SlopButton}">
      <Setter Property="Background" Value="{StaticResource SlopBrushDanger}"/>
      <Setter Property="Foreground" Value="{StaticResource SlopBrushTextOnFill}"/>
    </Style>
    <!-- Quiet secondary action ("Back to chat"): one shared look. -->
    <Style x:Key="SlopBackButton" TargetType="Button" BasedOn="{StaticResource SlopButtonQuiet}">
      <Setter Property="Foreground" Value="{StaticResource SlopBrushTextSecondary}"/>
      <Setter Property="Margin" Value="{StaticResource SlopMarginInline}"/>
    </Style>
    <!-- Bento toolbar tile: rounded segments instead of square buttons. -->
    <Style x:Key="SlopToolbarTile" TargetType="Button">
      <Setter Property="Background" Value="{StaticResource SlopBrushRaised}"/>
      <Setter Property="Foreground" Value="{StaticResource SlopBrushTextPrimary}"/>
      <Setter Property="BorderBrush" Value="{StaticResource SlopBrushBorderControl}"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Tile" CornerRadius="{StaticResource SlopRadiusControl}" Background="{TemplateBinding Background}"
                    BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}"
                    Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsEnabled" Value="False">
                <Setter Property="Opacity" Value="0.5"/>
              </Trigger>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Tile" Property="BorderBrush" Value="{StaticResource SlopBrushBorderStrong}"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="Tile" Property="Opacity" Value="0.72"/>
              </Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True">
                <Setter TargetName="Tile" Property="BorderBrush" Value="{StaticResource SlopBrushBorderFocus}"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="SlopHeaderTile" TargetType="Button" BasedOn="{StaticResource SlopToolbarTile}">
      <Setter Property="Width" Value="24"/>
      <Setter Property="Height" Value="24"/>
    </Style>
    <Style x:Key="SlopDeckTab" TargetType="Button" BasedOn="{StaticResource SlopToolbarTile}">
      <Setter Property="MinWidth" Value="72"/>
      <Setter Property="Height" Value="26"/>
      <Setter Property="Padding" Value="10,0"/>
      <Setter Property="Margin" Value="{StaticResource SlopMarginChip}"/>
      <!-- Same lift as the section cards, lighter: the strip sits above the page. -->
      <Setter Property="Effect">
        <Setter.Value>
          <DropShadowEffect BlurRadius="8" ShadowDepth="2" Direction="270" Opacity="0.35" Color="#000000"/>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="SlopComposerButton" TargetType="Button" BasedOn="{StaticResource SlopButton}">
      <Setter Property="Height" Value="28"/>
    </Style>
    <Style x:Key="SlopCheckBox" TargetType="CheckBox">
      <Setter Property="Foreground" Value="{StaticResource SlopBrushTextPrimary}"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Margin" Value="{StaticResource SlopMarginLabel}"/>
    </Style>
    <Style x:Key="SlopExpander" TargetType="Expander">
      <Setter Property="Foreground" Value="{StaticResource SlopBrushTextSecondary}"/>
      <Setter Property="FontSize" Value="13"/>
    </Style>

    <!-- Deck layout roles: a section is a direct card list; a page adds its
         own header and save block. -->
    <Style x:Key="SlopDeckSection" TargetType="StackPanel">
      <Setter Property="Margin" Value="{StaticResource SlopMarginSection}"/>
    </Style>
    <Style x:Key="SlopDeckPage" TargetType="StackPanel">
      <Setter Property="Margin" Value="{StaticResource SlopMarginPage}"/>
    </Style>

    <!-- Bento card: the deck's grouping tile for sections, fields and actions. -->
    <Style x:Key="SlopBentoCard" TargetType="Border">
      <Setter Property="CornerRadius" Value="{StaticResource SlopRadiusCard}"/>
      <Setter Property="Background" Value="{StaticResource SlopBrushRaised}"/>
      <Setter Property="BorderBrush" Value="{StaticResource SlopBrushBorderSubtle}"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="8"/>
      <Setter Property="Margin" Value="0,0,0,8"/>
      <!-- Soft lift so cards read as sections over the plate, not lines on it. -->
      <Setter Property="Effect">
        <Setter.Value>
          <DropShadowEffect BlurRadius="14" ShadowDepth="3" Direction="270" Opacity="0.45" Color="#000000"/>
        </Setter.Value>
      </Setter>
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
    <Border x:Name="ChatBackplate" Grid.RowSpan="4" Margin="{StaticResource SlopMarginWindow}" CornerRadius="{StaticResource SlopRadiusWindow}"
            Background="{StaticResource SlopBrushPlate}" BorderBrush="{StaticResource SlopBrushPlateEdge}" BorderThickness="2"
            SnapsToDevicePixels="True" IsHitTestVisible="False"/>
    <!-- Glass pass: a hairline inner highlight with a soft shadow adds depth
         without replacing the readable backplate. -->
    <Border x:Name="ChatGlassHighlight" Grid.RowSpan="4" Margin="{StaticResource SlopMarginGlass}" CornerRadius="{StaticResource SlopRadiusWindowInner}"
            BorderBrush="{StaticResource SlopBrushHairline}" BorderThickness="1" IsHitTestVisible="False">
      <Border.Effect><DropShadowEffect Color="#000000" BlurRadius="16" ShadowDepth="0" Opacity="0.35"/></Border.Effect>
    </Border>
    <Border x:Name="ChatDragGrip" Grid.Row="0" Margin="0,0,170,0" Background="Transparent"
            Cursor="SizeAll" ToolTip="Drag chat pane" AutomationProperties.Name="Drag chat pane"
            Panel.ZIndex="2"/>
    <Border x:Name="ChatChrome" Grid.Row="0" Background="{StaticResource SlopBrushChrome}"
            BorderBrush="{StaticResource SlopBrushBorderSubtle}" BorderThickness="1" CornerRadius="{StaticResource SlopRadiusChrome}">
      <Grid>
        <TextBlock Text="Sloppy chat" Style="{StaticResource SlopTextWindowTitle}"/>
        <!-- Bento toolbar: each control is a rounded tile inside one grouped tray. -->
        <Border x:Name="ChatToolbarBento" HorizontalAlignment="Right" VerticalAlignment="Center"
                Margin="0,0,8,0" CornerRadius="{StaticResource SlopRadiusControl}" Background="{StaticResource SlopBrushTray}" Padding="3">
          <StackPanel Orientation="Horizontal">
            <Button x:Name="ChatDeckButton" Style="{StaticResource SlopHeaderTile}" Content="&#xE700;"
                    FontFamily="{StaticResource SlopIconFont}"
                    ToolTip="Toggle control deck" AutomationProperties.Name="Toggle control deck"/>
            <Border Width="1" Margin="4,2" Background="{StaticResource SlopBrushHairline}"/>
            <Button x:Name="ViewBallButton" Style="{StaticResource SlopHeaderTile}" Margin="{StaticResource SlopMarginGap}" Content="&#xE91F;"
                    FontFamily="{StaticResource SlopIconFont}"
                    ToolTip="Back to the ball" AutomationProperties.Name="Show the ball"/>
            <Button x:Name="ViewChatButton" Style="{StaticResource SlopHeaderTile}" Margin="{StaticResource SlopMarginGap}" Content="&#xE8BD;"
                    FontFamily="{StaticResource SlopIconFont}"
                    ToolTip="Expanded chat" AutomationProperties.Name="Show expanded chat"/>
            <Button x:Name="ViewFullButton" Style="{StaticResource SlopHeaderTile}" Margin="{StaticResource SlopMarginGap}" Content="&#xE740;"
                    FontFamily="{StaticResource SlopIconFont}"
                    ToolTip="Full screen" AutomationProperties.Name="Show full screen chat"/>
            <Button x:Name="ExitButton" Style="{StaticResource SlopHeaderTile}" Margin="{StaticResource SlopMarginGap}" Content="&#xE711;"
                    FontFamily="{StaticResource SlopIconFont}"
                    ToolTip="Exit Sloppy" AutomationProperties.Name="Exit Sloppy"/>
          </StackPanel>
        </Border>
      </Grid>
    </Border>
    <Border x:Name="ChatDeckPanel" Grid.Row="1" Grid.RowSpan="3" Panel.ZIndex="3" Visibility="Visible" Margin="{StaticResource SlopMarginDeck}" CornerRadius="{StaticResource SlopRadiusCard}"
            Background="{StaticResource SlopBrushPlate}" BorderBrush="{StaticResource SlopBrushPlateEdge}" BorderThickness="2"
            Padding="8" VerticalAlignment="Top" SnapsToDevicePixels="True">
      <Grid>
        <Grid.RowDefinitions>
          <RowDefinition Height="Auto"/>
          <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>
        <WrapPanel x:Name="DeckStrip" Grid.Row="0" Margin="{StaticResource SlopMarginStack}">
          <Button x:Name="DeckSettingsButton" Style="{StaticResource SlopDeckTab}" Tag="Settings"
                  AutomationProperties.Name="Control deck settings">
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="&#xE713;" Style="{StaticResource SlopGlyph}"/>
              <TextBlock Text="Settings" Margin="{StaticResource SlopMarginGap}" VerticalAlignment="Center"/>
            </StackPanel>
          </Button>
          <Button x:Name="DeckCustomizeButton" Style="{StaticResource SlopDeckTab}" Tag="Customize"
                  AutomationProperties.Name="Control deck customize">
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="&#xE790;" Style="{StaticResource SlopGlyph}"/>
              <TextBlock Text="Customize" Margin="{StaticResource SlopMarginGap}" VerticalAlignment="Center"/>
            </StackPanel>
          </Button>
          <Button x:Name="DeckPrivacyButton" Style="{StaticResource SlopDeckTab}" Tag="Privacy"
                  AutomationProperties.Name="Control deck privacy">
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="&#xE72E;" Style="{StaticResource SlopGlyph}"/>
              <TextBlock Text="Privacy" Margin="{StaticResource SlopMarginGap}" VerticalAlignment="Center"/>
            </StackPanel>
          </Button>
          <Button x:Name="DeckToolsButton" Style="{StaticResource SlopDeckTab}" Tag="Tools"
                  AutomationProperties.Name="Control deck tools and skills">
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="&#xE90F;" Style="{StaticResource SlopGlyph}"/>
              <TextBlock Text="Tools" Margin="{StaticResource SlopMarginGap}" VerticalAlignment="Center"/>
            </StackPanel>
          </Button>
          <Button x:Name="DeckControlButton" Style="{StaticResource SlopDeckTab}" Tag="Control"
                  AutomationProperties.Name="Control deck command reference">
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="&#xE756;" Style="{StaticResource SlopGlyph}"/>
              <TextBlock Text="Control" Margin="{StaticResource SlopMarginGap}" VerticalAlignment="Center"/>
            </StackPanel>
          </Button>
          <Button x:Name="DeckExitButton" Style="{StaticResource SlopDeckTab}" Tag="Exit"
                  AutomationProperties.Name="Control deck exit">
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="&#xE7E8;" Style="{StaticResource SlopGlyph}"/>
              <TextBlock Text="Exit" Margin="{StaticResource SlopMarginGap}" VerticalAlignment="Center"/>
            </StackPanel>
          </Button>
        </WrapPanel>
        <Border x:Name="DeckBody" Grid.Row="1" CornerRadius="{StaticResource SlopRadiusControl}"
                Background="{StaticResource SlopBrushPlate}" BorderBrush="{StaticResource SlopBrushBorderSubtle}" BorderThickness="1" Padding="8">
          <Grid>
            <Grid.RowDefinitions>
              <RowDefinition Height="*"/>
              <RowDefinition Height="Auto"/>
            </Grid.RowDefinitions>
            <ScrollViewer Grid.Row="0" VerticalScrollBarVisibility="Auto">
              <StackPanel x:Name="DeckSectionsStack">
                <StackPanel x:Name="DeckToolsSection" Visibility="Collapsed" Style="{StaticResource SlopDeckSection}">
                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock Style="{StaticResource SlopTextHeading}"><Run Text="&#xE90F;" FontFamily="{StaticResource SlopIconFont}"/><Run Text="  Tools &amp; Skills"/></TextBlock>
                      <TextBlock Text="Switches apply immediately." Style="{StaticResource SlopTextCaption}"
                                 Margin="{StaticResource SlopMarginLabel}"/>
                      <CheckBox x:Name="WorkspaceFilesToggle" Content="Workspace files" Style="{StaticResource SlopCheckBox}"/>
                      <CheckBox x:Name="WebAccessToggle" Content="Web access" Style="{StaticResource SlopCheckBox}"/>
                      <TextBlock x:Name="WebAccessDisclosureText"
                                 Text="Can fetch web content; requests can reach beyond this PC."
                                 Style="{StaticResource SlopTextCaption}" Margin="{StaticResource SlopMarginDisclosure}"
                                 IsHitTestVisible="False"/>
                      <CheckBox x:Name="ShellCommandsToggle" Content="Shell commands" Style="{StaticResource SlopCheckBox}"/>
                      <TextBlock x:Name="ShellCommandsDisclosureText"
                                 Text="Can run shell commands that may change files on this PC."
                                 Style="{StaticResource SlopTextCaption}" Margin="{StaticResource SlopMarginDisclosure}"
                                 IsHitTestVisible="False"/>
                      <CheckBox x:Name="SkillsPluginsToggle" Content="Skills and plugins" Style="{StaticResource SlopCheckBox}"/>
                      <CheckBox x:Name="SubagentsTasksToggle" Content="Subagents and tasks" Style="{StaticResource SlopCheckBox}"/>
                      <CheckBox x:Name="ExternalFoldersToggle" Content="External folders" Style="{StaticResource SlopCheckBox}"/>
                      <CheckBox x:Name="SystemToolsToggle" Content="System info tools" Style="{StaticResource SlopCheckBox}"
                                ToolTip="Can read local system status: time, CPU, battery, ports, processes."/>
                    </StackPanel>
                  </Border>
                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock x:Name="DeckToolsStatusText" Text="" Style="{StaticResource SlopTextCaption}"
                                 Margin="{StaticResource SlopMarginLabel}" IsHitTestVisible="False"/>
                      <TextBox x:Name="DeckToolsReadOnlyText" Visibility="Collapsed" Style="{StaticResource SlopInputReadOnly}"/>
                    </StackPanel>
                  </Border>
                  <Button x:Name="ToolsBack" Content="Back to chat" HorizontalAlignment="Left"
                          Style="{StaticResource SlopBackButton}"/>
                </StackPanel>
                <StackPanel x:Name="DeckExitSection" Visibility="Collapsed" Style="{StaticResource SlopDeckSection}">
                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock Style="{StaticResource SlopTextHeadingDanger}"><Run Text="&#xE7E8;" FontFamily="{StaticResource SlopIconFont}"/><Run Text="  Exit"/></TextBlock>
                      <TextBlock Text="Exit stops Sloppy cleanly after one confirmation. In chat you can also say 'Sloppy, shutdown'."
                                 Style="{StaticResource SlopTextCaption}" Margin="{StaticResource SlopMarginStack}"
                                 IsHitTestVisible="False"/>
                      <Button x:Name="DeckShutdownButton" Content="Exit Sloppy" Height="26"
                              Style="{StaticResource SlopButtonDanger}"
                              AutomationProperties.Name="Exit Sloppy"/>
                    </StackPanel>
                  </Border>
                  <Button x:Name="ExitBack" Content="Back to chat" HorizontalAlignment="Left"
                          Style="{StaticResource SlopBackButton}"/>
                </StackPanel>
                <StackPanel x:Name="DeckControlSection" Visibility="Collapsed" Style="{StaticResource SlopDeckSection}">
                  <Border Style="{StaticResource SlopBentoCard}">
                    <StackPanel>
                      <TextBlock Style="{StaticResource SlopTextHeading}"><Run Text="&#xE756;" FontFamily="{StaticResource SlopIconFont}"/><Run Text="  Control"/></TextBlock>
                      <TextBlock Text="Every command and control, in one place - the same list /control shows in chat."
                                 Style="{StaticResource SlopTextCaption}" Margin="{StaticResource SlopMarginStack}"
                                 IsHitTestVisible="False"/>
                      <TextBox x:Name="DeckControlText" Style="{StaticResource SlopInputReadOnly}"/>
                    </StackPanel>
                  </Border>
                </StackPanel>
                <StackPanel x:Name="SettingsPanel" Visibility="Collapsed" Style="{StaticResource SlopDeckSection}">
                    <StackPanel Style="{StaticResource SlopDeckPage}">
                      <TextBlock Text="Settings" Style="{StaticResource SlopTextPageTitle}"/>
                      <Border Style="{StaticResource SlopBentoCard}">
                        <StackPanel>
                          <TextBlock Style="{StaticResource SlopTextHeading}"><Run Text="&#xE720;" FontFamily="{StaticResource SlopIconFont}"/><Run Text="  Voice"/></TextBlock>
                          <TextBlock Text="Voice changes apply when you press Save." Style="{StaticResource SlopTextCaption}"
                                     Margin="{StaticResource SlopMarginLabel}"/>
                          <CheckBox x:Name="VoiceEnabledCheck" Content="Voice input (local transcription, off by default)" Style="{StaticResource SlopCheckBox}"/>
                          <CheckBox x:Name="SpeakRepliesCheck" Content="Speak replies aloud (local voice, off by default)" Style="{StaticResource SlopCheckBox}"/>
                          <Grid Margin="{StaticResource SlopMarginLabel}">
                            <Grid.ColumnDefinitions>
                              <ColumnDefinition Width="120"/>
                              <ColumnDefinition Width="*"/>
                            </Grid.ColumnDefinitions>
                            <Grid.RowDefinitions>
                              <RowDefinition Height="Auto"/>
                              <RowDefinition Height="Auto"/>
                              <RowDefinition Height="Auto"/>
                              <RowDefinition Height="Auto"/>
                            </Grid.RowDefinitions>
                            <TextBlock Grid.Row="0" Grid.Column="0" Text="Speech voice" Style="{StaticResource SlopTextLabel}" VerticalAlignment="Center"/>
                            <ComboBox Grid.Row="0" Grid.Column="1" x:Name="SpeechVoiceCombo" Style="{StaticResource SlopRoundComboBox}" Width="180"
                                      HorizontalAlignment="Left" Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="Speech voice"/>
                            <TextBlock Grid.Row="1" Grid.Column="0" Text="Speech speed" Style="{StaticResource SlopTextLabel}" VerticalAlignment="Center"/>
                            <TextBox Grid.Row="1" Grid.Column="1" x:Name="SpeechRateBox" Style="{StaticResource SlopInput}" Width="80"
                                     HorizontalAlignment="Left" Margin="{StaticResource SlopMarginLabel}"
                                     AutomationProperties.Name="Speech speed (-10 to 10)"/>
                            <TextBlock Grid.Row="2" Grid.Column="0" Text="Language" Style="{StaticResource SlopTextLabel}" VerticalAlignment="Center"/>
                            <ComboBox Grid.Row="2" Grid.Column="1" x:Name="VoiceLanguageCombo" Style="{StaticResource SlopRoundComboBox}" Width="140"
                                      HorizontalAlignment="Left" Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="Voice language"/>
                            <TextBlock Grid.Row="3" Grid.Column="0" Text="Max seconds" Style="{StaticResource SlopTextLabel}" VerticalAlignment="Center"/>
                            <TextBox Grid.Row="3" Grid.Column="1" x:Name="VoiceMaxSecondsBox" Style="{StaticResource SlopInput}" Width="80"
                                     HorizontalAlignment="Left" Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="Voice max seconds"/>
                          </Grid>
                          <Button x:Name="VoiceRepairButton" Content="Repair voice" HorizontalAlignment="Left"
                                  Style="{StaticResource SlopButtonQuiet}" Margin="{StaticResource SlopMarginStack}"/>
                          <TextBlock x:Name="VoiceReadyText" Text="Whisper readiness: unknown" Style="{StaticResource SlopTextCaption}"
                                     Margin="{StaticResource SlopMarginLabel}"/>
                          <Button x:Name="SetupVoicesButton" Content="Set up natural voices" HorizontalAlignment="Left"
                                  Style="{StaticResource SlopButtonQuiet}" Margin="{StaticResource SlopMarginStack}"
                                  AutomationProperties.Name="Set up natural voices"/>
                          <TextBlock x:Name="NaturalVoiceStatusText" Text="" Style="{StaticResource SlopTextCaption}"/>
                        </StackPanel>
                      </Border>

                      <Border x:Name="BrainCard" Style="{StaticResource SlopBentoCard}">
                        <StackPanel>
                          <TextBlock Style="{StaticResource SlopTextHeading}"><Run Text="&#xE99A;" FontFamily="{StaticResource SlopIconFont}"/><Run Text="  Brain"/></TextBlock>
                          <TextBlock Text="Effective route" Style="{StaticResource SlopTextLabel}"/>
                          <TextBlock x:Name="SettingsRouteText" Style="{StaticResource SlopTextBody}" Margin="{StaticResource SlopMarginStack}"/>
                          <TextBlock Text="Brain tier" Style="{StaticResource SlopTextLabel}"/>
                          <ComboBox x:Name="BrainTypeCombo" Style="{StaticResource SlopRoundComboBox}" Width="180" HorizontalAlignment="Left"
                                    Margin="{StaticResource SlopMarginStack}" AutomationProperties.Name="Brain tier"/>
                          <Expander Header="Advanced" Style="{StaticResource SlopExpander}" IsExpanded="False" Margin="{StaticResource SlopMarginLabel}">
                            <StackPanel Margin="{StaticResource SlopMarginExpander}">
                              <TextBlock Text="Raw values for people who need them." Style="{StaticResource SlopTextCaption}"
                                         Margin="{StaticResource SlopMarginStack}"/>
                              <Grid>
                                <Grid.ColumnDefinitions>
                                  <ColumnDefinition Width="120"/>
                                  <ColumnDefinition Width="*"/>
                                </Grid.ColumnDefinitions>
                                <Grid.RowDefinitions>
                                  <RowDefinition Height="Auto"/>
                                  <RowDefinition Height="Auto"/>
                                  <RowDefinition Height="Auto"/>
                                  <RowDefinition Height="Auto"/>
                                  <RowDefinition Height="Auto"/>
                                  <RowDefinition Height="Auto"/>
                                  <RowDefinition Height="Auto"/>
                                  <RowDefinition Height="Auto"/>
                                </Grid.RowDefinitions>
                                <TextBlock Grid.Row="0" Grid.Column="0" Text="Model (synced to model/modelName)" TextWrapping="Wrap"
                                           Style="{StaticResource SlopTextLabel}" VerticalAlignment="Center"/>
                                <TextBox Grid.Row="0" Grid.Column="1" x:Name="SettingsModelBox" Style="{StaticResource SlopInput}"
                                         IsReadOnly="True" Margin="{StaticResource SlopMarginLabel}"/>
                                <TextBlock Grid.Row="1" Grid.Column="0" Text="OpenCode base URL" TextWrapping="Wrap"
                                           Style="{StaticResource SlopTextLabel}" VerticalAlignment="Center"/>
                                <TextBox Grid.Row="1" Grid.Column="1" x:Name="SettingsBaseUrlBox" Style="{StaticResource SlopInput}"
                                         IsReadOnly="True" Margin="{StaticResource SlopMarginLabel}"/>
                                <TextBlock Grid.Row="2" Grid.Column="0" Text="OpenCode agent id" TextWrapping="Wrap"
                                           Style="{StaticResource SlopTextLabel}" VerticalAlignment="Center"/>
                                <TextBox Grid.Row="2" Grid.Column="1" x:Name="SettingsAgentIdBox" Style="{StaticResource SlopInput}"
                                         IsReadOnly="True" Margin="{StaticResource SlopMarginLabel}"/>
                                <TextBlock Grid.Row="3" Grid.Column="0" Text="Provider"
                                           Style="{StaticResource SlopTextLabel}" VerticalAlignment="Center"/>
                                <TextBox Grid.Row="3" Grid.Column="1" x:Name="BrainProviderBox" Style="{StaticResource SlopInput}"
                                         Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="Provider"/>
                                <TextBlock Grid.Row="4" Grid.Column="0" Text="Endpoint URL (custom, loopback only)" TextWrapping="Wrap"
                                           Style="{StaticResource SlopTextLabel}" VerticalAlignment="Center"/>
                                <TextBox Grid.Row="4" Grid.Column="1" x:Name="BrainEndpointBox" Style="{StaticResource SlopInput}"
                                         Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="Endpoint URL"/>
                                <TextBlock Grid.Row="5" Grid.Column="0" Text="Model"
                                           Style="{StaticResource SlopTextLabel}" VerticalAlignment="Center"/>
                                <ComboBox Grid.Row="5" Grid.Column="1" x:Name="BrainModelBox" Style="{StaticResource SlopRoundComboBox}"
                                          IsEditable="True" Width="220" HorizontalAlignment="Left" Padding="6,3"
                                          Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="Brain model"/>
                                <TextBlock Grid.Row="6" Grid.Column="0" Text="Agent id"
                                           Style="{StaticResource SlopTextLabel}" VerticalAlignment="Center"/>
                                <TextBox Grid.Row="6" Grid.Column="1" x:Name="BrainAgentIdBox" Style="{StaticResource SlopInput}"
                                         Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="Agent id"/>
                                <TextBlock Grid.Row="7" Grid.Column="0" Text="Capability profile" TextWrapping="Wrap"
                                           Style="{StaticResource SlopTextLabel}" VerticalAlignment="Center"/>
                                <ComboBox Grid.Row="7" Grid.Column="1" x:Name="BrainProfileCombo" Style="{StaticResource SlopRoundComboBox}"
                                          Width="180" HorizontalAlignment="Left" AutomationProperties.Name="Capability profile"/>
                              </Grid>
                            </StackPanel>
                          </Expander>
                        </StackPanel>
                      </Border>

                      <Border Style="{StaticResource SlopBentoCard}">
                        <StackPanel>
                          <Button x:Name="BrainSaveButton" Content="Save brain" HorizontalAlignment="Left"
                                  Style="{StaticResource SlopButtonPrimary}" Margin="{StaticResource SlopMarginStack}"
                                  AutomationProperties.Name="Save brain settings"/>
                          <TextBlock x:Name="BrainStatusText" Text="" Style="{StaticResource SlopTextCaption}"/>
                        </StackPanel>
                      </Border>

                      <Border Style="{StaticResource SlopBentoCard}">
                        <StackPanel>
                          <TextBlock Style="{StaticResource SlopTextHeading}"><Run Text="&#xE768;" FontFamily="{StaticResource SlopIconFont}"/><Run Text="  Startup behaviour"/></TextBlock>
                          <Button x:Name="AutostartButton" Content="Autostart: Off" HorizontalAlignment="Left"
                                  Style="{StaticResource SlopButton}" Margin="{StaticResource SlopMarginStack}"/>
                        </StackPanel>
                      </Border>
                      <Border Style="{StaticResource SlopBentoCard}">
                        <StackPanel>
                          <Expander Header="Advanced / developer" Style="{StaticResource SlopExpander}" IsExpanded="False">
                            <StackPanel>
                              <CheckBox x:Name="DebugLoggingCheck" Content="Log activity for debugging (data\activity.jsonl)"
                                        Style="{StaticResource SlopCheckBox}" Margin="{StaticResource SlopMarginInset}"/>
                              <TextBox x:Name="DeckUnderHoodText" Style="{StaticResource SlopInputReadOnly}" IsReadOnly="True"
                                       Height="140" Margin="{StaticResource SlopMarginTop}"
                                       Text="Effective route and state appear here."/>
                            </StackPanel>
                          </Expander>
                        </StackPanel>
                      </Border>
                      <Border Style="{StaticResource SlopBentoCard}">
                        <StackPanel>
                          <Button x:Name="SettingsSaveButton" Content="Save voice &amp; debug" HorizontalAlignment="Left"
                                  Style="{StaticResource SlopButtonPrimary}" Margin="{StaticResource SlopMarginStack}"
                                  AutomationProperties.Name="Save settings"/>
                          <TextBlock x:Name="SettingsStatusText" Text="" Style="{StaticResource SlopTextCaption}"/>
                        </StackPanel>
                      </Border>
                      <Border Style="{StaticResource SlopBentoCard}">
                        <StackPanel>
                          <TextBlock Style="{StaticResource SlopTextHeading}"><Run Text="&#xE774;" FontFamily="{StaticResource SlopIconFont}"/><Run Text="  About &amp; updates"/></TextBlock>
                          <TextBlock x:Name="AboutText" Text="About and version" Style="{StaticResource SlopTextCaption}"
                                     Margin="{StaticResource SlopMarginLabel}"/>
                          <StackPanel Orientation="Horizontal">
                            <Button x:Name="CheckUpdatesButton" Content="Check for updates" HorizontalAlignment="Left"
                                    Style="{StaticResource SlopButtonQuiet}"/>
                            <Button x:Name="OpenReleasesButton" Content="Releases" HorizontalAlignment="Left" Margin="{StaticResource SlopMarginGap}"
                                    Style="{StaticResource SlopButtonQuiet}"/>
                          </StackPanel>
                        </StackPanel>
                      </Border>
                      <Button x:Name="SettingsBack" Content="Back to chat" HorizontalAlignment="Left"
                              Style="{StaticResource SlopBackButton}"/>
                    </StackPanel>
                </StackPanel>
                <StackPanel x:Name="CustomizePanel" Visibility="Collapsed" Style="{StaticResource SlopDeckSection}">
                    <StackPanel Style="{StaticResource SlopDeckPage}">
                      <TextBlock Text="Customize" Style="{StaticResource SlopTextPageTitle}"/>
                      <TextBlock Text="This is the only place your name, profile, colour, personality and persona text are edited."
                                 Style="{StaticResource SlopTextCaption}" Margin="{StaticResource SlopMarginStack}"/>
                      <Border Style="{StaticResource SlopBentoCard}">
                        <StackPanel>
                          <TextBlock Style="{StaticResource SlopTextHeading}"><Run Text="&#xE77B;" FontFamily="{StaticResource SlopIconFont}"/><Run Text="  Who are you?"/></TextBlock>
                          <TextBlock Text="What should I call you?" Style="{StaticResource SlopTextLabel}"/>
                          <TextBox x:Name="CustomizeProfileNameBox" Style="{StaticResource SlopInput}" MaxLength="40"
                                   Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="Your name"/>
                          <TextBlock Text="How do you describe yourself?" Style="{StaticResource SlopTextLabel}"/>
                          <ComboBox x:Name="CustomizeGenderCombo" Style="{StaticResource SlopRoundComboBox}" Width="180"
                                    HorizontalAlignment="Left" Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="How you describe yourself"/>
                          <TextBlock Text="Pronouns" Style="{StaticResource SlopTextLabel}"/>
                          <TextBox x:Name="CustomizePronounsBox" Style="{StaticResource SlopInput}" MaxLength="20"
                                   Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="Your pronouns"/>
                          <TextBlock Text="A little about you" Style="{StaticResource SlopTextLabel}"/>
                          <TextBox x:Name="CustomizeBioBox" Style="{StaticResource SlopInput}" MaxLength="500" Height="54"
                                   AcceptsReturn="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto"
                                   Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="About you"/>
                          <TextBlock Text="What do you do?" Style="{StaticResource SlopTextLabel}"/>
                          <TextBox x:Name="CustomizeOccupationBox" Style="{StaticResource SlopInput}" MaxLength="80"
                                   Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="What you do"/>
                          <TextBlock Text="Time zone" Style="{StaticResource SlopTextLabel}"/>
                          <ComboBox x:Name="CustomizeTimezoneCombo" Style="{StaticResource SlopRoundComboBox}" Width="220"
                                    HorizontalAlignment="Left" Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="Your time zone"/>
                          <TextBlock Text="Languages" Style="{StaticResource SlopTextLabel}"/>
                          <ComboBox x:Name="CustomizeLanguagesCombo" Style="{StaticResource SlopRoundComboBox}" Width="220" IsEditable="True"
                                    HorizontalAlignment="Left" Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="Your languages"/>
                          <TextBlock Text="Interests" Style="{StaticResource SlopTextLabel}"/>
                          <TextBox x:Name="CustomizeInterestsBox" Style="{StaticResource SlopInput}" MaxLength="120"
                                   Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="Your interests"/>
                          <TextBlock Text="Anything else I should remember?" Style="{StaticResource SlopTextLabel}"/>
                          <TextBox x:Name="CustomizeNotesBox" Style="{StaticResource SlopInput}" MaxLength="300"
                                   Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="Anything else to remember"/>
                        </StackPanel>
                      </Border>
                      <Border Style="{StaticResource SlopBentoCard}">
                        <StackPanel>
                          <TextBlock Style="{StaticResource SlopTextHeading}"><Run Text="&#xE91F;" FontFamily="{StaticResource SlopIconFont}"/><Run Text="  Who am I?"/></TextBlock>
                          <TextBlock Text="My name" Style="{StaticResource SlopTextLabel}"/>
                          <TextBox x:Name="CustomizeNameBox" Style="{StaticResource SlopInput}" Margin="{StaticResource SlopMarginLabel}"
                                   AutomationProperties.Name="Sloppy's name"/>
                          <TextBlock Text="Colour" Style="{StaticResource SlopTextLabel}"/>
                          <ComboBox x:Name="CustomizeColourCombo" Style="{StaticResource SlopRoundComboBox}" Width="180"
                                    HorizontalAlignment="Left" Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="Your colour"/>
                          <ListBox x:Name="PersonaListBox" Height="110" Background="{StaticResource SlopBrushPanel}"
                                   Foreground="{StaticResource SlopBrushTextPrimary}" BorderBrush="{StaticResource SlopBrushBorderSubtle}"
                                   BorderThickness="1" Margin="{StaticResource SlopMarginStack}" DisplayMemberPath="Display"
                                   AutomationProperties.Name="Persona list"/>
                          <TextBlock Text="Voice" Style="{StaticResource SlopTextLabel}"/>
                          <TextBlock x:Name="PersonaPreviewVoiceText" Style="{StaticResource SlopTextCaption}"
                                     Margin="{StaticResource SlopMarginLabel}"/>
                          <TextBlock Text="Sample" Style="{StaticResource SlopTextLabel}"/>
                          <TextBlock x:Name="PersonaPreviewSampleText" Style="{StaticResource SlopTextCaption}"
                                     Margin="{StaticResource SlopMarginLabel}"/>
                          <StackPanel Orientation="Horizontal" Margin="{StaticResource SlopMarginLabel}">
                            <Button x:Name="PersonaNewButton" Content="New" Style="{StaticResource SlopButtonQuiet}"
                                    Margin="{StaticResource SlopMarginGap}" AutomationProperties.Name="New persona"/>
                            <Button x:Name="PersonaDuplicateButton" Content="Duplicate" Style="{StaticResource SlopButtonQuiet}"
                                    Margin="{StaticResource SlopMarginGap}" AutomationProperties.Name="Duplicate persona"/>
                            <Button x:Name="PersonaEditButton" Content="Edit" Style="{StaticResource SlopButtonQuiet}"
                                    Margin="{StaticResource SlopMarginGap}" AutomationProperties.Name="Edit persona"/>
                            <Button x:Name="PersonaDeleteButton" Content="Delete" Style="{StaticResource SlopButtonQuiet}"
                                    Margin="{StaticResource SlopMarginGap}" AutomationProperties.Name="Delete persona"/>
                          </StackPanel>
                          <StackPanel x:Name="PersonaEditorPanel" Visibility="Collapsed" Margin="{StaticResource SlopMarginTop}">
                            <TextBlock Text="Label" Style="{StaticResource SlopTextLabel}"/>
                            <TextBox x:Name="PersonaLabelBox" Style="{StaticResource SlopInput}"
                                     Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="Persona label"/>
                            <TextBlock Text="Tagline" Style="{StaticResource SlopTextLabel}"/>
                            <TextBox x:Name="PersonaTaglineBox" Style="{StaticResource SlopInput}"
                                     Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="Persona tagline"/>
                            <TextBlock Text="Voice" Style="{StaticResource SlopTextLabel}"/>
                            <TextBox x:Name="PersonaVoiceBox" Style="{StaticResource SlopInput}" Height="90" AcceptsReturn="True"
                                     TextWrapping="Wrap" VerticalScrollBarVisibility="Auto"
                                     Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="Persona voice"/>
                            <TextBlock x:Name="PersonaVoiceCountText" Text="0/1200" Style="{StaticResource SlopTextValue}"
                                       Margin="{StaticResource SlopMarginLabel}"/>
                            <TextBlock Text="Sample" Style="{StaticResource SlopTextLabel}"/>
                            <TextBox x:Name="PersonaSampleBox" Style="{StaticResource SlopInput}"
                                     Margin="{StaticResource SlopMarginLabel}" AutomationProperties.Name="Persona sample"/>
                            <StackPanel Orientation="Horizontal">
                              <Button x:Name="PersonaEditorSaveButton" Content="Save persona"
                                      Style="{StaticResource SlopButtonPrimary}" Margin="{StaticResource SlopMarginGap}"
                                      AutomationProperties.Name="Save persona"/>
                              <Button x:Name="PersonaEditorCancelButton" Content="Cancel"
                                      Style="{StaticResource SlopButtonQuiet}" Margin="{StaticResource SlopMarginGap}"
                                      AutomationProperties.Name="Cancel persona edit"/>
                            </StackPanel>
                          </StackPanel>
                        </StackPanel>
                      </Border>
                      <Border Style="{StaticResource SlopBentoCard}">
                        <StackPanel>
                          <TextBlock Style="{StaticResource SlopTextHeading}"><Run Text="&#xE70F;" FontFamily="{StaticResource SlopIconFont}"/><Run Text="  Your additions"/></TextBlock>
                          <TextBlock Text="Applied on top of the personality." Style="{StaticResource SlopTextCaption}"
                                     Margin="{StaticResource SlopMarginLabel}"/>
                          <TextBox x:Name="CustomizePersonaBox" Style="{StaticResource SlopInput}" Height="110" AcceptsReturn="True"
                                   TextWrapping="Wrap" VerticalScrollBarVisibility="Auto" AutomationProperties.Name="Your persona additions"/>
                          <TextBlock x:Name="PersonaOverlayCountText" Text="0/1200" Style="{StaticResource SlopTextValue}"
                                     Margin="{StaticResource SlopMarginLabel}"/>
                        </StackPanel>
                      </Border>
                      <Border Style="{StaticResource SlopBentoCard}">
                        <StackPanel>
                          <TextBlock Style="{StaticResource SlopTextHeading}"><Run Text="&#xE790;" FontFamily="{StaticResource SlopIconFont}"/><Run Text="  Chat appearance"/></TextBlock>
                          <TextBlock Text="Extra transparency for the chat surfaces. 0 keeps the readable default."
                                     Style="{StaticResource SlopTextCaption}" Margin="{StaticResource SlopMarginLabel}"/>
                          <Grid>
                            <Grid.ColumnDefinitions>
                              <ColumnDefinition Width="*"/>
                              <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Slider x:Name="ChatTransparencySlider" Grid.Column="0" Minimum="0" Maximum="0.45"
                                    TickFrequency="0.05" IsSnapToTickEnabled="True" VerticalAlignment="Center"/>
                            <TextBlock x:Name="ChatTransparencyValueText" Grid.Column="1" Text="0%" Style="{StaticResource SlopTextValue}"
                                       Width="34" TextAlignment="Right"/>
                          </Grid>
                          <Button x:Name="ChatTransparencySaveButton" Content="Save appearance" HorizontalAlignment="Left"
                                  Style="{StaticResource SlopButtonQuiet}" Margin="{StaticResource SlopMarginTop}"
                                  AutomationProperties.Name="Save chat appearance"/>
                        </StackPanel>
                      </Border>
                      <Border Style="{StaticResource SlopBentoCard}">
                        <StackPanel>
                          <Button x:Name="CustomizeSaveButton" Content="Save" HorizontalAlignment="Left"
                                  Style="{StaticResource SlopButtonPrimary}" Margin="{StaticResource SlopMarginStack}"
                                  AutomationProperties.Name="Save customization"/>
                          <TextBlock x:Name="CustomizeStatusText" Text="" Style="{StaticResource SlopTextCaption}"/>
                        </StackPanel>
                      </Border>
                      <Button x:Name="CustomizeBack" Content="Back to chat" HorizontalAlignment="Left"
                              Style="{StaticResource SlopBackButton}"/>
                    </StackPanel>
                </StackPanel>
                <StackPanel x:Name="PrivacyPanel" Visibility="Collapsed" Style="{StaticResource SlopDeckSection}">
                    <StackPanel Style="{StaticResource SlopDeckPage}">
                      <TextBlock Text="Privacy" Style="{StaticResource SlopTextPageTitle}"/>
                      <Border Style="{StaticResource SlopBentoCard}">
                        <StackPanel>
                          <TextBlock Style="{StaticResource SlopTextHeading}"><Run Text="&#xE8B7;" FontFamily="{StaticResource SlopIconFont}"/><Run Text="  Data location"/></TextBlock>
                          <TextBlock Text="Config location (read-only)" Style="{StaticResource SlopTextLabel}"/>
                          <TextBlock x:Name="DeckDataPathText" Text="unavailable" Style="{StaticResource SlopTextCaption}"
                                     IsHitTestVisible="False"/>
                        </StackPanel>
                      </Border>
                      <Border Style="{StaticResource SlopBentoCard}">
                        <StackPanel>
                          <TextBlock Style="{StaticResource SlopTextHeading}"><Run Text="&#xE774;" FontFamily="{StaticResource SlopIconFont}"/><Run Text="  Active data route"/></TextBlock>
                          <TextBlock x:Name="PrivacyRouteText" Style="{StaticResource SlopTextBody}" MaxHeight="110"
                                     Margin="{StaticResource SlopMarginLabel}"/>
                          <TextBlock x:Name="PrivacyTermsLink" Style="{StaticResource SlopTextLink}" Visibility="Collapsed"/>
                        </StackPanel>
                      </Border>
                      <Border Style="{StaticResource SlopBentoCard}">
                        <StackPanel>
                          <TextBlock Style="{StaticResource SlopTextHeading}"><Run Text="&#xE74D;" FontFamily="{StaticResource SlopIconFont}"/><Run Text="  Deletion scopes"/></TextBlock>
                          <TextBlock x:Name="PrivacyConversationCopy" Style="{StaticResource SlopTextCaption}" Margin="{StaticResource SlopMarginLabel}"/>
                          <TextBlock x:Name="PrivacySessionCopy" Style="{StaticResource SlopTextCaption}" Margin="{StaticResource SlopMarginLabel}"/>
                          <TextBlock x:Name="PrivacyLocalDataCopy" Style="{StaticResource SlopTextCaption}"/>
                        </StackPanel>
                      </Border>
                      <Border Style="{StaticResource SlopBentoCard}">
                        <StackPanel>
                          <TextBlock Style="{StaticResource SlopTextHeadingDanger}"><Run Text="&#xE74D;" FontFamily="{StaticResource SlopIconFont}"/><Run Text="  Deletion actions"/></TextBlock>
                          <TextBlock Text="These actions cannot be undone." Style="{StaticResource SlopTextCaption}"
                                     Margin="{StaticResource SlopMarginLabel}"/>
                          <Button x:Name="DeleteConversationButton" Content="Clear conversation" HorizontalAlignment="Left"
                                  Style="{StaticResource SlopButtonDanger}" Margin="{StaticResource SlopMarginLabel}"/>
                          <Button x:Name="DeleteSessionButton" Content="Delete OpenCode session" HorizontalAlignment="Left"
                                  Style="{StaticResource SlopButtonDanger}" Margin="{StaticResource SlopMarginLabel}"/>
                          <Button x:Name="DeleteLocalDataButton" Content="Clear Sloppy local data" HorizontalAlignment="Left"
                                  Style="{StaticResource SlopButtonDanger}"/>
                        </StackPanel>
                      </Border>
                      <Border Style="{StaticResource SlopBentoCard}">
                        <StackPanel>
                          <TextBlock x:Name="PrivacyStatusText" Text="" Style="{StaticResource SlopTextCaption}"/>
                        </StackPanel>
                      </Border>
                      <Button x:Name="PrivacyBack" Content="Back to chat" HorizontalAlignment="Left"
                              Style="{StaticResource SlopBackButton}"/>
                    </StackPanel>
                </StackPanel>
              </StackPanel>
            </ScrollViewer>
            <TextBlock x:Name="DeckStatusText" Grid.Row="1" Text="" Style="{StaticResource SlopTextCaption}"
                       Margin="{StaticResource SlopMarginTop}" IsHitTestVisible="False"/>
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
    <Border x:Name="ChatInputChrome" Grid.Row="3" Margin="{StaticResource SlopMarginComposer}" Padding="8" CornerRadius="{StaticResource SlopRadiusWindow}"
            Background="{StaticResource SlopBrushPlate}" BorderBrush="{StaticResource SlopBrushBorderSubtle}" BorderThickness="1">
      <StackPanel>
        <Grid>
          <Grid.ColumnDefinitions>
            <ColumnDefinition Width="*"/>
            <ColumnDefinition Width="Auto"/>
            <ColumnDefinition Width="Auto"/>
            <ColumnDefinition Width="Auto"/>
            <ColumnDefinition Width="Auto"/>
          </Grid.ColumnDefinitions>
          <TextBox x:Name="InputBox" Style="{StaticResource SlopInputComposer}"
                   AutomationProperties.Name="Message"/>
          <TextBlock x:Name="InputPlaceholder" Grid.Column="0" Text="Say something..."
                     Style="{StaticResource SlopTextPlaceholder}"/>
          <Button x:Name="MicBtn" Grid.Column="1" Content="🎤" Width="40" Style="{StaticResource SlopComposerButton}"
                  Margin="{StaticResource SlopMarginGap}" AutomationProperties.Name="Voice input"/>
          <Button x:Name="SendBtn" Grid.Column="2" Content="Send" Width="52" Style="{StaticResource SlopComposerButton}"
                  Margin="{StaticResource SlopMarginGap}" AutomationProperties.Name="Send message"/>
          <Button x:Name="StopBtn" Grid.Column="3" Content="Stop" Width="52" Visibility="Collapsed"
                  Style="{StaticResource SlopComposerButton}" Margin="{StaticResource SlopMarginGap}"
                  AutomationProperties.Name="Stop request"/>
          <Button x:Name="HushBtn" Grid.Column="4" Content="🔇" Width="40" Style="{StaticResource SlopComposerButton}"
                  Margin="{StaticResource SlopMarginGap}" AutomationProperties.Name="Stop speaking"/>
        </Grid>
      </StackPanel>
    </Border>
  </Grid>
</Window>
'@
}
