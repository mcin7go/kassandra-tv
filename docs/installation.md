# Installation

## Requirements

- **A TV or streaming box running Android TV / Google TV.** For example Mi Box, Sony BRAVIA, Chromecast
  with Google TV, Nvidia Shield, TCL or Philips. Tizen (Samsung) and webOS (LG) are not supported.
- **Home Assistant** on the same home network. Any installation type works: OS, Container or Core.
  - The weather forecast needs HA 2023.9 or newer.
  - Floors need HA 2024.4 or newer. Without floors, all rooms share one row.
- **A phone** on the same Wi-Fi, only for the first setup.

You can try the app without Home Assistant: the setup screen has a **Demo mode** button.

## Which APK

Every release on the [Releases](../../../releases) page has two files:

| File | For |
|---|---|
| `kassandra-tv-vX.Y.Z-armv7.apk` | most TVs and boxes (Mi Box, Sony on Android TV 9, older TCL) |
| `kassandra-tv-vX.Y.Z-arm64.apk` | newer 64-bit devices (Nvidia Shield, Chromecast with Google TV, recent Sony) |

If you are not sure which one you need, take `armv7`: it also runs on 64-bit devices.

## Installing on the TV

### With adb (from a computer)

1. On the TV, turn on **Developer options**: Settings → About → click *Build* seven times.
2. In Developer options, turn on **USB debugging**. Many TVs also have a separate *Network debugging*
   switch.
3. On the computer:

   ```sh
   adb connect <tv-ip>:5555
   adb install -r kassandra-tv-v1.0.0-armv7.apk
   ```

   The first time you connect, the TV asks whether to allow debugging. Choose *Always allow*.

### Without a computer

1. Install **Downloader** or **Send Files to TV** from the Play Store.
2. Use it to download the APK, then open the APK.
3. The TV asks for permission to install apps from that source.

Kassandra then appears in the app list with its own banner.

## Updating

Install the newer APK the same way (`adb install -r …`). Your settings (HA address, token, household file)
are kept.

> **An update only installs if both APKs are signed with the same key.** Releases on GitHub are signed with
> the project key. If you built an APK yourself (with your own or a debug key), Android refuses the update
> with `INSTALL_FAILED_UPDATE_INCOMPATIBLE`. In that case, uninstall the old version and set Kassandra up
> again.

## Uninstalling

Settings → Apps → Kassandra → Uninstall, or:

```sh
adb uninstall io.github.kasandra.kassandra_android_tv
```

The saved address and token are removed with the app. To revoke the token itself, go to HA: your
profile → Security.

Next: [First start and settings](setup.md).
