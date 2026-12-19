$ErrorActionPreference = 'Stop'

$installDir = Join-Path $env:LOCALAPPDATA 'Programs\caffeinate'
$normalizedInstallDir = [Environment]::ExpandEnvironmentVariables($installDir.TrimEnd('\'))

Write-Host '[1/5] Reading your user PATH...'
$currentUserPath = [Environment]::GetEnvironmentVariable('Path', 'User')
$remainingEntries = @()

foreach ($entry in ($currentUserPath -split ';')) {
    if ([string]::IsNullOrWhiteSpace($entry)) {
        continue
    }

    $candidate = [Environment]::ExpandEnvironmentVariables($entry.Trim().Trim('"')).TrimEnd('\')
    if ([string]::Equals($candidate, $normalizedInstallDir, [StringComparison]::OrdinalIgnoreCase)) {
        continue
    }

    $remainingEntries += $entry
}

Write-Host '[2/5] Updating your user PATH...'
[Environment]::SetEnvironmentVariable('Path', ($remainingEntries -join ';'), 'User')

Write-Host "[3/5] Removing installed files from $installDir..."
if (Test-Path -LiteralPath $installDir) {
    Remove-Item -LiteralPath $installDir -Recurse -Force
}
else {
    Write-Host 'No installed files were found.'
}

Write-Host '[4/5] Preparing the Windows environment notification...'
if (-not ('CaffeinatePathNotifier' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class CaffeinatePathNotifier
{
    [DllImport("user32.dll", EntryPoint = "SendMessageTimeoutW", SetLastError = true)]
    public static extern IntPtr SendMessageTimeout(
        IntPtr hWnd, uint msg, IntPtr wParam, string lParam,
        uint flags, uint timeout, out IntPtr result);
}
"@ -Language CSharp -ErrorAction Stop
}

Write-Host '[5/5] Notifying Windows about the PATH change...'
$messageResult = [IntPtr]::Zero
$notificationResult = [CaffeinatePathNotifier]::SendMessageTimeout(
    [IntPtr]65535, 0x001A, [IntPtr]::Zero, 'Environment', 2, 250, [ref]$messageResult
)
if ($notificationResult -eq [IntPtr]::Zero) {
    Write-Warning 'The PATH was updated, but Windows did not confirm the environment refresh. Restart your terminal if needed.'
}

Write-Host 'Uninstallation completed.'
