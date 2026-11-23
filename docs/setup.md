# First start and settings

## Setting up from your phone

1. **Start Kassandra.** The TV shows a QR code and an address like `http://192.168.1.50:8099/123456`.
2. **Scan the code** with a phone on the same network. A page called *Kassandra · TV* opens.
3. **Enter the Home Assistant address**, for example `http://homeassistant.local:8123` or
   `http://192.168.1.10:8123`.
4. **Paste a long-lived access token** (see [The token](#the-token) below).
5. **Optional:** expand **Household file** and paste a `home.json` (see [The household file](home-file.md)).
6. **Press *Connect the TV*.** The TV checks the address and the token with `GET /api/`.
   - If something is wrong, the phone shows the error and keeps what you typed.
   - If everything is right, the phone says "Connected to Home Assistant." and the TV opens Kassandra.

On the first connection Kassandra looks at what is in HA and shows only the tabs it has data for (see
[How Kassandra finds your home](discovery.md)).

### The token

To create the token in Home Assistant:

1. Click your profile (bottom left) and open the **Security** tab.
2. Under **Long-lived access tokens**, choose **Create token**.
3. Name it, for example "TV", and copy it right away. HA shows it only once.

**Which user should own the token?**

| User | What works |
|---|---|
| **Administrator** | everything, including areas and floors from HA (rooms grouped by floor) |
| **Regular user** | everything except areas and floors: HA only answers `/api/template` for administrators. Kassandra then builds rooms from thermostats alone and lists only outlets (`device_class: outlet`) as switches. You can add rooms and floors yourself in the [household file](home-file.md). |

A separate token for the TV lets you revoke it without touching your own login. A separate HA user also
shows in HA what the TV did.

### The HA address and connection security

- **`http://` is allowed only inside your home network.** That means 10.x.x.x, 172.16–31.x.x,
  192.168.x.x, names ending in `.local`, `.lan` or `.home.arpa`, and Tailscale (100.64–100.127, `*.ts.net`; its traffic is encrypted by WireGuard).
- **Any other address must use `https://`,** for example Nabu Casa or your own domain. This keeps the token
  from crossing the internet in plain text.
- **The address may include a path** (`https://example.org/ha`). It may not include a login (`user@`),
  query parameters (`?…`) or a fragment (`#…`).

### How setup is protected

- **The setup page only exists while the setup screen is open.** It is served by the TV on port 8099 (or the
  next free port, up to 8108) and is reachable only from your home network.
- **It only answers at the address with a 6-digit code,** which is drawn at random each time the screen
  opens. Every other path returns 404.
- **The token stays on the TV,** in the app's private storage (SharedPreferences). It is sent only to your
  Home Assistant and is deleted when you uninstall the app.
- **Kassandra has no cloud service, no analytics and no telemetry.**

## Changing settings

The **⚙** button in the header reopens the setup screen: press up to reach the tabs, then go right.
- **On the phone,** the page is filled in with the current settings.
- **On the TV,** *Back* closes the setup screen without changes.

Use it to change:
- the Home Assistant address (a new server, or a move to https),
- the token (for example after revoking it),
- the household file (paste a new one, or clear the field to go back to discovery only).

## When HA rejects the token

If the token is deleted or expires, Kassandra shows "Home Assistant rejected the token" and a *Connect
again* button.

Network drops and HA restarts do not cause this. The app reconnects every few seconds, and the header shows
the connection state.

## Demo mode

**Demo mode** on the setup screen shows a fictional house: nine rooms on two floors, scenes, lights, a
boiler, a water meter, solar panels, a car and a camera. Nothing touches the network in this mode. Leave
demo mode with ⚙.

## Language

The interface is in English or Polish. Kassandra decides in this order:

1. `"language": "en"` / `"pl"` in the household file,
2. the language set at build time (`--dart-define=KASSANDRA_LANG=en`),
3. the TV's language: Polish gives Polish, anything else gives English.

## Settings built into the APK

If you build Kassandra yourself, you can put the address and token into the build. No phone is needed
then; see [Building](building.md#a-build-with-your-server-built-in). Settings saved on the TV from a phone
take priority over built-in ones.
