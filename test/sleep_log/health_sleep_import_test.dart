import 'package:flutter_test/flutter_test.dart';
import 'package:uyku/features/sleep_log/domain/health_sleep_import.dart';
import 'package:uyku/features/sleep_log/domain/movement_stages.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';

HealthSleepSegment _seg(DateTime start, int minutes, HealthSleepKind kind) =>
    HealthSleepSegment(
      start: start,
      end: start.add(Duration(minutes: minutes)),
      kind: kind,
    );

DateTime _t(int day, int hour, [int minute = 0]) =>
    DateTime(2026, 10, day, hour, minute);

void main() {
  test('boş liste → gece yok', () {
    expect(healthNightsFromSegments(const []), isEmpty);
    expect(entriesFromSegments(const [], existing: const []), isEmpty);
  });

  test('yalnız uyanık/yatak dışı segmentler gece üretmez', () {
    expect(
      healthNightsFromSegments([
        _seg(_t(20, 23), 30, HealthSleepKind.awake),
        _seg(_t(21, 0), 10, HealthSleepKind.outOfBed),
      ]),
      isEmpty,
    );
  });

  test('yalnız "yatakta": saatler dolar, evre ve günlük boş kalır', () {
    final nights = healthNightsFromSegments([
      _seg(_t(20, 23), 8 * 60, HealthSleepKind.inBed),
    ]);
    final e = nights.single.entry;
    expect(e.id, '2026-10-20');
    expect(e.bedtime, _t(20, 23));
    expect(e.wake, _t(21, 7));
    expect(e.stageSource, StageSource.health);
    expect(e.measuredStages, isNull);
    expect(e.latencyMinutes, isNull);
    expect(e.wasoMinutes, isNull);
    expect(e.awakenings, isNull);
    expect(e.totalSleepMinutes, 480);
    expect(e.diaryFromMovement, isFalse);
  });

  test('evresiz "uyuyor": evre toplamı yok (süreden tahmin) ama TST '
      'uykudan', () {
    final nights = healthNightsFromSegments([
      _seg(_t(20, 23), 8 * 60, HealthSleepKind.inBed),
      _seg(_t(20, 23, 20), 7 * 60, HealthSleepKind.asleep),
    ]);
    final e = nights.single.entry;
    expect(e.measuredStages, isNull);
    expect(e.latencyMinutes, 20);
    // Uyku 06:20'de biter; 07:00'a kadar yatakta.
    expect(e.wasoMinutes, 40);
    expect(e.totalSleepMinutes, 420);
    expect(stagesOf(e), StageEstimator.estimate(420));
  });

  test('evreli gece: toplamlar ölçümden; hafif = core', () {
    final nights = healthNightsFromSegments([
      _seg(_t(20, 23), 60, HealthSleepKind.light),
      _seg(_t(21, 0), 90, HealthSleepKind.deep),
      _seg(_t(21, 1, 30), 60, HealthSleepKind.rem),
    ]);
    final e = nights.single.entry;
    expect(e.measuredStages, const SleepStages(deep: 90, rem: 60, light: 60));
    expect(stagesOf(e), e.measuredStages);
    expect(e.latencyMinutes, 0);
    expect(e.wasoMinutes, 0);
    expect(e.totalSleepMinutes, 210);
  });

  test('çakışan segmentler: aynı dakika bir kez, evreli > evresiz > uyanık '
      '> yatakta', () {
    final nights = healthNightsFromSegments([
      // İki kaynak: telefon "yatakta" ve "uyuyor", saat evreleri.
      _seg(_t(20, 23), 4 * 60, HealthSleepKind.inBed),
      _seg(_t(20, 23), 3 * 60, HealthSleepKind.asleep),
      _seg(_t(21, 0), 60, HealthSleepKind.deep),
      _seg(_t(21, 0, 30), 60, HealthSleepKind.light),
      // 01:50–02:10 uyanık: ilk yarısı "uyuyor"a yenilir, ikincisi
      // "yatakta"yı ezer.
      _seg(_t(21, 1, 50), 20, HealthSleepKind.awake),
    ]);
    final e = nights.single.entry;
    expect(e.durationMinutes, 240);
    // 00:00–01:00 derin, 01:00–01:30 hafif (derin kazanır).
    expect(e.measuredStages, const SleepStages(deep: 60, rem: 0, light: 30));
    // 02:00–03:00 uyku yok: 10 dk uyanık + 50 dk yatakta.
    expect(e.wasoMinutes, 60);
    expect(e.awakenings, 0);
    expect(e.totalSleepMinutes, 180);
    final segs = nights.single.segments;
    expect(segs.map((s) => s.kind), [
      HealthSleepKind.asleep,
      HealthSleepKind.deep,
      HealthSleepKind.light,
      HealthSleepKind.asleep,
      HealthSleepKind.awake,
      HealthSleepKind.inBed,
    ]);
    // Saklanan segmentler ardışık ve çakışmasız.
    for (var i = 1; i < segs.length; i++) {
      expect(segs[i].start, segs[i - 1].end);
    }
    expect(segs.first.start, e.bedtime);
    expect(segs.last.end, e.wake);
  });

  test('gece yarısını aşan tek segment: gece akşamın tarihi', () {
    final nights = healthNightsFromSegments([
      _seg(_t(20, 22, 45), 8 * 60 + 15, HealthSleepKind.asleep),
    ]);
    final e = nights.single.entry;
    expect(e.id, '2026-10-20');
    expect(e.bedtime, _t(20, 22, 45));
    expect(e.wake, _t(21, 7));
    expect(e.totalSleepMinutes, 495);
  });

  test('iki gece ayrı kayıtlar; kısa kestirme geceye yazılmaz', () {
    final nights = healthNightsFromSegments([
      _seg(_t(19, 23), 7 * 60, HealthSleepKind.asleep),
      _seg(_t(20, 23, 30), 7 * 60, HealthSleepKind.asleep),
      // 21 Ekim 14:00 yarım saatlik kestirme: atlanır.
      _seg(_t(21, 14), 30, HealthSleepKind.asleep),
    ]);
    expect(nights.map((n) => n.id), ['2026-10-19', '2026-10-20']);
    expect(nights.last.entry.bedtime, _t(20, 23, 30));
    expect(nights.first.entry.wake, _t(20, 6));
  });

  test('aynı geceye düşen iki oturumdan uykusu çok olan seçilir', () {
    final nights = healthNightsFromSegments([
      // 20 Ekim 12:30–15:00 uzun öğle uykusu → nightOf(15:00) = 20 Ekim.
      _seg(_t(20, 12, 30), 150, HealthSleepKind.asleep),
      _seg(_t(20, 23), 7 * 60, HealthSleepKind.asleep),
    ]);
    expect(nights.single.id, '2026-10-20');
    expect(nights.single.entry.bedtime, _t(20, 23));
  });

  test('uyanık → waso, uyanma sayısı; dalma = ilk uykuya kadar yatakta', () {
    final nights = healthNightsFromSegments([
      _seg(_t(20, 23), 8 * 60, HealthSleepKind.inBed),
      _seg(_t(20, 23, 25), 95, HealthSleepKind.light),
      _seg(_t(21, 1), 15, HealthSleepKind.awake),
      _seg(_t(21, 1, 15), 120, HealthSleepKind.deep),
      _seg(_t(21, 3, 15), 5, HealthSleepKind.awake),
      _seg(_t(21, 3, 20), 200, HealthSleepKind.rem),
      // Sabah 06:40–07:00 yatakta uyanık.
    ]);
    final e = nights.single.entry;
    expect(e.latencyMinutes, 25);
    expect(e.awakenings, 2);
    // 15 + 5 + sabah 20 dk.
    expect(e.wasoMinutes, 40);
    expect(e.totalSleepMinutes, 415);
    expect(e.efficiencyPercent, (415 / 480 * 100).round());
  });

  test('saniyeler en yakın dakikaya yuvarlanır', () {
    final nights = healthNightsFromSegments([
      HealthSleepSegment(
        start: DateTime(2026, 10, 20, 23, 0, 40),
        end: DateTime(2026, 10, 21, 7, 0, 10),
        kind: HealthSleepKind.asleep,
      ),
    ]);
    final e = nights.single.entry;
    expect(e.bedtime, _t(20, 23, 1));
    expect(e.wake, _t(21, 7));
  });

  test('mevcut kaydın uyanış hissi, etkenler, not ve rüya alanları '
      'korunur', () {
    final existing = SleepEntry(
      id: '2026-10-20',
      bedtime: _t(20, 22),
      wake: _t(21, 6),
      mood: WakeMood.great,
      factors: const [SleepFactor.caffeine],
      note: 'Denizde yüzdüm',
      dreamKind: DreamKind.lucid,
      dreamEmotions: const [DreamEmotion.joy],
      latencyMinutes: 90,
      awakenings: 7,
      wasoMinutes: 100,
      stageSource: StageSource.movement,
      measuredStages: const SleepStages(deep: 1, rem: 1, light: 1),
      diaryFromMovement: true,
    );
    final segs = [
      _seg(_t(20, 23), 60, HealthSleepKind.light),
      _seg(_t(21, 0), 60, HealthSleepKind.deep),
    ];
    final e = entriesFromSegments(segs, existing: [existing]).single;
    expect(e.mood, WakeMood.great);
    expect(e.factors, const [SleepFactor.caffeine]);
    expect(e.note, 'Denizde yüzdüm');
    expect(e.dreamKind, DreamKind.lucid);
    expect(e.dreamEmotions, const [DreamEmotion.joy]);
    expect(e.bedtime, _t(20, 23));
    expect(e.wake, _t(21, 1));
    expect(e.latencyMinutes, 0);
    expect(e.awakenings, 0);
    expect(e.wasoMinutes, 0);
    expect(e.stageSource, StageSource.health);
    expect(e.measuredStages, const SleepStages(deep: 60, rem: 0, light: 60));
    expect(e.diaryFromMovement, isFalse);

    // Üzerine yazma reddedilirse elle/hareket kaydı atlanır; sağlık kaydı
    // ve kaydı olmayan gece yazılır.
    final healthPrev = existing.copyWith(
      id: '2026-10-19',
      stageSource: StageSource.health,
    );
    final kept = entriesFromSegments(
      [
        ...segs,
        _seg(_t(19, 23), 150, HealthSleepKind.asleep),
        _seg(_t(18, 23), 150, HealthSleepKind.asleep),
      ],
      existing: [existing, healthPrev],
      overwrite: false,
    );
    expect(kept.map((e) => e.id), ['2026-10-18', '2026-10-19']);
    expect(needsOverwriteConfirmation(existing), isTrue);
    expect(needsOverwriteConfirmation(healthPrev), isFalse);
    expect(
      needsOverwriteConfirmation(
        existing.copyWith(stageSource: StageSource.diary),
      ),
      isTrue,
    );
  });

  test('segment JSON gidiş-dönüş', () {
    final s = _seg(_t(20, 23), 30, HealthSleepKind.rem);
    expect(HealthSleepSegment.fromJson(s.toJson()), s);
  });

  test('hypnogramFromSegments: evreler, yatakta/uyanık = uyanık, evresiz '
      've boşluk null', () {
    final start = _t(20, 23);
    final minutes = hypnogramFromSegments(
      [
        _seg(start, 2, HealthSleepKind.inBed),
        _seg(_t(20, 23, 2), 2, HealthSleepKind.deep),
        _seg(_t(20, 23, 4), 1, HealthSleepKind.asleep),
        _seg(_t(20, 23, 6), 1, HealthSleepKind.rem),
        _seg(_t(20, 23, 7), 1, HealthSleepKind.light),
        _seg(_t(20, 23, 8), 1, HealthSleepKind.awake),
      ],
      start: start,
      minutes: 9,
    );
    expect(minutes, [
      SleepStage.awake,
      SleepStage.awake,
      SleepStage.deep,
      SleepStage.deep,
      null,
      null,
      SleepStage.rem,
      SleepStage.light,
      SleepStage.awake,
    ]);
  });
}
