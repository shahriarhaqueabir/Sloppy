# tools/showcase.ps1
# Deterministic showcase director for Sloppy.
#
# Drives the real Sloppy app through a fixed cue sheet of state changes, tricks,
# orb patterns and feel states so you can screenshot or record short clips.
# The app is launched fresh with SLOP_DEBUG_SIGNALS=1 so colour/state scenes work.
#
# Usage:
#   pwsh -NoProfile -File tools\showcase.ps1                # full run, auto pace
#   pwsh -NoProfile -File tools\showcase.ps1 -Manual         # Enter advances each scene
#   pwsh -NoProfile -File tools\showcase.ps1 -Scene spin     # one scene
#   pwsh -NoProfile -File tools\showcase.ps1 -Loop           # repeat forever
#   pwsh -NoProfile -File tools\showcase.ps1 -Speed 1.5      # faster holds
#   pwsh -NoProfile -File tools\showcase.ps1 -CaptureDir assets\showcase
#   pwsh -NoProfile -File tools\showcase.ps1 -Set reel      # 60 s marketing reel (loops)
#   pwsh -NoProfile -File tools\showcase.ps1 -Set reel -Once
#   pwsh -NoProfile -File tools\showcase.ps1 -List           # print the cue sheet
#   pwsh -NoProfile -File tools\showcase.ps1 -NoStart        # reuse a running app
param(
    [string]$Scene = '',
    [ValidateSet('full','reel')][string]$Set = 'full',
    [switch]$Once,
    [switch]$Loop,
    [switch]$Manual,
    [double]$Speed = 1.0,
    [string]$CaptureDir = '',
    [switch]$NoStart,
    [switch]$NoDebugSignals,
    [switch]$List
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$app  = Join-Path $repo 'src\Slop.ps1'

# ---------------------------------------------------------------------------
# Cue sheet. Each scene: Name, Title, Cmds (chat commands), Hold (seconds).
# Keep holds >= trick duration (3-5s) so a trick can finish before the next cue.
# ---------------------------------------------------------------------------
$scenes = @(
    @{ Name='idle';         Title='Idle - breathing';              Cmds=@();                                  Hold=4  }
    @{ Name='thinking';     Title='Thinking (blue)';               Cmds=@('/signal thinking');                Hold=4  }
    @{ Name='working';      Title='Working (blue)';                Cmds=@('/signal working');                 Hold=4  }
    @{ Name='tool';         Title='Tool executing (blue)';         Cmds=@('/signal tool');                    Hold=4  }
    @{ Name='success';      Title='Success (green)';               Cmds=@('/signal success');                 Hold=4  }
    @{ Name='error';        Title='Error (red shake)';             Cmds=@('/signal error');                   Hold=5  }
    @{ Name='critical';     Title='Critical (red, re-pulses)';     Cmds=@('/signal critical');                Hold=6  }
    @{ Name='approval';     Title='Approval (amber rock)';         Cmds=@('/signal approval');                Hold=5  }
    @{ Name='stalled';      Title='Stalled (amber sway)';          Cmds=@('/signal stalled');                 Hold=5  }
    @{ Name='warning';      Title='Warning (amber glance)';        Cmds=@('/signal warning');                 Hold=4  }
    @{ Name='cancelled';    Title='Cancelled (red deflate)';       Cmds=@('/signal cancelled');               Hold=4  }
    @{ Name='idle-reset';   Title='Back to idle';                  Cmds=@('/signal idle');                    Hold=3  }

    @{ Name='trick-jump';    Title='Trick: jump';                 Cmds=@('/jump');      Hold=4 }
    @{ Name='trick-dance';   Title='Trick: dance';                Cmds=@('/dance');     Hold=4 }
    @{ Name='trick-spin';    Title='Trick: spin';                 Cmds=@('/spin');      Hold=4 }
    @{ Name='trick-wave';    Title='Trick: wave';                 Cmds=@('/wave');      Hold=5 }
    @{ Name='trick-nod';     Title='Trick: nod';                  Cmds=@('/nod');       Hold=4 }
    @{ Name='trick-no';      Title='Trick: no';                   Cmds=@('/no');        Hold=4 }
    @{ Name='trick-wiggle';  Title='Trick: wiggle';               Cmds=@('/wiggle');    Hold=6 }
    @{ Name='trick-bow';     Title='Trick: bow';                  Cmds=@('/bow');       Hold=4 }
    @{ Name='trick-startle'; Title='Trick: startle';              Cmds=@('/startle');   Hold=4 }
    @{ Name='trick-sleepy';  Title='Trick: sleepy';               Cmds=@('/sleepy');    Hold=4 }
    @{ Name='trick-peekaboo';Title='Trick: peekaboo';             Cmds=@('/peekaboo');  Hold=4 }
    @{ Name='trick-celebrate';Title='Trick: celebrate';           Cmds=@('/celebrate'); Hold=4 }
    @{ Name='trick-flip';    Title='Trick: flip';                 Cmds=@('/flip');      Hold=4 }
    @{ Name='trick-stretch'; Title='Trick: stretch';              Cmds=@('/stretch');   Hold=4 }
    @{ Name='trick-squish';  Title='Trick: squish';               Cmds=@('/squish');    Hold=4 }
    @{ Name='trick-beckon';  Title='Trick: beckon';               Cmds=@('/beckon');    Hold=4 }
    @{ Name='trick-pop';     Title='Trick: pop';                  Cmds=@('/pop');       Hold=4 }
    @{ Name='trick-heartbeat';Title='Trick: heartbeat';           Cmds=@('/heartbeat'); Hold=6 }
    @{ Name='trick-saturn';  Title='Trick: saturn';               Cmds=@('/saturn');    Hold=6 }
    @{ Name='trick-tornado'; Title='Trick: tornado';              Cmds=@('/tornado');   Hold=6 }
    @{ Name='trick-rosette'; Title='Trick: rosette';              Cmds=@('/rosette');   Hold=6 }
    @{ Name='trick-lotus';   Title='Trick: lotus';                Cmds=@('/lotus');     Hold=6 }
    @{ Name='trick-weave';   Title='Trick: weave';                Cmds=@('/weave');     Hold=6 }
    @{ Name='trick-bloom';   Title='Trick: bloom';                Cmds=@('/bloom');     Hold=6 }
    @{ Name='trick-comet';   Title='Trick: comet';                Cmds=@('/comet');     Hold=6 }
    @{ Name='trick-strobe';  Title='Trick: strobe';               Cmds=@('/strobe');    Hold=6 }
    @{ Name='trick-cascade'; Title='Trick: cascade';              Cmds=@('/cascade');   Hold=6 }

    @{ Name='orb-heart';     Title='Orbs: heart';                 Cmds=@('/orb heart');      Hold=6 }
    @{ Name='orb-flower';    Title='Orbs: flower';                Cmds=@('/orb flower');     Hold=6 }
    @{ Name='orb-vortex';    Title='Orbs: vortex';                Cmds=@('/orb vortex');     Hold=6 }
    @{ Name='orb-rose';      Title='Orbs: spiro-rose';            Cmds=@('/orb spiro-rose'); Hold=6 }
    @{ Name='orb-burst';     Title='Orbs: burst';                 Cmds=@('/orb burst');      Hold=6 }
    @{ Name='orb-star';      Title='Orbs: star';                  Cmds=@('/orb star');       Hold=6 }
    @{ Name='orb-figure8';   Title='Orbs: figure8';               Cmds=@('/orb figure8');    Hold=6 }
    @{ Name='orb-helix';     Title='Orbs: helix';                 Cmds=@('/orb helix');      Hold=6 }
    @{ Name='orb-wave';      Title='Orbs: wave';                  Cmds=@('/orb wave');       Hold=6 }
    @{ Name='orb-diamond';   Title='Orbs: diamond';               Cmds=@('/orb diamond');    Hold=6 }
    @{ Name='orb-list';      Title='Orbs: catalog';               Cmds=@('/orbs');           Hold=4 }

    @{ Name='feel-happy';       Title='Feel: happy';              Cmds=@('/feel happy');       Hold=4 }
    @{ Name='feel-curious';     Title='Feel: curious';            Cmds=@('/feel curious');     Hold=4 }
    @{ Name='feel-surprised';   Title='Feel: surprised';          Cmds=@('/feel surprised');   Hold=4 }
    @{ Name='feel-confused';    Title='Feel: confused';           Cmds=@('/feel confused');    Hold=4 }
    @{ Name='feel-sad';         Title='Feel: sad';                Cmds=@('/feel sad');         Hold=5 }
    @{ Name='feel-frustrated';  Title='Feel: frustrated';         Cmds=@('/feel frustrated');  Hold=4 }
    @{ Name='feel-sleepy';      Title='Feel: sleepy';             Cmds=@('/feel sleepy');      Hold=5 }
    @{ Name='feel-excited';     Title='Feel: excited';            Cmds=@('/feel excited');     Hold=4 }
    @{ Name='feel-listening';   Title='Feel: listening';          Cmds=@('/feel listening');   Hold=4 }
    @{ Name='feel-deep';        Title='Feel: deep-reasoning';     Cmds=@('/feel deep-reasoning'); Hold=4 }
    @{ Name='feel-searching';   Title='Feel: searching';          Cmds=@('/feel searching');   Hold=4 }
    @{ Name='feel-processing';  Title='Feel: processing';         Cmds=@('/feel processing');  Hold=4 }
    @{ Name='feel-generating';  Title='Feel: generating';        Cmds=@('/feel generating');  Hold=4 }
    @{ Name='feel-waiting';     Title='Feel: waiting';           Cmds=@('/feel waiting');     Hold=4 }
    @{ Name='feel-paused';      Title='Feel: paused';             Cmds=@('/feel paused');      Hold=4 }
    @{ Name='feel-interrupted'; Title='Feel: interrupted';        Cmds=@('/feel interrupted'); Hold=4 }
    @{ Name='feel-learning';    Title='Feel: learning';           Cmds=@('/feel learning');    Hold=4 }
    @{ Name='feel-success';     Title='Feel: success';            Cmds=@('/feel success');     Hold=4 }
    @{ Name='feel-error';       Title='Feel: error';              Cmds=@('/feel error');       Hold=4 }
    @{ Name='feel-retry';       Title='Feel: retry';              Cmds=@('/feel retry');       Hold=4 }
    @{ Name='feel-disconnected';Title='Feel: disconnected';       Cmds=@('/feel disconnected');Hold=4 }
    @{ Name='feel-reconnecting';Title='Feel: reconnecting';       Cmds=@('/feel reconnecting');Hold=4 }
    @{ Name='feel-permission';  Title='Feel: permission-required';Cmds=@('/feel permission-required'); Hold=4 }
    @{ Name='feel-cancelled';   Title='Feel: cancelled';          Cmds=@('/feel cancelled');   Hold=4 }
    @{ Name='feel-privacy';     Title='Feel: privacy-mode';       Cmds=@('/feel privacy-mode');Hold=4 }
    @{ Name='feel-sleeping';    Title='Feel: sleeping';           Cmds=@('/feel sleeping');    Hold=5 }
    @{ Name='feel-list';        Title='Feels: catalog';           Cmds=@('/feels');            Hold=4 }
)

# ---------------------------------------------------------------------------
# The marketing reel: one continuous ~60 s story. Entries carry a Kind:
#   start   place the pet in the lower-right corner, collapse the chat
#   wander  just let the pet idle around
#   open    open the chat window (commands need its input box)
#   colors  send /color <name> for each swatch, one slice each
#   chat    type a message, send it and wait for the reply
#   close   collapse the chat window
#   cmd     (default) fire the Cmds, then hold
# ---------------------------------------------------------------------------
$reel = @(
    @{ Name='start';     Title='Pet to lower-right corner';  Kind='start';  Hold=0.6 }
    @{ Name='wander';    Title='Wandering';                  Kind='wander'; Hold=5 }
    @{ Name='open';      Title='Open chat';                  Kind='open';   Hold=1 }
    @{ Name='colors';    Title='Colour cycle (4)';           Kind='colors'; Colors=@('ocean','lime','plum','ember'); Slice=1.25 }
    @{ Name='hello';     Title='"hello Sloppy" + reply';     Kind='chat';   Text='hello Sloppy'; Hold=2 }
    @{ Name='pop';       Title='Trick: pop';                 Cmds=@('/pop');       Hold=3.3 }
    @{ Name='tornado';   Title='Trick: tornado';             Cmds=@('/tornado');   Hold=5.3 }
    @{ Name='comet';     Title='Trick: comet';               Cmds=@('/comet');     Hold=5.3 }
    @{ Name='flip';      Title='Trick: flip';                Cmds=@('/flip');      Hold=3.3 }
    @{ Name='spin';      Title='Trick: spin';                Cmds=@('/spin');      Hold=3.3 }
    @{ Name='startle';   Title='Trick: startle';             Cmds=@('/startle');   Hold=3.3 }
    @{ Name='heartbeat'; Title='Trick: heartbeat';           Cmds=@('/heartbeat'); Hold=5.3 }
    @{ Name='saturn';    Title='Trick: saturn';              Cmds=@('/saturn');    Hold=5.3 }
    @{ Name='strobe';    Title='Trick: strobe';              Cmds=@('/strobe');    Hold=5.3 }
    @{ Name='excited';   Title='Feel: excited';              Cmds=@('/feel excited'); Hold=3.3 }
    @{ Name='close';     Title='Close chat';                 Kind='close';  Hold=1 }
)

if ($List) {
    if ($Set -eq 'reel') { $reel | ForEach-Object { '{0,-12} {1}' -f $_.Name, $_.Title } }
    else { $scenes | ForEach-Object { '{0,-22} {1}' -f $_.Name, $_.Title } }
    return
}

if ($Scene) {
    if ($Set -eq 'reel') {
        $reel = @($reel | Where-Object { $_.Name -eq $Scene })
        if (-not $reel.Count) { throw "Unknown reel scene '$Scene'. Run with -List." }
    } else {
        $scenes = @($scenes | Where-Object { $_.Name -eq $Scene })
        if (-not $scenes.Count) { throw "Unknown scene '$Scene'. Run with -List." }
    }
}

# ---------------------------------------------------------------------------
# UI automation helpers (adapted from tools\capture-demo.ps1)
# ---------------------------------------------------------------------------
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Drawing, System.Windows.Forms

function Get-AppWindow($procId) {
    $root = [System.Windows.Automation.AutomationElement]::RootElement
    $cond = [System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::ProcessIdProperty, [int]$procId)
    for ($i = 0; $i -lt 40; $i++) {
        $wins = $root.FindAll([System.Windows.Automation.TreeScope]::Children, $cond)
        foreach ($w in $wins) {
            if ($w.Current.Name -eq 'Sloppy') { return $w }
        }
        Start-Sleep -Milliseconds 250
    }
    throw "Sloppy window not found (PID $procId)"
}

function Get-ChatWindow($procId) {
    $root = [System.Windows.Automation.AutomationElement]::RootElement
    $cond = [System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::ProcessIdProperty, [int]$procId)
    for ($i = 0; $i -lt 40; $i++) {
        $wins = $root.FindAll([System.Windows.Automation.TreeScope]::Children, $cond)
        foreach ($w in $wins) {
            if ($w.Current.Name -eq 'Sloppy chat') { return $w }
        }
        Start-Sleep -Milliseconds 250
    }
    throw "Sloppy chat window not found (PID $procId)"
}

function Find-Uia($root, $id) {
    $cond = [System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::AutomationIdProperty, $id)
    $root.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $cond)
}

