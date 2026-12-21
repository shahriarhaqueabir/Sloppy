# Four-screen first-run wizard. WPF is confined to Show-SlopOnboarding; the
# preset and markdown helpers below stay headless for tests.
$ErrorActionPreference = 'Stop'
if (-not (Get-Command Get-SlopIdentityColors -ErrorAction SilentlyContinue)) {
    throw 'Slop.Config.ps1 must be dot-sourced before Slop.Onboarding.ps1'
}

# A first-run dismissal still needs a usable default persona. Kept headless so
# the shell bootstrap can call it without opening a second window. personaText
# is the user overlay only: the preset voice is composed at request time.
function New-SlopFallbackOnboardingResult {
    param([Parameter(Mandatory)][hashtable]$Config)
    $result = @{} + (New-SlopDefaultConfig)
    foreach ($key in $Config.Keys) { if ($result.ContainsKey($key)) { $result[$key] = $Config[$key] } }
    $result.personaText = ''
    return $result
}

function Set-SlopDialogResult {
    # A click or a held Enter can arrive after the modal already closed;
    # assigning DialogResult then throws. Only a visible dialog may resolve.
    param($Dialog, [bool]$Value)
    if ($null -eq $Dialog -or -not $Dialog.IsVisible) { return }
    $Dialog.DialogResult = $Value
}

