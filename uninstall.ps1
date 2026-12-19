$ErrorActionPreference = 'Stop'

$installDir = Join-Path $env:LOCALAPPDATA 'Programs\caffeinate'
$normalizedInstallDir = [System.IO.Path]::GetFullPath($installDir).TrimEnd('\')

Write-Host '[1/4] Checking your user PATH...'
$currentUserPath = [Environment]::GetEnvironmentVariable('Path', 'User')
$remainingEntries = @()

foreach ($entry in ($currentUserPath -split ';')) {
    if ([string]::IsNullOrWhiteSpace($entry)) {
        continue
    }

    try {
        $normalizedEntry = [System.IO.Path]::GetFullPath($entry).TrimEnd('\')
        if ($normalizedEntry -ieq $normalizedInstallDir) {
            continue
        }
    }
    catch {
        # Keep unrelated PATH entries that cannot be normalized.
    }

    $remainingEntries += $entry
}

Write-Host '[2/4] Removing caffeinate from your user PATH...'
[Environment]::SetEnvironmentVariable('Path', ($remainingEntries -join ';'), 'User')

Write-Host "[3/4] Removing installed files from $installDir..."
if (Test-Path -LiteralPath $installDir) {
    Remove-Item -LiteralPath $installDir -Recurse -Force
}

Write-Host '[4/4] Notifying Windows about the PATH change...'
if (-not ('CaffeinatePathBroadcaster' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class CaffeinatePathBroadcaster
{
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern bool PostMessage(
        IntPtr hWnd, uint msg, IntPtr wParam, string lParam);
}
"@ -Language CSharp -ErrorAction Stop
}

$posted = [CaffeinatePathBroadcaster]::PostMessage(
    [IntPtr]65535, 0x001A, [IntPtr]::Zero, 'Environment'
)
if (-not $posted) {
    Write-Warning 'Windows did not accept the PATH notification. Restart your terminal to refresh PATH.'
}

Write-Host 'Uninstallation completed.'
