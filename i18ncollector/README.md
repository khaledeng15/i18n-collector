# i18n-collector (Flutter)

Collect and serve translations with **zero boilerplate keys at callsite**.
Write plain strings in dev → keys are auto-generated and saved to JSON.
Ship read-only JSON from **assets** in production.

- ✅ Auto key generation: `"Welcome home"` → `welcome_home`
- ✅ Dev mode (files): read/write JSON via `path_provider`
- ✅ Prod mode (assets): read-only JSON from `assets/i18n/`
- ✅ Multi-locale with fallback: `current → base → raw`
- ✅ Notifies listeners on `setLocale()` (rebuild with `AnimatedBuilder`/Provider)

---

## Quick start

```bash
flutter create i18n_collector_demo
# replace the generated files with repo files
flutter run
```

### pubspec

```yaml
dependencies:
  flutter:
    sdk: flutter
  path_provider: ^2.1.4

flutter:
  assets:
    - assets/i18n/
```

### Initialize

```dart
await t18n.init(
  baseLocale: 'en',
  locales: {'en','ar'},
  source: I18nSource.auto,     // dev: try files then assets
  assetsPrefix: 'assets/i18n', // prod JSON location
);
```

### Use

```dart
Text(t18n('Welcome home')); // creates "welcome_home" in files mode
t18n.setLocale('ar');       // switches language & notifies listeners
```

### Modes

- **I18nSource.files** – dev: JSON in app documents dir (read/write)
- **I18nSource.assets** – prod: JSON bundled in `assets/i18n/` (read-only)
- **I18nSource.auto** – try files, otherwise fallback to assets

### JSON format

```json
{
  "welcome_home": "Welcome home",
  "switch_language": "Switch language"
}
```

### Where are files stored (files/auto)?

Uses `path_provider` → app documents directory per platform.
Use `await t18n.exportFile('en')` to get the full path.

---

## 📄 Where is `i18n_en.json` saved? How do I find it?

This project uses two sources for translations:

- **Development (files mode / auto mode):** JSON files are **saved to the app’s documents directory** (writable).
  The English base file is named **`i18n_en.json`**.
- **Production (assets mode):** JSON files are **bundled under `assets/i18n/`** (read-only).
  The English asset file is **`assets/i18n/i18n_en.json`**.

### Finding the file in Development

Programmatically print the full path at runtime:

```dart
// Print the path to i18n_en.json (files/auto modes)
final file = await t18n.exportFile('en');
debugPrint('i18n_en.json path: ${file.path}');
```

Typical locations by platform (the exact path is determined by `path_provider`):

- **Android**: `/data/user/0/<package>/app_flutter/i18n_en.json`
- **iOS**: `<App Sandbox>/Documents/i18n_en.json`
- **macOS**: `~/Library/Containers/<bundle-id>/Data/Documents/i18n_en.json`
- **Windows**: `C:\\Users\\<User>\\AppData\\Roaming\\<bundle-id>\\i18n_en.json`
- **Linux**: `~/.local/share/<bundle-id>/i18n_en.json`

> Tip: Always rely on `t18n.exportFile('en')` or `getApplicationDocumentsDirectory()` rather than hardcoding paths.

### Using the file in Production (assets)

1. Place your JSON files in the repo:

   ```
   assets/i18n/i18n_en.json
   assets/i18n/i18n_ar.json
   ```

2. Reference the directory in `pubspec.yaml`:

   ```yaml
   flutter:
     assets:
       - assets/i18n/
   ```

3. Initialize the collector to read from assets:

   ```dart
   await t18n.init(
     baseLocale: 'en',
     locales: {'en','ar'},
     source: I18nSource.assets,     // read-only from assets in production
     assetsPrefix: 'assets/i18n',   // default
   );
   ```

### Verifying it works

- In **files/auto** modes, calling `Text(t18n('Welcome home'))` will auto-generate a key and write it to **`i18n_en.json`** in your app documents folder.
- In **assets** mode, the same call reads from **`assets/i18n/i18n_en.json`** (no writes). If a key isn’t found, it falls back to the base text.

---

## Why not ARB / gen_l10n?

You _can_ still export these JSONs to ARB later, but this approach:

- lets you prototype fast without touching ARB,
- keeps translators happy (simple JSON),
- and switches to assets-only in production.

## License

MIT