function Show-SlopOnboarding {
    param(
        [Parameter(Mandatory)][hashtable]$Config,
        [ValidateRange(1,7)][int]$StartScreen = 1
    )

    $xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Sloppy setup" Width="600" Height="470"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        ResizeMode="NoResize" WindowStartupLocation="CenterScreen">
  <Window.Resources>
    <ControlTemplate x:Key="SlopSwatchButton" TargetType="Button">
      <Border x:Name="SwatchSurface" CornerRadius="15" Background="{TemplateBinding Background}"
              BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}">
        <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
      </Border>
      <ControlTemplate.Triggers>
        <Trigger Property="IsMouseOver" Value="True">
          <Setter TargetName="SwatchSurface" Property="BorderBrush" Value="#99FFFFFF"/>
        </Trigger>
        <Trigger Property="IsKeyboardFocused" Value="True">
          <Setter TargetName="SwatchSurface" Property="BorderBrush" Value="#3B82F6"/>
        </Trigger>
      </ControlTemplate.Triggers>
    </ControlTemplate>
    <Style x:Key="SlopButton" TargetType="Button">
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="BorderBrush" Value="Transparent"/>
      <Style.Triggers>
        <Trigger Property="IsMouseOver" Value="True">
          <Setter Property="BorderBrush" Value="#77FFFFFF"/>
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
    <Style x:Key="SlopComboItem" TargetType="ComboBoxItem">
      <Setter Property="Foreground" Value="#EAEAEA"/>
      <Setter Property="Padding" Value="8,3"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBoxItem">
            <Border x:Name="Bd" Background="Transparent" CornerRadius="4" Padding="{TemplateBinding Padding}">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsHighlighted" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#334155"/>
                <Setter Property="Foreground" Value="#FFFFFF"/>
              </Trigger>
              <Trigger Property="IsSelected" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#4F46E5"/>
                <Setter Property="Foreground" Value="#FFFFFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="SlopCombo" TargetType="ComboBox">
      <!-- Dark field and popup so the dropdown never renders as a white box
           with inherited light text. Compact copy of the chat window's
           SlopRoundComboBox field: this dialog opens before that window exists. -->
      <Setter Property="Background" Value="#1E293B"/>
      <Setter Property="Foreground" Value="#EAEAEA"/>
      <Setter Property="BorderBrush" Value="#44FFFFFF"/>
      <Setter Property="ItemContainerStyle" Value="{StaticResource SlopComboItem}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBox">
            <Grid>
              <Border x:Name="Bd" CornerRadius="8" Background="{TemplateBinding Background}"
                      BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1"/>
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
                <ContentPresenter Grid.Column="0" VerticalAlignment="Center" IsHitTestVisible="False"
                                  Content="{TemplateBinding SelectionBoxItem}"
                                  ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}"
                                  ContentStringFormat="{TemplateBinding SelectionBoxItemStringFormat}"/>
                <Path Grid.Column="1" Data="M 0 0 L 4 4 L 8 0" Stroke="#B8B8C0" StrokeThickness="1.5"
                      Margin="8,0,8,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
              </Grid>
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
            <ControlTemplate.Triggers>
              <Trigger Property="IsEnabled" Value="False">
                <Setter Property="Opacity" Value="0.5"/>
              </Trigger>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="BorderBrush" Value="#77FFFFFF"/>
              </Trigger>
              <Trigger Property="IsDropDownOpen" Value="True">
                <Setter TargetName="Bd" Property="BorderBrush" Value="#A5B4FC"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>
  <Border Margin="12" CornerRadius="18" Background="#F21E293B"
          BorderBrush="#663B82F6" BorderThickness="1" Padding="18">
    <Grid>
      <Grid.RowDefinitions>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="*"/>
        <RowDefinition Height="Auto"/>
      </Grid.RowDefinitions>
      <TextBlock x:Name="StepTitle" Foreground="#EAEAEA" FontWeight="Bold" FontSize="15"
                 Margin="2,0,0,10" Text="1 of 7 - Hello there"/>
      <Grid Grid.Row="1">
        <StackPanel x:Name="Screen1" VerticalAlignment="Center">
          <Image x:Name="WelcomeArt" Width="96" Height="96" Margin="0,0,0,10" Opacity="0.92"
                 RenderOptions.BitmapScalingMode="HighQuality"/>
          <TextBlock Foreground="#EAEAEA" FontSize="15" FontWeight="SemiBold" TextWrapping="Wrap"
                     Text="Hello there, my new friend."/>
          <TextBlock Foreground="#B8B8C0" FontSize="11" TextWrapping="Wrap" Margin="0,8,0,0"
                     Text="Thank you for making me a home here. I am so glad you are here, and I cannot wait to hang out with you. But first - tell me about yourself, so I can be properly useful: who are you?"/>
        </StackPanel>
        <ScrollViewer x:Name="Screen2" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
          <StackPanel Margin="0,0,8,0">
            <TextBlock Foreground="#B8B8C0" FontSize="11" TextWrapping="Wrap" Margin="0,0,0,8"
                       Text="A few things about you - share only what you like. It stays on this PC."/>
            <TextBlock Text="What should I call you?" Foreground="#B8B8C0" FontSize="11" Margin="0,0,0,2"/>
            <TextBox x:Name="ProfileNameBox" Height="30" FontSize="12" MaxLength="40"
                     Background="#18FFFFFF" Foreground="#EAEAEA" BorderBrush="#44FFFFFF"
                     Padding="7,4" VerticalContentAlignment="Center" AutomationProperties.Name="Your name"/>
            <TextBlock Text="How do you describe yourself?" Foreground="#B8B8C0" FontSize="11" Margin="0,10,0,2"/>
            <ComboBox x:Name="ProfileGenderCombo" Style="{StaticResource SlopCombo}" Height="27" FontSize="11" Margin="0,0,0,4"
                      AutomationProperties.Name="How you describe yourself"/>
            <TextBlock Text="Pronouns" Foreground="#B8B8C0" FontSize="11" Margin="0,0,0,2"/>
            <TextBox x:Name="ProfilePronounsBox" Height="27" FontSize="11" MaxLength="20"
                     Background="#18FFFFFF" Foreground="#EAEAEA" BorderBrush="#44FFFFFF"
                     Padding="6,3" VerticalContentAlignment="Center" AutomationProperties.Name="Pronouns"/>
            <TextBlock Text="A little about you (optional)" Foreground="#B8B8C0" FontSize="11" Margin="0,10,0,2"/>
            <TextBox x:Name="ProfileBioBox" Height="54" FontSize="11" MaxLength="500" AcceptsReturn="True"
                     TextWrapping="Wrap" VerticalScrollBarVisibility="Auto"
                     Background="#18FFFFFF" Foreground="#EAEAEA" BorderBrush="#44FFFFFF" Padding="6,4"
                     AutomationProperties.Name="About you"/>
            <TextBlock Text="What do you do?" Foreground="#B8B8C0" FontSize="11" Margin="0,10,0,2"/>
            <TextBox x:Name="ProfileOccupationBox" Height="27" FontSize="11" MaxLength="80"
                     Background="#18FFFFFF" Foreground="#EAEAEA" BorderBrush="#44FFFFFF"
                     Padding="6,3" VerticalContentAlignment="Center" AutomationProperties.Name="What you do"/>
            <TextBlock Text="Time zone" Foreground="#B8B8C0" FontSize="11" Margin="0,10,0,2"/>
            <ComboBox x:Name="ProfileTimezoneBox" Style="{StaticResource SlopCombo}" Height="27" FontSize="11"
                      AutomationProperties.Name="Time zone"/>
            <TextBlock Text="Languages" Foreground="#B8B8C0" FontSize="11" Margin="0,10,0,2"/>
            <ComboBox x:Name="ProfileLanguagesBox" Style="{StaticResource SlopCombo}" Height="27" FontSize="11"
                      AutomationProperties.Name="Languages"/>
            <TextBlock Text="Interests" Foreground="#B8B8C0" FontSize="11" Margin="0,10,0,2"/>
            <TextBox x:Name="ProfileInterestsBox" Height="27" FontSize="11" MaxLength="120"
                     Background="#18FFFFFF" Foreground="#EAEAEA" BorderBrush="#44FFFFFF"
                     Padding="6,3" VerticalContentAlignment="Center" AutomationProperties.Name="Interests"/>
            <TextBlock Text="Anything else I should remember?" Foreground="#B8B8C0" FontSize="11" Margin="0,10,0,2"/>
            <TextBox x:Name="ProfileNotesBox" Height="27" FontSize="11" MaxLength="300"
                     Background="#18FFFFFF" Foreground="#EAEAEA" BorderBrush="#44FFFFFF"
                     Padding="6,3" VerticalContentAlignment="Center" AutomationProperties.Name="Anything else to remember"/>
          </StackPanel>
        </ScrollViewer>
        <ScrollViewer x:Name="Screen3" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
          <StackPanel Margin="0,0,8,0">
            <TextBlock Foreground="#B8B8C0" FontSize="11" TextWrapping="Wrap" Margin="0,0,0,8"
                       Text="Now me. What should I be called, how should I sound, and what should I look like?"/>
            <TextBlock Text="My name" Foreground="#B8B8C0" FontSize="11" Margin="0,0,0,2"/>
            <TextBox x:Name="NameBox" Height="30" FontSize="12" MaxLength="40"
                     Background="#18FFFFFF" Foreground="#EAEAEA" BorderBrush="#44FFFFFF"
                     Padding="7,4" VerticalContentAlignment="Center" AutomationProperties.Name="Sloppy's name"/>
            <TextBlock Text="My voice" Foreground="#B8B8C0" FontSize="11" Margin="0,10,0,2"/>
            <StackPanel x:Name="PresetList"/>
            <TextBlock x:Name="SampleLine" Foreground="#D6D6E0" FontSize="11" FontStyle="Italic"
                       TextWrapping="Wrap" MinHeight="34" Margin="10,6,0,8"/>
            <TextBlock Text="Anything you want to add to my personality?" Foreground="#B8B8C0" FontSize="11" Margin="0,0,0,2"/>
            <TextBox x:Name="CustomBox" Height="56" FontSize="11" AcceptsReturn="True" MaxLength="1200"
                     TextWrapping="Wrap" VerticalScrollBarVisibility="Auto"
                     Background="#18FFFFFF" Foreground="#EAEAEA" BorderBrush="#44FFFFFF"
                     Padding="7,5" ToolTip="Anything else I should remember?"
                     AutomationProperties.Name="Personality additions"/>
            <TextBlock Text="My colour" Foreground="#B8B8C0" FontSize="11" Margin="0,10,0,2"/>
            <WrapPanel x:Name="SwatchStrip" HorizontalAlignment="Left"/>
            <Ellipse x:Name="PreviewPea" Width="26" Height="26" Margin="0,10,0,0"
                     HorizontalAlignment="Left" Fill="#6366F1"/>
          </StackPanel>
        </ScrollViewer>
        <ScrollViewer x:Name="Screen4" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
          <StackPanel Margin="0,0,8,0">
            <TextBlock Foreground="#B8B8C0" FontSize="11" TextWrapping="Wrap" Margin="0,0,0,8"
                       Text="Choose where answers come from. Built-in works offline; OpenCode uses the service you set up. For a custom endpoint, open Advanced setup. Nothing leaves this PC until you opt in."/>
            <RadioButton x:Name="BrainBuiltIn" GroupName="SlopBrain" IsChecked="True"
                         Foreground="#EAEAEA" FontSize="11" Margin="0,2"
                         Content="Built-in — works offline (recommended)"/>
            <RadioButton x:Name="BrainCustom" GroupName="SlopBrain"
                         Foreground="#EAEAEA" FontSize="11" Margin="0,2"
                         Content="Custom — local OpenAI-compatible endpoint"/>
            <RadioButton x:Name="BrainOpenCodeLocal" GroupName="SlopBrain"
                         Foreground="#EAEAEA" FontSize="11" Margin="0,2"
                         Content="OpenCode — use a local provider"/>
            <RadioButton x:Name="BrainOpenCodeRemote" GroupName="SlopBrain"
                         Foreground="#EAEAEA" FontSize="11" Margin="0,2"
                         Content="OpenCode — use a remote provider (disclosure first)"/>
            <Expander Header="Advanced setup" Foreground="#B8B8C0" FontSize="11" IsExpanded="False" Margin="0,8,0,4">
              <StackPanel Margin="12,4,0,4">
                <TextBlock Text="Raw values for people who need them." Foreground="#93A4BD" FontSize="11"
                           TextWrapping="Wrap" Margin="0,0,0,6"/>
                <StackPanel x:Name="EndpointRow" Visibility="Collapsed" Margin="0,0,0,8">
                  <TextBox x:Name="EndpointBox" Height="28" FontSize="11" MaxLength="200"
                           Background="#18FFFFFF" Foreground="#EAEAEA" BorderBrush="#44FFFFFF"
                           Padding="6,3" VerticalContentAlignment="Center"
                           AutomationProperties.Name="Endpoint URL"
                           ToolTip="Local http URL, for example http://127.0.0.1:11434"/>
                  <TextBox x:Name="ModelBox" Height="28" FontSize="11" MaxLength="120" Margin="0,6,0,0"
                           Background="#18FFFFFF" Foreground="#EAEAEA" BorderBrush="#44FFFFFF"
                           Padding="6,3" VerticalContentAlignment="Center" ToolTip="Model name"
                           AutomationProperties.Name="Model name"/>
                </StackPanel>
                <StackPanel x:Name="OpenCodeRow" Visibility="Collapsed" Margin="0,0,0,8">
                  <TextBox x:Name="ProviderBox" Height="27" FontSize="11" MaxLength="80"
                           Background="#18FFFFFF" Foreground="#EAEAEA" BorderBrush="#44FFFFFF"
                           Padding="6,3" VerticalContentAlignment="Center" ToolTip="Provider, for example Ollama"
                           AutomationProperties.Name="Provider"/>
                  <TextBox x:Name="RouteModelBox" Height="27" FontSize="11" MaxLength="120" Margin="0,5,0,0"
                           Background="#18FFFFFF" Foreground="#EAEAEA" BorderBrush="#44FFFFFF"
                           Padding="6,3" VerticalContentAlignment="Center" ToolTip="Model"
                           AutomationProperties.Name="Model"/>
                  <TextBox x:Name="AgentBox" Height="27" FontSize="11" MaxLength="80" Margin="0,5,0,0"
                           Background="#18FFFFFF" Foreground="#EAEAEA" BorderBrush="#44FFFFFF"
                           Padding="6,3" VerticalContentAlignment="Center" ToolTip="OpenCode agent id"
                           AutomationProperties.Name="Agent id"/>
                  <ComboBox x:Name="ProfileCombo" Style="{StaticResource SlopCombo}" Height="27" FontSize="11" Margin="0,5,0,0"
                            ToolTip="Capability profile" AutomationProperties.Name="Capability profile"/>
                  <TextBlock x:Name="EffectiveModelText" Foreground="#B8B8C0" FontSize="11"
                             Margin="0,5,0,0" TextWrapping="Wrap"/>
                  <Button x:Name="TermsButton" Content="Read the data route and provider terms"
                          Style="{StaticResource SlopButton}" Background="#22FFFFFF"
                          Foreground="#EAEAEA" FontSize="11" HorizontalAlignment="Left"
                          Padding="8,3" Margin="0,8,0,0"/>
                </StackPanel>
              </StackPanel>
            </Expander>
          </StackPanel>
        </ScrollViewer>
        <ScrollViewer x:Name="Screen5" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
          <StackPanel Margin="0,0,8,0">
            <TextBlock Foreground="#B8B8C0" FontSize="11" TextWrapping="Wrap" Margin="0,0,0,8"
                       Text="How should I listen? Voice input is transcribed on this PC and off by default. You can pick my spoken voice later in Settings."/>
            <CheckBox x:Name="VoiceEnabledCheck" Foreground="#B8B8C0" FontSize="11" Margin="0,2,0,4"
                      Content="Enable voice input (local transcription, off by default)"/>
            <ComboBox x:Name="VoiceLanguageCombo" Style="{StaticResource SlopCombo}" Height="26" FontSize="11" Width="120"
                      HorizontalAlignment="Left" ToolTip="Whisper language" AutomationProperties.Name="Whisper language"/>
            <TextBlock x:Name="VoiceReadyText" Foreground="#93A4BD" FontSize="11" TextWrapping="Wrap"
                       Margin="0,5,0,0" Text="Whisper readiness: checking"/>
          </StackPanel>
        </ScrollViewer>
        <ScrollViewer x:Name="Screen6" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
          <StackPanel Margin="0,0,8,0">
            <TextBlock Foreground="#B8B8C0" FontSize="11" TextWrapping="Wrap" Margin="0,0,0,8"
                       Text="What may I touch? Switch on only what you want me to reach."/>
            <StackPanel x:Name="AbilitiesList"/>
          </StackPanel>
        </ScrollViewer>
        <ScrollViewer x:Name="Screen7" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
          <StackPanel Margin="0,0,8,0">
            <TextBlock Text="That is me. Here is the fast tour." Foreground="#EAEAEA" FontSize="14" FontWeight="SemiBold" Margin="0,0,0,8"/>
            <TextBlock x:Name="TutorialText" Foreground="#B8B8C0" FontSize="11" TextWrapping="Wrap"
                       Text="Talk to me in ordinary words - I answer, and I use real tools when a question is about your machine.&#10;The mic transcribes locally; Send, Stop and Hush sit beside the box.&#10;The menu button in the chat opens my deck: Settings, Customize, Privacy, Tools, Control, Exit.&#10;In Customize you can make your own voice personas; in Settings you pick my spoken voice.&#10;I remember: say /remember &lt;something&gt; and I keep it in long-term memory.&#10;&quot;Sloppy, shutdown&quot; (then yes) leaves cleanly."/>
          </StackPanel>
        </ScrollViewer>
      </Grid>
      <DockPanel Grid.Row="2" Margin="0,12,0,0" LastChildFill="False">
        <TextBlock x:Name="ErrorText" DockPanel.Dock="Left" Foreground="#FCA5A5" FontSize="10"
                   TextWrapping="Wrap" MaxWidth="320" VerticalAlignment="Center"/>
        <StackPanel DockPanel.Dock="Right" Orientation="Horizontal">
          <Button x:Name="CloseBtn" Content="Cancel" Style="{StaticResource SlopButton}"
                  Background="#22FFFFFF" Foreground="#EAEAEA" FontSize="11"
                  Padding="10,4" Margin="0,0,6,0"/>
          <Button x:Name="BackBtn" Content="Back" Style="{StaticResource SlopButton}"
                  Background="#22FFFFFF" Foreground="#EAEAEA" FontSize="11"
                  Padding="10,4" Margin="0,0,6,0"/>
          <Button x:Name="NextBtn" Content="Next" Style="{StaticResource SlopButton}"
                  Background="#3B82F6" Foreground="White" FontSize="11"
                  FontWeight="SemiBold" Padding="12,4"/>
        </StackPanel>
      </DockPanel>
    </Grid>
  </Border>
