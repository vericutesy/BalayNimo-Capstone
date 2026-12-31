import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/l10n/app_strings.dart';
import 'package:balaynimo/core/router/app_router.dart';
import 'package:balaynimo/core/theme/app_theme.dart';
import 'package:balaynimo/core/widgets/glass.dart';

class BalayNimoApp extends ConsumerWidget {
  const BalayNimoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: AppStrings.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.light,
      builder: (context, child) => GlassBackground(child: child!),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