function Set-UiaValue($root, $id, $value) {
    $el = Find-Uia $root $id
    if (-not $el) { throw "UIA element '$id' not found" }
    $el.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($value)
}

function Invoke-Uia($root, $id) {
    $el = Find-Uia $root $id
    if (-not $el) { throw "UIA element '$id' not found" }
    $el.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
}

function Expand-Chat($root) {
    # Compact pet window: clicking the body expands/opens the chat window.
    $h = [IntPtr]$root.Current.NativeWindowHandle
    Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class _FG { [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h); }
'@ -ErrorAction SilentlyContinue
    for ($try = 1; $try -le 3; $try++) {
        [_FG]::SetForegroundWindow($h) | Out-Null
        Start-Sleep -Milliseconds 150
        $r = $root.Current.BoundingRectangle
        $sx = $r.Width / 550.0; $sy = $r.Height / 500.0
        $cx = [int]($r.X + 275 * $sx); $cy = [int]($r.Y + 250 * $sy)
        [System.Windows.Forms.Cursor]::Position = [System.Drawing.Point]::new($cx, $cy)
        Start-Sleep -Milliseconds 80
        Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class _SM { [DllImport("user32.dll")] public static extern void mouse_event(uint f,int x,int y,uint d,int e); }
'@ -ErrorAction SilentlyContinue
        [_SM]::mouse_event(2,0,0,0,0); Start-Sleep -Milliseconds 50
        [_SM]::mouse_event(4,0,0,0,0)
        Start-Sleep -Milliseconds 1200
        $procId = [int]$root.Current.ProcessId
        $found = $false
        try { $chat = Get-ChatWindow $procId; $found = [bool]$chat } catch { $found = $false }
        if ($found) { return }
    }
}

