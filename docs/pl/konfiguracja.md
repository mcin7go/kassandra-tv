# Pierwsze uruchomienie i ustawienia

## Konfiguracja z telefonu

1. **Uruchom Kassandrę.** Telewizor pokaże kod QR i adres w postaci `http://192.168.1.50:8099/123456`.
2. **Zeskanuj kod telefonem** podłączonym do tej samej sieci. Otworzy się strona *Kassandra · telewizor*.
3. **Wpisz adres Home Assistant**, np. `http://homeassistant.local:8123` albo `http://192.168.1.10:8123`.
4. **Wklej token długoterminowy** (opis poniżej).
5. Jeśli chcesz, rozwiń **Plik domu** i wklej `home.json` (zobacz [Plik domu](plik-domu.md)).
6. **Naciśnij *Połącz telewizor*.** Telewizor sprawdza adres i token zapytaniem `GET /api/`:
   - jeśli coś się nie zgadza, telefon pokazuje błąd, a pola zostają wypełnione;
   - jeśli wszystko pasuje, telefon pisze „Połączono z Home Assistant”, a telewizor otwiera Kassandrę.

Kassandra przy pierwszym połączeniu sama sprawdza, co jest w HA, i pokazuje tylko te zakładki, do których
ma dane (zobacz [Jak Kassandra znajduje dom](wykrywanie.md)).

### Token

W Home Assistant: kliknij swój profil (lewy dolny róg) → zakładka **Bezpieczeństwo** → **Tokeny
długoterminowe** → **Utwórz token**. Nazwij go np. „Telewizor” i skopiuj od razu, bo HA pokazuje go tylko raz.

**Którego użytkownika użyć?**

| Użytkownik | Co działa |
|---|---|
| **Administrator** | wszystko, także obszary i piętra z HA (pokoje rozłożone na piętra) |
| **Zwykły użytkownik** | wszystko oprócz obszarów i pięter. HA udostępnia je przez `/api/template` tylko administratorom. Kassandra robi wtedy pokoje z samych termostatów i pokazuje tylko gniazdka (`device_class: outlet`). Pokoje i piętra możesz wtedy wpisać w [pliku domu](plik-domu.md). |

Osobny użytkownik „Telewizor” ma tę zaletę, że w HA widać, co zrobił telewizor, i możesz go zablokować bez
ruszania własnego konta.

### Adres HA i bezpieczeństwo połączenia

- **`http://`** jest dozwolony tylko w sieci domowej. Dotyczy to adresów 10.x.x.x, 172.16–31.x.x,
  192.168.x.x nazw kończących się na `.local`, `.lan` i `.home.arpa` oraz Tailscale (100.64–100.127, `*.ts.net`; ruch jest szyfrowany przez WireGuard).
- **Każdy inny adres** (Nabu Casa, własna domena) musi zaczynać się od **`https://`**. Dzięki temu token
  nie idzie przez internet otwartym tekstem.
- **Adres może mieć ścieżkę** (`https://example.org/ha`), ale nie może mieć loginu w adresie (`user@`),
  parametrów (`?…`) ani kotwicy (`#…`).

### Jak chroniona jest konfiguracja

- **Strona konfiguracji jest dostępna tylko w sieci domowej.** Serwer działa na telewizorze, nasłuchuje
  na porcie 8099 (albo na kolejnym wolnym, do 8108) i istnieje tylko wtedy, gdy ekran konfiguracji jest
  otwarty.
- **Bez kodu nie da się jej otworzyć.** Odpowiada tylko adres z 6-cyfrowym kodem losowanym przy każdym
  otwarciu ekranu. Każda inna ścieżka zwraca 404.
- **Token zostaje na telewizorze.** Jest zapisany w prywatnej pamięci aplikacji (SharedPreferences), nie
  jest nigdzie wysyłany poza Home Assistant i znika po odinstalowaniu.
- **Kassandra nie ma serwera w chmurze, analityki ani telemetrii.**

## Zmiana ustawień

Przycisk **⚙** w nagłówku (strzałka w górę do zakładek, potem w prawo) otwiera z powrotem ekran
konfiguracji. Pola na telefonie są już wypełnione obecnymi ustawieniami. Przycisk *Wróć* zamyka ekran
bez zmian.

Tak samo zmienisz:
- adres Home Assistant (nowy serwer, przejście na https),
- token (np. po jego unieważnieniu),
- plik domu (wklej nowy albo wyczyść pole, żeby wrócić do samego wykrywania).

## Gdy HA odrzuci token

Jeśli token zostanie usunięty albo wygaśnie, Kassandra pokaże komunikat „Home Assistant odrzucił token” i
przycisk ponownej konfiguracji. Zwykłe przerwy w sieci albo restart HA niczego takiego nie wywołują:
aplikacja łączy się ponownie co kilka sekund, a w nagłówku widać stan połączenia.

## Tryb demo

**Tryb demo** na ekranie konfiguracji pokazuje fikcyjny dom: 9 pokoi na dwóch piętrach, sceny, światła,
piec, wodomierz, fotowoltaikę, samochód i kamerę. Nic nie łączy się wtedy z siecią. Z trybu demo wychodzi
się przez ⚙.

## Język

Interfejs jest po polsku albo po angielsku. Kassandra wybiera go w takiej kolejności:

1. pole `"language": "pl"` / `"en"` w pliku domu,
2. język wpisany przy budowaniu (`--dart-define=KASSANDRA_LANG=en`),
3. język telewizora: polski daje polski interfejs, każdy inny angielski.

## Konfiguracja wbudowana w APK

Jeśli budujesz Kassandrę sam, możesz wpisać adres i token w czasie budowania. Telefon nie jest wtedy
potrzebny. Zobacz [Budowanie](budowanie.md#własny-build-z-wpisanym-serwerem). Ustawienia zapisane na
telewizorze przez telefon mają pierwszeństwo przed wbudowanymi.
