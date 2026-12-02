import 'package:flutter/foundation.dart';
import 'package:uyku/features/sleep_log/domain/movement_stages.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';

/// Sağlık uygulamasındaki bir uyku segmentinin türü (paket tiplerinden
/// bağımsız). Apple Sağlık: inBed, asleepUnspecified → [asleep], awake,
/// core → [light], deep, rem. Health Connect: oturum ve "unknown" →
/// [inBed], sleeping → [asleep], awake/awakeInBed → [awake], outOfBed,
/// light, deep, rem.
enum HealthSleepKind {
  inBed,
  asleep,
  awake,
  light,
  deep,
  rem,
  outOfBed;

  /// Çakışan segmentlerde aynı dakika tek türe düşer; yüksek olan kazanır:
  /// evreli uyku > evresiz uyku > uyanık > yatak dışı > yatakta.
  int get priority => switch (this) {
    deep => 6,
    rem => 5,
    light => 4,
    asleep => 3,
    awake => 2,
    outOfBed => 1,
    inBed => 0,
  };

  bool get isSleep => this == asleep || isStaged;

  bool get isStaged => this == light || this == deep || this == rem;

  /// Yatış/uyanışı belirleyen türler (uyanık ve yatak dışı yalnız bu
  /// aralığın içinde sayılır).
  bool get bounds => this == inBed || isSleep;
}

/// Sağlık uygulamasından okunan tek bir uyku segmenti: `[start, end)`.
@immutable
class HealthSleepSegment {
  const HealthSleepSegment({
    required this.start,
    required this.end,
    required this.kind,
  });

  factory HealthSleepSegment.fromJson(Map<String, dynamic> json) =>
      HealthSleepSegment(
        start: DateTime.parse(json['s'] as String),
        end: DateTime.parse(json['e'] as String),
        kind: HealthSleepKind.values.byName(json['k'] as String),
      );

  final DateTime start;
  final DateTime end;
  final HealthSleepKind kind;

  Map<String, dynamic> toJson() => <String, dynamic>{
    's': start.toIso8601String(),
    'e': end.toIso8601String(),
    'k': kind.name,
  };

  @override
  bool operator ==(Object other) =>
      other is HealthSleepSegment &&
      other.start == start &&
      other.end == end &&
      other.kind == kind;

  @override
  int get hashCode => Object.hash(start, end, kind);

  @override
  String toString() => 'HealthSleepSegment($start – $end, $kind)';
}

abstract final class HealthSleepRules {
  /// Bundan uzun boşlukla ayrılan segmentler ayrı uyku oturumudur (ör.
  /// öğle uykusu ile gece uykusu).
  static const sessionGap = Duration(hours: 2);

  /// Bundan az uykusu (uyku yoksa yatakta süresi) olan oturum kestirme
  /// sayılır ve geceye yazılmaz.
  static const minSessionMinutes = 120;

  /// Saklanan segmentler bu kadar geceden eskiyse silinir.
  static const keepNights = 90;
}

/// Bir gecenin sağlık verisinden çıkan kaydı ve dakikaya yuvarlanmış,
/// çakışmasız segmentleri (hipnogram için saklanır).
@immutable
class HealthNight {
  const HealthNight({required this.entry, required this.segments});

  /// Yalnız zaman ve evre alanları dolu yeni kayıt (`stageSource: health`).
  final SleepEntry entry;

  /// Yatıştan uyanışa ardışık, çakışmasız segmentler.
  final List<HealthSleepSegment> segments;

  String get id => entry.id;
}

DateTime _roundToMinute(DateTime t) {
  final floor = DateTime(t.year, t.month, t.day, t.hour, t.minute);
  return t.second >= 30 ? floor.add(const Duration(minutes: 1)) : floor;
}

