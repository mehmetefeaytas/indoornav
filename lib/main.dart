/// INDOORNAV — Metropol İstanbul offline indoor navigasyon.
/// Tüm veriler cihaz üzerindedir; çalışma zamanında ağ isteği yapılmaz.
library;

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'features/shell/app_shell.dart';
import 'shared/theme/app_theme.dart';

void main() {
  runApp(const IndoornavApp());
}

class IndoornavApp extends StatefulWidget {
  const IndoornavApp({super.key});

  @override
  State<IndoornavApp> createState() => _IndoornavAppState();
}

class _IndoornavAppState extends State<IndoornavApp> {
  final AppState _state = AppState();

  @override
  void initState() {
    super.initState();
    _state.initialize();
    _state.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'INDOORNAV — Metropol İstanbul',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: IndoornavShell(state: _state),
    );
  }
}
