# Kassandra TV — Home Assistant na Android TV

[English](README.md) · **Polski**

**Home Assistant na telewizorze z Androidem — pod pilota, nie pod myszkę.**

Kassandra to aplikacja na Android TV / Google TV (Mi Box, Sony BRAVIA, Chromecast z Google TV, Nvidia Shield…),
która pokazuje dom z Home Assistant na dużym ekranie: pokoje i temperatury, termostaty, światła i sceny, kamery,
pogodę, wodomierz, fotowoltaikę, auto elektryczne i piec. Wszystko obsługuje się strzałkami i OK na pilocie.

Nie jest to przeglądarka z panelem HA: ekrany są narysowane od zera pod 10-stopowy interfejs (duże liczby,
wyraźny fokus, żadnego przewijania myszką), a aplikacja **sama znajduje** w Home Assistant to, co pokazać.

![Dom](docs/screenshots/pl/01-dom.png)

| | |
|---|---|
| ![Ogrzewanie](docs/screenshots/pl/04-ogrzewanie.png) | ![Pogoda](docs/screenshots/pl/03-pogoda.png) |
| ![Sterowanie](docs/screenshots/pl/02-sterowanie.png) | ![Woda](docs/screenshots/pl/05-woda.png) |
| ![PV](docs/screenshots/pl/07-pv.png) | ![Ford](docs/screenshots/pl/06-ford.png) |
| ![Kamery](docs/screenshots/pl/09-kamery.png) | ![Vaillant](docs/screenshots/pl/08-vaillant.png) |

<sub>Zrzuty z trybu demo — fikcyjny dom, generowane przez `flutter test tool/screenshots_test.dart --dart-define=KASSANDRA_LANG=pl`.</sub>

**Dokumentacja:** [instalacja](docs/pl/instalacja.md) · [konfiguracja](docs/pl/konfiguracja.md) ·
[obsługa pilotem](docs/pl/obsluga.md) · [wykrywanie domu](docs/pl/wykrywanie.md) · [plik domu](docs/pl/plik-domu.md) ·
[problemy](docs/pl/problemy.md) · [budowanie](docs/pl/budowanie.md) · [architektura](docs/pl/architektura.md) —
[spis treści](docs/pl/README.md)

## Co potrafi

| Zakładka | Co pokazuje | Skąd bierze dane |
|---|---|---|
| **Dom** | pokoje wg pięter, temperatura i wilgotność, co grzeje, ostrzeżenia (czujnik milczy), szybkie włączniki, sceny | obszary i piętra HA, termostaty `climate.*`, termometry |
| **Sterowanie** | sceny Hue pogrupowane wg pokoi, włączniki, lampy z jasnością | `scene.*`, `light.*`, `switch.*` z obszarów |
| **Kamery** | podgląd na żywo (HLS), pełny ekran, **obracanie kamerą PTZ z pilota**, dźwięk z kamery (tylko odsłuch) | `camera.*`, `onvif.ptz`, WebRTC przez HA |
| **Pogoda** | temperatura z własnego czujnika, 24 h co godzinę, 6 dni | `weather.*` (`weather.get_forecasts`) |
| **Ogrzewanie** | wykres 24 h / 7 / 30 dni, **zmiana temperatury pilotem** (z limitem — np. 23 °C dla dzieci) | `climate.*` |
| **Woda** | zużycie dziś / miesiąc, przepływ, wykres godzinowy i dzienny, zalanie | licznik `device_class: water` |
| **PV** | inwerter, stringi, bateria, licznik sieci | encje z pliku domu |
| **Ford** | bateria, zasięg, zamek, ładowanie, zdalna klimatyzacja i grzanie, przyciski do auta | integracja FordPass |
| **Vaillant** | kocioł, CWU, obieg, pompy, liczniki godzin | ebusd (MQTT) |

Zakładka pojawia się tylko wtedy, gdy w Home Assistant są do niej dane — kto nie ma auta, nie zobaczy „Ford”.

## Instalacja

1. Pobierz APK z [Releases](../../releases): `armv7` pasuje do większości telewizorów i przystawek
   (Mi Box, Sony z Android TV 9), `arm64` do nowszych (Shield, Chromecast z Google TV).
2. Zainstaluj na telewizorze, np. przez adb:
   ```sh
   adb connect <ip-telewizora>:5555
   adb install -r kassandra-tv-v1.0.0-armv7.apk
   ```
   (albo aplikacją typu *Downloader* / *Send Files to TV*).
3. Uruchom Kassandrę. Telewizor pokaże kod QR:

   ![Konfiguracja](docs/screenshots/pl/00-konfiguracja.png)

4. Zeskanuj go telefonem w tej samej sieci, wpisz adres Home Assistant i wklej
   **token długoterminowy** (HA → twój profil → Bezpieczeństwo → *Tokeny długoterminowe*).
   Telewizor sprawdzi połączenie i od razu pokaże twój dom.

Bez Home Assistant? Wybierz **Tryb demo** na ekranie konfiguracji.
Zmiana serwera, tokenu albo pliku domu: ikona ⚙ w nagłówku.
Gdy Home Assistant odrzuci token (usunięty albo wygasły), Kassandra powie to wprost i zaproponuje ponowne
połączenie z telefonu.