function Grab($root) {
    $r = $root.Current.BoundingRectangle
    $b = [System.Drawing.Bitmap]::new([int]$r.Width, [int]$r.Height)
    $g = [System.Drawing.Graphics]::FromImage($b)
    $g.CopyFromScreen([int]$r.X, [int]$r.Y, 0, 0, $b.Size)
    $g.Dispose()
    $b
}

function Send-Cmd($root, $text) {
    Set-UiaValue $root 'InputBox' $text
    Start-Sleep -Milliseconds 120
    Invoke-Uia $root 'SendBtn'
    Start-Sleep -Milliseconds 350
}

function Hold($seconds) {
    $ms = [int]($seconds * 1000 / [Math]::Max(0.25, $Speed))
    Start-Sleep -Milliseconds $ms
}

function Pause([double]$Seconds) {
    Start-Sleep -Milliseconds ([int]($Seconds * 1000 / [Math]::Max(0.25, $Speed)))
}

# --- reel helpers ---------------------------------------------------------
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class _WINPOS {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int hgt, bool repaint);
}
'@ -ErrorAction SilentlyContinue

function Get-PetRect($Pet) {
    $r = New-Object '_WINPOS+RECT'
    [void][_WINPOS]::GetWindowRect([IntPtr]$Pet.Current.NativeWindowHandle, [ref]$r)
    @{ X = $r.Left; Y = $r.Top; W = ($r.Right - $r.Left); H = ($r.Bottom - $r.Top) }
}

