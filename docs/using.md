# Using the remote and the screens

Kassandra uses only the arrows, **OK** and **Back**. The selected item has a clear outline, and the footer
of every screen shows what the buttons do.

## Moving around

| Button | What it does |
|---|---|
| ◀ ▶ on the tab bar | switch tab (a tab opens as soon as it is selected) |
| ▼ from the tab bar | move into the screen |
| ◀ ▶ ▲ ▼ on a screen | move between items |
| **OK** | turn on / off, start, open |
| **Back** on a screen | return to the tab bar |
| **Back** on the tab bar | shows "Press Back again to close Kassandra"; a second press within 3 s closes the app |
| ⚙ in the header | settings (HA address, token, household file) |

The header also shows the connection to HA, the outdoor temperature and the clock.

![Home](screenshots/01-home.png)

## Tabs

A tab appears only when HA has data for it. The household file can change their order (`tabs`).

### Home

The start screen. It has five parts:

- **Top strip:**
  - outdoor temperature (with the 24 h average, if there is one),
  - which heating loops are running,
  - hot water,
  - circuit flow temperature.

  Fields with no data in HA are left out.
- **Rooms by floor,** five per row. Each room shows its temperature, its humidity (if there is a sensor) and
  whether it is heating. **OK** on a room opens its details.
- **Quick switches:** the first three switches, or the list `dom.quick` from the household file.
- **Warnings:** "*Room* — sensor silent" when a thermometer has not reported for more than 2 hours. If the
  thermostat in that room is heating at the same time, the warning says so, because it usually means a
  flat battery.
- **Scenes:** the first four, or the list `dom.scenes`. When they all belong to one room, the card is titled
  "*Room* · scenes". Below them is **All controls**, which opens the Controls tab.

### Controls

![Controls](screenshots/02-controls.png)

- **Scenes:** Hue scenes in one row per room. The biggest room comes first, and small rooms share a row
  called "Other". The most recently started scene is highlighted.
- **Switches:** **OK** toggles.
- **Lights:** state and brightness ("On · 80%"). **OK** toggles.

### Cameras

![Cameras](screenshots/09-cameras.png)

- **Live video:** an HLS stream through Home Assistant.
  - If the stream does not start, Kassandra shows a snapshot every 2 s and tries live video again every
    10 s.
  - A camera's motion sensor, if it has one, is shown with it.
- **OK** opens a camera full screen.
- **Pan and tilt (PTZ):** on a camera that can turn, the arrows turn it in full screen (`onvif.ptz`).
  - One press is a short turn; holding an arrow turns it steadily.
  - The camera must be marked in the household file (`ptz`).
- **Dual-lens cameras** (for example iCSee) send both views in one frame. Kassandra shows them side by side.
- **Sound:** **OK** on the sound button starts listening through HA's WebRTC (go2rtc).
  - Listening only: nothing is sent to the camera.
  - The remote's volume keys control it like any TV sound.

### Weather

![Weather](screenshots/03-weather.png)

- **Outdoor temperature** from your own sensor; without one, from the forecast.
- **Current conditions.**
- **The next 24 hours:** temperature and rain.
- **Six days ahead.**

The forecast comes from a `weather.*` entity (`weather.get_forecasts`) and refreshes every 30 minutes.

### Heating

![Heating](screenshots/04-heating.png)

- **Room list** on the left (▲ ▼).
- **The selected room** on the right:
  - temperature, target, 24 h min and max, hours of heating;
  - a **24 h / 7 days / 30 days** chart with heating periods shaded and the target as a dashed line.
- **Changing the temperature:** ▶ moves to the **− / +** buttons.
  - Every press changes the target by 0.5 °C.
  - Kassandra sends the change 1.2 s after the last press, so five quick presses make one call to HA.
- **The upper limit** is the lower of two values: the thermostat's own maximum, or `heating.setpointMax`
  from the household file (24 °C by default).

### Water

![Water](screenshots/05-water.png)

- Usage today and this month, flow, meter reading.
- An hourly chart (today) or a daily chart (14 days); switch with ◀ ▶.
- Meter status (alarms, battery, radio signal) and the leak sensor.

Data comes from the HA history and refreshes every 10 minutes.

### Solar

![Solar](screenshots/07-solar.png)

- **Inverter:**
  - AC and DC power;
  - daily, monthly, yearly and total yield;
  - efficiency and temperature;
  - strings.
- **Battery and grid meter.**

When the inverter stops answering at night, Kassandra shows the last good values from history.

### Ford

![Ford](screenshots/06-ford.png)

- **Status:** battery, range, mileage, lock, doors, windows, plug and charging, location (home / away).
- **Buttons:** **Lock**, **Unlock**, **Pause / Resume charging**, **Refresh data**.
- **Climate** (FordPass remote start): **Remote start** / **Stop**, **Extend** while it runs, time left,
  cabin temperature (− / +), heated windshield and rear window, and front seat heating (OK steps through the
  levels). Each control shows only if FordPass has it for your car.

A command goes from HA through Ford's cloud to the car, so the answer can take up to a minute. The screen
shows "Sending…" in the meantime.

### Boiler

![Boiler](screenshots/08-boiler.png)

- **Boiler:** flow and return temperature, pump, fan.
- **Hot water:** tank temperature and target.
- **Heating circuit:** the 700 controller.
- **Hour counters.**

Data comes from ebusd over MQTT.
