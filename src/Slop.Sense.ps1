# src/Slop.Sense.ps1 — opt-in, read-only local system observations for Sloppy.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName Microsoft.VisualBasic -ErrorAction SilentlyContinue

$script:SlopSenseBaseline = $null
$script:SlopSenseLastAlert = @{}
$script:SlopSenseFreshKinds = @()

function Get-SlopSenseSettingsPath {
    $root = if ($env:APPDATA) { $env:APPDATA } else { Join-Path $HOME '.config' }
    return Join-Path $root 'Slop\settings.json'
}

function Get-SlopSenseSettings {
    # One tolerant reader for the shared settings file: a missing file or a
    # broken key is a default, never an error.
    $path = Get-SlopSenseSettingsPath
    $map = @{}
    if (-not (Test-Path $path)) { return $map }
    try {
        foreach ($prop in (Get-Content $path -Raw | ConvertFrom-Json).PSObject.Properties) { $map[$prop.Name] = $prop.Value }
    } catch { }
    return $map
}

function Get-SlopSenseSetting {
    param([Parameter(Mandatory)][string]$Name, $Default = $null)
    $settings = Get-SlopSenseSettings
    if ($settings.ContainsKey($Name) -and $null -ne $settings[$Name]) { return $settings[$Name] }
    return $Default
}

function Set-SlopSenseSetting {
    # Merge one key: writing the whole map back keeps the other switches.
    param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)]$Value)
    $settings = Get-SlopSenseSettings
    $settings[$Name] = $Value
    $ordered = [ordered]@{}
    foreach ($key in ($settings.Keys | Sort-Object)) { $ordered[$key] = $settings[$key] }
    $path = Get-SlopSenseSettingsPath
    $dir = Split-Path $path -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    ($ordered | ConvertTo-Json) | Set-Content $path
}

function Get-SlopSenseEnabled {
    return [bool](Get-SlopSenseSetting -Name 'SystemSense' -Default $false)
}

function Set-SlopSenseEnabled {
    param([Parameter(Mandatory)][bool]$Enabled)
    Set-SlopSenseSetting -Name 'SystemSense' -Value $Enabled
}

function Convert-SlopThermalToCelsius {
    # ACPI reports tenths of Kelvin; the perf counter reports Kelvin. A missing
    # or nonsense sensor is $null - never a fake zero.
    param([AllowNull()]$Value, [ValidateSet('acpi', 'perf')][string]$Source = 'acpi')
    if ($null -eq $Value -or [string]::IsNullOrWhiteSpace([string]$Value)) { return $null }
    $raw = 0.0
    if (-not [double]::TryParse([string]$Value, [ref]$raw) -or $raw -le 0) { return $null }
    $kelvin = if ($Source -eq 'acpi') { $raw / 10.0 } else { $raw }
    return [Math]::Round($kelvin - 273.15, 1)
}

function Select-SlopNewWindowedProcesses {
    # Only apps that own a visible window count as "started"; the list is
    # deduped and Sloppy's own hosts are ignored.
    param([string[]]$Current = @(), [string[]]$Baseline = @(), [string[]]$Ignore = @())
    $seen = @{}
    $result = [Collections.Generic.List[string]]::new()
    foreach ($name in @($Current)) {
        if ([string]::IsNullOrWhiteSpace($name)) { continue }
        if ($Baseline -contains $name) { continue }
        if ($Ignore -contains $name) { continue }
        if ($seen.ContainsKey($name)) { continue }
        $seen[$name] = $true
        $result.Add($name)
    }
    return @($result)
}

