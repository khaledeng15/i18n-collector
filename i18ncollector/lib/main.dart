import 'package:flutter/material.dart';
import 'i18n_collector.dart';

final t18n = I18nCollector.instance;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // DEV: use files or auto (files -> assets)
  // PROD: set source: I18nSource.assets
  await t18n.init(
    baseLocale: 'en',
    locales: {'en', 'ar'},
    source: I18nSource.auto, // auto = try files, else assets
    assetsPrefix: 'assets/i18n',
  );

  // Try Arabic to see it working (toggle via button too)
  t18n.setLocale('ar');

  runApp(const DemoApp());
}

class DemoApp extends StatelessWidget {
  const DemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Rebuild UI on locale change using AnimatedBuilder
    return AnimatedBuilder(
      animation: t18n,
      builder: (context, _) {
        return MaterialApp(
          home: Scaffold(
            appBar: AppBar(title: Text(t18n('welcome home'))),
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(t18n('login')),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: () {
                      t18n.setLocale(t18n.locale == 'en' ? 'ar' : 'en');
                    },
                    child: Text(t18n('switch language')),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
