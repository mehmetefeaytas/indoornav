/// Sesli yönlendirme: adım metinlerini cihazın kendi TTS motoruyla (iOS
/// AVSpeechSynthesizer / Android TextToSpeech) Türkçe okur.
///
/// Tamamen çevrimdışıdır: ağ isteği yoktur, metin cihazdaki ses motoruna
/// verilir. Cihazda Türkçe ses paketi yoksa motor İngilizce telaffuz edebilir;
/// bu durumda uygulama sessizce devam eder (çökmez).
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../models/route_models.dart';

/// Bir talimatı sesli okunacak Türkçe cümleye çevirir (saf fonksiyon —
/// birim testine uygun, TTS gerektirmez).
///
/// Metinlerdeki "m", "sn", "dk" kısaltmaları sese uygun açık karşılıklarına
/// çevrilir; aksi hâlde motor "m" harfini okur.
String spokenInstruction(
  RouteInstruction ins, {
  int? index,
  int? stepCount,
  bool includeStepNumber = false,
}) {
  final text = _expandUnits(ins.text);
  final buffer = StringBuffer();
  if (includeStepNumber && index != null && stepCount != null && stepCount > 1) {
    buffer.write('${index + 1}. adım. ');
  }
  buffer.write(text);
  if (ins.distanceM > 0) {
    buffer.write('. Yaklaşık ${ins.distanceM.round()} metre');
  }
  return _ensureSentence(buffer.toString());
}

/// "Sonraki adım" duyurusu (adım kartındaki bilgiyle aynı içerik).
String spokenStepAnnouncement(
  RouteInstruction ins, {
  int? index,
  int? stepCount,
}) =>
    spokenInstruction(ins, index: index, stepCount: stepCount, includeStepNumber: true);

/// Varış duyurusu.
String spokenArrival({String? destination, double? totalDistanceM}) {
  final target = (destination == null || destination.isEmpty) ? 'hedefinize' : '$destination konumuna';
  final distance = totalDistanceM == null || totalDistanceM <= 0
      ? ''
      : ' Toplam ${totalDistanceM.round()} metre yürüdünüz.';
  return 'Hedefe ulaştınız. $target hoş geldiniz.$distance';
}

/// Rota başlangıç duyurusu.
String spokenRouteStart({String? destination, double? totalDistanceM}) {
  final target = (destination == null || destination.isEmpty) ? 'hedefinize' : '$destination konumuna';
  final distance = totalDistanceM == null || totalDistanceM <= 0
      ? ''
      : ' Toplam ${totalDistanceM.round()} metre.';
  return 'Navigasyon başladı. $target gidiyorsunuz.$distance';
}

String _expandUnits(String raw) {
  // "343,8 m" → "344 metre": ondalık virgülü TTS'in Türkçe okuması değişken
  // olduğu için tam sayıya yuvarlanır.
  String num(Match m) {
    final v = double.tryParse((m[1] ?? '').replaceAll(',', '.'));
    return v == null ? (m[1] ?? '') : v.round().toString();
  }

  var s = raw;
  s = s.replaceAllMapped(
      RegExp(r'(\d+(?:[.,]\d+)?)\s*km\b', unicode: true), (m) => '${num(m)} kilometre');
  s = s.replaceAllMapped(
      RegExp(r'(\d+(?:[.,]\d+)?)\s*m\b(?!\p{L})', unicode: true), (m) => '${num(m)} metre');
  s = s.replaceAllMapped(
      RegExp(r'(\d+(?:[.,]\d+)?)\s*sn\b', unicode: true), (m) => '${num(m)} saniye');
  s = s.replaceAllMapped(
      RegExp(r'(\d+(?:[.,]\d+)?)\s*dk\b', unicode: true), (m) => '${num(m)} dakika');
  return s;
}

String _ensureSentence(String s) {
  final t = s.trim();
  if (t.isEmpty) return t;
  final endsWithPunct = t.endsWith('.') || t.endsWith('!') || t.endsWith('?');
  return endsWithPunct ? t : '$t.';
}

/// Cihaz TTS motorunun ince sarmalayıcısı.
class VoiceGuide {
  VoiceGuide({FlutterTts? tts}) : _injected = tts;

  /// Motor tembel oluşturulur: kullanıcı sesi kapattıysa veya test ortamında
  /// hiç platform kanalı yoksa cihaz motoru hiç açılmaz.
  final FlutterTts? _injected;
  FlutterTts? _tts;

  bool _initialized = false;
  bool _available = true;

  FlutterTts get _engine => _tts ??= _injected ?? FlutterTts();

  /// Sesli yönlendirme kullanıcı tarafından kapatılabilir.
  bool enabled = true;

  /// Test/durum göstergesi: motor hazır mı?
  bool get available => _available && _initialized;

  Future<void> initialize() async {
    if (_initialized || !enabled) return;
    final tts = _engine;
    try {
      await tts.setLanguage('tr-TR');
      await tts.setSpeechRate(0.5);
      await tts.setVolume(1.0);
      await tts.setPitch(1.0);
      // iOS: sessize alma anahtarında da duyulsun (playback), ama kullanıcının
      // müziği tamamen kesilmesin (mixWithOthers).
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await tts.setIosAudioCategory(
          IosTextToSpeechAudioCategory.playback,
          [IosTextToSpeechAudioCategoryOptions.mixWithOthers],
          IosTextToSpeechAudioMode.voicePrompt,
        );
      }
      _initialized = true;
    } catch (e) {
      // Motor yoksa (test ortamı, ses paketi eksik) sessizce devre dışı kalır.
      _available = false;
      if (kDebugMode) debugPrint('VoiceGuide başlatılamadı: $e');
    }
  }

  /// Verilen metni okur; önceki cümleyi keser (adım geçişinde üst üste
  /// binmesin).
  Future<void> speak(String text) async {
    if (!enabled || text.trim().isEmpty) return;
    if (!_initialized) await initialize();
    if (!_available) return;
    try {
      await _engine.stop();
      await _engine.speak(text);
    } catch (e) {
      _available = false;
      if (kDebugMode) debugPrint('VoiceGuide.speak hata: $e');
    }
  }

  Future<void> speakStep(RouteInstruction ins, {int? index, int? stepCount}) =>
      speak(spokenStepAnnouncement(ins, index: index, stepCount: stepCount));

  Future<void> stop() async {
    if (!_initialized) return;
    try {
      await _tts?.stop();
    } catch (_) {
      // yoksay
    }
  }

  void dispose() {
    stop();
  }
}