function Get-SlopSenseReading {
    # Every probe is independently optional: a missing sensor or an unreadable
    # log leaves its key $null and never disables the rest. Sloppy ships to the
    # general public, so nothing here may assume this machine's hardware,
    # locale or privileges.
    $reading = @{
        CpuPct = $null; RamPct = $null; DiskFreePct = $null
        Listeners = $null; Connections = $null; Processes = $null; ProcessNames = $null
        FailedLogins = $null; LogonEventsReadable = $false; LogonTopProcess = ''
        BatteryPercent = $null; BatteryOnAc = $null
        ThermalC = $null
        GatewayLatencyMs = $null
        FirewallOff = $false; FirewallBlocks = 0; FirewallBlockNames = @()
        CpuHighStreak = 0
    }

    try {
        $cpuData = Get-CimInstance -ClassName Win32_PerfFormattedData_PerfOS_Processor -ErrorAction Stop |
            Where-Object { $_.Name -eq '_Total' } | Select-Object -First 1
        if ($cpuData) { $reading.CpuPct = [double]$cpuData.PercentProcessorTime }
    } catch { }

    try {
        $ci = [Microsoft.VisualBasic.Devices.ComputerInfo]::new()
        if ($ci.TotalPhysicalMemory -gt 0) {
            $reading.RamPct = [Math]::Round(100.0 * ($ci.TotalPhysicalMemory - $ci.AvailablePhysicalMemory) / $ci.TotalPhysicalMemory, 1)
        }
    } catch { }

    try {
        $drive = [System.IO.DriveInfo]::new([System.IO.Path]::GetPathRoot($env:SystemDrive))
        if ($drive.TotalSize -gt 0) { $reading.DiskFreePct = [Math]::Round(100.0 * $drive.AvailableFreeSpace / $drive.TotalSize, 1) }
    } catch { }

    try {
        $net = [System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties()
        $reading.Listeners = @($net.GetActiveTcpListeners() | ForEach-Object { $_.Port } | Sort-Object -Unique)
        $reading.Connections = @($net.GetActiveTcpConnections() | Where-Object { $_.State -eq 'Established' }).Count
    } catch { }

    try {
        $procs = [System.Diagnostics.Process]::GetProcesses()
        $reading.Processes = @($procs).Count
        $reading.ProcessNames = @($procs |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_.MainWindowTitle) } |
            ForEach-Object { $_.ProcessName } | Sort-Object -Unique)
    } catch { }

    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        $power = [System.Windows.Forms.SystemInformation]::PowerStatus
        if ($power.BatteryChargeStatus -ne [System.Windows.Forms.BatteryChargeStatus]::NoSystemBattery) {
            if ([double]$power.BatteryLifePercent -ne 255.0) { $reading.BatteryPercent = [int][Math]::Round([double]$power.BatteryLifePercent * 100) }
            $reading.BatteryOnAc = ($power.PowerLineStatus -eq [System.Windows.Forms.PowerLineStatus]::Online)
        }
    } catch { }

    try {
        $celsius = @()
        $zones = @(Get-CimInstance -Namespace root/wmi -ClassName MSAcpi_ThermalZoneTemperature -ErrorAction Stop)
        $celsius = @($zones | ForEach-Object { Convert-SlopThermalToCelsius -Value $_.CurrentTemperature -Source 'acpi' } | Where-Object { $null -ne $_ })
        if ($celsius.Count -eq 0) {
            $perf = @(Get-CimInstance -ClassName Win32_PerfFormattedData_Counters_ThermalZoneInformation -ErrorAction SilentlyContinue)
            $celsius = @($perf | ForEach-Object { Convert-SlopThermalToCelsius -Value $_.Temperature -Source 'perf' } | Where-Object { $null -ne $_ })
        }
        if ($celsius.Count -gt 0) { $reading.ThermalC = ($celsius | Measure-Object -Maximum).Maximum }
    } catch { }

    try {
        $gateway = (Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop |
            Sort-Object RouteMetric | Select-Object -First 1).NextHop
        if ($gateway) {
            $latencies = @(Test-Connection -TargetName $gateway -Count 2 -ErrorAction Stop | ForEach-Object { [double]$_.Latency })
            if ($latencies.Count -gt 0) { $reading.GatewayLatencyMs = [Math]::Round(($latencies | Measure-Object -Average).Average, 0) }
        }
    } catch { }

    try {
        $profiles = @(Get-NetFirewallProfile -ErrorAction Stop)
        $reading.FirewallOff = @($profiles | Where-Object { -not [bool]$_.Enabled }).Count -gt 0
    } catch { }

    try {
        $blocked = @(Get-WinEvent -FilterHashtable @{
            LogName = 'Security'; Id = 5157; StartTime = [DateTime]::Now.AddMinutes(-5)
        } -MaxEvents 20 -ErrorAction Stop)
        $reading.FirewallBlocks = @($blocked).Count
        $reading.FirewallBlockNames = @($blocked | ForEach-Object {
            $app = [string]$_.Properties[0].Value
            if ($app) { [System.IO.Path]::GetFileNameWithoutExtension($app) }
        } | Where-Object { $_ } | Sort-Object -Unique | Select-Object -First 3)
    } catch { }

    try {
        $logons = @(Get-WinEvent -FilterHashtable @{
            LogName = 'Security'; Id = 4625; StartTime = [DateTime]::Now.AddMinutes(-5)
        } -MaxEvents 10 -ErrorAction Stop)
        $reading.LogonEventsReadable = $true
        $reading.FailedLogins = @($logons).Count
        $top = @($logons | ForEach-Object {
            $proc = [string]$_.Properties[18].Value
            if ($proc) { [System.IO.Path]::GetFileNameWithoutExtension($proc) }
        } | Where-Object { $_ } | Group-Object | Sort-Object Count -Descending | Select-Object -First 1)
        if ($top) { $reading.LogonTopProcess = [string]$top.Name }
    } catch { }

    return $reading
}

