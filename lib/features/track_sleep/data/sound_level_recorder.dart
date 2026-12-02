import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:record/record.dart';
import 'package:uyku/core/providers/core_providers.dart';
import 'package:uyku/features/track_sleep/domain/sound_events.dart';
import 'package:uyku/features/track_sleep/domain/sound_repository.dart';

/// Mikrofon ses seviyesi akışı (dBFS). Ses **kaydedilmez**: kaynak yalnız
/// seviye sayıları verir. Testte sahte kaynakla değiştirilir.
abstract interface class SoundLevelSource {
  /// Cihazda mikrofon kullanılabilir mi (web'de ve no-op'ta false).
  bool get isAvailable;

  /// Mikrofon izni var mı; [request] true ise yoksa sistemden ister.
  Future<bool> hasPermission({bool request = false});

  /// Kısa pencerelerin RMS seviyesi (dBFS, ≤ 0). Abonelik iptal edilince
  /// mikrofon kapanır.
  Stream<double> levels();
}

/// Mikrofonsuz ortam (web, test varsayılanı).
class NoopSoundLevelSource implements SoundLevelSource {
  const NoopSoundLevelSource();

  @override
  bool get isAvailable => false;

  @override
  Future<bool> hasPermission({bool request = false}) async => false;

  @override
  Stream<double> levels() => const Stream.empty();
}

/// `record` paketiyle mikrofon. Yalnız **akış** modu (`startStream`)
/// kullanılır: dosya yolu isteyen kayıt metodu hiç çağrılmaz, diske ses
/// yazılmaz. Gelen PCM parçaları bellekte RMS'e çevrilir ve atılır.
class RecordSoundLevelSource implements SoundLevelSource {
  const RecordSoundLevelSource();

  /// 16 kHz mono 16 bit PCM; otomatik kazanç kapalı (seviyeyi ezmesin).
  static const config = RecordConfig(
    encoder: AudioEncoder.pcm16bits,
    sampleRate: 16000,
    numChannels: 1,
  );

  @override
  bool get isAvailable => true;

  @override
  Future<bool> hasPermission({bool request = false}) async {
    final recorder = AudioRecorder();
    try {
      return await recorder.hasPermission(request: request);
    } on Object {
      return false;
    } finally {
      try {
        await recorder.dispose();
      } on Object {
        // Yok sayılır.
      }
    }
  }

  @override
  Stream<double> levels() {
    final session = _MicSession();
    return session.controller.stream;
  }
}

/// Tek bir dinleme: abone olunca mikrofon açılır, iptal edilince kapanır.
/// PCM parçaları yalnız [pcm16Dbfs] için okunur ve atılır.
class _MicSession {
  _MicSession() {
    controller = StreamController<double>(
      onListen: () => unawaited(_open()),
      onCancel: _close,
    );
  }

  late final StreamController<double> controller;
  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _bytes;

  Future<void> _open() async {
    final r = _recorder = AudioRecorder();
    try {
      final stream = await r.startStream(RecordSoundLevelSource.config);
      // Başlarken iptal edildiyse dinlenmez; _close kaydediciyi kapattı.
      if (!identical(_recorder, r)) return;
      _bytes = stream.listen(
        (chunk) => controller.add(pcm16Dbfs(chunk)),
        onError: controller.addError,
      );
    } on Object catch (e) {
      if (!controller.isClosed) controller.addError(e);
    }
  }

  Future<void> _close() async {
    final r = _recorder;
    _recorder = null;
    try {
      await _bytes?.cancel();
    } on Object {
      // Abonelik zaten bırakıldı.
    }
    _bytes = null;
    if (r == null) return;
    try {
      await r.stop();
    } on Object {
      // Yok sayılır.
    }
    try {
      await r.dispose();
    } on Object {
      // Yok sayılır.
    }
  }
}

/// Uyku modu boyunca ses seviyesini dakikalık özetler ve her yeni dakikada
/// diske yazar (yalnız sayılar). [isAllowed] ayar ve premium kontrolüdür;
/// izin yoksa başlamaz. [stop] aboneliği kesin kapatır.
class SoundLevelRecorder {
  SoundLevelRecorder({
    required this.source,
    required this.repository,
    required this.clock,
    required this.isAllowed,
  });

  final SoundLevelSource source;
  final SoundRepository repository;
  final Clock clock;
  final bool Function() isAllowed;

  /// Uyku modu ekranındaki "Ses seviyesi ölçülüyor" göstergesi için.
  final ValueNotifier<bool> recording = ValueNotifier(false);

  StreamSubscription<double>? _sub;
  SoundLevelCounter? _counter;
  int _flushedMinute = -1;
  bool _starting = false;
  int _generation = 0;
  Future<void> _writing = Future.value();

  bool get isRecording => _sub != null;

  /// Süren oturumun saklandığı anahtar.
  static const String sessionKey = SoundRepository.liveKey;

  static DateTime truncateToMinute(DateTime t) =>
      DateTime(t.year, t.month, t.day, t.hour, t.minute);

  /// Başlarsa true. Ayar kapalı, premium değil, mikrofon yok ya da izin
  /// yoksa başlamaz (izin burada istenmez; Ayarlar'da istenir).
  Future<bool> start(DateTime trackingStart) async {
    if (_sub != null || _starting) return false;
    if (!source.isAvailable || !isAllowed()) return false;
    _starting = true;
    final generation = _generation;
    try {
      if (!await source.hasPermission()) return false;
      await repository.prune(clock.now());
      final begin = truncateToMinute(trackingStart);
      // Uygulama yeniden açıldıysa aynı oturumun verisine devam edilir.
      final stored = await repository.load(sessionKey);
      // Beklerken stop() çağrıldıysa hiç başlamaz.
      if (generation != _generation) return false;
      final resume = stored != null && stored.start == begin;
      _counter = SoundLevelCounter(
        begin,
        means: resume ? stored.means : null,
        peaks: resume ? stored.peaks : null,
      );
      _sub = source.levels().listen(_onLevel, onError: (Object _) {});
      recording.value = true;
      return true;
    } finally {
      _starting = false;
    }
  }

  void _onLevel(double db) {
    final counter = _counter;
    if (counter == null) return;
    final now = clock.now();
    counter.add(now, db);
    final minute = counter.minuteOf(now);
    if (minute > _flushedMinute) {
      _flushedMinute = minute;
      unawaited(flush());
    }
  }

  SoundNight? _snapshot() {
    final counter = _counter;
    if (counter == null) return null;
    final (means, peaks) = counter.snapshot(clock.now());
    return SoundNight(start: counter.start, means: means, peaks: peaks);
  }

  /// O ana kadarki veriyi yazar.
  Future<void> flush() {
    final data = _snapshot();
    if (data == null) return _writing;
    return _writing = _writing.then((_) => repository.save(sessionKey, data));
  }

  /// Ölçümü bitirir; o ana kadarki veriyi döner (ölçüm yoksa null).
  Future<SoundNight?> stop() async {
    _generation++;
    if (_sub == null) return null;
    // Önce kaynak bırakılır (mikrofon kapanır); iptal hata verse de
    // abonelik bırakılmış sayılır.
    final cancelling = _sub?.cancel();
    _sub = null;
    recording.value = false;
    try {
      await cancelling;
    } on Object {
      // Yok sayılır.
    }
    await flush();
    final data = _snapshot();
    _counter = null;
    _flushedMinute = -1;
    return data;
  }
}
