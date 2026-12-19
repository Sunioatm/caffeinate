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
    caffeinate -d -t 3600
    caffeinate -w 1234

You can also run it from the project folder without installing:

    .\caffeinate.cmd --help
    .\caffeinate.cmd -d -t 900

Options:

- -i prevents idle sleep. This is the default, including when no options are supplied.
- -d also keeps the display on.
- -t seconds stops automatically after the given number of seconds.
- -w processId stays active until that process exits.
- -h, -Help, and --help display help.

When both -t and -w are supplied, the command stops when either condition is met. Without a duration or process ID, press Ctrl+C to stop.

## How it works

The script uses the Windows SetThreadExecutionState API and clears its request when it exits. It does not simulate keyboard or mouse input, change the power plan, or override a manual sleep action such as closing a laptop lid.

## License

MIT. See [LICENSE](LICENSE).
