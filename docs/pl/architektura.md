# Architektura

Kassandra to aplikacja Flutter tylko na Android TV. Nie ma własnego serwera: rozmawia bezpośrednio z Home
Assistant przez jego REST API i WebSocket.

## Przepływ danych

```text
                ┌─────────────── telewizor ───────────────────────────────────────┐
 telefon ──QR──▶│ SetupServer (:8099) ─▶ SetupStore (SharedPreferences)             │
                │                                │                                 │
                │ KassandraRoot ─ loading / setup / app / demo                      │
                │      │                                                           │
                │ KassandraTvApp                                                   │
                │   HaReader ── WebSocket: auth, subscribe_events(state_changed) ──┼──▶ Home Assistant
                │      │        + GET /api/states na start i po każdym połączeniu  │
                │   discoverHome(stany, HaLayout) ◀── POST /api/template ──────────┼──▶ (obszary, piętra)
                │      │   home.json.over(wykryte) ─▶ Home.config                  │
                │   ekrany (lib/features) ── historia, prognoza, kamery, usługi ───┼──▶ REST / WS
                └──────────────────────────────────────────────────────────────────┘
```

1. **Start:** `main()` wczytuje wbudowany `assets/config/home.json` (jeśli jest), wybiera język i
   uruchamia `KassandraRoot`.
2. **`KassandraRoot`** decyduje, co pokazać:
   - ekran konfiguracji, gdy nie ma zapisanego ani wbudowanego HA;
   - aplikację;
   - dom demo.
3. **`HaReader`** trzyma stany wszystkich encji w pamięci i aktualizuje je zdarzeniami `state_changed`.
   - Po utracie połączenia łączy się ponownie co 3 s.
   - Gdy HA odrzuci token, ustawia flagę, a aplikacja pokazuje „Home Assistant odrzucił token”.
4. **Wykrywanie:** po pierwszych danych z HA `discoverHome()` buduje `HomeConfig`. Plik domu jest
   nakładany na wynik (`file.over(discovered)`), a efekt trafia do globalnego `Home.config`. Powłoka
   przebudowuje zakładki, zachowując bieżącą.
5. **Ekrany** czytają `Home.config` i `HaReader` i same pobierają to, czego nie ma w stanach:
   - historię (`/api/history/period`): wykresy, min/max, woda, PV;
   - prognozę (`weather.get_forecasts`);
   - obraz kamer (`camera_proxy`, WS `camera/stream`, `camera/webrtc/offer`).
6. **Polecenia** idą przez `HaActions` (`POST /api/services/<domena>/<usługa>`).
   - Klient `HaTransport` jest celowo tylko do odczytu: dopuszcza GET `/api/` i `/api/states`.
   - Na WebSocket dozwolone są tylko komendy z krótkiej listy.

## Struktura katalogów

| Katalog | Zawartość |
|---|---|
| `lib/main.dart` | `main()`, `KassandraTvApp`: zakładki, wykrywanie, nakładka odrzuconego tokenu |
| `lib/app_root.dart` | `KassandraRoot` (fazy aplikacji), `AppHttp` (klient HTTP: sieć albo demo) |
| `lib/setup/` | konfiguracja z telefonu: `SetupServer` (mały serwer HTTP + strona), `SetupScreen` (QR), `SetupStore` |
| `lib/demo/` | `DemoHome`: fikcyjny HA w pamięci (stany, historia, prognoza, kamera, usługi) |
| `lib/shared/config/` | `HomeConfig` (model domu), `home_discovery.dart`, `home_loader.dart` (plik, zakładki), `url_policy.dart` |
| `lib/shared/core/ha/` | `HaReader`, `HaEntity`, transport REST/WebSocket |
| `lib/shared/dashboards/` | `HaHomeSource`: pokoje, obiegi, min/max 24 h, świeżość odczytów; modele ekranów Dom i Ogrzewanie |
| `lib/shared/design/` | motyw, kolory, rozmiary pod 10-stopowy interfejs, widżety z fokusem |
| `lib/shared/i18n/` | `tr()`, wybór języka, `en.dart` |
| `lib/features/<zakładka>/` | ekrany: dom, controls, cameras, weather, heating, water, ford, solar, boiler, room |
| `lib/tv_shell/` | `TvShell` (zakładki, nagłówek, stopka, Wstecz), `TvCanvas` (płótno 1920×1080) |
| `test/` | testy jednostkowe i widżetów; `test/support/` to dom testowy |
| `tool/` | zrzuty ekranu, generowanie obrazu kamery demo |