> **Wskazówka:** utwórz w HA osobny token dla telewizora. Token administratora pozwala wykryć obszary i
> piętra; przy zwykłym użytkowniku pokoje bierze się z termostatów albo z pliku domu
> ([szczegóły](docs/pl/konfiguracja.md#token)). Token jest zapisany tylko w pamięci aplikacji na telewizorze. Strona konfiguracji działa wyłącznie w sieci domowej i tylko wtedy,
> gdy ekran konfiguracji jest otwarty; adres zawiera jednorazowy kod.

**Komputer z Windows?** Pobierz `kassandra-tv-vX.Y.Z-windows-x64.zip`, rozpakuj, wpisz adres HA i token w `kassandra.ini`
i uruchom `kassandra.exe` ([szczegóły](docs/pl/instalacja.md#windows)).

## Plik domu (opcjonalnie)

Wykrywanie wystarcza w większości domów. Plik `home.json` pozwala zmienić nazwy, kolejność, dodać
fotowoltaikę albo ustawić limit temperatury. Każda sekcja jest opcjonalna — czego nie wpiszesz, Kassandra
znajdzie sama. Pełny przykład: [`docs/pl/home.example.json`](docs/pl/home.example.json).

```json
{
  "rooms": [
    { "name": "Pokój Kuby", "climate": "climate.pokoj_kuby", "icon": "person" }
  ],
  "cameras": { "camera.brama_mainstream": { "name": "Przed domem", "ptz": "bottom", "invertPan": true } },
  "heating": { "setpointMax": 23 },
  "tabs": ["dom", "cameras", "heating", "weather"]
}
```

Plik wkleja się na telefonie podczas konfiguracji (pole *Plik domu*) albo dołącza do własnego buildu
jako `assets/config/home.json` (plik jest w `.gitignore`).

| Sekcja | Co ustawia |
|---|---|
| `floors`, `rooms` | piętra i pokoje: `temperature`, `humidity`, `climate`, `icon` (sofa · door · bath · car · bed · desk · person), `label` |
| `house` | czujniki domu: `outdoor` (lista, pierwszy dostępny wygrywa), `weather`, `hotWater`, `boilerFlow`… |
| `controls`, `dom` | sceny, włączniki, lampy; szybkie włączniki i sceny na ekranie Dom |
| `cameras` | `name`, `ptz` (`whole` / `top` / `bottom` dla kamer z dwoma obiektywami), `invertPan` |
| `water` | wodomierz i jego encje (`meter` w m³, `today`/`month` w litrach, `flow`, `leak`…) |
| `solar` | encje inwertera, baterii i licznika; `name` i `source` do podpisów |
| `ford` | `vin` i `name` auta (VIN wykrywany też sam) |
| `heating` | `setpointMax` — najwyższa temperatura ustawiana z telewizora |
| `tabs` | które zakładki i w jakiej kolejności |
| `language` | `pl` albo `en` — język interfejsu (domyślnie język telewizora) |

## Budowanie

Wymaga [Fluttera](https://docs.flutter.dev/get-started/install) (stable).

```sh
flutter pub get
flutter test
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64
```

Własny build z wpisanym serwerem (bez konfiguracji przez telefon):

```sh
cp .env.example .env        # HA_URL, HA_TOKEN — plik nie trafia do gita
flutter build apk --release --dart-define-from-file=.env
```

Tryb demo od startu: `--dart-define=KASSANDRA_DEMO=true`. Zrzuty ekranu do README:
`flutter test tool/screenshots_test.dart` (angielskie, `docs/screenshots/`) i z `--dart-define=KASSANDRA_LANG=pl` (polskie, `docs/screenshots/pl/`).

### Języki

Interfejs jest po polsku i po angielsku: telewizor z polskim językiem dostaje polski, każdy inny — angielski;
`"language"` w pliku domu wymusza wybór. Teksty pisze się po polsku w `tr('…')`, tłumaczenia są w
[`lib/shared/i18n/en.dart`](lib/shared/i18n/en.dart), a test pilnuje, żeby żadnego nie brakowało.

Wydania: tag `v*` uruchamia GitHub Actions, które budują APK i dołączają je do Release. Żeby kolejne wersje
instalowały się jako aktualizacje, dodaj w sekretach repozytorium własny klucz (`KEYSTORE_BASE64`,
`KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD`); lokalnie — `android/key.properties`.

Szczegóły: [budowanie i wydania](docs/pl/budowanie.md), [architektura](docs/pl/architektura.md),
[jak pomóc](docs/pl/jak-pomoc.md).

### Jak to jest zbudowane

- `lib/shared/config/` — model domu (`home_config.dart`), wykrywanie z HA (`home_discovery.dart`:
  obszary i piętra przez `/api/template`, reszta ze stanów encji), wybór zakładek.
- `lib/setup/` — konfiguracja z telefonu: mały serwer HTTP na telewizorze + kod QR.
- `lib/demo/` — fikcyjny Home Assistant w pamięci; całe HTTP aplikacji idzie przez `http.runWithClient`.
- `lib/features/` — ekrany; `lib/tv_shell/` — rama 1920×1080, zakładki, obsługa Wstecz.

## Ograniczenia

- Android TV / Google TV oraz wersja na Windows ([szczegóły](docs/pl/instalacja.md#windows)). Tizen i webOS nie są
  wspierane. Na Windows kamery pokazują zdjęcia zamiast obrazu na żywo.
- Moduł Vaillant zna nazwy encji ebusd dla kotłów Vaillant (BAI + regulator 700).
- Fotowoltaiki nie da się wykryć automatycznie (każdy inwerter nazywa encje inaczej) — wpisz ją w pliku domu.

## Licencja

[MIT](LICENSE). Czcionka Inter: SIL Open Font License 1.1.