function Get-SlopSenseAlerts {
    param(
        [Parameter(Mandatory)][hashtable]$Reading,
        [hashtable]$Baseline,
        [Parameter(Mandatory)][DateTime]$Now
    )

    $streak = 0
    if ($Baseline -and $Baseline.ContainsKey('CpuHighStreak')) { $streak = [int]$Baseline.CpuHighStreak }
    $streak = if ([double]$Reading.CpuPct -ge 90.0) { $streak + 1 } else { 0 }
    $Reading.CpuHighStreak = $streak

    $alerts = [System.Collections.Generic.List[hashtable]]::new()
    if ([double]$Reading.RamPct -ge 85.0) {
        $alerts.Add(@{ Kind = 'ram'; Text = "RAM at $([int]$Reading.RamPct)% — Sloppy feels sluggish." })
    }
    if ($null -ne $Reading.DiskFreePct -and [double]$Reading.DiskFreePct -le 10.0) {
        $alerts.Add(@{ Kind = 'disk'; Text = "Disk free space down to $([int]$Reading.DiskFreePct)%." })
    }
    if ($streak -ge 2) {
        $alerts.Add(@{ Kind = 'cpu'; Text = "CPU held at $([int]$Reading.CpuPct)% for two samples." })
    }

    if ($Baseline) {
        if ($null -ne $Reading.Listeners -and $null -ne $Baseline.Listeners) {
            $newPorts = @($Reading.Listeners | Where-Object { $null -ne $_ -and $_ -notin $Baseline.Listeners })
            if ($newPorts.Count -gt 0) {
                $alerts.Add(@{ Kind = 'listener'; Text = "New listening port: $($newPorts -join ', ')." })
            }
        }
        $oldConn = [double]$Baseline.Connections
        if ($oldConn -gt 0 -and [double]$Reading.Connections -gt $oldConn * 1.3) {
            $alerts.Add(@{ Kind = 'connections'; Text = "TCP connections jumped $([int]$oldConn) -> $([int]$Reading.Connections)." })
        }
        $oldProc = [double]$Baseline.Processes
        if ($oldProc -gt 0 -and [double]$Reading.Processes -gt $oldProc * 1.25) {
            $alerts.Add(@{ Kind = 'processes'; Text = "Process count jumped $([int]$oldProc) -> $([int]$Reading.Processes)." })
        }
    }
    if ($null -ne $Reading.BatteryPercent -and [int]$Reading.BatteryPercent -le 20 -and $Reading.BatteryOnAc -eq $false) {
        $alerts.Add(@{ Kind = 'battery'; Text = "Battery at $([int]$Reading.BatteryPercent)% - find a charger?" })
    }
    if ($Baseline -is [hashtable] -and $Baseline.ContainsKey('BatteryOnAc') -and $Baseline.BatteryOnAc -eq $false -and $Reading.BatteryOnAc -eq $true) {
        $alerts.Add(@{ Kind = 'battery-ac'; Text = 'Plugged in - charging.' })
    }
    if ($null -ne $Reading.ThermalC -and [double]$Reading.ThermalC -ge 90.0) {
        $alerts.Add(@{ Kind = 'thermal'; Text = "Running warm: $([int][Math]::Round([double]$Reading.ThermalC)) C. Give it some air." })
    }
    if ($Baseline -and $null -ne $Reading.ProcessNames) {
        $ignore = @('Slop', 'pwsh', 'conhost', 'opencode')
        $newApps = @(Select-SlopNewWindowedProcesses -Current @($Reading.ProcessNames) -Baseline @($Baseline.ProcessNames) -Ignore $ignore)
        if ($newApps.Count -gt 0) {
            $alerts.Add(@{ Kind = 'process'; Text = "New app: $(($newApps | Select-Object -First 3) -join ', ')." })
        }
    }
    if ($null -ne $Reading.GatewayLatencyMs -and [double]$Reading.GatewayLatencyMs -ge 150) {
        $alerts.Add(@{ Kind = 'network'; Text = "Network feels slow: $([int]$Reading.GatewayLatencyMs) ms to your router." })
    }
    if ($Reading.FirewallOff -eq $true) {
        $alerts.Add(@{ Kind = 'firewall'; Text = 'Windows Firewall is off.' })
    }
    if ([int]$Reading.FirewallBlocks -gt 0) {
        $names = @($Reading.FirewallBlockNames | Where-Object { $_ })
        $who = if ($names.Count -gt 0) { " ($($names -join ', '))" } else { '' }
        $alerts.Add(@{ Kind = 'firewall-block'; Text = "Firewall blocked $([int]$Reading.FirewallBlocks) connection(s)$who." })
    }
    if ($Reading.LogonEventsReadable -eq $true -and [int]$Reading.FailedLogins -gt 0) {
        $who = if ($Reading.LogonTopProcess) { " ($($Reading.LogonTopProcess))" } else { '' }
        $alerts.Add(@{ Kind = 'logins'; Text = "$([int]$Reading.FailedLogins) failed login(s) in the last 5 minutes$who." })
    }

    $fresh = @()
    $freshKinds = @()
    foreach ($a in $alerts) {
        $last = $null
        if ($script:SlopSenseLastAlert.ContainsKey($a.Kind)) { $last = $script:SlopSenseLastAlert[$a.Kind] }
        if (-not $last -or ($Now - $last).TotalMinutes -ge 5) {
            $script:SlopSenseLastAlert[$a.Kind] = $Now
            $script:SlopSenseLastKind = $a.Kind
            $freshKinds += $a.Kind
            $fresh += $a.Text
        }
    }
    $script:SlopSenseFreshKinds = $freshKinds
    return $fresh
}