## Model domu

`HomeConfig` opisuje wszystko, co jest specyficzne dla jednego domu: piętra, pokoje, czujniki domu,
sterowanie, kamery, wodomierz, fotowoltaikę, samochód, limit temperatury, zakładki i język. **W kodzie nie
ma żadnych identyfikatorów encji konkretnego domu.** Ekrany sięgają po nie przez `Home.config` albo przez
cienkie fasady:

| Fasada | Plik |
|---|---|
| `kHaRooms` | `rooms_config.dart` |
| `SolarIds` | `solar_ids.dart` |
| `WaterIds` | `water_history.dart` |
| `kFordVin` | `ford_page.dart` |

Brakująca encja dostaje identyfikator, który nigdy nie istnieje w HA (`sensor.kassandra_missing_…`), więc
ekran pokazuje „—” zamiast się wywracać.

Zakładki wynikają z danych:
- `availableModules()` sprawdza, co jest w HA;
- `fileModules()` sprawdza, co obiecuje plik domu, zanim HA odpowie;
- `tabOrder()` ustala kolejność z `tabs`.

## Konfiguracja z telefonu

- **`SetupScreen`:**
  1. uruchamia `SetupServer` na pierwszym wolnym porcie od 8099;
  2. losuje 6-cyfrowy kod;
  3. pokazuje QR z adresem `http://<ip-telewizora>:<port>/<kod>`.
- **`SetupServer`** odpowiada tylko na ścieżkę z kodem, przyjmuje formularz do 512 KB i nie ładuje
  zewnętrznych zasobów (style są w stronie). Formularz jest sprawdzany przez `checkHomeAssistant()`
  (`GET /api/`) i zapisywany w `SetupStore`. Serwer jest zamykany razem z ekranem.

## Tryb demo

Całe HTTP aplikacji idzie przez `http.runWithClient(…, AppHttp.create)`. W trybie demo `AppHttp.demo`
podstawia `MockClient` z `DemoHome`, a `HaReader` dostaje gotowe stany zamiast WebSocketu. Dlatego tryb
demo można włączyć w trakcie działania aplikacji, a ekrany nie wiedzą, że rozmawiają z atrapą. Z tego
samego mechanizmu korzystają zrzuty ekranu.

## Interfejs pod pilota

- **`TvCanvas`** rysuje na płótnie 1920×1080 i skaluje do ekranu (Sony raportuje 960×540 dp, Mi Box
  1920×1080).
- **`TvFocusable`:** każdy element, który można wybrać, ma wyraźny stan fokusu, a **OK** to
  `ActivateIntent`.
- **`TvShell`:**
  - Wstecz z treści wraca do zakładek;
  - Wstecz na zakładkach wymaga potwierdzenia;
  - podwójne zdarzenie jednego naciśnięcia (klawisz i systemowe Wstecz) jest ignorowane.

## Tłumaczenia

- **Teksty źródłowe są po polsku:** `tr('Ostatni ruch: {ago}', {'ago': …})`.
- **Angielski:** mapa `kEnglish` w `lib/shared/i18n/en.dart` (polski tekst → angielski).
- **Liczby i dni tygodnia:** `decimal()` (21,5 / 21.5), `weekdayShort()` / `weekdayLong()`.
- **Pilnuje tego test `test/shared/i18n_test.dart`.** Wyszukuje wszystkie `tr('…')` w `lib/` i sprawdza,
  czy:
  - każdy tekst ma tłumaczenie,
  - wstawki `{…}` się zgadzają,
  - w angielskim nie ma polskich liter.

**Nowy tekst:** napisz go po polsku w `tr('…')`, uruchom `flutter test test/shared/i18n_test.dart` i dopisz
brakujące pozycje do `en.dart`.

**Nowy język:** dodaj wartość do `Lang`, mapę tłumaczeń i jej wybór w `tr()` oraz w `I18n.pick()`.

## Dane przykładowe

`DemoSource` (`lib/shared/dashboards/demo_source.dart`) to fikcyjny dom dla modeli ekranów Dom i
Ogrzewanie. Korzystają z niego testy widżetów, a aplikacja używa go jako zapasu, gdy nie ma połączenia z HA.
