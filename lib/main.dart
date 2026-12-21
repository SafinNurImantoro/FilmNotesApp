import 'package:material_ui/material_ui.dart';
import 'package:scenema/core/theme/app_theme.dart';
import 'package:scenema/l10n/app_localizations.dart';

void main() {
  runApp(const ScenemaApp());
}

class ScenemaApp extends StatelessWidget {
  const ScenemaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Scenema',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: const [Locale('en'), Locale('id')],
      localeResolutionCallback: (locale, supportedLocales) {
        if (locale?.languageCode == 'id') {
          return const Locale('id');
        }
        return const Locale('en');
      },
      home: const _BootstrapHome(),
    );
  }
}

class _BootstrapHome extends StatelessWidget {
  const _BootstrapHome();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Text(
          'SCENEMA.',
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}
