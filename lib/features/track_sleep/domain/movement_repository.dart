import 'package:flutter/foundation.dart';

/// Bir Uyku modu oturumunun dakikalık hareket sayıları. [counts]'un i.
/// öğesi [start]'tan sonraki i. takvim dakikasıdır; `-1` bilinmiyor.
@immutable
class MovementNight {
  const MovementNight({required this.start, required this.counts});

  factory MovementNight.fromJson(Map<String, dynamic> json) => MovementNight(
    start: DateTime.parse(json['start'] as String),
    counts: [
      for (final c in json['counts'] as List<dynamic>? ?? const [])
        (c as num).toInt(),
    ],
  );

  /// Dakikaya yuvarlanmış başlangıç.
  final DateTime start;
  final List<int> counts;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'start': start.toIso8601String(),
    'counts': counts,
  };

  @override
  bool operator ==(Object other) =>
      other is MovementNight &&
      other.start == start &&
      listEquals(other.counts, counts);

  @override
  int get hashCode => Object.hash(start, Object.hashAll(counts));
}

/// Gece başına hareket verisi; `SleepEntry` JSON'undan ayrı tutulur
/// (ISKELET V8).
abstract interface class MovementRepository {
  Future<MovementNight?> load(String nightKey);

  Future<void> save(String nightKey, MovementNight night);

  Future<void> saveAll(Map<String, MovementNight> nights);

  Future<void> delete(String nightKey);

  Future<void> clear();

  /// [today]'den [keepNights] geceden eski kayıtları siler; süren oturum
  /// ([liveKey]) silinmez.
  Future<void> prune(DateTime today);

  static const keepNights = 90;

  /// Süren Uyku modu oturumunun anahtarı. Oturum bitince veri gece
  /// kimliğine taşınır; böylece aynı gece için yeni bir oturum başlatıp
  /// iptal etmek önceki oturumun verisini silmez.
  static const liveKey = 'live';
}
