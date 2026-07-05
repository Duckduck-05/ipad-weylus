# Security Policy

`ipad-weylus` is a local-network helper script. It changes display configuration,
installs packages through `apt`/Flatpak, and configures `uinput` permissions so
Weylus can provide touch and stylus input.

## Supported Use

Use this project only on:

- your own Linux machine
- a trusted private LAN
- a private VPN such as Tailscale

Do not expose Weylus directly to the public internet.

## Audit Before Running

This project is intentionally a single Bash entrypoint:

```bash
less ipad-weylus.sh
```

Look for the commands that use `sudo` before running `setup`.

## Reporting Security Issues

Please open a GitHub issue if you find a risky default, unsafe command, or
misleading documentation. If the issue is sensitive, avoid posting secrets,
tokens, public IPs, or private network details.

## Notes

GitHub Actions run syntax and shell checks, but CI is not a security guarantee.
Users should still read shell scripts before executing them.
