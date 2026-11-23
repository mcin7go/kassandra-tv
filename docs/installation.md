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

Every release on the [Releases](../../../releases) page has two Android files (and a Windows zip, see [Windows](#windows)):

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

## Windows

Kassandra also runs on a Windows PC (64-bit Windows 10 or 11), for example on a wall-mounted screen or a
PC connected to the TV.

1. **Download** `kassandra-tv-vX.Y.Z-windows-x64.zip` from [Releases](../../../releases).
2. **Unpack it** to a folder of your choice, e.g. `C:\Program Files\Kassandra`, and start `kassandra.exe`.
   - The exe is not code-signed, so SmartScreen may warn about an unknown app. Choose *More info* →
     *Run anyway*.
   - When the setup screen starts, Windows Firewall asks whether Kassandra may accept connections. Allow it
     on **private networks**; this is the setup page.
3. **Set it up,** in one of two ways:
   - **With a settings file (simplest on a PC):** rename `kassandra.example.ini` (in the zip) to
     `kassandra.ini`, enter your HA address and token, and start Kassandra again. It connects straight
     away. A `home.json` next to `kassandra.exe` is used as the [household file](home-file.md).
   - **With the setup page:** open the address shown on the screen (e.g. `http://192.168.1.50:8099/123456`)
     in a browser, on this PC or on your phone, and enter the HA address and token.

   ```ini
   [homeassistant]
   url = http://192.168.1.10:8123
   token = eyJhbGciOi...
   ```

   `kassandra.ini` wins over settings made on the setup page. It holds your token, so keep it to yourself.

**On a PC:**
- **Keys:** arrows move, **Enter** is OK, **Esc** is Back. The mouse works too.
- **Cameras:** snapshots every 2 seconds instead of live video (the video player has no Windows version).
  Sound and pan & tilt work.

To update, replace the folder's contents with the new zip; settings are kept. To uninstall, delete the
folder.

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
