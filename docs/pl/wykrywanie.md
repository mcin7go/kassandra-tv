# Jak Kassandra znajduje dom

Po połączeniu z HA Kassandra pobiera stany wszystkich encji oraz obszary i piętra. Z tego buduje opis domu.
Wynik jest deterministyczny: ten sam HA zawsze daje te same ekrany.

Plik domu ([`home.json`](plik-domu.md)) **nadpisuje całe sekcje**. Jeśli wpiszesz w nim `rooms`, Kassandra
użyje Twojej listy pokoi zamiast wykrytej, a resztę (sceny, wodomierz…) dalej wykryje sama.

Encje o stanie `unavailable` są pomijane przy wykrywaniu.

## Obszary i piętra

Kassandra pobiera je jednym zapytaniem `POST /api/template`. Każdy obszar ma listę swoich encji, w tym encji
przypisanych przez urządzenie.

- **Piętra** wymagają HA 2024.4+. Na starszym HA Kassandra pobiera same obszary.
- **`/api/template` wymaga tokenu administratora.** Przy zwykłym użytkowniku obszarów nie ma i działają
  zasady „bez obszarów” opisane niżej.

## Pokoje

1. **Pokojem staje się każdy obszar, który ma** termostat (`climate.*`) albo termometr *i* czujnik
   wilgotności (`sensor.*` z `device_class: temperature` i `humidity`).
   - Termometr i czujnik wilgotności są dobierane w pary z tego samego urządzenia (wspólny początek
     identyfikatora, np. `sensor.0x…_temperature` i `sensor.0x…_humidity`).
   - Pomijane są termometry „techniczne”: procesor, bateria, inwerter, router, NAS, dysk, ebusd, FordPass.
2. **Każdy termostat spoza takich obszarów** też staje się pokojem. Jego nazwa jest oczyszczana
   („Salon termostat” → „Salon”), a temperatura pochodzi z atrybutu `current_temperature`.
3. **Ikona** jest dobierana z nazwy (łazienka, sypialnia, salon/kuchnia, garaż, biuro, korytarz; w
   pozostałych przypadkach postać). Rozpoznawane są nazwy polskie i angielskie.
4. **Piętro** pochodzi z obszaru. Pokoje bez piętra trafiają na pierwsze piętro albo na wspólną kartę „Dom”.

**Wskazówka:** przypisz w HA termostaty i termometry do obszarów, a obszary do pięter. To najlepszy sposób,
żeby Kassandra dobrze rozpoznała dom.

## Czujniki domu

| Co | Skąd |
|---|---|
| Temperatura na zewnątrz | najpierw czujniki ebusd (`sensor.ebusd_broadcast_outsidetemp` i podobne), potem termometry z „outdoor / outside / zewn / ogród…” w nazwie. Pokazywany jest pierwszy dostępny. |
| Średnia zewnętrzna | `number.ebusd_700_outsidetempavg` (jeśli jest) |
| Prognoza | pierwsza encja `weather.*` |
| Ciepła woda, zasilanie, powrót, obieg | stałe nazwy encji ebusd dla kotłów Vaillant |

## Sceny, światła, włączniki

- **Sceny:** jeśli w HA są sceny Hue (atrybut `group_name`), Kassandra bierze tylko je. Pozostałe sceny to
  często sceny pomocnicze automatyzacji. Jeśli scen Hue nie ma, bierze wszystkie.
- **Światła:** wszystkie `light.*` oprócz grup (encji z atrybutem `entity_id`) i lamp z technicznymi
  nazwami w rodzaju `0x1000000000009907`.
- **Włączniki:** tylko `switch.*` przypisane do jakiegoś obszaru, bo integracje tworzą dużo technicznych
  przełączników. Jeśli HA nie ma obszarów (albo token nie jest administratora), Kassandra bierze tylko
  gniazdka (`device_class: outlet`).

Wszystko jest sortowane alfabetycznie. Na ekranie Dom trafiają pierwsze 3 włączniki i 4 sceny, chyba że
plik domu mówi inaczej.

## Kamery

- **Lista:** wszystkie dostępne `camera.*`. Z nazwy znika końcówka „mainstream / substream”.
- **Czujnik ruchu:** `binary_sensor.<pierwsze słowo id kamery>_*motion*`. Na przykład `camera.nvt_mainstream`
  ma czujnik `binary_sensor.nvt_motion_alarm`.
- **Obracanie (PTZ) nie jest wykrywane.** Kamery obrotowe oznacza się w pliku domu (`cameras.<id>.ptz`).

## Wodomierz

- **Licznik:** spośród czujników `device_class: water`, `state_class: total_increasing` w m³ Kassandra
  bierze ten o **największym wskazaniu**. Pomija liczniki z nazwami dziennymi, tygodniowymi, miesięcznymi
  i od podlewania (`today`, `month`, `irrigation`, `ogrod`…).
- **Pozostałe encje wodomierza** to encje o identyfikatorze zaczynającym się od identyfikatora licznika
  (`sensor.<licznik>_…`):

  | Pole | Co rozpoznaje |
  |---|---|
  | `today` | litry, w nazwie „dzis / today / day” |
  | `month` | litry, w nazwie „miesi / month” |
  | `flow` | `volume_flow_rate`, L/h albo m³/h |
  | `running` | `binary_sensor.<licznik>_…` |
  | `alarms` | „alarm” w nazwie |
  | `battery` | bateria |
  | `rssi` | siła sygnału |

- **Czujnik zalania:** pierwszy `binary_sensor` z `device_class: moisture` w całym HA.

## Samochód (FordPass)

VIN jest wykrywany z encji `sensor.fordpass_<vin>_…`. Zakładka Ford pokazuje się, gdy takie encje istnieją.

## Piec (Vaillant / ebusd)

Zakładka Vaillant pokazuje się, gdy w HA jest jakakolwiek encja `sensor.ebusd_…`. Nazwy encji są takie,
jakie tworzy ebusd dla kotłów Vaillant z modułem BAI i regulatorem 700. Inne kotły mogą mieć inne nazwy i
część pól pokaże „—”.

## Fotowoltaika

**Nie jest wykrywana:** każdy inwerter i każda integracja nazywa encje inaczej. Wpisz je w sekcji `solar`
pliku domu. Zakładka PV pokazuje się, gdy encja `powerAc` istnieje w HA.

## Kiedy pokazuje się która zakładka

| Zakładka | Warunek |
|---|---|
| Dom | zawsze |
| Sterowanie | są sceny, światła albo włączniki |
| Kamery | jest jakaś `camera.*` |
| Pogoda | jest `weather.*` albo czujnik zewnętrzny |
| Ogrzewanie | jest co najmniej jeden pokój |
| Woda | licznik wody istnieje w HA |
| Ford | są encje FordPass dla VIN |
| PV | encja `solar.powerAc` istnieje w HA |
| Vaillant | są encje `sensor.ebusd_…` |

Zanim HA odpowie, Kassandra pokazuje zakładki obiecane przez plik domu, żeby nie migały puste.
