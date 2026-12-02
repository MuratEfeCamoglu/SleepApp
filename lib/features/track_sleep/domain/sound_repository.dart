import 'package:flutter/foundation.dart';
import 'package:uyku/features/track_sleep/domain/sound_events.dart';

/// Bir Uyku modu oturumunun dakikalık ses seviyeleri (dBFS). [means] ve
/// [peaks]'in i. öğesi [start]'tan sonraki i. takvim dakikasıdır; `null`
/// ölçülmedi. Ses kaydı değildir: yalnız iki sayı listesi.
@immutable
class SoundNight {
  const SoundNight({
    required this.start,
    required this.means,
    required this.peaks,
  });

  factory SoundNight.fromJson(Map<String, dynamic> json) {
    List<int?> list(Object? raw) => [
      for (final v in raw as List<dynamic>? ?? const []) (v as num?)?.toInt(),
    ];
    return SoundNight(
      start: DateTime.parse(json['start'] as String),
      means: list(json['mean']),
      peaks: list(json['peak']),
    );
  }

  /// Dakikaya yuvarlanmış başlangıç.
  final DateTime start;
  final List<int?> means;
  final List<int?> peaks;

  int get length => peaks.length;

  /// Ölçülmüş dakika var mı.
  bool get hasData => peaks.any((p) => p != null);

  SoundMinute? minute(int i) {
    final mean = i < means.length ? means[i] : null;
    final peak = i < peaks.length ? peaks[i] : null;
    return mean == null || peak == null
        ? null
        : SoundMinute(mean: mean, peak: peak);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'start': start.toIso8601String(),
    'mean': means,
    'peak': peaks,
  };

  @override
  bool operator ==(Object other) =>
      other is SoundNight &&
      other.start == start &&
      listEquals(other.means, means) &&
      listEquals(other.peaks, peaks);

  @override
  int get hashCode =>
      Object.hash(start, Object.hashAll(means), Object.hashAll(peaks));
}

/// Gece başına ses seviyesi verisi (`sound.<gece>`); `SleepEntry`
/// JSON'undan ayrı tutulur (ISKELET V8).
abstract interface class SoundRepository {
  Future<SoundNight?> load(String nightKey);

  Future<void> save(String nightKey, SoundNight night);

  Future<void> delete(String nightKey);

  Future<void> clear();

  /// [today]'den [keepNights] geceden eski kayıtları siler; süren oturum
  /// ([liveKey]) silinmez.
  Future<void> prune(DateTime today);

  static const keepNights = 90;

  /// Süren Uyku modu oturumunun anahtarı; oturum bitince gece kimliğine
  /// taşınır.
  static const liveKey = 'live';
}
