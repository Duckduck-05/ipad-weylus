# ipad-weylus.sh

Use an iPad browser as a left-side second monitor for Ubuntu/Xorg with Weylus.

This project is intentionally a single Bash entrypoint: `ipad-weylus.sh`.

## What It Does

- Installs Flatpak and Weylus Community Edition.
- Enables Xorg `VirtualHeads` so Ubuntu exposes `VIRTUAL1`.
- Starts Weylus and prints the iPad URL.
- Serves a small cache-busting Weylus client patch that auto-selects `Monitor: VIRTUAL1`.
- Provides a foreground mode where `Ctrl+C` stops Weylus and disables the virtual screen.

## Requirements

- Ubuntu on Xorg/X11.
- Intel Xorg driver support for `VirtualHeads`.
- iPad and Ubuntu on the same LAN, or Tailscale.

Wayland is not the target for this script.

## Quick Start

```bash
git clone <your-repo-url>
cd <your-repo>
bash ipad-weylus.sh setup
sudo reboot
```

After logging back in with Ubuntu on Xorg:

```bash
bash ipad-weylus.sh serve
```

Open the printed URL on the iPad. If Safari keeps stale state, close the old tab and open a new one.

## Daily Use

Background mode:

```bash
bash ipad-weylus.sh start
```

Stop and return to the laptop-only layout:

```bash
bash ipad-weylus.sh stop
```

Foreground mode:

```bash
bash ipad-weylus.sh serve
```

In foreground mode, press `Ctrl+C` to stop Weylus and disable `VIRTUAL1`.

## Useful Commands

```bash
bash ipad-weylus.sh status
bash ipad-weylus.sh recover
bash ipad-weylus.sh nettest
bash ipad-weylus.sh undo
```

## Configuration

Override defaults with environment variables:

```bash
LAPTOP_OUTPUT=eDP-1 VIRTUAL_OUTPUT=VIRTUAL1 WEYLUS_PORT=1701 bash ipad-weylus.sh serve
```

Common variables:

- `LAPTOP_OUTPUT`: laptop display output, default `eDP1`
- `VIRTUAL_OUTPUT`: virtual display output, default `VIRTUAL1`
- `WEYLUS_PORT`: Weylus HTTP port, default `1701`
- `WEYLUS_ACCESS_CODE`: Weylus access code, default `ipad`

## Security Notes

The setup command configures `uinput` so Weylus can provide touch and stylus input. This lets your user synthesize input system-wide. Only use this on machines you trust.

Do not expose the Weylus port directly to the public internet. Use a private LAN or a VPN such as Tailscale.

## License

MIT
