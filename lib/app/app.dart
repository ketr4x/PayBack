import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/app_providers.dart';
import 'router.dart';
import 'theme.dart';

class PayBackApp extends ConsumerStatefulWidget {
  const PayBackApp({super.key});

  @override
  ConsumerState<PayBackApp> createState() => _PayBackAppState();
}

class _PayBackAppState extends ConsumerState<PayBackApp> {
  late final GoRouter _router;
  final _light = PayBackTheme.light();
  final _dark = PayBackTheme.dark();

  @override
  void initState() {
    super.initState();
    _router = createAppRouter();
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(settingsProvider.select((s) => s.themeMode));

    return MaterialApp.router(
      title: 'PayBack',
      debugShowCheckedModeBanner: false,
      theme: _light,
      darkTheme: _dark,
      themeMode: mode,
      themeAnimationDuration: Duration.zero,
      routerConfig: _router,
    );
  }
}
