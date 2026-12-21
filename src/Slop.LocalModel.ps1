# Bundled llama.cpp lifecycle. Headless: process/argument helpers and HTTP health only.
$ErrorActionPreference = 'Stop'
if (-not (Get-Command Get-SlopAppRoot -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Slop.Config.ps1')
}
$script:SlopModelPort = 18080
$script:SlopAllowedContextSizes = @(8192, 16384, 32768)

# The brain is a child process, and Windows does not reap children when the
# parent dies. Put every brain this app starts into a job object with
# KILL_ON_JOB_CLOSE: when the last job handle closes - normal exit, crash or a
# hard kill - the OS terminates the brain instead of leaving the port held.
$script:SlopBrainJobHandle = [IntPtr]::Zero
if (-not ([System.Management.Automation.PSTypeName]'SlopBrainJob').Type) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class SlopBrainJob {
    [StructLayout(LayoutKind.Sequential)]
    private struct JOBOBJECT_BASIC_LIMIT_INFORMATION {
        public long PerProcessUserTimeLimit;
        public long PerJobUserTimeLimit;
        public uint LimitFlags;
        public UIntPtr MinimumWorkingSetSize;
        public UIntPtr MaximumWorkingSetSize;
        public uint ActiveProcessLimit;
        public UIntPtr Affinity;
        public uint PriorityClass;
        public uint SchedulingClass;
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct IO_COUNTERS {
        public ulong ReadOperationCount;
        public ulong WriteOperationCount;
        public ulong OtherOperationCount;
        public ulong ReadTransferCount;
        public ulong WriteTransferCount;
        public ulong OtherTransferCount;
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct JOBOBJECT_EXTENDED_LIMIT_INFORMATION {
        public JOBOBJECT_BASIC_LIMIT_INFORMATION BasicLimitInformation;
        public IO_COUNTERS IoInfo;
        public UIntPtr ProcessMemoryLimit;
        public UIntPtr JobMemoryLimit;
        public UIntPtr PeakProcessMemoryUsed;
        public UIntPtr PeakJobMemoryUsed;
    }

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr CreateJobObject(IntPtr attributes, string name);
    [DllImport("kernel32.dll")]
    private static extern bool SetInformationJobObject(IntPtr job, int infoClass, IntPtr info, uint infoLength);
    [DllImport("kernel32.dll")]
    private static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool CloseHandle(IntPtr handle);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr OpenProcess(uint access, bool inherit, int processId);

    private const int JobObjectExtendedLimitInformation = 9;
    private const uint JobObjectLimitKillOnJobClose = 0x2000;
    private const uint ProcessSetQuota = 0x0100;
    private const uint ProcessTerminate = 0x0001;

    public static IntPtr CreateKillOnClose() {
        IntPtr job = CreateJobObject(IntPtr.Zero, null);
        if (job == IntPtr.Zero) { return IntPtr.Zero; }
        var info = new JOBOBJECT_EXTENDED_LIMIT_INFORMATION();
        info.BasicLimitInformation.LimitFlags = JobObjectLimitKillOnJobClose;
        int length = Marshal.SizeOf(typeof(JOBOBJECT_EXTENDED_LIMIT_INFORMATION));
        IntPtr buffer = Marshal.AllocHGlobal(length);
        try {
            Marshal.StructureToPtr(info, buffer, false);
            if (!SetInformationJobObject(job, JobObjectExtendedLimitInformation, buffer, (uint)length)) {
                CloseHandle(job);
                return IntPtr.Zero;
            }
        } finally {
            Marshal.FreeHGlobal(buffer);
        }
        return job;
    }
    public static bool Assign(IntPtr job, int processId) {
        if (job == IntPtr.Zero) { return false; }
        IntPtr process = OpenProcess(ProcessSetQuota | ProcessTerminate, false, processId);
        if (process == IntPtr.Zero) { return false; }
        try { return AssignProcessToJobObject(job, process); }
        finally { CloseHandle(process); }
    }
    public static void Close(IntPtr job) {
        if (job != IntPtr.Zero) { CloseHandle(job); }
    }
}
'@
}

function Get-SlopAllowedContextSizes { return @($script:SlopAllowedContextSizes) }

function Resolve-SlopLocalContextSize {
    param([int]$ContextSize = 16384)
    if ($script:SlopAllowedContextSizes -contains [int]$ContextSize) { return [int]$ContextSize }
    return 16384
}

function Get-SlopBundledModelName { return 'Gemma-4-E2B Q4_0' }

function Resolve-SlopRuntimeFilePath {
    param(
        [Parameter(Mandatory)][string]$InstallRoot,
        [Parameter(Mandatory)][AllowEmptyString()][string]$File,
        [Parameter(Mandatory)][string]$DefaultRelativePath
    )
    $value = if ([string]::IsNullOrWhiteSpace($File)) { $DefaultRelativePath } else { $File.Trim() }
    if ([IO.Path]::IsPathRooted($value)) { return [IO.Path]::GetFullPath($value) }
    return [IO.Path]::GetFullPath((Join-Path $InstallRoot $value))
}

function Get-SlopRuntimePaths {
    param(
        [string]$InstallRoot = (Get-SlopAppRoot),
        [AllowEmptyString()][string]$ModelFile = 'runtime\models\gemma-4-E2B_q4_0-it.gguf',
        [AllowEmptyString()][string]$MmprojFile = ''
    )
    $resolvedMmproj = ''
    if (-not [string]::IsNullOrWhiteSpace($MmprojFile)) {
        # File is non-empty here, so Resolve-SlopRuntimeFilePath never falls back
        # to DefaultRelativePath; passing the same value keeps the mandatory
        # parameter satisfied without allowing an empty mandatory string.
        $resolvedMmproj = Resolve-SlopRuntimeFilePath -InstallRoot $InstallRoot -File $MmprojFile -DefaultRelativePath $MmprojFile
    }
    # Pick the best available bundled runtime: prefer CUDA when an NVIDIA GPU is
    # present, otherwise fall back to the CPU build so Tier 1 works on any PC.
    $cudaExe = Join-Path $InstallRoot 'runtime\llama-b12676-bin-win-cuda-13.5-x64\llama-server.exe'
    $cpuExe  = Join-Path $InstallRoot 'runtime\llama-b12676-bin-win-cpu-x64\llama-server.exe'
    $hasNvidia = $false
    try { if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) { $hasNvidia = $true } } catch { }
    if (-not $hasNvidia) {
        try { $hasNvidia = [bool](Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'NVIDIA' }) } catch { }
    }
    $serverExe = if ($hasNvidia -and (Test-Path -LiteralPath $cudaExe)) { $cudaExe }
                 elseif (Test-Path -LiteralPath $cpuExe) { $cpuExe }
                 else { $cudaExe }
    return @{
        InstallRoot = $InstallRoot
        ServerExe   = $serverExe
        ModelFile   = (Resolve-SlopRuntimeFilePath -InstallRoot $InstallRoot -File $ModelFile -DefaultRelativePath 'runtime\models\gemma-4-E2B_q4_0-it.gguf')
        MmprojFile  = $resolvedMmproj
        Port        = $script:SlopModelPort
        BaseUrl     = "http://127.0.0.1:$script:SlopModelPort"
    }
}

