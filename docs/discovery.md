# How Kassandra finds your home

After connecting, Kassandra reads the state of every entity, plus the areas and floors. From these it
builds a description of your home. The result is deterministic: the same HA always gives the same screens.

The household file ([`home.json`](home-file.md)) **replaces whole sections.** If it has `rooms`, your list
is used instead of the discovered one; everything else (scenes, water meter…) is still discovered.

Entities in the `unavailable` state are ignored.

## Areas and floors

Read with one `POST /api/template` call, which returns every area with its entities (including entities
assigned through their device).

- **Floors** need HA 2024.4 or newer. On older HA, only areas are read.
- **`/api/template` needs an administrator token.** With a regular user there are no areas, and the
  "without areas" rules below apply.

## Rooms

1. **Every area becomes a room if it has** a thermostat (`climate.*`), or a thermometer *and* a humidity
   sensor (`sensor.*` with `device_class: temperature` and `humidity`).
   - **Pairing:** the thermometer and the humidity sensor are matched from the same device by their shared
     id prefix, e.g. `sensor.0x…_temperature` and `sensor.0x…_humidity`.
   - **Ignored:** "technical" thermometers on CPUs, batteries, inverters, routers, NAS, disks, ebusd and
     FordPass.
2. **Every thermostat not in such an area** also becomes a room.
   - **Name:** cleaned up ("Living room thermostat" → "Living room").
   - **Temperature:** read from its `current_temperature` attribute.
3. **The icon** is chosen from the name: bathroom, bedroom, living room or kitchen, garage, office,
   hallway, otherwise a person. Both English and Polish names are recognised.
4. **The floor** comes from the area. Rooms without a floor go to the first floor, or to one "Home" card.

**Tip:** in HA, assign thermostats and thermometers to areas, and areas to floors. That is the best way to
help Kassandra.

## House sensors

| What | Where from |
|---|---|
| Outdoor temperature | ebusd sensors first (`sensor.ebusd_broadcast_outsidetemp` and similar), then thermometers with "outdoor / outside / exterior" (or the Polish "zewn / ogród") in the id or name. The first available one is shown. |
| Outdoor average | `number.ebusd_700_outsidetempavg`, if present |
| Forecast | the first `weather.*` entity |
| Hot water, boiler flow / return, circuit | the fixed ebusd entity names for Vaillant boilers |

## Scenes, lights, switches

- **Scenes:** if HA has Hue scenes (the `group_name` attribute), only those are used; the other scenes are
  often helpers for automations. Without Hue scenes, all scenes are used.
- **Lights:** every `light.*` except groups (entities with an `entity_id` attribute) and lights with raw
  names like `0x1000000000009907`.
- **Switches:** only `switch.*` assigned to an area, because integrations create many technical switches.
  If HA has no areas (or the token is not an administrator's), only outlets (`device_class: outlet`) are
  used.

Everything is sorted alphabetically. The Home tab shows the first 3 switches and the first 4 scenes,
unless the household file says otherwise.

## Cameras

- **Which cameras:** every available `camera.*`. A "mainstream / substream" suffix is dropped from the name.
- **Motion sensor:** `binary_sensor.<first word of the camera id>_*motion*`. For example, `camera.nvt_mainstream`
  goes with `binary_sensor.nvt_motion_alarm`.
- **Pan and tilt (PTZ) is not discovered.** Mark turning cameras in the household file (`cameras.<id>.ptz`).

## Water meter

- **The meter:** among sensors with `device_class: water`, `state_class: total_increasing` and unit m³,
  Kassandra takes the one with the **highest reading**. Daily, weekly, monthly and irrigation counters are
  skipped by name (`today`, `month`, `irrigation`, `garden`…).
- **The rest** are entities whose id starts with the meter's id (`sensor.<meter>_…`):

  | Field | What it matches |
  |---|---|
  | `today` | litres, with "today / day" in the id |
  | `month` | litres, with "month" in the id |
  | `flow` | `volume_flow_rate`, L/h or m³/h |
  | `running` | `binary_sensor.<meter>_…` |
  | `alarms` | "alarm" in the id |
  | `battery` | battery |
  | `rssi` | signal strength |

- **Leak sensor:** the first `binary_sensor` in HA with `device_class: moisture`.

## Car (FordPass)

The VIN is found from `sensor.fordpass_<vin>_…` entities. The Ford tab appears when such entities exist.

## Boiler (Vaillant / ebusd)

The Boiler tab appears when HA has any `sensor.ebusd_…` entity. The entity names are the ones ebusd creates
for Vaillant boilers with a BAI unit and a 700 controller. Other boilers may use other names, and some
fields will then show "—".

## Solar

Solar is **not discovered**: every inverter and integration names its entities differently. Add them in
the `solar` section of the household file. The Solar tab appears when the `powerAc` entity exists in HA.

## When each tab appears

| Tab | Condition |
|---|---|
| Home | always |
| Controls | there are scenes, lights or switches |
| Cameras | there is a `camera.*` |
| Weather | there is a `weather.*` or an outdoor sensor |
| Heating | there is at least one room |
| Water | the water meter exists in HA |
| Ford | FordPass entities for the VIN exist |
| Solar | `solar.powerAc` exists in HA |
| Boiler | `sensor.ebusd_…` entities exist |

Before HA answers, Kassandra shows the tabs the household file promises, so empty tabs do not flicker.
