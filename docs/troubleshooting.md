# Troubleshooting

## Setup

**The phone cannot open the page from the QR code.**
- **Same network:** the phone must be on the same network as the TV, not on mobile data or a guest network.
- **Client isolation:** some routers keep Wi-Fi devices apart ("AP isolation", "client isolation"). Turn
  this off, or connect the TV with a cable.
- **No network on the TV:** if the screen says "The TV has no address in the home network", the TV is not
  connected.

**"The TV cannot reach … — check the address and the network."**
- **Address:** enter it with the port, e.g. `http://192.168.1.10:8123`. Check it in the phone's browser
  first.
- **`homeassistant.local`:** some TVs cannot resolve `.local` names (mDNS). Use the IP address instead.

**"Outside the home network use an https:// address."** The address is not a private one, and plain
`http://` is only allowed inside the home network. Use `https://` or a local IP address.

**"Home Assistant rejected the token."** The token was copied incompletely or with extra characters, or it
was deleted. Create a new one: your profile → Security → Long-lived access tokens.

## Tabs and data

**Rooms are in one row without floors, or switches are missing.**
- **Regular user's token:** areas and floors are only available with an administrator's token (see
  [The token](setup.md#the-token)).
- **Old HA:** floors need HA 2024.4 or newer.
- **Alternative:** list `floors` and `rooms` in the [household file](home-file.md).

**A tab is missing.**
- **No data:** a tab appears only when HA has data for it. See the conditions in
  [How Kassandra finds your home](discovery.md#when-each-tab-appears).
- **`tabs` list:** if the household file has `tabs`, the tab must be in that list.

**The wrong water meter or outdoor sensor was picked.** Name the right entities in the `water` and
`house.outdoor` sections of the household file.

**"*Room* — sensor silent".** The thermometer has not reported for more than 2 hours. This is usually a
flat battery or a sensor out of Zigbee range. If the thermostat in that room is heating, the warning says
so, because the thermostat may be heating based on an old reading.

**A field shows "—".** The entity does not exist in HA, or it is `unavailable` / `unknown`.

**No 24 h min / max right after start.** They are computed in the background from the HA history, so they
appear after a moment and refresh every 10 minutes. The entity must be recorded by the *recorder*.

## Cameras

**Snapshots every 2 seconds instead of live video.** HA did not start an HLS stream. Check that the *Stream*
integration is on (it is part of `default_config`) and that live view works in the HA dashboard. Kassandra
tries live video again every 10 s.

**No sound.** Sound goes through HA's WebRTC (go2rtc, built in since HA 2024.11). The camera must send
audio, and WebRTC live view in HA must play it.

**The camera turns the wrong way.** Add `"invertPan": true` under `cameras.<id>` in the household file.

**The arrows do not turn the camera.** Add `"ptz": "whole"` (or `top` / `bottom`). The camera needs the
ONVIF integration in HA, with the `onvif.ptz` action.

## Controls

**Ford: a command takes long, or ends with a message that HA did not answer in time.** The command travels
through Ford's cloud to the car and back, which usually takes 15–60 s. HA keeps running it after the wait
ends, so refresh the data after a moment.

**I cannot set a higher temperature.** The `heating.setpointMax` limit applies (24 °C by default), or the
thermostat's own maximum.

## Other

**An update does not install (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`).** The new APK is signed with a
different key than the installed one. Uninstall the old version (see [Installation](installation.md#updating)).

**The app is in the wrong language.** Set `"language"` in the household file (see
[Language](setup.md#language)).

Your problem is not here? Open an issue on GitHub. Include your HA version, the TV model and a description,
but **do not paste your token or the address of your HA**.