function Test-SlopLocalModelPaths {
    param([Parameter(Mandatory)][hashtable]$Paths)
    $errors = [Collections.Generic.List[string]]::new()
    if (-not (Test-Path -LiteralPath $Paths.ServerExe)) { $errors.Add('the built-in brain is missing llama-server.exe') }
    elseif ((Get-Item -LiteralPath $Paths.ServerExe).Length -lt 1KB) {
        $errors.Add('llama-server.exe is a Git LFS pointer; run "git lfs pull" in the Sloppy folder')
    }
    if (-not (Test-Path -LiteralPath $Paths.ModelFile)) { $errors.Add('the built-in brain model file is missing') }
    elseif ((Get-Item -LiteralPath $Paths.ModelFile).Length -lt 1KB) {
        $errors.Add('the model file is a Git LFS pointer; run "git lfs pull" in the Sloppy folder')
    }
    if (-not [string]::IsNullOrWhiteSpace([string]$Paths.MmprojFile) -and
        -not (Test-Path -LiteralPath $Paths.MmprojFile)) {
        $errors.Add('the built-in brain mmproj file is missing')
    }
    if ($Paths.Port -lt 1024 -or $Paths.Port -gt 65535) { $errors.Add('the local model port is invalid') }
    return @{ Ok = ($errors.Count -eq 0); Reason = ($errors -join '; ') }
}