/// Segmentleri gecelere dönüştürür. Saf ve deterministiktir.
///
/// 1. Uçlar en yakın dakikaya yuvarlanır; boş segmentler atılır.
/// 2. Başlangıca göre sıralanır; [HealthSleepRules.sessionGap]'ten uzun
///    boşlukla ayrılanlar ayrı oturumdur. Oturumun gecesi uyanıştan 12 sa
///    geri gidilerek bulunur ([nightOf]); bir geceye birden çok oturum
///    düşerse en çok uyku dakikası olan seçilir.
///    Uykusu [HealthSleepRules.minSessionMinutes]'tan kısa oturum (kestirme)
///    atlanır.
/// 3. Yatış = ilk "yatakta"/uyku başlangıcı, uyanış = son "yatakta"/uyku
///    bitişi. Aradaki her dakika, onu kapsayan en öncelikli türü alır
///    ([HealthSleepKind.priority]); böylece aynı dakika iki kez sayılmaz.
/// 4. Evre toplamları yalnız evreli dakikalardan (hafif/core, derin, REM);
///    evreli dakika yoksa `measuredStages` null kalır ve evreler toplam
///    uykudan tahmin edilir. Evresiz "uyuyor" dakikaları toplam uykuya
///    girer ama bir evreye yazılmaz.
/// 5. Dalma = ilk uyku dakikasına kadarki dakikalar; uyanık = ilk uyku
///    dakikasından sonraki uyku dışı dakikalar (kayıt boşlukları dahil);
///    uyanma sayısı = ilk ve son uyku dakikası arasındaki uyku dışı bölüm
///    sayısı. Hiç uyku dakikası yoksa (yalnız "yatakta") bu alanlar null.
List<HealthNight> healthNightsFromSegments(List<HealthSleepSegment> segs) {
  final rounded =
      <HealthSleepSegment>[
        for (final s in segs)
          HealthSleepSegment(
            start: _roundToMinute(s.start),
            end: _roundToMinute(s.end),
            kind: s.kind,
          ),
      ].where((s) => s.end.isAfter(s.start)).toList()..sort((a, b) {
        final c = a.start.compareTo(b.start);
        return c != 0 ? c : a.end.compareTo(b.end);
      });

  // Oturumlara ayır.
  final sessions = <List<HealthSleepSegment>>[];
  DateTime? sessionEnd;
  for (final s in rounded) {
    if (sessionEnd == null ||
        s.start.isAfter(sessionEnd.add(HealthSleepRules.sessionGap))) {
      sessions.add([s]);
      sessionEnd = s.end;
    } else {
      sessions.last.add(s);
      if (s.end.isAfter(sessionEnd)) sessionEnd = s.end;
    }
  }

  final best = <String, _Session>{};
  for (final segments in sessions) {
    final session = _Session.from(segments);
    if (session == null) continue;
    final asleep = session.sleepMinutes;
    if ((asleep > 0 ? asleep : session.kinds.length) <
        HealthSleepRules.minSessionMinutes) {
      continue;
    }
    final current = best[session.id];
    if (current == null || session.betterThan(current)) {
      best[session.id] = session;
    }
  }
  final nights = [for (final s in best.values) s.toNight()]
    ..sort((a, b) => a.id.compareTo(b.id));
  return nights;
}

class _Session {
  _Session(this.bedtime, this.kinds);

  final DateTime bedtime;

  /// Yatıştan itibaren dakika başına tür; null = kayıt yok.
  final List<HealthSleepKind?> kinds;

  static _Session? from(List<HealthSleepSegment> segments) {
    final bounding = segments.where((s) => s.kind.bounds).toList();
    if (bounding.isEmpty) return null;
    var bedtime = bounding.first.start;
    var wake = bounding.first.end;
    for (final s in bounding) {
      if (s.start.isBefore(bedtime)) bedtime = s.start;
      if (s.end.isAfter(wake)) wake = s.end;
    }
    final n = wake.difference(bedtime).inMinutes;
    if (n <= 0) return null;
    final kinds = List<HealthSleepKind?>.filled(n, null);
    for (final s in segments) {
      final from = s.start.difference(bedtime).inMinutes.clamp(0, n);
      final to = s.end.difference(bedtime).inMinutes.clamp(0, n);
      for (var i = from; i < to; i++) {
        final k = kinds[i];
        if (k == null || s.kind.priority > k.priority) kinds[i] = s.kind;
      }
    }
    return _Session(bedtime, kinds);
  }

  DateTime get wake => bedtime.add(Duration(minutes: kinds.length));

  String get id => nightKey(nightOf(wake));

  int get sleepMinutes => kinds.where((k) => k?.isSleep ?? false).length;

  bool betterThan(_Session other) {
    if (sleepMinutes != other.sleepMinutes) {
      return sleepMinutes > other.sleepMinutes;
    }
    if (kinds.length != other.kinds.length) {
      return kinds.length > other.kinds.length;
    }
    return wake.isAfter(other.wake);
  }

