# Budowanie i wydania

## Wymagania

- [Flutter](https://docs.flutter.dev/get-started/install) z kanału stable (Dart 3.13+)
- Android SDK oraz JDK 17 (instaluje je Android Studio albo `flutter doctor`)
- Do testów na sprzęcie: telewizor z włączonym debugowaniem przez sieć (zobacz [Instalacja](instalacja.md))

```sh
flutter pub get
flutter analyze
flutter test
```

## Build publiczny

Wydania z Releases są budowane bez wpisanego serwera, tokenu i pliku domu. Telewizor konfiguruje się
wtedy z telefonu.

```sh
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64
# build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk, app-arm64-v8a-release.apk
```

## Własny build z wpisanym serwerem

Jeśli chcesz, żeby APK od razu łączył się z Twoim HA (bez telefonu):

```sh
cp .env.example .env              # wpisz HA_URL i HA_TOKEN; .env jest w .gitignore
cp docs/home.example.json assets/config/home.json   # opcjonalnie; też w .gitignore
flutter build apk --release --split-per-abi --target-platform android-arm --dart-define-from-file=.env
```

> **Uwaga:** token wbudowany w APK da się z niego wyciągnąć. Taki APK trzymaj u siebie i nie publikuj go.

## Uruchamianie podczas pracy

```sh
adb connect <ip-telewizora>:5555
flutter run -d <ip-telewizora>:5555                          # konfiguracja z telefonu
flutter run -d <ip-telewizora>:5555 --dart-define-from-file=.env
flutter run -d <ip-telewizora>:5555 --dart-define=KASSANDRA_DEMO=true
```

Interfejs jest rysowany na stałym płótnie 1920×1080 i skalowany do ekranu, więc wygląda tak samo na każdym
telewizorze. Zakładki da się też przeglądać na emulatorze Android TV.

## Flagi budowania

| Flaga (`--dart-define`) | Działanie |
|---|---|
| `HA_URL`, `HA_TOKEN` | wbudowany serwer HA. Ustawienia zapisane na telewizorze wygrywają. |
| `KASSANDRA_DEMO=true` | start w trybie demo |
| `KASSANDRA_LANG=en` / `pl` | język, gdy plik domu go nie ustawia |

## Testy

```sh
flutter test                                   # wszystkie testy
flutter test test/shared/config/              # wybrany katalog
```

Testy niczego nie wysyłają do sieci. Home Assistant jest zastępowany przez `MockClient` albo dom demo.
Dom testowy jest w `test/support/test_home.json`.

Ważniejsze testy:
- `home_config_test.dart`: odczyt pliku domu, łączenie z wykrytymi danymi, wykrywanie na fikcyjnym HA.
- `setup_test.dart`: serwer konfiguracji z prawdziwym HTTP na localhost, sprawdzanie tokenu, odrzucony
  token.
- `i18n_test.dart`: każdy tekst w `tr('…')` ma tłumaczenie angielskie z tymi samymi wstawkami `{…}`.

## Zrzuty ekranu

Zrzuty w `docs/screenshots` są robione z trybu demo, więc nie zawierają prawdziwych danych:

```sh
flutter test tool/screenshots_test.dart                                  # docs/screenshots/ (angielskie)
flutter test tool/screenshots_test.dart --dart-define=KASSANDRA_LANG=pl   # docs/screenshots/pl/
```

Obraz kamery demo (`assets/demo/camera.jpg`) generuje `python tool/demo_camera.py`.

## Wydania (GitHub Actions)

Workflow [`.github/workflows/ci.yml`](../../.github/workflows/ci.yml):

- **Każdy push do `main` i każdy pull request:** `flutter analyze` i `flutter test`.
- **Tag `v*`** (np. `v1.0.0`):
  1. testy;
  2. build `armv7` i `arm64`;
  3. pliki `kassandra-tv-v1.0.0-armv7.apk` i `…-arm64.apk` trafiają do GitHub Release z automatycznymi
     notatkami.

```sh
# podnieś version w pubspec.yaml (np. 1.0.0+2), zatwierdź zmianę, potem:
git tag v1.0.0
git push origin v1.0.0
```

### Klucz podpisu

Android instaluje aktualizację tylko wtedy, gdy jest podpisana tym samym kluczem co zainstalowana wersja.
Bez klucza workflow podpisuje APK jednorazowym kluczem debugowym (i ostrzega o tym), więc kolejnych wydań
nie da się zainstalować jako aktualizacji.

1. **Utwórz klucz raz i przechowuj go bezpiecznie.** Bez niego nie wydasz już aktualizacji.

   ```sh
   keytool -genkeypair -v -keystore release.jks -keyalg RSA -keysize 4096 -validity 10000 -alias kassandra
   ```

2. **Dodaj sekrety repozytorium** (Settings → Secrets and variables → Actions):

   | Sekret | Wartość |
   |---|---|
   | `KEYSTORE_BASE64` | `base64 -w0 release.jks` |
   | `KEYSTORE_PASSWORD` | hasło magazynu |
   | `KEY_ALIAS` | `kassandra` |
   | `KEY_PASSWORD` | hasło klucza |

3. **Do podpisywania lokalnie** utwórz `android/key.properties` (jest w `.gitignore`):

   ```properties
   storeFile=release.jks
   storePassword=…
   keyAlias=kassandra
   keyPassword=…
   ```

   `storeFile` jest liczony względem katalogu `android/`, więc w tym przykładzie klucz leży w
   `android/release.jks` (pliki `*.jks` są w `.gitignore`). Bez `key.properties` build release jest
   podpisany kluczem debugowym.
