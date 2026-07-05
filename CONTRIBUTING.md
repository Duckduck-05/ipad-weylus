# Contributing

Thanks for improving `ipad-weylus`.

The project goal is a readable one-file Bash launcher for using an iPad as a
Linux second monitor through Weylus. Keep changes simple and easy to audit.

## Development Checks

Run:

```bash
bash -n ipad-weylus.sh
shellcheck ipad-weylus.sh
```

If `shellcheck` is not installed:

```bash
sudo apt install shellcheck
```

## Pull Request Guidelines

- Keep the Bash script readable.
- Avoid hidden downloads or opaque install steps.
- Document new system changes in `README.md`.
- Explain security-sensitive behavior, especially anything involving `sudo`,
  networking, or `uinput`.
- Prefer private LAN/VPN assumptions over public-internet exposure.