function New-SlopLlamaArguments {
    param(
        [Parameter(Mandatory)][hashtable]$Paths,
        [int]$Threads = 0,
        [int]$ContextSize = 8192,
        [int]$MaxTokens = 2048
    )
    if ($Threads -le 0) { $Threads = [Environment]::ProcessorCount - 2 }
    $Threads = [Math]::Max(2, [Math]::Min(8, $Threads))
    $ContextSize = Resolve-SlopLocalContextSize -ContextSize $ContextSize
    $llamaArgs = [Collections.Generic.List[string]]::new()
    $llamaArgs.Add('--model')
    $llamaArgs.Add([string]$Paths.ModelFile)
    if (-not [string]::IsNullOrWhiteSpace([string]$Paths.MmprojFile)) {
        $llamaArgs.Add('--mmproj')
        $llamaArgs.Add([string]$Paths.MmprojFile)
    }
    $llamaArgs.Add('--jinja')
    $llamaArgs.Add('--host')
    $llamaArgs.Add('127.0.0.1')
    $llamaArgs.Add('--port')
    $llamaArgs.Add([string]$Paths.Port)
    $llamaArgs.Add('--ctx-size')
    $llamaArgs.Add([string]$ContextSize)
    $llamaArgs.Add('--cache-ram')
    $llamaArgs.Add('0')
    $llamaArgs.Add('--threads')
    $llamaArgs.Add([string]$Threads)
    $llamaArgs.Add('--n-predict')
    $llamaArgs.Add([string]$MaxTokens)
    $llamaArgs.Add('--alias')
    $llamaArgs.Add('sloppy')
    return $llamaArgs.ToArray()
}

function Test-SlopLocalModelHealth {
    param([Parameter(Mandatory)][string]$BaseUrl, [int]$TimeoutMs = 1000)
    $uri = $null
    if (-not [Uri]::TryCreate($BaseUrl, [UriKind]::Absolute, [ref]$uri) -or
        $uri.Scheme -ne 'http' -or -not $uri.IsLoopback) {
        return @{ Ok = $false; Reason = 'local model health URL must be loopback http' }
    }
    try {
        $resp = Invoke-WebRequest -Uri "$BaseUrl/health" -Method Get -TimeoutSec ([Math]::Max(1, [int]($TimeoutMs / 1000))) -UseBasicParsing
        return @{ Ok = ($resp.StatusCode -eq 200); Reason = $null }
    }
    catch { return @{ Ok = $false; Reason = $_.Exception.Message } }
}

function Test-SlopOwnedModelProcess {
    param([Parameter(Mandatory)][hashtable]$Paths, [System.Diagnostics.Process]$Process)
    if ($null -eq $Process) { return $false }
    try {
        $Process.Refresh()
        if ($Process.HasExited) { return $false }
        $actualPath = [IO.Path]::GetFullPath($Process.MainModule.FileName)
        $expectedPath = [IO.Path]::GetFullPath($Paths.ServerExe)
        if (-not $actualPath.Equals($expectedPath, [StringComparison]::OrdinalIgnoreCase)) { return $false }
        $processInfo = Get-CimInstance Win32_Process -Filter "ProcessId=$($Process.Id)" -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace([string]$processInfo.CommandLine) -or
            $processInfo.CommandLine.IndexOf([string]$Paths.ModelFile, [StringComparison]::OrdinalIgnoreCase) -lt 0) {
            return $false
        }

        $listeners = @(Get-NetTCPConnection -State Listen -LocalPort $Paths.Port -ErrorAction SilentlyContinue)
        if (@($listeners | Where-Object {
            $_.OwningProcess -eq $Process.Id -and $_.LocalAddress -in @('127.0.0.1','::1')
        }).Count -eq 0) { return $false }
        return (Test-SlopLocalModelHealth -BaseUrl $Paths.BaseUrl -TimeoutMs 1000).Ok
    }
    catch { return $false }
}