function Move-PetWindow($Pet, [int]$X, [int]$Y) {
    $cur = Get-PetRect $Pet
    [void][_WINPOS]::MoveWindow([IntPtr]$Pet.Current.NativeWindowHandle, $X, $Y, $cur.W, $cur.H, $true)
}

function Set-PetCorner($Pet) {
    # Lower-right corner of the primary work area, a small margin in.
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $cur = Get-PetRect $Pet
    Move-PetWindow $Pet ($wa.Right - $cur.W - 24) ($wa.Bottom - $cur.H - 24)
}

function Close-Chat($Chat) {
    # Ball view collapses the chat window (Exit would quit the app).
    Invoke-Uia $Chat 'ViewBallButton'
    Start-Sleep -Milliseconds 900
}

function Send-ChatAndWait($Chat, $Text, [double]$MaxWait = 180) {
    Set-UiaValue $Chat 'InputBox' $Text
    Start-Sleep -Milliseconds 150
    Invoke-Uia $Chat 'SendBtn'
    $sent = [DateTime]::UtcNow
    $deadline = $sent.AddSeconds($MaxWait)
    Start-Sleep -Milliseconds 800
    while ([DateTime]::UtcNow -lt $deadline) {
        $btn = Find-Uia $Chat 'SendBtn'
        # Send is disabled (or collapsed) while a reply streams.
        $busy = ($null -eq $btn) -or (-not $btn.Current.IsEnabled)
        if (-not $busy -and ([DateTime]::UtcNow - $sent).TotalSeconds -gt 2.5) { return $true }
        Start-Sleep -Milliseconds 250
    }
    return $false
}

