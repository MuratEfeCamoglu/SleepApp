import 'dart:async';
import 'dart:math' as math;

import 'package:sensors_plus/sensors_plus.dart';
import 'package:uyku/core/providers/core_providers.dart';
import 'package:uyku/features/sleep_log/domain/movement_stages.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';
import 'package:uyku/features/track_sleep/domain/movement_repository.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// İvme büyüklüğü akışı (m/s²). Testte sahte akışla değiştirilir.
abstract interface class MovementSensor {
  /// Cihazda ivmeölçer kullanılabilir mi (web'de ve no-op'ta false).
  bool get isAvailable;

  Stream<double> magnitudes();
}

/// Sensörsüz ortam (web, test varsayılanı): akış boştur.
class NoopMovementSensor implements MovementSensor {
  const NoopMovementSensor();

  @override
  bool get isAvailable => false;

  @override
  Stream<double> magnitudes() => const Stream.empty();
}

/// `sensors_plus` ivmeölçeri, ~10 Hz. Yerçekimi dahil ham ivme kullanılır
/// (her cihazda vardır); büyüklüğün örnekten örneğe farkı yerçekimini eler.
class SensorsPlusMovementSensor implements MovementSensor {
  const SensorsPlusMovementSensor();

  static const samplingPeriod = Duration(milliseconds: 100);

  @override
  bool get isAvailable => true;

  @override
  Stream<double> magnitudes() => accelerometerEventStream(
    samplingPeriod: samplingPeriod,
  ).map((e) => math.sqrt(e.x * e.x + e.y * e.y + e.z * e.z));
}

/// Ekranı açık tutma. Android ekran kapanınca sensör akışını keser.
abstract interface class ScreenWake {
  Future<void> enable();

  Future<void> disable();
}

class NoopScreenWake implements ScreenWake {
  const NoopScreenWake();

  @override
  Future<void> enable() async {}

  @override
  Future<void> disable() async {}
}

class WakelockScreenWake implements ScreenWake {
  const WakelockScreenWake();

  @override
  Future<void> enable() async {
    try {
      await WakelockPlus.enable();
    } on Object {
      // Desteklenmeyen platform: kayıt yine sürer.
    }
  }

  @override
  Future<void> disable() async {
    try {
      await WakelockPlus.disable();
    } on Object {
      // Yok sayılır.
    }
  }
}

/// Örnekleri dakikalık hareket sayısına çevirir. Saf; saat dışarıdan gelir.
class MovementCounter {
  MovementCounter(DateTime start, {List<int>? initial})
    : start = truncateToMinute(start),
      _counts = [...?initial];

  /// Büyüklük farkı bunu aşan örnek hareket sayılır (~0,02 g).
  static const deltaThreshold = 0.2;

  /// İki örnek arası bundan uzunsa (arka plan) fark alınmaz.
  static const maxGap = Duration(seconds: 2);

  final DateTime start;
  final List<int> _counts;
  double? _last;
  DateTime? _lastTime;

  static DateTime truncateToMinute(DateTime t) =>
      DateTime(t.year, t.month, t.day, t.hour, t.minute);

  int minuteOf(DateTime time) => time.difference(start).inMinutes;

  void add(DateTime time, double magnitude) {
    final index = minuteOf(time);
    if (index < 0) return;
    while (_counts.length <= index) {
      _counts.add(MovementStageRules.unknown);
    }
    if (_counts[index] < 0) _counts[index] = 0;
    final last = _last;
    final lastTime = _lastTime;
    _last = magnitude;
    _lastTime = time;
    if (last == null ||
        lastTime == null ||
        time.difference(lastTime) > maxGap) {
      return;
    }
    if ((magnitude - last).abs() > deltaThreshold) _counts[index]++;
  }

  /// [until]'e kadar tamamlanan dakikalar; örneği olmayanlar `-1`.
  List<int> snapshot(DateTime until) {
    final length = math.max(_counts.length, minuteOf(until));
    return [
      ..._counts,
      for (var i = _counts.length; i < length; i++) MovementStageRules.unknown,
    ];
  }
}

/// Uyku modu boyunca hareketi kaydeder: ekranı açık tutar, sensörü dinler
/// ve her yeni dakikada diske yazar (uygulama kapansa da veri kalır).
/// [stop] aboneliği iptal eder ve ekran kilidini kesin bırakır.
class MovementRecorder {
  MovementRecorder({
    required this.sensor,
    required this.wake,
    required this.repository,
    required this.clock,
  });

  final MovementSensor sensor;
  final ScreenWake wake;
  final MovementRepository repository;
  final Clock clock;

  StreamSubscription<double>? _sub;
  MovementCounter? _counter;
  String? _key;
  int _flushedMinute = -1;
  bool _starting = false;
  int _generation = 0;
  Future<void> _writing = Future.value();

  bool get isRecording => _sub != null;

  /// Başlangıcın gecesi (eski sürümler süren oturumu bu anahtarda tutardı).
  static String keyFor(DateTime trackingStart) =>
      nightKey(nightOf(trackingStart));

  /// Süren oturumun saklandığı anahtar.
  static const String sessionKey = MovementRepository.liveKey;

  Future<void> start(DateTime trackingStart) async {
    if (_sub != null || _starting || !sensor.isAvailable) return;
    _starting = true;
    final generation = _generation;
    try {
      const key = sessionKey;
      final begin = MovementCounter.truncateToMinute(trackingStart);
      await repository.prune(clock.now());
      // Uygulama yeniden açıldıysa aynı oturumun verisine devam edilir.
      final stored = await repository.load(key);
      // Beklerken stop() çağrıldıysa hiç başlamaz.
      if (generation != _generation) return;
      _key = key;
      _counter = MovementCounter(
        begin,
        initial: stored != null && stored.start == begin ? stored.counts : null,
      );
      _sub = sensor.magnitudes().listen(_onSample, onError: (Object _) {});
      await wake.enable();
      // enable() beklenirken durdurulduysa kilit açık kalmasın.
      if (generation != _generation) await wake.disable();
    } finally {
      _starting = false;
    }
  }

  void _onSample(double magnitude) {
    final counter = _counter;
    if (counter == null) return;
    final now = clock.now();
    counter.add(now, magnitude);
    final minute = counter.minuteOf(now);
    if (minute > _flushedMinute) {
      _flushedMinute = minute;
      unawaited(flush());
    }
  }

  /// O ana kadarki veriyi yazar.
  Future<void> flush() {
    final counter = _counter;
    final key = _key;
    if (counter == null || key == null) return _writing;
    final data = MovementNight(
      start: counter.start,
      counts: counter.snapshot(clock.now()),
    );
    return _writing = _writing.then((_) => repository.save(key, data));
  }

  /// Kaydı bitirir; o ana kadarki veriyi döner (kayıt yoksa null).
  Future<MovementNight?> stop() async {
    _generation++;
    if (_sub == null) return null;
    // Kilit, abonelik iptalini beklemeden bırakılır: iptal hata verse ya da
    // tamamlanmasa da ekran açık kalmaz.
    final releasing = wake.disable();
    final cancelling = _sub?.cancel();
    _sub = null;
    try {
      await cancelling;
    } on Object {
      // Abonelik zaten bırakıldı; hata yok sayılır.
    }
    await releasing;
    await flush();
    final counter = _counter;
    _counter = null;
    _flushedMinute = -1;
    return counter == null
        ? null
        : MovementNight(
            start: counter.start,
            counts: counter.snapshot(clock.now()),
          );
  }
}
