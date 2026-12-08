/// Regresyon: veri yüklenmeden önce (floors boş) harita ekranı çizilirse
/// uygulama çökmemeli. Bu hata sürüm 1.2.1'de açılışta sonsuz yükleme
/// ekranına yol açtı: IndexedStack haritayı hemen kuruyor, `floors.first`
/// boş listede `Bad state: No element` fırlatıyordu.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:indoornav/app_state.dart';
import 'package:indoornav/core/models/models.dart';
import 'package:indoornav/features/home/home_screen.dart';
import 'package:indoornav/features/map/map_screen.dart';
import 'package:indoornav/features/shell/app_shell.dart';

List<Floor> _realFloors() {
  final raw = File('assets/data/metropol_istanbul/floors.json').readAsStringSync();
  return (jsonDecode(raw) as List)
      .map((e) => Floor.fromJson(e as Map<String, dynamic>))
      .toList();
}

void main() {
  testWidgets('harita: veri hazır değilken çökmeden yükleniyor gösterir',
      (tester) async {
    final state = AppState();
    expect(state.ready, isFalse);
    expect(state.floors, isEmpty);

    await tester.pumpWidget(MaterialApp(home: MapScreen(state: state)));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Kat Planı'), findsOneWidget);
  });

  testWidgets('kabuk: veri yüklenmeden açılırsa çökmez', (tester) async {
    final state = AppState();

    await tester.pumpWidget(MaterialApp(home: IndoornavShell(state: state)));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    // Ana ekran (Keşfet) hâlâ yükleme durumunda; harita çökmedi.
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('harita: katlar sonradan gelince ilk kat çizilir', (tester) async {
    final state = AppState();
    await tester.pumpWidget(MaterialApp(home: MapScreen(state: state)));
    await tester.pump();
    expect(tester.takeException(), isNull);

    // Gerçek uygulamada AppState.initialize bitince notifyListeners tetikler
    // ve widget yeni state ile yeniden kurulur.
    state.floors = _realFloors();
    state.currentFloorNo = state.floors.first.levelNo;
    await tester.pumpWidget(MaterialApp(home: MapScreen(state: state)));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
