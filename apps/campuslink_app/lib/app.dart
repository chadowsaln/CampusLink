import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth/auth_controller.dart';
import 'auth/auth_state.dart';
import 'routing/app_router.dart';

class CampusApp extends ConsumerWidget {
  const CampusApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final locale = _resolveLocale(authState);

    return MaterialApp.router(
      title: 'CampusLink',
      debugShowCheckedModeBanner: false,
      theme: CampusTheme.light(),
      darkTheme: CampusTheme.dark(),
      themeMode: ThemeMode.system,
      locale: locale,
      supportedLocales: const <Locale>[
        Locale('ar'),
        Locale('en'),
      ],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: ref.watch(appRouterProvider),
    );
  }

  Locale _resolveLocale(AuthState state) {
    final preferred = state.profile?['preferred_locale']?.toString();
    if (preferred == 'en') {
      return const Locale('en');
    }
    if (preferred == 'ar') {
      return const Locale('ar');
    }
    return const Locale('ar');
  }
}
