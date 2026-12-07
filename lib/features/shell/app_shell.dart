/// Uygulama kabuğu: alt navigasyon (Keşfet · Harita · QR) + ortak durum.
library;

import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../home/home_screen.dart';
import '../map/map_screen.dart';
import '../qr_scanner/qr_scanner_screen.dart';

class IndoornavShell extends StatefulWidget {
  final AppState state;
  const IndoornavShell({super.key, required this.state});

  @override
  State<IndoornavShell> createState() => _IndoornavShellState();
}

class _IndoornavShellState extends State<IndoornavShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final pages = [
      HomeScreen(state: s),
      MapScreen(state: s, embedded: true),
      const SizedBox.shrink(), // QR ayrı sayfa olarak açılır
    ];
    return Scaffold(
      body: IndexedStack(
        index: _tab.clamp(0, pages.length - 1),
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab.clamp(0, 2),
        onDestinationSelected: (i) {
          if (i == 2) {
            _openQr();
            return;
          }
          setState(() => _tab = i);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore_rounded),
            label: 'Keşfet',
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map_rounded),
            label: 'Harita',
          ),
          NavigationDestination(
            icon: Icon(Icons.qr_code_scanner_rounded),
            label: 'QR',
          ),
        ],
      ),
    );
  }

  Future<void> _openQr() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => QrScannerScreen(state: widget.state)),
    );
  }
}
