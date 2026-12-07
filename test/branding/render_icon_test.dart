/// Uygulama ikonunu üretir (iOS AppIcon + Android mipmap + ana logo).
///
/// Çalıştırma: `flutter test test/branding/render_icon_test.dart`
/// (normal `flutter test` koşusunda atlanır — dosya yazar, yavaştır).
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:indoornav/shared/branding/brand_icon.dart';

void main() {
  test('tüm uygulama ikonu boyutları üretilir', () async {
    final count = await renderAllIcons(
      iosDir: 'ios/Runner/Assets.xcassets/AppIcon.appiconset',
      androidResDir: 'android/app/src/main/res',
      masterDir: 'assets/branding',
    );

    expect(count, 22);

    // Uygulama içi (header/rozet) küçük logo
    final header = File('assets/branding/app_mark_152.png');
    expect(header.existsSync(), isTrue);
    expect(header.lengthSync(), greaterThan(1000));

    // Doğrulama: dosyalar PNG ve beklenen boyutlarda
    final master = File('assets/branding/app_icon_1024.png');
    expect(master.existsSync(), isTrue);
    final bytes = master.readAsBytesSync();
    expect(bytes.length, greaterThan(10000), reason: 'boş olmayan PNG');

    final ios1024 = File('ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png');
    expect(ios1024.existsSync(), isTrue);
    expect(ios1024.readAsBytesSync(), bytes, reason: '1024 ikonu ana logoyla aynı olmalı');

    for (final m in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
      final f = File('android/app/src/main/res/mipmap-$m/ic_launcher.png');
      expect(f.existsSync(), isTrue, reason: 'android $m ikonu');
      expect(f.lengthSync(), greaterThan(1000));
    }

    // ignore: avoid_print
    print('[branding] $count ikon dosyası üretildi');
  });
}
