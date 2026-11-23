# Household file

Put your `home.json` here: it is bundled into the APK at build time and never committed
(`.gitignore`). Start from [`docs/home.example.json`](../../docs/home.example.json).

Without `home.json` Kassandra discovers everything from Home Assistant: areas and floors, thermostats,
room thermometers, scenes, lights, switches in areas, cameras, weather, water meter, FordPass and
eBUS (Vaillant). The file only needs the sections you want to change.
