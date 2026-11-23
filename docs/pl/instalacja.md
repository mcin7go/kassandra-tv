# Instalacja

## Wymagania

- **Telewizor albo przystawka z Android TV / Google TV**: Mi Box, Sony BRAVIA, Chromecast z Google TV,
  Nvidia Shield, TCL, Philips i podobne. Tizen (Samsung) i webOS (LG) nie są obsługiwane.
- **Home Assistant** w tej samej sieci domowej (dowolna instalacja: OS, Container, Core). Prognoza pogody
  wymaga HA 2023.9 lub nowszego, a piętra HA 2024.4 lub nowszego. Bez pięter pokoje stoją w jednym rzędzie.
- **Telefon** w tej samej sieci Wi-Fi. Jest potrzebny tylko do pierwszej konfiguracji.

Nie potrzebujesz Home Assistant, żeby zobaczyć aplikację: na ekranie konfiguracji jest **Tryb demo**.

## Który plik APK

Każde wydanie w [Releases](../../../../releases) ma dwa pliki:

| Plik | Dla jakich urządzeń |
|---|---|
| `kassandra-tv-vX.Y.Z-armv7.apk` | większość telewizorów i przystawek (Mi Box, Sony z Android TV 9, starsze TCL) |
| `kassandra-tv-vX.Y.Z-arm64.apk` | nowsze 64-bitowe urządzenia (Nvidia Shield, Chromecast z Google TV, nowe Sony) |

Jeśli nie wiesz, który wybrać, weź `armv7`: działa też na urządzeniach 64-bitowych.

## Instalacja na telewizorze

### Przez adb (z komputera)

1. Na telewizorze włącz **Opcje programisty**: Ustawienia → Informacje → siedem razy kliknij *Kompilacja*.
2. W opcjach programisty włącz **Debugowanie USB** (na wielu telewizorach także *Debugowanie przez sieć*).
3. Na komputerze:

   ```sh
   adb connect <ip-telewizora>:5555
   adb install -r kassandra-tv-v1.0.0-armv7.apk
   ```

   Przy pierwszym połączeniu telewizor zapyta, czy zezwolić na debugowanie. Wybierz *Zawsze zezwalaj*.

### Bez komputera

Zainstaluj ze Sklepu Play aplikację **Downloader** albo **Send Files to TV**, pobierz nią APK i otwórz go.
Telewizor poprosi o zgodę na instalowanie aplikacji z tego źródła.

Kassandra pojawi się na liście aplikacji z własnym banerem.

## Aktualizacja

Zainstaluj nowszy APK tak samo (`adb install -r …`). Ustawienia (adres HA, token, plik domu) zostają.

> Aktualizacja działa tylko wtedy, gdy oba APK są podpisane **tym samym kluczem**. Wydania z GitHub
> Releases są podpisane kluczem projektu. Jeśli wcześniej zbudowałeś APK sam (własnym albo debugowym
> kluczem), Android odrzuci aktualizację (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`). Wtedy odinstaluj starą
> wersję i skonfiguruj Kassandrę od nowa.

## Odinstalowanie

Ustawienia → Aplikacje → Kassandra → Odinstaluj, albo `adb uninstall io.github.kasandra.kassandra_android_tv`.
Razem z aplikacją znika zapisany adres i token. Sam token unieważnisz w HA: profil → Bezpieczeństwo.

Dalej: [Pierwsze uruchomienie](konfiguracja.md).
