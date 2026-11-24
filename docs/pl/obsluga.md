# Obsługa pilotem i ekrany

Kassandra obsługuje się wyłącznie strzałkami, **OK** i **Wstecz**. Zaznaczony element ma wyraźną ramkę.
Stopka każdego ekranu podpowiada, co robią przyciski.

## Poruszanie się

| Przycisk | Działanie |
|---|---|
| ◀ ▶ na pasku zakładek | zmiana zakładki (zakładka otwiera się od razu po zaznaczeniu) |
| ▼ z paska zakładek | wejście do treści ekranu |
| ◀ ▶ ▲ ▼ w treści | przejście między elementami |
| **OK** | włącz / wyłącz / uruchom / otwórz |
| **Wstecz** w treści | powrót do paska zakładek |
| **Wstecz** na pasku zakładek | „Naciśnij Wstecz ponownie, aby wyjść”; drugie naciśnięcie w ciągu 3 s zamyka aplikację |
| ⚙ w nagłówku | ustawienia (adres HA, token, plik domu) |

W nagłówku są też: stan połączenia z HA, temperatura na zewnątrz i zegar.

## Zakładki

Zakładka pojawia się tylko wtedy, gdy w HA są do niej dane. Kolejność można zmienić w pliku domu (`tabs`).

### Dom

Ekran startowy, a w nim:
- **Pasek najważniejszych odczytów:** temperatura na zewnątrz (ze średnią z 24 h, jeśli jest), które
  obiegi grzeją, ciepła woda i zasilanie obiegu. Pole bez danych w HA jest pomijane.
- **Pokoje według pięter,** po pięć w rzędzie: temperatura, wilgotność (jeśli jest czujnik) i czy grzeje.
  **OK** na pokoju otwiera jego szczegóły.
- **Szybkie włączniki:** domyślnie pierwsze trzy włączniki albo lista `dom.quick` z pliku domu.
- **Ostrzeżenia:** „*Pokój* — czujnik milczy”, gdy termometr nie odezwał się od ponad 2 godzin. Jeśli w
  tym pokoju jednocześnie grzeje termostat, ostrzeżenie mówi to wprost, bo to zwykle znak rozładowanej
  baterii.
- **Sceny:** domyślnie pierwsze cztery albo lista `dom.scenes`. Gdy wszystkie są z jednego pokoju, karta
  nazywa się „*Pokój* · sceny”.
- **Wszystkie sterowania:** przejście do zakładki Sterowanie.

### Sterowanie

- **Sceny:** sceny Hue pogrupowane w rzędy według pokoi, największy pokój na górze, małe pokoje razem w
  rzędzie „Pozostałe”. Wyróżniona jest ostatnio uruchomiona scena.
- **Włączniki:** **OK** przełącza.
- **Światła:** stan i jasność („Włączona · 80%”); **OK** przełącza.

### Kamery

- **Siatka kamer:** obraz na żywo (HLS przez Home Assistant). Gdy strumień się nie uruchamia, Kassandra
  pokazuje zdjęcia co 2 s i co 10 s próbuje wrócić do obrazu na żywo. Przy kamerze widać też stan czujnika
  ruchu, jeśli jest.
- **OK** otwiera kamerę na pełnym ekranie.
- **Obracanie kamerą PTZ:** na pełnym ekranie strzałki obracają kamerę (`onvif.ptz`). Jedno naciśnięcie to
  krótki ruch; przytrzymana strzałka obraca płynnie. Kamera musi być oznaczona w pliku domu (`ptz`).
- **Kamery z dwoma obiektywami** (np. iCSee) wysyłają oba obrazy w jednej klatce. Kassandra pokazuje je
  obok siebie.
- **Dźwięk:** **OK** na przycisku dźwięku włącza odsłuch przez WebRTC w HA (go2rtc). Kassandra niczego nie
  wysyła do kamery. Głośność reguluje się pilotem jak każdy dźwięk telewizora.

### Pogoda

- **Temperatura na zewnątrz:** z własnego czujnika, jeśli jest; w przeciwnym razie z prognozy.
- **Warunki teraz.**
- **Najbliższe 24 h:** temperatura i opady.
- **6 dni naprzód.**

Prognoza pochodzi z encji `weather.*` (`weather.get_forecasts`) i odświeża się co 30 minut.

### Ogrzewanie

- **Lista pokoi** po lewej (▲ ▼). Po prawej szczegóły wybranego pokoju: temperatura, temperatura zadana,
  minimum i maksimum z 24 h, godziny grzania oraz wykres za **24 h / 7 dni / 30 dni** z pasami czasu
  grzania i przerywaną linią temperatury zadanej.
- **Zmiana temperatury:** ▶ prowadzi do przycisków **− / +**. Każde naciśnięcie zmienia temperaturę o
  0,5 °C. Kassandra wysyła zmianę do HA dopiero 1,2 s po ostatnim naciśnięciu, więc pięć szybkich
  naciśnięć to jedno polecenie.
- **Górny limit** to mniejsza z dwóch wartości: maksimum termostatu albo `heating.setpointMax` z pliku domu
  (domyślnie 24 °C).

### Woda

- Zużycie dziś i w tym miesiącu, przepływ, stan licznika.
- Wykres godzinowy (dziś) albo dzienny (14 dni); przełącza się ◀ ▶.
- Stan licznika: alarmy, bateria, zasięg radiowy oraz czujnik zalania.

Dane z historii HA odświeżają się co 10 minut.

### PV (fotowoltaika)

- Inwerter: moc AC i DC, uzysk dzienny, miesięczny, roczny i całkowity, sprawność, temperatura, stringi.
- Bateria i licznik sieci.

Gdy inwerter w nocy przestaje odpowiadać, Kassandra pokazuje ostatnie poprawne wartości z historii.

### Ford

- Bateria, zasięg, przebieg, zamek, drzwi, szyby, wtyczka i ładowanie, lokalizacja (w domu albo poza nim).
- Przyciski: **Zablokuj**, **Odblokuj**, **Pauza / Wznów ładowanie**, **Odśwież dane**.
- **Klimatyzacja i grzanie** (zdalny start FordPass): **Uruchom zdalnie** / **Zatrzymaj**, **Przedłuż** w trakcie,
  pozostały czas, temperatura w kabinie (− / +), podgrzewana szyba przednia i tylna oraz grzanie przednich foteli
  (OK zmienia poziom). Każdy element pokazuje się tylko, jeśli FordPass ma go dla Twojego auta.

Polecenie idzie przez HA i chmurę Forda do samochodu, więc odpowiedź może zająć do minuty. Ekran pokazuje
w tym czasie „Wysyłanie…”.

### Vaillant

- Kocioł: temperatura zasilania i powrotu, pompa, wentylator.
- Ciepła woda: temperatura zasobnika i zadana.
- Obieg grzewczy z regulatorem 700 oraz liczniki godzin pracy.

Dane pochodzą z ebusd przez MQTT.
