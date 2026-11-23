# Instalacja

## Wymagania

- **Telewizor albo przystawka z Android TV / Google TV**: Mi Box, Sony BRAVIA, Chromecast z Google TV,
  Nvidia Shield, TCL, Philips i podobne. Tizen (Samsung) i webOS (LG) nie są obsługiwane.
- **Home Assistant** w tej samej sieci domowej (dowolna instalacja: OS, Container, Core). Prognoza pogody
  wymaga HA 2023.9 lub nowszego, a piętra HA 2024.4 lub nowszego. Bez pięter pokoje stoją w jednym rzędzie.
- **Telefon** w tej samej sieci Wi-Fi. Jest potrzebny tylko do pierwszej konfiguracji.

Nie potrzebujesz Home Assistant, żeby zobaczyć aplikację: na ekranie konfiguracji jest **Tryb demo**.

## Który plik APK

Każde wydanie w [Releases](../../../../releases) ma dwa pliki dla Androida (oraz zip dla Windows, zobacz [Windows](#windows)):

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

## Windows

Kassandra działa też na komputerze z Windows (64-bitowy Windows 10 albo 11), np. na ekranie na ścianie albo
na komputerze podłączonym do telewizora.

1. **Pobierz** `kassandra-tv-vX.Y.Z-windows-x64.zip` z [Releases](../../../../releases).
2. **Rozpakuj** do wybranego folderu, np. `C:\Program Files\Kassandra`, i uruchom `kassandra.exe`.
   - Plik nie jest podpisany certyfikatem, więc SmartScreen może ostrzec o nieznanej aplikacji. Wybierz
     *Więcej informacji* → *Uruchom mimo to*.
   - Gdy włączy się ekran konfiguracji, Zapora Windows zapyta, czy Kassandra może przyjmować połączenia.
     Zezwól w **sieciach prywatnych**; to strona konfiguracji.
3. **Skonfiguruj,** na jeden z dwóch sposobów:
   - **Plikiem ustawień (najprościej na komputerze):** zmień nazwę `kassandra.example.ini` (jest w zipie) na
     `kassandra.ini`, wpisz adres HA i token i uruchom Kassandrę ponownie. Połączy się od razu. Plik
     `home.json` obok `kassandra.exe` zostanie użyty jako [plik domu](plik-domu.md).
   - **Stroną konfiguracji:** otwórz adres z ekranu (np. `http://192.168.1.50:8099/123456`) w przeglądarce,
     na tym komputerze albo na telefonie, i wpisz adres HA i token.

   ```ini
   [homeassistant]
   url = http://192.168.1.10:8123
   token = eyJhbGciOi...
   ```

   `kassandra.ini` ma pierwszeństwo przed ustawieniami ze strony konfiguracji. Zawiera Twój token, więc
   nikomu go nie wysyłaj.

**Na komputerze:**
- **Klawisze:** strzałki to poruszanie, **Enter** to OK, **Esc** to Wstecz. Działa też mysz.
- **Kamery:** zdjęcia co 2 sekundy zamiast obrazu na żywo (odtwarzacz wideo nie ma wersji na Windows).
  Dźwięk i obracanie kamery działają.

Aktualizacja: podmień zawartość folderu na nowy zip; ustawienia zostają. Odinstalowanie: usuń folder.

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
