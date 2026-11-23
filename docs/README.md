# Kassandra TV documentation

Kassandra TV shows your Home Assistant home on an Android TV and is driven entirely by the remote.
The short version is in the [README](../README.md); this is the full documentation.
[Dokumentacja po polsku](pl/README.md).

## For users

| Document | What it covers |
|---|---|
| [Installation](installation.md) | requirements, which APK, installing on the TV, updates, uninstalling |
| [First start and settings](setup.md) | setup from your phone with a QR code, the token, security, changing the server, demo mode, language |
| [Using the remote and the screens](using.md) | what each tab shows and what the remote buttons do |
| [How Kassandra finds your home](discovery.md) | discovery rules for rooms, scenes, lights, water meter, car and boiler, and how to prepare HA |
| [The household file `home.json`](home-file.md) | every field, with examples |
| [Troubleshooting](troubleshooting.md) | missing tabs, a "silent" sensor, cameras without video, a rejected token |

## For developers

| Document | What it covers |
|---|---|
| [Building and releases](building.md) | Flutter, tests, custom builds, demo mode, screenshots, signing, GitHub Actions |
| [Architecture](architecture.md) | how data flows from HA, the source tree, setup, demo mode, translations |
| [Contributing](../CONTRIBUTING.md) | rules for changes, tests, keeping household data out |
| [Security](../SECURITY.md) | reporting a vulnerability, what the app does with the token |
