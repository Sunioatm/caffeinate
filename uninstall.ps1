$ErrorActionPreference = 'Stop'

$installDir = Join-Path $env:LOCALAPPDATA 'Programs\caffeinate'
$normalizedInstallDir = [System.IO.Path]::GetFullPath($installDir).TrimEnd('\')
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

[Environment]::SetEnvironmentVariable('Path', ($remainingEntries -join ';'), 'User')

if (Test-Path -LiteralPath $installDir) {
    Remove-Item -LiteralPath $installDir -Recurse -Force
}

if (-not ('CaffeinatePathNotify' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class CaffeinatePathNotify
{
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern IntPtr SendMessageTimeout(
        IntPtr hWnd, uint msg, IntPtr wParam, string lParam,
        uint flags, uint timeout, out IntPtr result);
}
"@ -Language CSharp -ErrorAction Stop
}

$messageResult = [IntPtr]::Zero
[void][CaffeinatePathNotify]::SendMessageTimeout(
    [IntPtr]65535, 0x001A, [IntPtr]::Zero, 'Environment', 2, 5000, [ref]$messageResult
)

Write-Host "Removed caffeinate from $installDir and your user PATH."
