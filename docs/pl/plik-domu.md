# Plik domu `home.json`

Plik domu jest **opcjonalny**. Służy do zmiany tego, co Kassandra wykryła sama (zobacz
[Jak Kassandra znajduje dom](wykrywanie.md)), oraz do dodania tego, czego wykryć się nie da (fotowoltaika,
kamery obrotowe, limit temperatury).

- **Każda sekcja jest opcjonalna.** Sekcja wpisana w pliku zastępuje w całości wykrytą, a pominięta jest
  wykrywana.
- **Wyjątki:**
  - `house`: każde pole osobno; wpisane wygrywa, pozostałe są wykrywane.
  - `cameras`: ustawienia z pliku dokładają się do wykrytych kamer.
- **Błędny plik nie blokuje aplikacji.** Gdy wkleisz niepoprawny JSON na telefonie, strona to zgłosi.
  Błędny plik wbudowany w APK jest pomijany.

Pełny przykład: [`home.example.json`](home.example.json).

## Gdzie umieścić plik

| Sposób | Kiedy |
|---|---|
| Wklej na telefonie w polu *Plik domu* podczas konfiguracji (⚙) | zwykła instalacja z Releases |
| Zapisz jako `assets/config/home.json` przed budowaniem | własny build. Plik jest w `.gitignore` i nie trafi do repozytorium. |

Plik wklejony na telefonie ma pierwszeństwo przed wbudowanym w APK.

## Sekcje

### `floors`

Piętra w kolejności wyświetlania.

```json
"floors": [ { "id": "parter", "name": "Parter" }, { "id": "pietro", "name": "Piętro" } ]
```

### `rooms`

Lista pokoi. Zastępuje pokoje wykryte.

| Pole | Wymagane | Opis |
|---|---|---|
| `name` | tak | nazwa na ekranie |
| `id` | nie | identyfikator; domyślnie z nazwy (`Pokój Kuby` → `pokoj_kuby`) |
| `floor` | nie | `id` piętra; domyślnie pierwsze piętro |
| `icon` | nie | `sofa` · `door` · `bath` · `car` · `bed` · `desk` · `person`; domyślnie dobierana z nazwy |
| `temperature` | nie | `sensor.*` z temperaturą; bez niego Kassandra bierze `current_temperature` termostatu |
| `humidity` | nie | `sensor.*` z wilgotnością |
| `climate` | nie | `climate.*`: stan grzania, temperatura zadana i przyciski − / + |
| `label` | nie | krótka nazwa do wąskich miejsc (legenda, obieg grzewczy) |

```json
"rooms": [
  { "name": "Salon z kuchnią", "floor": "parter", "temperature": "sensor.salon_temperature",
    "humidity": "sensor.salon_humidity", "climate": "climate.salon", "label": "Salon" },
  { "name": "Pokój Kuby", "floor": "pietro", "climate": "climate.pokoj_kuby", "icon": "person" }
]
```

### `house`

Czujniki całego domu. Każde pole jest osobne i opcjonalne.

| Pole | Opis |
|---|---|
| `outdoor` | **lista** czujników temperatury zewnętrznej; pokazywany jest pierwszy dostępny |
| `outdoorAverage` | średnia temperatura zewnętrzna (np. z regulatora pieca) |
| `weather` | encja `weather.*` z prognozą; domyślnie pierwsza w HA |
| `hotWater` | temperatura ciepłej wody w zasobniku |
| `boilerFlow`, `boilerReturn` | temperatura zasilania i powrotu kotła |
| `circuitFlow`, `circuitDesired` | temperatura obiegu grzewczego: rzeczywista i zadana |

### `controls`

Rzędy na zakładce Sterowanie. Każda lista zastępuje wykrytą.

| Pole | Opis |
|---|---|
| `scenes` | sceny (`scene.*`) |
| `switches` | włączniki (`switch.*`, `input_boolean.*`…) |
| `lights` | światła (`light.*`) |

Element listy to `{ "entity": "…", "label": "…" }` albo sam identyfikator encji jako tekst. Wtedy
etykietą jest część po kropce.

