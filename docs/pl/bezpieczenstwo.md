# Bezpieczeństwo

## Zgłaszanie podatności

Nie opisuj podatności w publicznym zgłoszeniu. Użyj **Security → Report a vulnerability** w repozytorium
na GitHubie (prywatne zgłoszenie). Odpowiemy tak szybko, jak się da.

## Co Kassandra robi z dostępem do Home Assistant

- **Gdzie jest token:** tylko na telewizorze, w prywatnej pamięci aplikacji. Znika razem z aplikacją.
- **Dokąd idzie ruch:** tylko do adresu HA podanego przez użytkownika. Nie ma serwera w chmurze, analityki
  ani telemetrii.
- **`http://` tylko w sieci domowej:** adresy prywatne, `.local`, `.lan`, `.home.arpa` oraz Tailscale (100.64–100.127, `*.ts.net`). Każdy inny adres
  wymaga `https://`.
- **Strona konfiguracji:**
  - istnieje tylko wtedy, gdy ekran konfiguracji jest otwarty;
  - odpowiada tylko pod adresem z losowym 6-cyfrowym kodem;
  - przyjmuje formularz do 512 KB.

  Działa po zwykłym HTTP w sieci lokalnej, więc ktoś podsłuchujący tę sieć mógłby zobaczyć wysyłany
  token. Konfiguruj telewizor w zaufanej sieci domowej.
- **Co telewizor może zmieniać w HA:**
  - sceny, przełączniki i światła;
  - temperaturę termostatu, ograniczoną przez `heating.setpointMax`;
  - zamek, ładowanie i zdalny start klimatyzacji samochodu (FordPass);
  - obracanie kamer ONVIF.

  Odczyt przez WebSocket jest ograniczony do krótkiej listy komend.

## Zalecenia

- **Osobny token:** utwórz dla telewizora osobny token, najlepiej dla osobnego użytkownika. Unieważnisz go
  bez ruszania innych urządzeń.
- **Administrator czy nie:** konto administratora daje Kassandrze wykrywanie obszarów i pięter, ale też
  pełną władzę nad HA (zobacz [konfiguracja](konfiguracja.md#token)). Jeśli wolisz zwykłego
  użytkownika, wpisz pokoje w pliku domu.
- **Własny build z tokenem:** nie publikuj APK zbudowanego z wpisanym tokenem (`--dart-define-from-file=.env`).
  Token da się z niego wyciągnąć.
