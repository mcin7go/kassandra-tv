# Jak pomóc

Zgłoszenia błędów, pomysły i pull requesty są mile widziane.

## Zgłoszenia

Podaj w zgłoszeniu:
- wersję Kassandry,
- wersję Home Assistant,
- model telewizora albo przystawki,
- co się stało i czego się spodziewałeś.

Gdy chodzi o wykrywanie, przydadzą się identyfikatory i atrybuty encji, których dotyczy problem
(Narzędzia deweloperskie → Stany).

**Nie wklejaj tokenów, adresów swojego HA, numerów VIN ani zdjęć z kamer.**

## Pull requesty

1. Zacznij od `flutter analyze` i `flutter test`; oba muszą przechodzić (CI sprawdza to samo).
2. **Nic, co dotyczy konkretnego domu, nie trafia do kodu.** Identyfikatory encji, nazwy pokoi i adresy
   należą do pliku domu albo do reguł wykrywania. Do testów i przykładów używaj fikcyjnego domu
   (`test/support/test_home.json`, `lib/demo/`).
3. **Zmiana wykrywania wymaga testu** w `test/shared/config/` z fikcyjnymi encjami, które pokazują
   przypadek.
4. **Nowe teksty** w interfejsie piszesz po polsku w `tr('…')` i dopisujesz angielskie tłumaczenie w
   `lib/shared/i18n/en.dart` (test wskaże brakujące).
5. **Interfejs musi działać pilotem.** Każdy element, który można wybrać, musi być osiągalny strzałkami i
   mieć widoczny fokus. Sprawdź to na prawdziwym telewizorze albo emulatorze Android TV.
6. **Zmiana wyglądu ekranu:** odśwież zrzuty (`flutter test tool/screenshots_test.dart` i wersję
   polską).

Opis architektury i katalogów: [docs/architektura.md](architektura.md). Budowanie:
[docs/budowanie.md](budowanie.md).

## Pliki, które nigdy nie trafiają do repozytorium

| Plik | Co zawiera |
|---|---|
| `.env` | adres i token HA |
| `assets/config/home.json` | Twój dom |
| `android/key.properties`, `*.jks` | klucz podpisu |

Wszystkie są w `.gitignore`. Zanim zrobisz commit, sprawdź `git status`.

## Licencja

Wysyłając zmiany, zgadzasz się na ich udostępnienie na licencji [MIT](../../LICENSE).
