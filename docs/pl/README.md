# Dokumentacja Kassandra TV

Kassandra TV pokazuje dom z Home Assistant na telewizorze z Androidem i daje się obsługiwać pilotem.
Krótki opis jest w [README](../../README.pl.md). Tutaj są szczegóły.

## Dla użytkownika

| Dokument | Co w nim jest |
|---|---|
| [Instalacja](instalacja.md) | wymagania, wybór APK, instalacja na telewizorze, aktualizacje, odinstalowanie |
| [Pierwsze uruchomienie i ustawienia](konfiguracja.md) | konfiguracja z telefonu przez kod QR, token, bezpieczeństwo, zmiana serwera, tryb demo |
| [Obsługa pilotem i ekrany](obsluga.md) | co pokazuje każda zakładka i które przyciski pilota co robią |
| [Jak Kassandra znajduje dom](wykrywanie.md) | reguły wykrywania pokoi, scen, świateł, wodomierza, auta i pieca, oraz jak przygotować HA |
| [Plik domu `home.json`](plik-domu.md) | pełny opis wszystkich pól |
| [Rozwiązywanie problemów](problemy.md) | brakujące zakładki, czujnik „milczy”, kamera bez obrazu, odrzucony token |

## Dla programisty

| Dokument | Co w nim jest |
|---|---|
| [Budowanie i wydania](budowanie.md) | Flutter, testy, własny build, tryb demo, zrzuty ekranu, podpisywanie, GitHub Actions |
| [Architektura](architektura.md) | jak płyną dane z HA, struktura katalogów, ekran konfiguracji, tryb demo, tłumaczenia |
| [Jak pomóc](jak-pomoc.md) | zasady zmian, testy, prywatność danych |
| [Bezpieczeństwo](bezpieczenstwo.md) | jak zgłosić podatność, co aplikacja robi z tokenem |
