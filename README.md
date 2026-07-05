# ipad-weylus

Use an iPad as a second monitor for Ubuntu/Xorg through Weylus.

[![Shell checks](https://github.com/Duckduck-05/ipad-weylus/actions/workflows/shellcheck.yml/badge.svg?branch=main)](https://github.com/Duckduck-05/ipad-weylus/actions/workflows/shellcheck.yml?query=branch%3Amain)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

Keywords: iPad second monitor Linux, Ubuntu iPad external display, Weylus iPad
monitor, Linux tablet monitor, Xorg VirtualHeads, VIRTUAL1, iPad as monitor.

`ipad-weylus.sh` is a single Bash script that creates an Xorg virtual display,
starts Weylus, and prints the URL to open on the iPad. It is built for the
practical case where you want an iPad sitting next to a Linux laptop as an
extra screen, without buying a hardware display dongle.

The script is plain text and intentionally small enough to audit before running:

```bash
less ipad-weylus.sh
```

The default layout puts the iPad on the **left** side of the laptop display.

## Why This Exists

Weylus is good, but the Linux virtual-monitor setup around it is easy to get
wrong:

- Ubuntu must be running Xorg, not Wayland.
- Xorg must expose a virtual output such as `VIRTUAL1`.
- Weylus must capture `Monitor: VIRTUAL1`, not the whole desktop.
- iPad Safari may keep stale page state, which can make the Capture dropdown
  look empty until a new tab is opened.

This script automates the boring parts and adds a small Weylus client patch so
the iPad page keeps refreshing the capture list and auto-selects
`Monitor: VIRTUAL1` when possible.

## How It Works

The script:

1. Installs Flatpak and Weylus Community Edition.
2. Installs the Intel Xorg driver used for `VirtualHeads`.
3. Writes an Xorg config that exposes `VIRTUAL1` and `VIRTUAL2`.
4. Configures `uinput` permissions for touch and stylus input.
5. Enables `VIRTUAL1` with a 1368x1024 mode.
6. Starts Weylus on `0.0.0.0:1701`.
7. Prints the LAN URL to open on the iPad.
8. Serves a cache-busted Weylus client script that auto-selects
   `Monitor: VIRTUAL1`.

## Requirements

- Ubuntu or an Ubuntu-based desktop Linux distribution.
- Xorg/X11 session.
- Intel graphics path that supports Xorg `VirtualHeads`.
- iPad on the same LAN as the Linux machine, or connected through a private VPN
  such as Tailscale.
- `sudo` access on the Linux machine.

Wayland is not supported by this script. Log out and choose **Ubuntu on Xorg**
from the login-screen gear menu if your distribution starts Wayland by default.

## Install

Clone the repository:

```bash
git clone https://github.com/Duckduck-05/ipad-weylus.git
cd ipad-weylus
```

Run one-time setup:

```bash
bash ipad-weylus.sh setup
```

Reboot:

```bash
sudo reboot
```

At the login screen, choose **Ubuntu on Xorg** if the option is available.

Verify after login:

```bash
echo "$XDG_SESSION_TYPE"
xrandr | grep VIRTUAL
```

Expected:

```text
x11
VIRTUAL1 disconnected ...
VIRTUAL2 disconnected ...
```

## Daily Use

Recommended foreground mode:

```bash
bash ipad-weylus.sh serve
```

Open the printed URL on the iPad, for example:

```text
http://192.168.1.47:1701/?access_code=ipad
```

When you are done, press `Ctrl+C` in the terminal. The script will stop Weylus,
disable `VIRTUAL1`, and return to the normal laptop-only layout.

Background mode:

```bash
bash ipad-weylus.sh start
```

Stop background mode:

```bash
bash ipad-weylus.sh stop
```

## iPad Steps

1. Open the printed `http://...:1701/?access_code=ipad` URL in Safari.
2. If Safari asks for an access code, enter `ipad`.
3. If the Capture dropdown is visible, choose `Monitor: VIRTUAL1`.
4. If Capture is empty or stale, close the tab and open a new one.
5. For a cleaner full-screen feel, use Safari Share -> Add to Home Screen.

Do not choose:

- `Desktop`
- `Monitor: eDP1`
- the whole desktop / all monitors

Choose:

```text
Monitor: VIRTUAL1
```

## Commands

```bash
bash ipad-weylus.sh setup
bash ipad-weylus.sh serve
bash ipad-weylus.sh start
bash ipad-weylus.sh stop
bash ipad-weylus.sh recover
bash ipad-weylus.sh status
bash ipad-weylus.sh nettest
bash ipad-weylus.sh undo
```

Command summary:

- `setup`: install Weylus and write the Xorg/uinput configuration.
- `serve`: start a foreground session; `Ctrl+C` cleans everything up.
- `start`: start a background session.
- `stop`: stop Weylus and disable `VIRTUAL1`.
- `recover`: restart Weylus and recreate the virtual screen.
- `status`: show session, display, network, URL, and log status.
- `nettest`: start a plain HTTP page to check whether the iPad can reach Linux.
- `undo`: remove the Xorg VirtualHeads and uinput configuration.

## Configuration

Defaults:

```text
LAPTOP_OUTPUT=eDP1
VIRTUAL_OUTPUT=VIRTUAL1
VIRTUAL_WIDTH=1368
VIRTUAL_HEIGHT=1024
WEYLUS_PORT=1701
WEYLUS_ACCESS_CODE=ipad
```

Override values with environment variables:

```bash
LAPTOP_OUTPUT=eDP-1 VIRTUAL_OUTPUT=VIRTUAL1 WEYLUS_PORT=1701 bash ipad-weylus.sh serve
```

If your laptop display is not `eDP1`, find the right output:

```bash
xrandr | grep " connected"
```

Then run with the correct output:

```bash
LAPTOP_OUTPUT=eDP-1 bash ipad-weylus.sh serve
```

## Troubleshooting

### The iPad cannot open the URL

Run:

```bash
bash ipad-weylus.sh status
```

Check that the output shows:

```text
Weylus local HTTP: 200
Weylus LAN HTTP: 200
```

Then test raw network access:

```bash
bash ipad-weylus.sh nettest
```

Open the printed `:8765` URL on the iPad. If that plain test page does not
open, the issue is Wi-Fi/router isolation, VPN, or a different network.

Common fixes:

- Put the iPad and Linux machine on the same Wi-Fi network.
- Avoid guest Wi-Fi networks.
- Disable iCloud Private Relay or VPN temporarily.
- Use `http://`, not `https://`.
- Try a phone hotspot with both devices connected to the hotspot.

### The Capture dropdown is empty

Close the old iPad tab and open a new one. Safari can keep stale JavaScript and
WebSocket state across reloads.

The script serves a cache-busted Weylus client patch, but an already-open tab
may still be running the old page state.

### Capture shows options but no `VIRTUAL1`

Look for:

```text
Monitor: VIRTUAL1
```

Weylus names monitor captures with the `Monitor:` prefix.

### `VIRTUAL1` does not exist

You are probably not in an Xorg session, or the Xorg VirtualHeads config has not
loaded yet.

Check:

```bash
echo "$XDG_SESSION_TYPE"
xrandr | grep VIRTUAL
```

If needed:

```bash
bash ipad-weylus.sh setup
sudo reboot
```

Then log in with **Ubuntu on Xorg**.

### Weylus opens on the invisible virtual screen

Run:

```bash
bash ipad-weylus.sh recover
```

The script turns off the virtual output first, restarts Weylus, then turns the
virtual output back on.

## Security

This script is meant for private LAN or private VPN use.

Do not expose Weylus directly to the public internet. Weylus can receive input
events from the browser, and this script configures `uinput` so touch/stylus
input can be injected into the Linux desktop session.

Before running any shell script from the internet, inspect it:

```bash
less ipad-weylus.sh
```

This repository also includes GitHub Actions shell checks so changes are syntax
checked in public CI. CI does not prove a script is safe, but it makes the
project easier to review and harder to accidentally break.

Use one of these instead:

- trusted home LAN
- phone hotspot
- Tailscale or another private VPN

## Uninstall

Remove the Xorg VirtualHeads and uinput rules:

```bash
bash ipad-weylus.sh undo
sudo reboot
```

If you also want to remove Weylus:

```bash
flatpak uninstall io.github.electronstudio.WeylusCommunityEdition
```

## Scope

This project is intentionally small:

- one Bash entrypoint
- no daemon
- no packaging system yet
- no Wayland support

The goal is a reliable, understandable setup path for Linux users who want an
iPad as an extra monitor through Weylus.

## Contributing

Issues and pull requests are welcome, especially for:

- other laptop output names such as `eDP-1`
- other iPad resolutions
- clearer troubleshooting notes
- safer defaults
- testing on more Ubuntu versions

Please keep the project easy to audit. Prefer simple Bash and documented system
commands over opaque installers.

## License

MIT
