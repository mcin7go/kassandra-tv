# Security

## Reporting a vulnerability

Please do not describe vulnerabilities in public issues. Use **Security → Report a vulnerability** in the
GitHub repository, which sends a private report. We will answer as soon as we can.

## What Kassandra does with access to Home Assistant

- **The token** stays only on the TV, in the app's private storage, and is deleted with the app.
- **Traffic** goes only to the HA address you entered. There is no cloud service, no analytics and no
  telemetry.
- **Plain `http://`** is allowed only inside the home network: private addresses, `.local`, `.lan` and
  `.home.arpa`, and Tailscale (100.64–100.127, `*.ts.net`). Any other address requires `https://`.
- **The setup page:**
  - exists only while the setup screen is open;
  - answers only at an address with a random 6-digit code;
  - accepts forms of up to 512 KB.

  It uses plain HTTP on the local network, so someone sniffing that network could see the token being sent.
  Set the TV up on a trusted home network.
- **What the TV can change in HA:**
  - scenes, switches and lights;
  - thermostat targets, capped by `heating.setpointMax`;
  - the car's lock, charging and remote climate start (FordPass);
  - turning ONVIF cameras.

  The WebSocket is limited to a short list of commands.

## Recommendations

- **A separate token:** create one just for the TV, ideally for a separate user, so you can revoke it without
  affecting other devices.
- **Administrator or not:** an administrator token lets Kassandra discover areas and floors, but it also
  gives full control of HA (see [setup](docs/setup.md#the-token)). If you prefer a regular user, list your
  rooms in the household file.
- **Your own build:** do not publish an APK built with a token inside (`--dart-define-from-file=.env`). The
  token can be extracted from it.
