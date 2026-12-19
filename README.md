# caffeinate for Windows

A small command-line utility that prevents Windows from entering idle sleep. It can also keep the display on, stop after a duration, or stay active while another process runs.

## Requirements

- Windows 10 or Windows 11
- Windows PowerShell 5.1 or PowerShell 7

## Install

From the project folder, run:

    .\install.cmd

This installs the command under your user profile at LocalAppData\Programs\caffeinate and adds that folder to your user PATH. It does not require administrator rights. Open a new terminal after installation.

To remove the installed command, run:

    .\uninstall.cmd

## Usage

After installing, use the command without a file extension:

    caffeinate
    caffeinate --help
    caffeinate -d
    caffeinate -s -t 3600
    caffeinate -u -t 5
    caffeinate -w 1234

You can also run it from the project folder without installing:

    .\caffeinate.cmd --help
    .\caffeinate.cmd -d -t 900

Options:

- -i prevents idle sleep, regardless of power source. This is the default when no power behavior flag is supplied.
- -d keeps the system and display awake.
- -s prevents idle sleep only while Windows reports AC power.
- -u requests the system and display stay awake temporarily. It lasts 5 seconds by default, or for the duration given by -t. It does not simulate input.
- -m is recognized for compatibility, but Windows has no disk-idle request equivalent; disks may still spin down.
- -t seconds stops after the given number of seconds.
- -w processId stays active until that process exits.
- -h, -Help, and --help display help.

When both -t and -w are supplied, the command stops when either condition is met. Without a duration or process ID, press Ctrl+C to stop.

## How it works

The script uses the Windows SetThreadExecutionState API and checks AC power for -s. It clears its request when it exits. Windows does not support declaring synthetic user activity through this API, so -u requests a temporary awake display instead of simulating input. Disk idle prevention with -m is not available through this implementation. The script does not change the power plan or override manual sleep actions such as closing a laptop lid.

## License

MIT. See [LICENSE](LICENSE).
