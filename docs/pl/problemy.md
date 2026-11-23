# Rozwiązywanie problemów

## Konfiguracja

**Telefon nie otwiera strony z kodu QR.**
- **Ta sama sieć:** telefon musi być w tej samej sieci co telewizor, nie na danych komórkowych ani w
  sieci dla gości.
- **Izolacja klientów:** niektóre routery izolują urządzenia Wi-Fi od siebie („AP isolation”, „client
  isolation”). Wyłącz ją albo podłącz telewizor kablem.
- **Brak adresu na ekranie:** jeśli ekran pisze „Telewizor nie ma adresu w sieci domowej”, telewizor nie
  ma połączenia z siecią.

**„Telewizor nie łączy się z … — sprawdź adres i sieć”.**
- **Adres:** wpisz go z portem, np. `http://192.168.1.10:8123`. Najpierw sprawdź, czy otwiera się w
  przeglądarce telefonu.
- **`homeassistant.local`:** część telewizorów nie rozwiązuje nazw `.local` (mDNS). Użyj adresu IP.

**„Poza siecią domową użyj adresu https://”.** Adres nie jest adresem prywatnym, a `http://` jest dozwolony
tylko w sieci domowej. Użyj `https://` albo lokalnego adresu IP.

**„Home Assistant odrzucił token”.** Token jest skopiowany niecały, z dodatkowymi znakami, albo został
usunięty. Utwórz nowy (profil → Bezpieczeństwo → Tokeny długoterminowe).

## Zakładki i dane

**Pokoje są w jednym rzędzie bez pięter / brakuje włączników.**
- **Token zwykłego użytkownika:** obszary i piętra są dostępne tylko z tokenem administratora (zobacz
  [Token](konfiguracja.md#token)).
- **Stary HA:** piętra wymagają HA 2024.4+.
- **Inne wyjście:** wpisz `floors` i `rooms` w [pliku domu](plik-domu.md).

**Nie ma jakiejś zakładki.** Zakładka pojawia się tylko wtedy, gdy są do niej dane. Warunki dla każdej
zakładki są w [Jak Kassandra znajduje dom](wykrywanie.md#kiedy-pokazuje-się-która-zakładka). Jeśli w
pliku domu jest `tabs`, zakładka musi być na tej liście.

**Wykrył się nie ten wodomierz / nie ten czujnik zewnętrzny.** Wpisz właściwe encje w sekcjach `water`
i `house.outdoor` pliku domu.

**„*Pokój* — czujnik milczy”.** Termometr nie przysłał odczytu od ponad 2 godzin. Najczęściej to
rozładowana bateria albo czujnik poza zasięgiem Zigbee. Jeśli w tym pokoju grzeje termostat, ostrzeżenie
mówi o tym wprost: termostat może grzeć na podstawie starego odczytu.

**Pole pokazuje „—”.** Encji nie ma w HA albo ma stan `unavailable` / `unknown`.

**Brak minimum i maksimum z 24 h zaraz po starcie.** Te wartości są liczone w tle z historii HA i
pojawiają się po chwili. Odświeżają się co 10 minut. Encja musi być zapisywana przez *recorder*.

## Kamery

**Zamiast obrazu na żywo są zdjęcia co 2 sekundy.** HA nie uruchomił strumienia HLS. Sprawdź, czy w HA
działa integracja *Stream* (włączona domyślnie w `default_config`) i czy podgląd na żywo działa w panelu HA.
Kassandra co 10 s próbuje wrócić do obrazu na żywo.

**Brak dźwięku.** Dźwięk idzie przez WebRTC w HA (go2rtc, wbudowane od HA 2024.11). Kamera musi wysyłać
dźwięk, a w panelu HA podgląd WebRTC musi mieć dźwięk.

**Kamera obraca się w złą stronę.** Dodaj `"invertPan": true` w `cameras.<id>` w pliku domu.

**Strzałki nie obracają kamery.** Dodaj `"ptz": "whole"` (albo `top` / `bottom`). Kamera musi mieć w HA
integrację ONVIF z usługą `onvif.ptz`.

## Sterowanie

**Ford: polecenie trwa długo albo kończy się informacją, że HA nie odpowiedział na czas.** Polecenie idzie przez chmurę Forda do
samochodu i z powrotem; zwykle trwa 15–60 s. HA wykonuje je dalej nawet po upływie czasu oczekiwania, więc
po chwili odśwież dane.

**Nie da się ustawić wyższej temperatury.** Działa limit `heating.setpointMax` (domyślnie 24 °C) albo
maksimum termostatu.

## Inne

**Nie da się zainstalować aktualizacji (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`).** Nowy APK jest podpisany
innym kluczem niż zainstalowany. Odinstaluj starą wersję (zobacz [Instalacja](instalacja.md#aktualizacja)).

**Aplikacja jest w złym języku.** Ustaw `"language"` w pliku domu (zobacz [Język](konfiguracja.md#język)).

Nie ma tu Twojego problemu? Otwórz zgłoszenie (issue) na GitHubie. Podaj wersję HA, model telewizora i
opis, ale **nie wklejaj tokenu ani adresu swojego HA**.
