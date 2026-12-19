[CmdletBinding()]
param(
    [Alias('d')]
    [switch]$Display,

    [Alias('i')]
    [switch]$Idle,

    [Alias('m')]
    [switch]$Disk,

    [Alias('s')]
    [switch]$System,

    [Alias('u')]
    [switch]$UserActivity,

    [Alias('t')]
    [ValidateRange(1, 2147483647)]
    [int]$Seconds,

    [Alias('w')]
    [ValidateRange(1, 2147483647)]
    [int]$WaitForProcess,

    [Alias('h')]
    [switch]$Help,

    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$ExtraArguments
)

if ($Help -or ($ExtraArguments -contains '--help')) {
    Write-Output @"
caffeinate for Windows

Usage:
  caffeinate [--help]
  caffeinate [-d] [-i] [-m] [-s] [-u] [-t seconds] [-w processId]

Options:
  -d, -Display         Keep the system and display awake.
  -i, -Idle            Prevent idle sleep, regardless of power source.
  -m, -Disk            Recognized for compatibility; does not prevent disk idle on Windows.
  -s, -System          Prevent idle sleep only while AC power is detected.
  -u, -UserActivity    Request the system/display awake temporarily (5 seconds by default).
  -t, -Seconds         Stop after the given number of seconds.
  -w, -WaitForProcess  Stay active until this process ID exits.
  -h, -Help, --help    Show this help.

Windows does not simulate keyboard or mouse activity for -u.
With no duration or process ID, press Ctrl+C to stop.
"@
    return
}

$unknownArguments = @($ExtraArguments | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and $_ -ne '--help' })
if ($unknownArguments.Count -gt 0) {
    throw "Unknown argument(s): $($unknownArguments -join ' ')"
}

if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
    throw 'caffeinate for Windows must be run on Windows.'
}

$durationSpecified = $PSBoundParameters.ContainsKey('Seconds')
$hasExplicitPowerBehavior = $Display -or $Idle -or $System -or $UserActivity
$defaultIdle = -not $hasExplicitPowerBehavior
$userActivitySeconds = if ($durationSpecified) { $Seconds } else { 5 }

if ($Disk) {
    Write-Warning 'Windows has no disk-idle request equivalent. -m adds no disk-idle protection; the disk may still spin down.'
}

if (-not ('CaffeinateNative' -as [type])) {
    $nativeSource = @"
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;

[StructLayout(LayoutKind.Sequential)]
public struct CaffeinateSystemPowerStatus
{
    public byte ACLineStatus;
    public byte BatteryFlag;
    public byte BatteryLifePercent;
    public byte SystemStatusFlag;
    public uint BatteryLifeTime;
    public uint BatteryFullLifeTime;
}

public static class CaffeinateNative
{
    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern uint SetThreadExecutionState(uint executionState);

    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GetSystemPowerStatus(out CaffeinateSystemPowerStatus status);

    public static byte GetAcLineStatus()
    {
        CaffeinateSystemPowerStatus status;
        if (!GetSystemPowerStatus(out status))
        {
            throw new Win32Exception(Marshal.GetLastWin32Error());
        }

        return status.ACLineStatus;
    }
}
"@
    Add-Type -TypeDefinition $nativeSource -Language CSharp -ErrorAction Stop
}

if ($WaitForProcess) {
    $targetProcess = Get-Process -Id $WaitForProcess -ErrorAction SilentlyContinue
    if ($null -eq $targetProcess) {
        throw "No running process was found with ID $WaitForProcess."
    }
}

$continuousFlag = [uint32]2147483648
$systemRequiredFlag = [uint32]1
$displayRequiredFlag = [uint32]2
$lastExecutionState = $null
$warnedUnknownAcPower = $false
$lastAcStatus = $null

try {
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $durationText = if ($durationSpecified) { " for $Seconds second(s)" } else { '' }
    $waitText = if ($WaitForProcess) { " until process $WaitForProcess exits" } else { '' }
    Write-Output "Caffeinate is active$durationText$waitText. Press Ctrl+C to stop."

    if ($System) {
        Write-Output 'The -s system-sleep request is active only while AC power is detected.'
    }
    if ($UserActivity) {
        Write-Output "The -u temporary display request lasts $userActivitySeconds second(s); it does not simulate keyboard or mouse input."
    }

    while ($true) {
        if ($durationSpecified -and $clock.Elapsed.TotalSeconds -ge $Seconds) {
            break
        }

        if ($WaitForProcess) {
            $targetProcess = Get-Process -Id $WaitForProcess -ErrorAction SilentlyContinue
            if ($null -eq $targetProcess) {
                break
            }
        }

        $onAcPower = $false
        if ($System) {
            $acStatus = [CaffeinateNative]::GetAcLineStatus()
            $onAcPower = $acStatus -eq 1
            if ($acStatus -eq 1 -and $lastAcStatus -ne 1) {
                Write-Output 'AC power detected; -s request enabled.'
            }
            elseif ($acStatus -eq 0 -and $lastAcStatus -ne 0) {
                Write-Output 'Battery power detected; -s request disabled.'
            }
            $lastAcStatus = $acStatus
            if ($acStatus -ne 0 -and $acStatus -ne 1 -and -not $warnedUnknownAcPower) {
                Write-Warning 'AC power status is unknown, so -s will not request an awake state.'
                $warnedUnknownAcPower = $true
            }
        }

        $userActivityActive = $UserActivity -and ($clock.Elapsed.TotalSeconds -lt $userActivitySeconds)
        $needsSystem = $defaultIdle -or $Idle -or $Display -or ($System -and $onAcPower) -or $userActivityActive
        $needsDisplay = $Display -or $userActivityActive

        $requiredFlags = [uint32]0
        if ($needsSystem) {
            $requiredFlags = $requiredFlags -bor $systemRequiredFlag
        }
        if ($needsDisplay) {
            $requiredFlags = $requiredFlags -bor $displayRequiredFlag
        }

        $nextExecutionState = $continuousFlag -bor $requiredFlags
        if (($null -eq $lastExecutionState) -or ($nextExecutionState -ne $lastExecutionState)) {
            $previousState = [CaffeinateNative]::SetThreadExecutionState($nextExecutionState)
            if ($previousState -eq 0) {
                $nativeError = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw [System.ComponentModel.Win32Exception]::new($nativeError, 'Could not update the awake request.')
            }
            $lastExecutionState = $nextExecutionState
        }

        Start-Sleep -Seconds 1
    }
}
finally {
    # ES_CONTINUOUS without required-state flags releases this script's request.
    $clearResult = [CaffeinateNative]::SetThreadExecutionState($continuousFlag)
    if ($clearResult -eq 0) {
        Write-Warning 'Could not explicitly clear the awake request.'
    }
}
