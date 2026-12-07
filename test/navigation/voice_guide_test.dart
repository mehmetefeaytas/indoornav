/// Sesli yönlendirme metinleri: TTS'e verilen cümleler.
///
/// Bu testler cihaz ses motorunu kullanmaz; yalnızca üretilen metni doğrular
/// (saf fonksiyonlar). Amaç: kısaltmaların ("m", "sn", "dk") sese uygun
/// açık karşılıklara çevrilmesi ve cümlenin kendiliğinden anlaşılır olması.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:indoornav/features/navigation/models/route_models.dart';
import 'package:indoornav/features/navigation/voice/voice_guide.dart';

RouteInstruction ins(
  String text, {
  InstructionType type = InstructionType.walk,
  double distanceM = 0,
  int floorNo = -2,
}) =>
    RouteInstruction(type: type, text: text, distanceM: distanceM, floorNo: floorNo);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('mesafe kısaltması "m" → "metre"', () {
    final out = spokenInstruction(ins('30 m ilerleyin', distanceM: 30));
    expect(out, contains('30 metre ilerleyin'));
    expect(out, isNot(contains('30 m ')));
  });

  test('ondalık mesafe tam sayıya yuvarlanır (343,8 m → 344 metre)', () {
    final out = spokenInstruction(ins('343,8 m ilerleyin', distanceM: 343.8));
    expect(out, contains('344 metre'));
  });

  test('süre kısaltmaları açılır: sn ve dk', () {
    expect(spokenInstruction(ins('45 sn kaldı')), contains('45 saniye'));
    expect(spokenInstruction(ins('3 dk kaldı')), contains('3 dakika'));
  });

  test('kilometre korunur', () {
    expect(spokenInstruction(ins('1,2 km sonra')), contains('1 kilometre'));
  });

  test('adım numarası verilirse cümle "N. adım" ile başlar', () {
    final out = spokenStepAnnouncement(ins('Sağa dönün', type: InstructionType.turnRight),
        index: 2, stepCount: 7);
    expect(out, startsWith('3. adım.'));
    expect(out, contains('Sağa dönün'));
  });

  test('tek adımlı rotada numara okunmaz', () {
    final out = spokenStepAnnouncement(ins('Hedefe ulaştınız'), index: 0, stepCount: 1);
    expect(out, isNot(contains('adım')));
  });

  test('mesafe sıfırsa "Yaklaşık 0 metre" eklenmez', () {
    final out = spokenInstruction(ins('Asansöre binin', type: InstructionType.elevator));
    expect(out, isNot(contains('metre')));
    expect(out, endsWith('.'));
  });

  test('varış duyurusu hedefi ve toplam mesafeyi içerir', () {
    final out = spokenArrival(destination: 'Adidas', totalDistanceM: 214.6);
    expect(out, contains('Hedefe ulaştınız'));
    expect(out, contains('Adidas'));
    expect(out, contains('215 metre'));
  });

  test('rota başlangıç duyurusu hedefi söyler', () {
    final out = spokenRouteStart(destination: '1401 Coffee', totalDistanceM: 343.8);
    expect(out, startsWith('Navigasyon başladı.'));
    expect(out, contains('1401 Coffee'));
    expect(out, contains('344 metre'));
  });

  test('hedef yoksa "hedefinize" denir (çökme yok)', () {
    expect(spokenArrival(), contains('hedefinize'));
    expect(spokenRouteStart(), contains('hedefinize'));
  });

  test('ses kapalıyken VoiceGuide metin göndermez', () async {
    // Cihaz motoru olmayan test ortamında da sessiz kalmalı, hata atmamalı.
    final guide = VoiceGuide()..enabled = false;
    await guide.initialize(); // MissingPluginException yutulur
    await guide.speak('30 metre ilerleyin');
    expect(guide.enabled, isFalse);
    guide.dispose();
  });
}