function Invoke-ReelPass($Pet, $ChatRef) {
    $index = 0
    $originalRect = $null
    foreach ($s in $reel) {
        $index++
        Write-Host ''
        Write-Host ('▶  {0}/{1}  {2}' -f $index, $reel.Count, $s.Title) -ForegroundColor Cyan
        $kind = if ($s.Kind) { [string]$s.Kind } else { 'cmd' }
        switch ($kind) {
            'start' {
                if (-not $originalRect) { $originalRect = Get-PetRect $Pet }
                if ($ChatRef.Value) {
                    try { Close-Chat $ChatRef.Value } catch { }
                    $ChatRef.Value = $null
                }
                Set-PetCorner $Pet
                Pause $s.Hold
            }
            'wander' { Pause $s.Hold }
            'open' {
                if (-not $ChatRef.Value) {
                    Expand-Chat $Pet
                    Start-Sleep -Milliseconds 1200
                    $ChatRef.Value = Get-ChatWindow ([int]$Pet.Current.ProcessId)
                }
                Pause $s.Hold
            }
            'colors' {
                foreach ($c in $s.Colors) {
                    if ($ChatRef.Value) {
                        try { Send-Cmd $ChatRef.Value "/color $c" } catch { Write-Host "   ! $($_.Exception.Message)" -ForegroundColor Red }
                    }
                    Pause $s.Slice
                }
            }
            'chat' {
                if (-not $ChatRef.Value) {
                    Expand-Chat $Pet
                    Start-Sleep -Milliseconds 1200
                    $ChatRef.Value = Get-ChatWindow ([int]$Pet.Current.ProcessId)
                }
                $done = Send-ChatAndWait $ChatRef.Value $s.Text
                Write-Host ('   reply: ' + $(if ($done) { 'received' } else { 'timed out - moving on' })) -ForegroundColor $(if ($done) { 'Green' } else { 'Yellow' })
                Pause $s.Hold
            }
            'close' {
                if ($ChatRef.Value) {
                    try { Close-Chat $ChatRef.Value } catch { }
                    $ChatRef.Value = $null
                }
                Pause $s.Hold
            }
            default {
                foreach ($cmd in $s.Cmds) {
                    if ($ChatRef.Value) {
                        try { Send-Cmd $ChatRef.Value $cmd } catch { Write-Host "   ! $($_.Exception.Message)" -ForegroundColor Red }
                    }
                    Start-Sleep -Milliseconds 200
                }
                Pause $s.Hold
            }
        }
    }
    return $originalRect
}

