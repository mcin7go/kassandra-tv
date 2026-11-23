# The household file `home.json`

The household file is **optional**. Use it to change what Kassandra discovered by itself (see
[How Kassandra finds your home](discovery.md)) and to add what cannot be discovered: solar, turning
cameras, a temperature limit.

- **Every section is optional.** A section in the file replaces the discovered one entirely; a section left
  out is discovered.
- **Two exceptions:**
  - `house`: each field on its own; the ones you set win, the others are discovered.
  - `cameras`: settings are added to the discovered cameras.
- **A broken file never stops the app.** When you paste invalid JSON on the phone, the page tells you. A
  broken file built into the APK is ignored.

Full example: [`home.example.json`](home.example.json).

## Where the file goes

| How | When |
|---|---|
| Paste it on the phone in the *Household file* field during setup (⚙) | a normal install from Releases |
| Save it as `assets/config/home.json` before building | your own build. The file is in `.gitignore` and never reaches the repository. |

A file pasted on the phone takes priority over one built into the APK.

## Sections

### `floors`

Floors in display order.

```json
"floors": [ { "id": "ground", "name": "Ground floor" }, { "id": "first", "name": "First floor" } ]
```

### `rooms`

The list of rooms. Replaces the discovered rooms.

| Field | Required | Description |
|---|---|---|
| `name` | yes | name on screen |
| `id` | no | identifier; by default made from the name (`Jack's room` → `jack_s_room`) |
| `floor` | no | floor `id`; the first floor by default |
| `icon` | no | `sofa` · `door` · `bath` · `car` · `bed` · `desk` · `person`; chosen from the name by default |
| `temperature` | no | `sensor.*` with the temperature; without it, the thermostat's `current_temperature` |
| `humidity` | no | `sensor.*` with the humidity |
| `climate` | no | `climate.*`: heating state, target and the − / + buttons |
| `label` | no | short name for narrow places (chart legend, heating loop) |

```json
"rooms": [
  { "name": "Living room & kitchen", "floor": "ground", "temperature": "sensor.living_room_temperature",
    "humidity": "sensor.living_room_humidity", "climate": "climate.living_room", "label": "Living room" },
  { "name": "Jack's room", "floor": "first", "climate": "climate.jacks_room", "icon": "person" }
]
```

### `house`

Sensors for the whole house. Each field is separate and optional.

| Field | Description |
|---|---|
| `outdoor` | a **list** of outdoor temperature sensors; the first available one is shown |
| `outdoorAverage` | averaged outdoor temperature (e.g. from the boiler controller) |
| `weather` | the `weather.*` entity with the forecast; the first in HA by default |
| `hotWater` | hot water tank temperature |
| `boilerFlow`, `boilerReturn` | boiler flow and return temperature |
| `circuitFlow`, `circuitDesired` | heating circuit flow temperature: actual and target |

### `controls`

Rows on the Controls tab. Each list replaces the discovered one.

| Field | Description |
|---|---|
| `scenes` | scenes (`scene.*`) |
| `switches` | switches (`switch.*`, `input_boolean.*`…) |
| `lights` | lights (`light.*`) |

An item is `{ "entity": "…", "label": "…" }`, or just the entity id as a string. In that case, the label is
the part after the dot.

### `dom`

What the Home tab shows. (The section is called `dom`, Polish for "home".)

| Field | Description | Default |
|---|---|---|
| `quick` | quick switches | the first 3 switches |
| `scenes` | favourite scenes | the first 4 scenes |

### `cameras`

Camera settings keyed by entity id. Cameras appear without being listed here.

| Field | Description |
|---|---|
| `name` | name on screen |
| `ptz` | the camera turns (`onvif.ptz`). Use `whole` for the whole picture. For a dual-lens camera, `top` or `bottom` says which lens turns. |
| `invertPan` | `true` when ◀ turns the picture right (camera mounted or reporting mirrored) |

```json
"cameras": { "camera.gate_mainstream": { "name": "Front gate", "ptz": "bottom", "invertPan": true } }
```

### `water`

The water meter. `meter` is required when the section is present.

| Field | Description |
|---|---|
| `meter` | meter reading in m³ (`total_increasing`) |
| `today`, `month` | usage today and this month, in litres |
| `flow` | flow rate |
| `running` | `binary_sensor`: water is running |
| `alarms` | meter alarms. The states `brak`, `none`, `ok`, `no`, `0`, `false` and `off` mean no alarm; anything else is a warning. |
| `battery`, `rssi` | meter battery and signal strength |
| `leak` | the leak sensor `binary_sensor` |

### `solar`

Solar panels. Fill in the entities you have; missing fields show "—". The Solar tab appears when
`powerAc` exists in HA.

| Group | Fields |
|---|---|
| Inverter | `powerAc`, `powerDc`, `daily`, `monthly`, `yearly`, `total`, `efficiency`, `temp`, `state` |
| Strings | `pvLink`, `pv1Current`, `pv2Voltage`, `pv2Current` |
| Battery | `battSoc`, `battPower`, `battPackPower`, `battChargeDay`, `battDischargeDay` |
| Grid / meter | `gridPower`, `gridImport`, `gridDay`, `gridKwh`, `meterUse`, `meterExport`, `meterStatus` |
| Captions | `name` (card title, e.g. "Inverter SUN2000"), `source` (footer, e.g. "Huawei · FusionSolar · HA") |

### `ford`

| Field | Description |
|---|---|
| `vin` | the car's VIN in the FordPass integration (found automatically when there is one car) |
| `name` | caption, e.g. "Ford · Kuga PHEV" |

### `heating`

| Field | Description | Default |
|---|---|---|
| `setpointMax` | the highest target the TV can set. The thermostat's own limit still applies. | 24 |

### `tabs`

Which tabs to show, and in what order. Tabs without data are skipped. Home is always shown; if you leave it
out, it comes first.

Names: `dom` (Home), `controls`, `cameras`, `weather`, `heating`, `water`, `ford`, `solar`, `boiler`. The
English or Polish tab labels work too ("Heating", "Ogrzewanie"), in any letter case.

```json
"tabs": ["dom", "cameras", "heating", "weather"]
```

### `language`

`"en"` or `"pl"`. Without it, the TV's language is used.

## Finding an entity id

In HA, go to Settings → Devices & services → **Entities**. Find the entity, open it and click ⚙ to see the
*Entity ID*. Alternatively, use Developer tools → **States**.
