import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/push/push_controller.dart';
import '../features/settings/theme_mode.dart';
import 'router.dart';
import 'theme.dart';

class VendorApp extends ConsumerWidget {
  const VendorApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(
      pushControllerProvider,
    ); // keeps device registration and notification taps alive for the whole session
    return MaterialApp.router(
      title: 'My Cycle Clinic Partner',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      darkTheme: buildDarkTheme(),
      themeMode: ref.watch(themeModeProvider),
      scaffoldMessengerKey: pushMessengerKey,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