# Which face expression an alert deserves. Pure mapping: the shell reads it
# after Invoke-SlopSenseScan and shows it as a short-lived face override.
function Get-SlopSenseFacePattern {
    param([string]$Kind)
    switch -Exact ($Kind) {
        'ram'         { return 'spiro-heavy' }
        'disk'        { return 'spiro-contract' }
        'cpu'         { return 'spiro-fever' }
        'listener'    { return 'spiro-scan' }
        'connections' { return 'spiro-scan' }
        'processes'   { return 'spiro-orbit' }
        'process'     { return 'spiro-orbit' }
        'network'     { return 'spiro-scan' }
        'firewall'    { return 'cross' }
        'firewall-block' { return 'spiro-scan' }
        'battery'     { return 'cross' }
        'battery-ac'  { return 'spiro-heavy' }
        'thermal'     { return 'spiro-fever' }
        'logins'      { return 'cross' }
        default       { return $null }
    }
}

function Get-SlopSenseRollup {
    # At most two bubbles per scan: the two most important alerts, with the
    # remainder counted on the second so a burst never becomes a bubble storm.
    param([AllowEmptyCollection()][string[]]$Alerts = @())
    $all = @($Alerts | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($all.Count -le 2) { return $all }
    return @($all[0], (($all[1] -replace '\.$', '') + ". (+$($all.Count - 2) more)"))
}

function Invoke-SlopSenseScan {
    if (-not (Get-SlopSenseEnabled)) { return @() }
    $reading = Get-SlopSenseReading
    if (-not $reading) { return @() }
    $alerts = Get-SlopSenseAlerts -Reading $reading -Baseline $script:SlopSenseBaseline -Now ([DateTime]::UtcNow)
    $script:SlopSenseBaseline = $reading
    return @(Get-SlopSenseRollup -Alerts @($alerts))
}

function Get-SlopIdleMinutes {
    # Time since the last keyboard/mouse input. user32 exists on every Windows
    # machine; a probe failure reports 0 (treat as active) rather than throwing.
    if (-not ('SlopIdleProbe' -as [type])) {
        Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class SlopIdleProbe {
  [StructLayout(LayoutKind.Sequential)] struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }
  [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);
  [DllImport("kernel32.dll")] static extern uint GetTickCount();
  public static uint IdleMilliseconds() {
    var info = new LASTINPUTINFO(); info.cbSize = (uint)Marshal.SizeOf(info);
    if (!GetLastInputInfo(ref info)) return 0;
    return GetTickCount() - info.dwTime;
  }
}
"@
    }
    return [int][Math]::Floor([SlopIdleProbe]::IdleMilliseconds() / 60000.0)
}
