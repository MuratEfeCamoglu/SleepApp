import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Gece sesleri (F14) eşikleri. Hepsi dBFS (0 = tam ölçek, sessizlik
/// negatif) ya da dakika cinsindendir. Ses **kaydedilmez**: yalnız
/// dakikalık ortalama ve tepe seviyesi işlenir. Sonuçlar tahminidir; tanı
/// değildir.
abstract final class SoundEventRules {
  /// Saklanan seviyelerin alt sınırı (sessizlik / ölçülemeyen).
  static const minDb = -160;

  /// Saklanan seviyelerin üst sınırı (tam ölçek).
  static const maxDb = 0;

  /// Gece taban gürültüsü, dakikalık ortalamaların bu yüzdeliğidir
  /// (0,5 = medyan). Medyan, gecenin çoğunun sessiz geçtiği varsayımıyla
  /// klima/fan gibi sürekli sesi taban sayar.
  static const floorPercentile = 0.5;

  /// Tepe seviyesi tabanı bu kadar dB aşan dakika "ses olayı"dır.
  static const eventDelta = 15;

  /// Tepe tabanı bu kadar dB aşan kısa olay "yüksek ses"tir.
  static const loudDelta = 25;

  /// "Yüksek ses" sayılabilecek en uzun olay (dk); daha uzunu `other`.
  static const loudMaxMinutes = 5;

  /// Horlama olabilir adayı: tepe tabanın [snoringMinDelta] ile
  /// [loudDelta] (hariç) dB üstünde.
  static const snoringMinDelta = 8;

  /// Aday dakikalar arasında en çok bu kadar aday olmayan dakika varsa
  /// aynı bölüme sayılır.
  static const snoringMaxGap = 2;

  /// Horlama olabilir bölümünün en kısa uzunluğu (dk).
  static const snoringMinMinutes = 10;

  /// Bölümde aday dakikaların en az oranı.
  static const snoringMinShare = 0.6;

  /// Düzenlilik: aday dakikaların tepe seviyelerinin standart sapması
  /// bundan küçük olmalı (dB).
  static const snoringMaxStdDev = 4.0;
}

enum SoundEventKind {
  /// Düzenli tekrar eden orta şiddetli ses; horlama **olabilir** (tahmini).
  possibleSnoring,

  /// Kısa ve çok yüksek ses.
  loud,

  /// Diğer ses olayları.
  other,
}

/// Bir ses olayı ya da horlama olabilir bölümü. [start] gece verisinin
/// başından itibaren dakika sırasıdır.
@immutable
class SoundEvent {
  const SoundEvent({
    required this.start,
    required this.minutes,
    required this.peak,
    required this.kind,
  });

  final int start;
  final int minutes;

  /// Olaydaki en yüksek tepe (dBFS).
  final int peak;
  final SoundEventKind kind;

  int get end => start + minutes;

  bool contains(int minute) => minute >= start && minute < end;

  @override
  bool operator ==(Object other) =>
      other is SoundEvent &&
      other.start == start &&
      other.minutes == minutes &&
      other.peak == peak &&
      other.kind == kind;

  @override
  int get hashCode => Object.hash(start, minutes, peak, kind);

  @override
  String toString() => 'SoundEvent($kind, $start+$minutes, $peak dBFS)';
}

/// Bir dakikanın ses seviyesi özeti (dBFS).
@immutable
class SoundMinute {
  const SoundMinute({required this.mean, required this.peak});

  final int mean;
  final int peak;

  @override
  bool operator ==(Object other) =>
      other is SoundMinute && other.mean == mean && other.peak == peak;

  @override
  int get hashCode => Object.hash(mean, peak);
}

/// Seviyeyi saklanan aralığa sığdırıp tamsayıya yuvarlar.
int clampDb(double db) {
  if (db.isNaN) return SoundEventRules.minDb;
  return db.round().clamp(SoundEventRules.minDb, SoundEventRules.maxDb);
}

/// 16 bit işaretli, little-endian PCM parçasının RMS seviyesi (dBFS).
/// Parça yalnız bu hesap için okunur; saklanmaz. Boş ya da sessiz parça
/// [SoundEventRules.minDb].
double pcm16Dbfs(Uint8List bytes) {
  final samples = bytes.length ~/ 2;
  if (samples == 0) return SoundEventRules.minDb.toDouble();
  final data = ByteData.sublistView(bytes);
  var sum = 0.0;
  for (var i = 0; i < samples; i++) {
    final v = data.getInt16(i * 2, Endian.little) / 32768;
    sum += v * v;
  }
  final rms = math.sqrt(sum / samples);
  if (rms <= 0) return SoundEventRules.minDb.toDouble();
  return math.max(
    SoundEventRules.minDb.toDouble(),
    20 * math.log(rms) / math.ln10,
  );
}

/// Dakikalık ortalamaların [SoundEventRules.floorPercentile] yüzdeliği;
/// bilinen dakika yoksa null.
int? soundFloor(List<int?> meanPerMinute) {
  final known = meanPerMinute.whereType<int>().toList()..sort();
  if (known.isEmpty) return null;
  final index = ((known.length - 1) * SoundEventRules.floorPercentile).round();
  return known[index];
}

/// Dakikalık tepe ve ortalama seviyelerden ses olaylarını çıkarır. `null`
/// dakika bilinmiyor (ölçüm yok) demektir ve olay sayılmaz. Saf ve
/// deterministiktir.
///
/// 1. Taban = ortalamaların medyanı ([soundFloor]).
/// 2. Horlama olabilir: tepesi taban +8…+25 dB arasındaki aday dakikalar,
///    aralarında en çok 2 dk boşlukla bölüm oluşturur. Bölüm ≥ 10 dk,
///    adayları ≥ %60 ve aday tepelerinin standart sapması < 4 dB ise bölüm
///    `possibleSnoring` olur.
/// 3. Kalan dakikalardan tepesi taban +15 dB'yi aşanlar ses olayıdır;
///    ardışık olanlar birleşir. Tepe ≥ taban +25 ve ≤ 5 dk ise `loud`,
///    değilse `other`. Horlama bölümü içindeki çok yüksek (≥ +25) dakikalar
///    bölüme katılmaz, ayrı olay olarak sayılır.
List<SoundEvent> detectSoundEvents(
  List<int?> peakPerMinute,
  List<int?> meanPerMinute,
) {
  final floor = soundFloor(meanPerMinute);
  if (floor == null) return const [];
  final n = peakPerMinute.length;

  bool isCandidate(int i) {
    final p = peakPerMinute[i];
    return p != null &&
        p >= floor + SoundEventRules.snoringMinDelta &&
        p < floor + SoundEventRules.loudDelta;
  }

  final snoring = <SoundEvent>[];
  var i = 0;
  while (i < n) {
    if (!isCandidate(i)) {
      i++;
      continue;
    }
    final candidates = <int>[i];
    var last = i;
    var j = i + 1;
    while (j < n && j - last - 1 <= SoundEventRules.snoringMaxGap) {
      if (isCandidate(j)) {
        candidates.add(j);
        last = j;
      }
      j++;
    }
    final span = last - i + 1;
    final peaks = [for (final c in candidates) peakPerMinute[c]!];
    if (span >= SoundEventRules.snoringMinMinutes &&
        candidates.length / span >= SoundEventRules.snoringMinShare &&
        _stdDev(peaks) < SoundEventRules.snoringMaxStdDev) {
      snoring.add(
        SoundEvent(
          start: i,
          minutes: span,
          peak: peaks.reduce(math.max),
          kind: SoundEventKind.possibleSnoring,
        ),
      );
    }
    i = last + 1;
  }

  bool covered(int m) {
    final p = peakPerMinute[m];
    if (p != null && p >= floor + SoundEventRules.loudDelta) return false;
    return snoring.any((e) => e.contains(m));
  }

  bool isEvent(int m) {
    final p = peakPerMinute[m];
    return p != null && p >= floor + SoundEventRules.eventDelta && !covered(m);
  }

  final events = <SoundEvent>[...snoring];
  var m = 0;
  while (m < n) {
    if (!isEvent(m)) {
      m++;
      continue;
    }
    final start = m;
    var peak = peakPerMinute[m]!;
    while (m < n && isEvent(m)) {
      peak = math.max(peak, peakPerMinute[m]!);
      m++;
    }
    final minutes = m - start;
    final loud =
        peak >= floor + SoundEventRules.loudDelta &&
        minutes <= SoundEventRules.loudMaxMinutes;
    events.add(
      SoundEvent(
        start: start,
        minutes: minutes,
        peak: peak,
        kind: loud ? SoundEventKind.loud : SoundEventKind.other,
      ),
    );
  }
  events.sort((a, b) => a.start.compareTo(b.start));
  return events;
}

double _stdDev(List<int> values) {
  if (values.length < 2) return 0;
  final mean = values.reduce((a, b) => a + b) / values.length;
  final variance =
      values.map((v) => (v - mean) * (v - mean)).reduce((a, b) => a + b) /
      values.length;
  return math.sqrt(variance);
}

/// Gecenin özeti: olay sayısı (horlama bölümleri hariç) ve horlama
/// olabilir dakikaları.
@immutable
class SoundSummary {
  const SoundSummary({required this.eventCount, required this.snoringMinutes});

  factory SoundSummary.of(List<SoundEvent> events) => SoundSummary(
    eventCount: events
        .where((e) => e.kind != SoundEventKind.possibleSnoring)
        .length,
    snoringMinutes: events
        .where((e) => e.kind == SoundEventKind.possibleSnoring)
        .fold(0, (sum, e) => sum + e.minutes),
  );

  final int eventCount;
  final int snoringMinutes;
}

/// Seviye örneklerini (dBFS) takvim dakikası başına ortalama ve tepeye
/// çevirir. Saf; saat dışarıdan gelir. Örnek tutulmaz, yalnız dakikalık
/// toplam ve tepe tutulur.
class SoundLevelCounter {
  SoundLevelCounter(DateTime start, {List<int?>? means, List<int?>? peaks})
    : start = DateTime(
        start.year,
        start.month,
        start.day,
        start.hour,
        start.minute,
      ),
      _means = [...?means],
      _peaks = [...?peaks] {
    // Saklanan listeler eşit uzunlukta tutulur.
    while (_peaks.length < _means.length) {
      _peaks.add(null);
    }
    while (_means.length < _peaks.length) {
      _means.add(null);
    }
  }

  final DateTime start;
  final List<int?> _means;
  final List<int?> _peaks;

  int _minute = -1;
  double _sum = 0;
  int _count = 0;
  double _max = double.negativeInfinity;

  int minuteOf(DateTime time) => time.difference(start).inMinutes;

  void add(DateTime time, double db) {
    final index = minuteOf(time);
    if (index < 0 || db.isNaN) return;
    if (index != _minute) {
      _minute = index;
      _sum = 0;
      _count = 0;
      _max = double.negativeInfinity;
    }
    _sum += db;
    _count++;
    _max = math.max(_max, db);
    while (_means.length <= index) {
      _means.add(null);
      _peaks.add(null);
    }
    _means[index] = clampDb(_sum / _count);
    _peaks[index] = clampDb(_max);
  }

  /// [until]'e kadar dakikalar; ölçülmeyenler `null`.
  (List<int?>, List<int?>) snapshot(DateTime until) {
    final length = math.max(_means.length, minuteOf(until));
    List<int?> pad(List<int?> list) => [
      ...list,
      for (var i = list.length; i < length; i++) null,
    ];
    return (pad(_means), pad(_peaks));
  }
}
