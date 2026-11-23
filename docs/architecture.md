# Architecture

Kassandra is a Flutter app for Android TV only. There is no Kassandra server: the app talks to Home
Assistant directly, over its REST API and WebSocket.

## Data flow

```text
               ┌──────────────────────────── TV ─────────────────────────────────┐
 phone ──QR──▶ │ SetupServer (:8099) ─▶ SetupStore (SharedPreferences)            │
               │                                │                                │
               │ KassandraRoot ─ loading / setup / app / demo                    │
               │      │                                                          │
               │ KassandraTvApp                                                  │
               │   HaReader ── WebSocket: auth, subscribe_events(state_changed) ─┼──▶ Home Assistant
               │      │        + GET /api/states at start and after reconnects  │
               │   discoverHome(states, HaLayout) ◀── POST /api/template ────────┼──▶ (areas, floors)
               │      │   homeFile.over(discovered) ─▶ Home.config               │
               │   screens (lib/features) ── history, forecast, cameras, actions ┼──▶ REST / WS
               └─────────────────────────────────────────────────────────────────┘
```

1. **Start.** `main()` loads the bundled `assets/config/home.json` (if any), picks the language and starts
   `KassandraRoot`.
2. **`KassandraRoot`** decides what to show:
   - the setup screen, when there is no saved or built-in HA;
   - the app;
   - the demo house.
3. **`HaReader`** keeps the state of every entity in memory and applies `state_changed` events.
   - After a disconnect, it reconnects every 3 s.
   - When HA rejects the token, it raises a flag, and the app shows "Home Assistant rejected the token".
4. **Discovery.** After the first data from HA, `discoverHome()` builds a `HomeConfig`.
   - The household file is laid over the result (`file.over(discovered)`).
   - The outcome goes into the global `Home.config`.
   - The shell rebuilds the tabs and keeps the current one.
5. **Screens** read `Home.config` and `HaReader`, and fetch what states do not carry:
   - history (`/api/history/period`): charts, 24 h min/max, water, solar;
   - the forecast (`weather.get_forecasts`);
   - camera video (`camera_proxy`, WS `camera/stream`, `camera/webrtc/offer`).
6. **Commands** go through `HaActions` (`POST /api/services/<domain>/<service>`).
   - The shared `HaTransport` is read-only on purpose: it allows GET `/api/` and `/api/states` only.
   - The WebSocket allows only a short list of commands.

## Source tree

| Path | Contents |
|---|---|
| `lib/main.dart` | `main()`, `KassandraTvApp`: tabs, discovery, the rejected-token overlay |
| `lib/app_root.dart` | `KassandraRoot` (app phases), `AppHttp` (HTTP client: network or demo) |
| `lib/setup/` | setup from a phone: `SetupServer` (tiny HTTP server and page), `SetupScreen` (QR), `SetupStore` |
| `lib/demo/` | `DemoHome`: a fictional HA in memory (states, history, forecast, camera, actions) |
| `lib/shared/config/` | `HomeConfig` (the household model), `home_discovery.dart`, `home_loader.dart` (file, tabs), `url_policy.dart` |
| `lib/shared/core/ha/` | `HaReader`, `HaEntity`, REST / WebSocket transport |
| `lib/shared/dashboards/` | `HaHomeSource`: rooms, heating loops, 24 h min/max, reading freshness; models for the Home and Heating tabs |
| `lib/shared/design/` | theme, colours, 10-foot sizes, focusable widgets |
| `lib/shared/i18n/` | `tr()`, language choice, `en.dart` |
| `lib/features/<tab>/` | screens: dom (Home), controls, cameras, weather, heating, water, ford, solar, boiler, room |
| `lib/tv_shell/` | `TvShell` (tabs, header, footer, Back), `TvCanvas` (1920×1080 canvas) |
| `test/` | unit and widget tests; `test/support/` holds the test household |
| `tool/` | screenshots, demo camera picture |

## The household model

`HomeConfig` describes everything specific to one home: floors, rooms, house sensors, controls, cameras,
water meter, solar, car, temperature limit, tabs and language. **The code contains no entity ids of any
particular home.**

Screens reach the entity ids through `Home.config`, or through thin facades:

| Facade | File |
|---|---|
| `kHaRooms` | `rooms_config.dart` |
| `SolarIds` | `solar_ids.dart` |
| `WaterIds` | `water_history.dart` |
| `kFordVin` | `ford_page.dart` |

A missing entity gets an id that never exists in HA (`sensor.kassandra_missing_…`), so the screen shows
"—" instead of failing.

Three functions decide the tabs:
- `availableModules()` checks what HA has;
- `fileModules()` checks what the household file promises before HA answers;
- `tabOrder()` applies `tabs`.

## Setup from a phone

- **`SetupScreen`:**
  1. starts `SetupServer` on the first free port from 8099;
  2. draws a 6-digit code;
  3. shows a QR code for `http://<tv-ip>:<port>/<code>`.
- **`SetupServer`:**
  - answers only that path;
  - accepts a form of up to 512 KB;
  - loads nothing external (the styles are inline).

  The form is checked with `checkHomeAssistant()` (`GET /api/`) and saved in `SetupStore`. The server stops
  together with the screen.

## Demo mode

All app HTTP runs inside `http.runWithClient(…, AppHttp.create)`. In demo mode, `AppHttp.demo` supplies a
`MockClient` from `DemoHome`, and `HaReader` gets ready-made states instead of a WebSocket. This has three
consequences:

- demo mode can be switched on while the app is running;
- the screens cannot tell that they are talking to a stand-in;
- the screenshots tool uses the same mechanism.

## Built for the remote

- **`TvCanvas`** draws on a 1920×1080 canvas and scales it to the screen. Sony reports 960×540 dp, Mi Box
  1920×1080.
- **`TvFocusable`:** every selectable item has a clear focus state, and **OK** is an `ActivateIntent`.
- **`TvShell`:**
  - Back from a screen returns to the tabs;
  - Back on the tabs asks for confirmation;
  - when one press arrives twice (key event, then system back), the second is ignored.

## Translations

- **Source texts are Polish:** `tr('Ostatni ruch: {ago}', {'ago': …})`.
- **English:** the `kEnglish` map in `lib/shared/i18n/en.dart` (Polish text → English).
- **Numbers and weekdays:** `decimal()` (21.5 / 21,5), `weekdayShort()` / `weekdayLong()`.
- **`test/shared/i18n_test.dart`** finds every `tr('…')` in `lib/` and checks that:
  - each text has a translation;
  - the `{…}` placeholders match;
  - the English texts contain no Polish letters.

**Adding a text:** write it in Polish inside `tr('…')`, run `flutter test test/shared/i18n_test.dart` and add
the missing entries to `en.dart`.

**Adding a language:** add a value to `Lang`, a translation map, and its selection in `tr()` and
`I18n.pick()`.

## Sample data

`DemoSource` (`lib/shared/dashboards/demo_source.dart`) is a fictional house for the Home and Heating
models. Widget tests use it, and the app falls back to it when it has no Home Assistant connection.