# ---------------------------------------------------------------------------
# Start / reuse the app
# ---------------------------------------------------------------------------
$proc = $null
if (-not $NoStart) {
    # Stop any existing instance so the debug-signal env var (if enabled) is live.
    & (Join-Path $repo 'tools\slop-control.ps1') -Action Stop | Out-Null
    Start-Sleep -Milliseconds 900
    if (-not $NoDebugSignals) { $env:SLOP_DEBUG_SIGNALS = '1' }
    else { Remove-Item Env:SLOP_DEBUG_SIGNALS -ErrorAction SilentlyContinue }
    & (Join-Path $repo 'tools\slop-control.ps1') -Action Start | Out-Host
    Start-Sleep -Seconds 3
    $proc = Get-CimInstance Win32_Process -Filter "Name='pwsh.exe'" |
        Where-Object { $_.CommandLine -match 'src[/\\]Slop\.ps1' } |
        Select-Object -First 1
    if (-not $proc) { throw 'Sloppy did not start' }
    $procId = [int]$proc.ProcessId
} else {
    $existing = @(Get-CimInstance Win32_Process -Filter "Name='pwsh.exe'" |
        Where-Object { $_.CommandLine -match 'src[/\\]Slop\.ps1' })
    if (-not $existing.Count) { throw 'No running Sloppy found. Drop -NoStart or start it first.' }
    $procId = [int]$existing[0].ProcessId
}