</Window>
'@
    $dlg = [System.Windows.Markup.XamlReader]::Parse($xaml)
    if (Get-Command Set-SlopWindowIcon -ErrorAction SilentlyContinue) { Set-SlopWindowIcon -Target $dlg }
    # WPF refuses Owner when the owner window has not been shown yet. First run
    # opens the wizard before the shell window, so only attach when it is safe.
    if ($window -and $window.IsVisible) { $dlg.Owner = $window }

    $script:SlopOnboardingDialog = $dlg
    $script:SlopOnboardingScreen = $StartScreen
    $script:SlopOnboardingResult = $null
    $script:SelectedColor = if ($Config.color) { [string]$Config.color } else { 'ocean' }
    $script:SelectedPreset = if ($Config.personality) { [string]$Config.personality } else { 'calm' }

    $NameBox = $dlg.FindName('NameBox')
    $WelcomeArt = $dlg.FindName('WelcomeArt')
    $ProfileNameBox = $dlg.FindName('ProfileNameBox')
    $ProfileGenderCombo = $dlg.FindName('ProfileGenderCombo')
    $ProfilePronounsBox = $dlg.FindName('ProfilePronounsBox')
    $ProfileBioBox = $dlg.FindName('ProfileBioBox')
    $ProfileOccupationBox = $dlg.FindName('ProfileOccupationBox')
    $ProfileTimezoneBox = $dlg.FindName('ProfileTimezoneBox')
    $ProfileLanguagesBox = $dlg.FindName('ProfileLanguagesBox')
    $ProfileInterestsBox = $dlg.FindName('ProfileInterestsBox')
    $ProfileNotesBox = $dlg.FindName('ProfileNotesBox')
    $AbilitiesList = $dlg.FindName('AbilitiesList')
    $SwatchStrip = $dlg.FindName('SwatchStrip')
    # Event handlers cannot close over function locals, so the two live-preview
    # controls are published to script scope before any handler is registered.
    $script:PreviewPea = $dlg.FindName('PreviewPea')
    $PresetList = $dlg.FindName('PresetList')
    $script:SampleLine = $dlg.FindName('SampleLine')
    $CustomBox = $dlg.FindName('CustomBox')
    $EndpointRow = $dlg.FindName('EndpointRow')
    $EndpointBox = $dlg.FindName('EndpointBox')
    $ModelBox = $dlg.FindName('ModelBox')
    $OpenCodeRow = $dlg.FindName('OpenCodeRow')
    $BrainBuiltIn = $dlg.FindName('BrainBuiltIn')
    $BrainCustom = $dlg.FindName('BrainCustom')
    $BrainOpenCodeLocal = $dlg.FindName('BrainOpenCodeLocal')
    $BrainOpenCodeRemote = $dlg.FindName('BrainOpenCodeRemote')
    $ProviderBox = $dlg.FindName('ProviderBox')
    $RouteModelBox = $dlg.FindName('RouteModelBox')
    $AgentBox = $dlg.FindName('AgentBox')
    $ProfileCombo = $dlg.FindName('ProfileCombo')
    $EffectiveModelText = $dlg.FindName('EffectiveModelText')
    $VoiceEnabledCheck = $dlg.FindName('VoiceEnabledCheck')
    $VoiceLanguageCombo = $dlg.FindName('VoiceLanguageCombo')
    $VoiceReadyText = $dlg.FindName('VoiceReadyText')
    $StepTitle = $dlg.FindName('StepTitle')
    $ErrorText = $dlg.FindName('ErrorText')
    $BackBtn = $dlg.FindName('BackBtn')
    $NextBtn = $dlg.FindName('NextBtn')
    $CloseBtn = $dlg.FindName('CloseBtn')

    $defaults = New-SlopDefaultConfig
    $NameBox.Text = if ($Config.name) { [string]$Config.name } else { [string]$defaults.name }
    $userProfile = Read-SlopProfile
    $ProfileNameBox.Text = [string]$userProfile.displayName
    foreach ($gender in @('man', 'woman', 'diverse', 'prefer-not-to-say')) { $ProfileGenderCombo.Items.Add($gender) | Out-Null }
    $ProfileGenderCombo.SelectedItem = if ($userProfile.gender) { [string]$userProfile.gender } else { 'prefer-not-to-say' }
    $ProfilePronounsBox.Text = [string]$userProfile.pronouns
    $ProfileBioBox.Text = [string]$userProfile.bio
    $ProfileOccupationBox.Text = [string]$userProfile.occupation
    # Dropdowns: system time zones, and the same language suggestions the deck uses.
    foreach ($zone in @([TimeZoneInfo]::GetSystemTimeZones() | ForEach-Object { [string]$_.Id } | Sort-Object)) {
        $ProfileTimezoneBox.Items.Add($zone) | Out-Null
    }
    $savedTimezone = [string]$userProfile.timezone
    if ([string]::IsNullOrWhiteSpace($savedTimezone)) { $savedTimezone = [TimeZoneInfo]::Local.Id }
    if (-not $ProfileTimezoneBox.Items.Contains($savedTimezone)) { $ProfileTimezoneBox.Items.Add($savedTimezone) | Out-Null }
    $ProfileTimezoneBox.SelectedItem = $savedTimezone
    foreach ($language in @(Get-SlopProfileLanguageChoices)) { $ProfileLanguagesBox.Items.Add($language) | Out-Null }
    $savedLanguages = [string]$userProfile.languages
    if (-not [string]::IsNullOrWhiteSpace($savedLanguages) -and -not $ProfileLanguagesBox.Items.Contains($savedLanguages)) {
        # A saved multi-language value is preserved even though the wizard picks one.
        $ProfileLanguagesBox.Items.Add($savedLanguages) | Out-Null
    }
    if ([string]::IsNullOrWhiteSpace($savedLanguages)) { $ProfileLanguagesBox.SelectedIndex = 0 }
    else { $ProfileLanguagesBox.SelectedItem = $savedLanguages }
    $ProfileInterestsBox.Text = [string]$userProfile.interests
    $ProfileNotesBox.Text = [string]$userProfile.notes
    # A handler cannot close over a local, so the pronouns field is published.
    $script:ProfilePronounsBox = $ProfilePronounsBox
    $ProfileGenderCombo.Add_SelectionChanged({
        param($s, $e)
        $pronouns = switch ([string]$s.SelectedItem) { 'man' { 'he/him' } 'woman' { 'she/her' } 'diverse' { 'they/them' } default { '' } }
        if ($pronouns -and $script:ProfilePronounsBox) { $script:ProfilePronounsBox.Text = $pronouns }
    })
    $artPath = Join-Path (Get-SlopAppRoot) 'assets\sloppy.png'
    if (Test-Path -LiteralPath $artPath) {
        $WelcomeArt.Source = [System.Windows.Media.Imaging.BitmapImage]::new([Uri]$artPath)
    } else {
        $WelcomeArt.Visibility = 'Collapsed'
    }
    $abilityLabels = @{
        workspaceFiles  = 'Read files in my workspace'
        webAccess       = 'Browse the web'
        shellCommands   = 'Run shell commands'
        skillsPlugins   = 'Use skills and plugins'
        subagentsTasks  = 'Start subagents and tasks'
        externalFolders = 'Read folders outside my workspace'
        systemTools     = 'Check system info (time, CPU, battery, ports)'
    }
    $savedToggles = if ($Config.capabilityToggles) { $Config.capabilityToggles } else { @{} }
    foreach ($key in ((Get-SlopCapabilityToggleMap).Keys | Sort-Object)) {
        $toggleBox = New-Object System.Windows.Controls.CheckBox
        $toggleBox.Content = if ($abilityLabels.ContainsKey($key)) { $abilityLabels[$key] } else { $key }
        $toggleBox.Tag = $key
        $toggleBox.Foreground = [System.Windows.Media.Brushes]::White
        $toggleBox.FontSize = 11
        $toggleBox.Margin = [System.Windows.Thickness]::new(10, 2, 0, 2)
        $toggleBox.IsChecked = [bool]$savedToggles[$key]
        $AbilitiesList.Children.Add($toggleBox) | Out-Null
    }
    $CustomBox.Text = Read-SlopUserPersona
    $EndpointBox.Text = if ($Config.endpointUrl) { [string]$Config.endpointUrl } else { [string]$defaults.endpointUrl }
    $ModelBox.Text = if ($Config.modelName) { [string]$Config.modelName } elseif ($Config.model) { [string]$Config.model } else { [string]$defaults.modelName }
    $ProviderBox.Text = if ($Config.provider) { [string]$Config.provider } else { [string]$defaults.provider }
    $RouteModelBox.Text = if ($Config.model) { [string]$Config.model } else { Get-SlopTierDefaultModel -TierId 'tier-2' }
    $AgentBox.Text = if ($Config.agentId) { [string]$Config.agentId } else { 'sloppy' }
    foreach ($profile in Get-SlopCapabilityProfiles) { $ProfileCombo.Items.Add($profile) | Out-Null }
    $ProfileCombo.SelectedItem = if ($Config.capabilityProfile) { [string]$Config.capabilityProfile } else { 'companion' }
    $VoiceEnabledCheck.IsChecked = [bool]$Config.voiceEnabled
    foreach ($language in Get-SlopWhisperLanguages) { $VoiceLanguageCombo.Items.Add($language) | Out-Null }
    $VoiceLanguageCombo.SelectedItem = if ($Config.whisperLanguage) { [string]$Config.whisperLanguage } else { 'auto' }
    $VoiceReadyText.Text = 'Whisper readiness: ' + (Get-SlopVoiceReadinessText -Config $Config)

    $titles = @(
        '1 of 7 - Hello there',
        '2 of 7 - Who are you?',
        '3 of 7 - Who am I?',
        '4 of 7 - Where do answers come from?',
        '5 of 7 - How should I listen?',
        '6 of 7 - What may I touch?',
        '7 of 7 - Getting started'
    )

    function Set-SlopWizardScreen {
        param([int]$Number)
        $script:SlopOnboardingScreen = $Number
        for ($i = 1; $i -le 7; $i++) {
            $screen = $dlg.FindName("Screen$i")
            if ($screen) { $screen.Visibility = if ($i -eq $Number) { 'Visible' } else { 'Collapsed' } }
        }
        $StepTitle.Text = $titles[$Number - 1]
        $ErrorText.Text = ''
        $BackBtn.IsEnabled = ($Number -gt 1)
        $NextBtn.Content = if ($Number -eq 7) { 'Start chatting' } else { 'Next' }
    }

    foreach ($entry in (Get-SlopIdentityColors).GetEnumerator() | Sort-Object Key) {
        $key = [string]$entry.Key
        $swatch = New-Object System.Windows.Controls.Button
        $swatch.Width = 30; $swatch.Height = 30; $swatch.Template = $dlg.Resources['SlopSwatchButton']
        $swatch.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString([string]$entry.Value)
        $swatch.Margin = [System.Windows.Thickness]::new(0,0,8,8)
        $swatch.Cursor = 'Hand'; $swatch.ToolTip = $key; $swatch.Tag = $key
        $swatch.Style = $dlg.Resources['SlopButton']
        $swatch.Add_Click({ param($s,$e)
            $script:SelectedColor = [string]$s.Tag
            $script:PreviewPea.Fill = [System.Windows.Media.BrushConverter]::new().ConvertFromString((Get-SlopIdentityColor -ColorKey $script:SelectedColor))
        })
        $SwatchStrip.Children.Add($swatch) | Out-Null
    }
    $script:PreviewPea.Fill = [System.Windows.Media.BrushConverter]::new().ConvertFromString((Get-SlopIdentityColor -ColorKey $script:SelectedColor))

    foreach ($preset in Get-SlopPersonaPresets) {
        $id = [string]$preset.Id
        $radio = New-Object System.Windows.Controls.RadioButton
        $radio.GroupName = 'SlopPreset'
        $radio.Content = "$($preset.Label) - $($preset.Tagline)"
        $radio.Tag = $id
        $radio.Foreground = [System.Windows.Media.Brushes]::White
        $radio.FontSize = 11
        $radio.Margin = [System.Windows.Thickness]::new(10,2,0,2)
        $radio.IsChecked = ($id -eq $script:SelectedPreset)
        $radio.Add_Checked({ param($s,$e)
            $script:SelectedPreset = [string]$s.Tag
            $sample = Get-SlopPersonaPresets | Where-Object { $_.Id -eq $script:SelectedPreset } | Select-Object -First 1
            if ($sample) { $script:SampleLine.Text = $sample.Sample }
        })
        $PresetList.Children.Add($radio) | Out-Null
    }
    $initialSample = Get-SlopPersonaPresets | Where-Object { $_.Id -eq $script:SelectedPreset } | Select-Object -First 1
    if ($initialSample) { $script:SampleLine.Text = $initialSample.Sample }

    function Update-SlopBrainFields {
        if ($BrainCustom.IsChecked) {
            $EndpointRow.Visibility = 'Visible'
            $OpenCodeRow.Visibility = 'Collapsed'
        }
        elseif ($BrainOpenCodeLocal.IsChecked -or $BrainOpenCodeRemote.IsChecked) {
            $EndpointRow.Visibility = 'Collapsed'
            $OpenCodeRow.Visibility = 'Visible'
        }
        else {
            $EndpointRow.Visibility = 'Collapsed'
            $OpenCodeRow.Visibility = 'Collapsed'
        }
        $cfg = @{} + (New-SlopDefaultConfig)
        $cfg.agent = @{}
        $cfg.model = [string]$RouteModelBox.Text
        $agentStub = @{ model = [string]$RouteModelBox.Text }
        $EffectiveModelText.Text = 'Effective model: ' + (Resolve-SlopEffectiveModel -Agent $agentStub -Config $cfg)
    }
    foreach ($r in @($BrainBuiltIn,$BrainCustom,$BrainOpenCodeLocal,$BrainOpenCodeRemote)) {
        $r.Add_Checked({ param($s,$e) Update-SlopBrainFields })
    }
    Update-SlopBrainFields

    $TermsButton = $dlg.FindName('TermsButton')
    $TermsButton.Add_Click({ param($s,$e)
        if (Get-Command Show-SlopDisclosure -ErrorAction SilentlyContinue) {
            $kind = if ($BrainOpenCodeRemote.IsChecked) { 'opencode-remote' } else { 'opencode-local' }
            # No verified provider terms URL is bundled. An empty value makes the
            # disclosure state plainly that retention/training terms are unknown.
            Show-SlopDisclosure -Route @{ Kind=$kind; Provider=[string]$ProviderBox.Text; Model=[string]$RouteModelBox.Text } | Out-Null
        }
    })

    function Get-SlopWizardConfig {
        $result = @{} + (New-SlopDefaultConfig)
        $result.name = $NameBox.Text.Trim()
        $result.ownerName = $ProfileNameBox.Text.Trim()
        $result.profile = @{
            displayName = $ProfileNameBox.Text.Trim()
            gender      = [string]$ProfileGenderCombo.SelectedItem
            pronouns    = $ProfilePronounsBox.Text.Trim()
            bio         = $ProfileBioBox.Text.Trim()
            occupation  = $ProfileOccupationBox.Text.Trim()
            timezone    = $ProfileTimezoneBox.Text.Trim()
            languages   = $ProfileLanguagesBox.Text.Trim()
            interests   = $ProfileInterestsBox.Text.Trim()
            notes       = $ProfileNotesBox.Text.Trim()
        }
        $toggles = @{}
        foreach ($toggleBox in @($AbilitiesList.Children)) {
            if ($toggleBox -is [System.Windows.Controls.CheckBox]) { $toggles[[string]$toggleBox.Tag] = [bool]$toggleBox.IsChecked }
        }
        $result.capabilityToggles = $toggles
        $result.color = $script:SelectedColor
        $result.personality = $script:SelectedPreset
        $result.autostart = [bool]$Config.autostart
        $result.voiceEnabled = [bool]$VoiceEnabledCheck.IsChecked
        $result.whisperLanguage = ([string]$VoiceLanguageCombo.SelectedItem).Trim().ToLowerInvariant()

        if ($BrainCustom.IsChecked) {
            $result.brain = 'custom'
            $result.endpointUrl = $EndpointBox.Text.Trim()
            $result.model = $ModelBox.Text.Trim()
            $result.modelName = $ModelBox.Text.Trim()
        }
        elseif ($BrainOpenCodeLocal.IsChecked -or $BrainOpenCodeRemote.IsChecked) {
            $result.brain = 'opencode'
            $result.providerLocality = if ($BrainOpenCodeLocal.IsChecked) { 'local' } else { 'remote' }
            $result.termsUrl = ''
            $result.provider = $ProviderBox.Text.Trim()
            $result.model = $RouteModelBox.Text.Trim()
            $result.modelName = $RouteModelBox.Text.Trim()
            $result.agentId = $AgentBox.Text.Trim()
            $result.agent = @{}
            $result.capabilityProfile = [string]$ProfileCombo.SelectedItem
            $result.openCodeBaseUrl = if ($Config.openCodeBaseUrl) { [string]$Config.openCodeBaseUrl } else { 'http://127.0.0.1:28894' }
            $serviceJson = Join-Path $env:USERPROFILE '.config/opencode/service.json'
            $result.serviceConfigPath = if (Test-Path -LiteralPath $serviceJson) { $serviceJson } else { '' }
        }
        else {
            $result.brain = 'builtin'
        }
        # persona.md holds only the user's own additions; the personality voice
        # is applied from config.personality when the prompt is built.
        $result.personaText = [string]$CustomBox.Text
        return $result
    }

    function Test-SlopWizardStep {
        param([int]$Number)
        if ($Number -eq 2) {
            $name = $ProfileNameBox.Text.Trim()
            if ([string]::IsNullOrWhiteSpace($name) -or $name.Length -gt 40) {
                return 'Tell me what to call you (1-40 characters).'
            }
        }
        if ($Number -eq 3) {
            $name = $NameBox.Text.Trim()
            if ([string]::IsNullOrWhiteSpace($name) -or $name.Length -gt 40) {
                return 'Give me a name between 1 and 40 characters.'
            }
        }
        if ($Number -eq 4) {
            $candidate = Get-SlopWizardConfig
            $check = Test-SlopConfig -Config $candidate
            if (-not $check.Ok) { return ($check.Errors -join '; ') }
            if ($candidate.brain -eq 'custom' -and [string]::IsNullOrWhiteSpace($candidate.model)) {
                return 'Enter the model name your local server expects.'
            }
            if ($candidate.brain -eq 'opencode' -and [string]::IsNullOrWhiteSpace($candidate.model)) {
                return 'Enter the provider model name so the badge can name the real route.'
            }
        }
        return $null
    }

    function Move-SlopWizard {
        param([int]$Delta)
        if ($Delta -gt 0) {
            $problem = Test-SlopWizardStep -Number $script:SlopOnboardingScreen
            if ($problem) { $ErrorText.Text = $problem; return }
            if ($script:SlopOnboardingScreen -eq 7) {
                $script:SlopOnboardingResult = Get-SlopWizardConfig
                Set-SlopDialogResult -Dialog $dlg -Value $true
                return
            }
            Set-SlopWizardScreen -Number ($script:SlopOnboardingScreen + 1)
            return
        }
        if ($script:SlopOnboardingScreen -gt 1) { Set-SlopWizardScreen -Number ($script:SlopOnboardingScreen - 1) }
    }

    $NextBtn.Add_Click({ param($s,$e) Move-SlopWizard -Delta 1 })
    $BackBtn.Add_Click({ param($s,$e) Move-SlopWizard -Delta -1 })
    $CloseBtn.Add_Click({ param($s,$e) $script:SlopOnboardingResult = $null; Set-SlopDialogResult -Dialog $dlg -Value $false })
    $dlg.Add_KeyDown({ param($s,$e)
        if ($e.Key -eq [System.Windows.Input.Key]::Escape) { $script:SlopOnboardingResult = $null; Set-SlopDialogResult -Dialog $dlg -Value $false; $e.Handled = $true; return }
        if ($e.Key -eq [System.Windows.Input.Key]::Enter) {
            # Multiline instructions keep Enter as a newline; every other
            # control commits the current screen.
            $focused = [System.Windows.Input.Keyboard]::FocusedElement
            if ($focused -eq $CustomBox -or $focused -eq $ProfileBioBox) { return }
            Move-SlopWizard -Delta 1
            $e.Handled = $true
        }
    })

    Set-SlopWizardScreen -Number $StartScreen
    $accepted = $dlg.ShowDialog()
    if ($accepted -and $script:SlopOnboardingResult) { return $script:SlopOnboardingResult }
    return $null
}
