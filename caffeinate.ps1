[CmdletBinding()]
param(
    [Alias('d')]
    [switch]$Display,

    [Alias('i')]
    [switch]$Idle,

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
  caffeinate [-d] [-i] [-t seconds] [-w processId]

Options:
  -d, -Display         Keep the display on as well as the system.
  -i, -Idle            Explicitly prevent idle sleep (the default behavior).
  -t, -Seconds         Stop after the given number of seconds.
  -w, -WaitForProcess  Stay awake until this process ID exits.
  -h, -Help, --help    Show this help.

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

if (-not ('CaffeinateNative' -as [type])) {
    $nativeSource = @"
using System;
using System.Runtime.InteropServices;

public static class CaffeinateNative
{
    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern uint SetThreadExecutionState(uint executionState);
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

# ES_CONTINUOUS | ES_SYSTEM_REQUIRED. With ES_CONTINUOUS, Windows keeps
# this request in effect until it is cleared during shutdown of this script.
$executionState = [uint32]2147483649
if ($Display) {
    # ES_DISPLAY_REQUIRED
    $executionState = $executionState -bor [uint32]2
}

$previousState = [CaffeinateNative]::SetThreadExecutionState($executionState)
if ($previousState -eq 0) {
    $nativeError = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
    throw [System.ComponentModel.Win32Exception]::new($nativeError, 'Could not request an awake system state.')
}

try {
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $displayText = if ($Display) { ' and display' } else { '' }
    $waitText = if ($WaitForProcess) { " until process $WaitForProcess exits" } else { '' }
    $durationText = if ($Seconds) { " for $Seconds second(s)" } else { '' }
    Write-Output "Keeping the system$displayText awake$durationText$waitText. Press Ctrl+C to stop."

    while ($true) {
        if ($Seconds -and $clock.Elapsed.TotalSeconds -ge $Seconds) {
            break
        }

        if ($WaitForProcess) {
            $targetProcess = Get-Process -Id $WaitForProcess -ErrorAction SilentlyContinue
            if ($null -eq $targetProcess) {
                break
            }
        }

        Start-Sleep -Seconds 1
    }
}
finally {
    # ES_CONTINUOUS without required-state flags releases this script's request.
    $clearResult = [CaffeinateNative]::SetThreadExecutionState([uint32]2147483648)
    if ($clearResult -eq 0) {
        Write-Warning 'Could not explicitly clear the awake request.'
    }
}