function Test-SlopPortAvailable {
    param([Parameter(Mandatory)][int]$Port)
    $listener = $null
    try {
        $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, $Port)
        $listener.Start()
        return $true
    }
    catch { return $false }
    finally { if ($listener) { $listener.Stop() } }
}

function Get-SlopOwnedModelProcessOnPort {
    param(
        [Parameter(Mandatory)][hashtable]$Paths,
        [object[]]$Connections,
        [scriptblock]$ProcessResolver,
        [scriptblock]$Verifier
    )
    if ($null -eq $Connections) {
        $Connections = @(Get-NetTCPConnection -State Listen -LocalPort $Paths.Port -ErrorAction SilentlyContinue)
    }
    if (-not $ProcessResolver) {
        $ProcessResolver = { param($id) Get-Process -Id $id -ErrorAction SilentlyContinue }
    }
    if (-not $Verifier) {
        $Verifier = { param($process) Test-SlopOwnedModelProcess -Paths $Paths -Process $process }
    }
    $ownerIds = @($Connections | Where-Object {
        $_ -and $_.OwningProcess -gt 0 -and $_.LocalAddress -in @('127.0.0.1','::1')
    } | Select-Object -ExpandProperty OwningProcess -Unique)
    foreach ($id in $ownerIds) {
        $process = & $ProcessResolver $id
        if ($null -eq $process) { continue }
        if (& $Verifier $process) { return $process }
    }
    return $null
}

function Register-SlopBrainJob {
    # Best effort: a brain that is not in the job still works, it just loses
    # the kill-on-parent-exit guarantee. Never fail brain startup over this.
    param([System.Diagnostics.Process]$Process)
    if ($null -eq $Process) { return $null }
    try {
        if ($script:SlopBrainJobHandle -eq [IntPtr]::Zero) {
            $script:SlopBrainJobHandle = [SlopBrainJob]::CreateKillOnClose()
        }
        if ($script:SlopBrainJobHandle -eq [IntPtr]::Zero) { return $null }
        if ([SlopBrainJob]::Assign($script:SlopBrainJobHandle, $Process.Id)) {
            return $script:SlopBrainJobHandle
        }
    } catch { }
    return $null
}

function Get-SlopCpuServerFallback {
    # A CUDA build that cannot start (old driver, broken GPU runtime) must not
    # take the local brain down with it. Return the CPU twin once; a CPU set
    # returns nothing, so a retry can never loop.
    param([Parameter(Mandatory)][hashtable]$Paths)
    if ([string]$Paths.ServerExe -notmatch 'cuda') { return $null }
    $cpuExe = Join-Path ([string]$Paths.InstallRoot) 'runtime\llama-b12676-bin-win-cpu-x64\llama-server.exe'
    if (-not (Test-Path -LiteralPath $cpuExe)) { return $null }
    # Compare resolved paths, not just the name: an install root that itself
    # contains "cuda" must not turn the CPU retry into a loop.
    if ([IO.Path]::GetFullPath([string]$Paths.ServerExe) -eq [IO.Path]::GetFullPath($cpuExe)) { return $null }
    $fallback = @{} + $Paths
    $fallback.ServerExe = $cpuExe
    return $fallback
}

function Get-SlopCpuRetryResult {
    # One bounded CPU retry after a GPU runtime failure; $null when there is
    # nothing to retry. The note is only attached when the retry succeeds.
    param(
        [Parameter(Mandatory)][hashtable]$Paths,
        [int]$ContextSize = 8192,
        [int]$WaitSeconds = 90,
        [string]$Note
    )
    $cpuPaths = Get-SlopCpuServerFallback -Paths $Paths
    if (-not $cpuPaths) { return $null }
    $retry = Start-SlopLocalModel -Paths $cpuPaths -ContextSize $ContextSize -WaitSeconds $WaitSeconds
    if ($retry.Ok) { $retry.Note = $Note }
    return $retry
}