$pet = Get-AppWindow $procId

if ($CaptureDir) {
    if (-not (Test-Path $CaptureDir)) { New-Item -ItemType Directory -Path $CaptureDir -Force | Out-Null }
}

if ($Set -eq 'reel') {
    $chatRef = [ref]$null
    try { $chatRef.Value = Get-ChatWindow $procId } catch { $chatRef.Value = $null }
    $originalRect = $null
    $pass = 0
    while ($true) {
        $pass++
        Write-Host ''
        Write-Host ("=== reel pass $pass ===") -ForegroundColor Magenta
        $rect = Invoke-ReelPass -Pet $pet -ChatRef $chatRef
        if ($rect -and -not $originalRect) { $originalRect = $rect }
        if ($Once) { break }
    }
    if ($originalRect) {
        Move-PetWindow $pet $originalRect.X $originalRect.Y
        Write-Host 'pet window restored.' -ForegroundColor DarkGray
    }
    Write-Host ''
    Write-Host 'Reel complete.' -ForegroundColor Green
    return
}

$chat = $null
for ($try = 1; $try -le 3 -and -not $chat; $try++) {
    Expand-Chat $pet
    Start-Sleep -Milliseconds 1200
    try { $chat = Get-ChatWindow $procId } catch { $chat = $null }
}
if (-not $chat) { throw "Sloppy chat window not found (PID $procId)" }
$root = $pet
$chatRoot = $chat

$total = $scenes.Count
$index = 0
:show while ($true) {
    foreach ($s in $scenes) {
        $index++
        $label = '{0,2}/{1}  {2}' -f $index, $total, $s.Title
        Write-Host ''
        Write-Host ('▶  ' + $label) -ForegroundColor Cyan
        Write-Host ('   hold {0}s   cmds: {1}' -f $s.Hold, ($s.Cmds -join ' | ')) -ForegroundColor DarkGray

        if ($Manual) {
            Read-Host '   press Enter to run this scene (Ctrl+C to stop)' | Out-Null
        }

        foreach ($cmd in $s.Cmds) {
            try { Send-Cmd $chatRoot $cmd } catch { Write-Host "   ! $($_.Exception.Message)" -ForegroundColor Red }
            Start-Sleep -Milliseconds 200
        }

        # Let the scene play before capturing / advancing.
        $holdMs = [int]($s.Hold * 1000 / [Math]::Max(0.25, $Speed))
        $half = [int]($holdMs / 2)
        Start-Sleep -Milliseconds $half

        if ($CaptureDir) {
            $file = Join-Path $CaptureDir ('{0:00}-{1}.png' -f $index, $s.Name)
            try {
                $bmp = Grab $root
                $bmp.Save($file, [System.Drawing.Imaging.ImageFormat]::Png)
                $bmp.Dispose()
                Write-Host ('   saved ' + $file) -ForegroundColor Green
            } catch { Write-Host ('   capture failed: ' + $_.Exception.Message) -ForegroundColor Red }
        }

        Start-Sleep -Milliseconds ($holdMs - $half)
    }

    if (-not $Loop) { break show }
    $index = 0
    Write-Host ''
    Write-Host '↻  loop' -ForegroundColor Magenta
}

Write-Host ''
Write-Host 'Showcase complete.' -ForegroundColor Green