  HealthNight toNight() {
    bool isSleep(int i) => kinds[i]?.isSleep ?? false;
    final n = kinds.length;
    final first = List.generate(n, isSleep).indexOf(true);
    var deep = 0;
    var rem = 0;
    var light = 0;
    for (final k in kinds) {
      switch (k) {
        case HealthSleepKind.deep:
          deep++;
        case HealthSleepKind.rem:
          rem++;
        case HealthSleepKind.light:
          light++;
        case _:
          break;
      }
    }
    int? latency;
    int? waso;
    int? awakenings;
    if (first >= 0) {
      var last = first;
      var awake = 0;
      for (var i = first; i < n; i++) {
        if (isSleep(i)) {
          last = i;
        } else {
          awake++;
        }
      }
      var count = 0;
      for (var i = first + 1; i <= last; i++) {
        if (!isSleep(i) && isSleep(i - 1)) count++;
      }
      latency = first;
      waso = awake;
      awakenings = count;
    }
    final staged = deep + rem + light;
    final entry = SleepEntry(
      id: id,
      bedtime: bedtime,
      wake: wake,
      latencyMinutes: latency,
      awakenings: awakenings,
      wasoMinutes: waso,
      stageSource: StageSource.health,
      measuredStages: staged > 0
          ? SleepStages(deep: deep, rem: rem, light: light)
          : null,
    );

    // Dakikaları ardışık, çakışmasız segmentlere sıkıştır.
    final runs = <HealthSleepSegment>[];
    var i = 0;
    while (i < n) {
      final k = kinds[i];
      var j = i + 1;
      while (j < n && kinds[j] == k) {
        j++;
      }
      if (k != null) {
        runs.add(
          HealthSleepSegment(
            start: bedtime.add(Duration(minutes: i)),
            end: bedtime.add(Duration(minutes: j)),
            kind: k,
          ),
        );
      }
      i = j;
    }
    return HealthNight(entry: entry, segments: runs);
  }
}

/// İçe aktarılan geceyi mevcut kayda işler: yalnız zaman, sabah günlüğü
/// (dalma, uyanma, uyanık) ve evre alanları sağlık verisinden gelir;
/// uyanış hissi, etkenler, not ve rüya alanları korunur.
SleepEntry mergeHealthEntry(SleepEntry? existing, SleepEntry imported) {
  if (existing == null) return imported;
  return existing.copyWith(
    bedtime: imported.bedtime,
    wake: imported.wake,
    latencyMinutes: imported.latencyMinutes,
    awakenings: imported.awakenings,
    wasoMinutes: imported.wasoMinutes,
    stageSource: StageSource.health,
    measuredStages: imported.measuredStages,
    diaryFromMovement: false,
  );
}

/// Mevcut kaydın üzerine yazmadan önce kullanıcıya sorulmalı mı? Elle
/// girilmiş (`duration`/`diary`) ve hareketten tahmini kayıtlar için evet;
/// daha önce sağlıktan gelmiş kayıt sormadan yenilenir.
bool needsOverwriteConfirmation(SleepEntry existing) =>
    existing.stageSource != StageSource.health;

/// Segmentlerden kayıtlar: her gece için mevcut kayıt korunarak
/// birleştirilir. [overwrite] false ise onay gerektiren mevcut kayıtlar
/// atlanır (yalnız kaydı olmayan ve sağlıktan gelmiş geceler döner).
List<SleepEntry> entriesFromSegments(
  List<HealthSleepSegment> segs, {
  required List<SleepEntry> existing,
  bool overwrite = true,
}) {
  final byId = {for (final e in existing) e.id: e};
  return [
    for (final night in healthNightsFromSegments(segs))
      if (overwrite ||
          byId[night.id] == null ||
          !needsOverwriteConfirmation(byId[night.id]!))
        mergeHealthEntry(byId[night.id], night.entry),
  ];
}

/// Saklanan segmentlerden dakika dakika hipnogram ([start]'tan itibaren
/// [minutes] dakika). Yatakta ve uyanık dakikalar uyanık; evresiz uyku ve
/// kayıt boşlukları null (çizilmez).
List<SleepStage?> hypnogramFromSegments(
  List<HealthSleepSegment> segs, {
  required DateTime start,
  required int minutes,
}) {
  final out = List<SleepStage?>.filled(minutes < 0 ? 0 : minutes, null);
  final priority = List<int>.filled(out.length, -1);
  for (final s in segs) {
    final stage = switch (s.kind) {
      HealthSleepKind.deep => SleepStage.deep,
      HealthSleepKind.rem => SleepStage.rem,
      HealthSleepKind.light => SleepStage.light,
      HealthSleepKind.asleep => null,
      HealthSleepKind.awake ||
      HealthSleepKind.outOfBed ||
      HealthSleepKind.inBed => SleepStage.awake,
    };
    final from = s.start.difference(start).inMinutes.clamp(0, out.length);
    final to = s.end.difference(start).inMinutes.clamp(0, out.length);
    for (var i = from; i < to; i++) {
      if (s.kind.priority > priority[i]) {
        priority[i] = s.kind.priority;
        out[i] = stage;
      }
    }
  }
  return out;
}

/// Gece başına saklanan sağlık segmentleri; `SleepEntry` JSON'undan ayrı
/// (`healthsleep.<gece>`, ISKELET V8 deseni).
abstract interface class HealthNightRepository {
  Future<List<HealthSleepSegment>?> load(String nightKey);

  Future<void> saveAll(Map<String, List<HealthSleepSegment>> nights);

  Future<void> clear();

  /// [today]'den [HealthSleepRules.keepNights] geceden eskileri siler.
  Future<void> prune(DateTime today);
}
