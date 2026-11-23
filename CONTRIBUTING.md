# Contributing

Bug reports, ideas and pull requests are welcome.

## Issues

Please include:
- the Kassandra version,
- the Home Assistant version,
- the TV or box model,
- what happened and what you expected.

For discovery problems, the ids and attributes of the entities involved help a lot (Developer tools →
States).

**Do not paste tokens, your HA address, VINs or camera pictures.**

## Pull requests

1. **Checks:** run `flutter analyze` and `flutter test`; both must pass. CI runs the same.
2. **No household data in code.** Entity ids, room names and addresses belong in the household file or in
   discovery rules. Use the fictional house for tests and examples (`test/support/test_home.json`,
   `lib/demo/`).
3. **Discovery changes come with a test** in `test/shared/config/`, using fictional entities that show the
   case.
4. **New interface texts:** write them in Polish inside `tr('…')`, and add the English translation to
   `lib/shared/i18n/en.dart`. The test lists missing ones.
5. **Everything must work with the remote.** Every selectable item must be reachable with the arrows and
   have a visible focus. Check on a real TV or an Android TV emulator.
6. **Screen changes:** refresh the screenshots (`flutter test tool/screenshots_test.dart`, plus
   `--dart-define=KASSANDRA_LANG=pl` for the Polish set).

See [docs/architecture.md](docs/architecture.md) for the code layout and
[docs/building.md](docs/building.md) for builds.

## Files that never go into the repository

| File | Contains |
|---|---|
| `.env` | HA address and token |
| `assets/config/home.json` | your home |
| `android/key.properties`, `*.jks` | the signing key |

All of these are in `.gitignore`. Check `git status` before committing.

## License

By contributing, you agree that your changes are released under the [MIT](LICENSE) license.