### `dom`

Co pokazuje ekran Dom.

| Pole | Opis | Domyślnie |
|---|---|---|
| `quick` | szybkie włączniki | pierwsze 3 włączniki |
| `scenes` | ulubione sceny | pierwsze 4 sceny |

### `cameras`

Ustawienia kamer według identyfikatora encji. Kamer nie trzeba tu wpisywać, żeby się pokazały.

| Pole | Opis |
|---|---|
| `name` | nazwa na ekranie |
| `ptz` | kamera się obraca (`onvif.ptz`): `whole` dla całego obrazu albo `top` / `bottom` dla kamery z dwoma obiektywami, gdzie wskazuje, który obiektyw się obraca |
| `invertPan` | `true`, gdy ◀ obraca obraz w prawo (kamera zamontowana albo raportująca odwrotnie) |

```json
"cameras": { "camera.brama_mainstream": { "name": "Przed domem", "ptz": "bottom", "invertPan": true } }
```

### `water`

Wodomierz. Pole `meter` jest wymagane, gdy sekcja jest wpisana.

| Pole | Opis |
|---|---|
| `meter` | stan licznika w m³ (`total_increasing`) |
| `today`, `month` | zużycie dziś i w miesiącu, w litrach |
| `flow` | przepływ |
| `running` | `binary_sensor`: woda płynie |
| `alarms` | alarmy licznika. Stany `brak`, `none`, `ok`, `no`, `0`, `false` i `off` oznaczają brak alarmów; każdy inny to ostrzeżenie. |
| `battery`, `rssi` | bateria i siła sygnału licznika |
| `leak` | `binary_sensor` czujnika zalania |

### `solar`

Fotowoltaika. Wpisz encje, które masz; brakujące pola pokażą „—”. Zakładka PV pojawia się, gdy
`powerAc` istnieje w HA.

| Grupa | Pola |
|---|---|
| Inwerter | `powerAc`, `powerDc`, `daily`, `monthly`, `yearly`, `total`, `efficiency`, `temp`, `state` |
| Stringi | `pvLink`, `pv1Current`, `pv2Voltage`, `pv2Current` |
| Bateria | `battSoc`, `battPower`, `battPackPower`, `battChargeDay`, `battDischargeDay` |
| Sieć / licznik | `gridPower`, `gridImport`, `gridDay`, `gridKwh`, `meterUse`, `meterExport`, `meterStatus` |
| Podpisy | `name` (tytuł karty, np. „Inwerter SUN2000”), `source` (stopka, np. „Huawei · FusionSolar · HA”) |

### `ford`

| Pole | Opis |
|---|---|
| `vin` | VIN samochodu w integracji FordPass (wykrywany sam, gdy jest jeden samochód) |
| `name` | podpis, np. „Ford · Kuga PHEV” |

### `heating`

| Pole | Opis | Domyślnie |
|---|---|---|
| `setpointMax` | najwyższa temperatura, jaką można ustawić z telewizora. Własny limit termostatu nadal obowiązuje. | 24 |

### `tabs`

Które zakładki pokazać i w jakiej kolejności. Pomijane są zakładki, do których nie ma danych. Dom jest
zawsze; jeśli go nie wpiszesz, będzie pierwszy.

Nazwy: `dom`, `controls`, `cameras`, `weather`, `heating`, `water`, `ford`, `solar`, `boiler`. Działają też
etykiety po polsku albo angielsku („Ogrzewanie”, „Heating”); wielkość liter nie ma znaczenia.

```json
"tabs": ["dom", "cameras", "heating", "weather"]
```

### `language`

`"pl"` albo `"en"`. Bez tego pola obowiązuje język telewizora.

## Jak znaleźć identyfikator encji

W HA: Ustawienia → Urządzenia i usługi → **Encje**. Wyszukaj encję, kliknij ją i otwórz ustawienia (⚙),
gdzie widać *Identyfikator encji*. Możesz też użyć Narzędzi deweloperskich → **Stany**.