function Start-SlopLocalModel {
    # This readiness loop may wait up to 90 seconds. Call it from a worker, never
    # from the WPF dispatcher thread.
    param(
        [Parameter(Mandatory)][hashtable]$Paths,
        [System.Diagnostics.Process]$Process,
        [int]$ContextSize = 8192,
        [int]$WaitSeconds = 90
    )
    $pre = Test-SlopLocalModelPaths -Paths $Paths
    if (-not $pre.Ok) { return @{ Ok = $false; Reason = $pre.Reason; Process = $null } }
    if ($Process) {
        if (Test-SlopOwnedModelProcess -Paths $Paths -Process $Process) {
            return @{ Ok = $true; Reason = $null; Process = $Process }
        }
        return @{ Ok = $false; Reason = 'the existing local brain is no longer the Sloppy-owned model process; restart the brain before continuing'; Process = $null }
    }
    if (-not (Test-SlopPortAvailable -Port $Paths.Port)) {
        $adopted = Get-SlopOwnedModelProcessOnPort -Paths $Paths
        if ($adopted) {
            return @{ Ok = $true; Reason = $null; Process = $adopted }
        }
        return @{ Ok = $false; Reason = 'another program is using the local brain port; Sloppy will not send prompts to an unverified local service'; Process = $null }
    }
    $ContextSize = Resolve-SlopLocalContextSize -ContextSize $ContextSize
    $llamaArgs = New-SlopLlamaArguments -Paths $Paths -ContextSize $ContextSize
    $startInfo = [Diagnostics.ProcessStartInfo]::new()
    $startInfo.FileName = $Paths.ServerExe
    $startInfo.WorkingDirectory = Split-Path -Parent $Paths.ServerExe
    $startInfo.UseShellExecute = $false
    $startInfo.CreateNoWindow = $true
    foreach ($arg in $llamaArgs) { [void]$startInfo.ArgumentList.Add([string]$arg) }
    try { $proc = [Diagnostics.Process]::Start($startInfo) }
    catch {
        $retry = Get-SlopCpuRetryResult -Paths $Paths -ContextSize $ContextSize -WaitSeconds $WaitSeconds `
            -Note 'The GPU runtime could not start, so the built-in brain is running on the CPU build.'
        if ($retry -and $retry.Ok) { return $retry }
        return @{ Ok = $false; Reason = 'the built-in brain could not be started; check the installed runtime and try again'; Process = $null }
    }
    # Tie the brain's lifetime to this process before anything can fail.
    Register-SlopBrainJob -Process $proc | Out-Null
    $deadline = [DateTime]::UtcNow.AddSeconds($WaitSeconds)
    while ([DateTime]::UtcNow -lt $deadline) {
        if ($proc.HasExited) {
            $retry = Get-SlopCpuRetryResult -Paths $Paths -ContextSize $ContextSize -WaitSeconds $WaitSeconds `
                -Note 'The GPU runtime stopped during startup, so the built-in brain is running on the CPU build.'
            if ($retry -and $retry.Ok) { return $retry }
            return @{ Ok = $false; Reason = 'the built-in brain stopped while starting; close other apps to free memory and try again'; Process = $null }
        }
        if ((Test-SlopOwnedModelProcess -Paths $Paths -Process $proc)) {
            return @{ Ok = $true; Reason = $null; Process = $proc }
        }
        Start-Sleep -Milliseconds 500
    }
    if (-not $proc.HasExited) { Stop-Process -Id $proc.Id -Force }
    return @{ Ok = $false; Reason = 'the built-in brain took too long to wake; close other apps and try again'; Process = $null }
}

function Stop-SlopLocalModel {
    param([System.Diagnostics.Process]$Process)
    if ($null -eq $Process -or $Process.HasExited) { return }
    Stop-Process -Id $Process.Id -Force
}

function Format-SlopLocalModelFailure {
    param([Parameter(Mandatory)][string]$Reason)
    if ($Reason -match 'memory|resource|out of memory') {
        return 'There is not enough free memory. Close a few apps or use Sleep model in the tray, then try again.'
    }
    return "$Reason You can change brains any time from the tray."
}
