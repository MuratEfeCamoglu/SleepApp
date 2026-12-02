import 'package:flutter_test/flutter_test.dart';
import 'package:uyku/features/sleep_log/domain/movement_stages.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';

import 'movement_fakes.dart';

List<int> zeros(int n) => List<int>.filled(n, 0);

void main() {
  group('MovementStageEstimator (F11b)', () {
    final night = syntheticNight();
    final h = MovementStageEstimator.estimate(night)!;

    test('sentetik 8 saatlik dizi 480 dk ve deterministik', () {
      expect(night, hasLength(480));
      expect(MovementStageEstimator.estimate(syntheticNight()), h);
      expect(h.minutes, hasLength(480));
      expect(h.latencyMinutes, 20);
    });

    test('ilk 15 dk (dalma kıpırtısı) uyanık', () {
      for (var i = 0; i < 15; i++) {
        expect(h.minutes[i], SleepStage.awake, reason: 'dakika $i');
      }
    });

    test('evre toplamları TST (uyku dakikaları) ile aynı', () {
      final sleep = h.minutes
          .where((m) => m != null && m != SleepStage.awake)
          .length;
      expect(h.stages.total, sleep);
      expect(h.totalSleepMinutes, sleep);
      final awake = h.minutes.where((m) => m == SleepStage.awake).length;
      expect(h.latencyMinutes + h.wasoMinutes, awake);
      expect(sleep + awake, 480);
    });

    test('1. döngü derin ağırlıklı; derin sonraki döngülerde azalır', () {
      final onset = h.latencyMinutes;
      int deepIn(int k) => h.minutes
          .sublist(onset + k * 90, onset + (k + 1) * 90)
          .where((m) => m == SleepStage.deep)
          .length;
      int remIn(int k) => h.minutes
          .sublist(onset + k * 90, onset + (k + 1) * 90)
          .where((m) => m == SleepStage.rem)
          .length;
      expect(deepIn(0), greaterThan(remIn(0)));
      expect(deepIn(0), greaterThan(deepIn(1)));
      expect(deepIn(1), greaterThanOrEqualTo(deepIn(2)));
      expect(deepIn(3), 0);
    });

    test('son döngülerde REM var ve öncekilerden fazla', () {
      final onset = h.latencyMinutes;
      int remIn(int from, int to) => h.minutes
          .sublist(onset + from, onset + to)
          .where((m) => m == SleepStage.rem)
          .length;
      expect(remIn(270, 450), greaterThan(0));
      expect(remIn(270, 450), greaterThan(remIn(0, 180)));
    });

    test('büyük hareket dakikası uyanık', () {
      final counts = zeros(300)..[150] = 150;
      final r = MovementStageEstimator.estimate(counts)!;
      expect(r.minutes[150], SleepStage.awake);
      expect(r.minutes[140], isNot(SleepStage.awake));
    });

    test('Webster: ≥10 dk uyanıktan sonraki 3 dk uyanık', () {
      final counts = zeros(300);
      for (var i = 100; i <= 104; i++) {
        counts[i] = 200;
      }
      final r = MovementStageEstimator.estimate(counts)!;
      // Pencere puanı 98…108'i uyanık yapar (11 dk) → 109–111 de uyanık.
      for (var i = 98; i <= 111; i++) {
        expect(r.minutes[i], SleepStage.awake, reason: 'dakika $i');
      }
      expect(r.minutes[112], isNot(SleepStage.awake));
    });

    test('Webster: ≥4 dk uyanıktan sonraki 1 dk uyanık', () {
      final counts = zeros(300)..[100] = 100;
      final r = MovementStageEstimator.estimate(counts)!;
      // 98…104 puanla uyanık (7 dk) → 105 de; 106 uyku.
      expect(r.minutes[105], SleepStage.awake);
      expect(r.minutes[106], isNot(SleepStage.awake));
    });

    test('iki uyanık arasındaki kısa uyku adacığı uyanık', () {
      final counts = zeros(300)
        ..[100] = 50
        ..[104] = 50;
      final r = MovementStageEstimator.estimate(counts)!;
      // Puan: 100 uyanık, 101 uyku, 102–104 uyanık → 101 adacık.
      expect(r.minutes[101], SleepStage.awake);
      // 3 dk'lık uyanıklık Webster kuyruğu doğurmaz.
      expect(r.minutes[105], isNot(SleepStage.awake));
    });

    test('-1 dakikalar bilinmiyor: çizilmez, toplamdan çıkar', () {
      final counts = zeros(300);
      for (var i = 150; i < 200; i++) {
        counts[i] = MovementStageRules.unknown;
      }
      final r = MovementStageEstimator.estimate(counts)!;
      expect(r.minutes.sublist(150, 200), everyElement(isNull));
      expect(r.validMinutes, 250);
      expect(r.stages.total, 250);
      expect(r.latencyMinutes, 0);
    });

    test("60'tan az geçerli dakika → null (eski tahmine düşülür)", () {
      final few = [...zeros(59), ...List.filled(200, -1)];
      expect(MovementStageEstimator.estimate(few), isNull);
      expect(MovementStageEstimator.estimate(const []), isNull);
      expect(MovementStageEstimator.estimate(zeros(60)), isNotNull);
    });

    test('kıpırtısız gecede REM çıkmaz; derin döngü tavanını aşmaz', () {
      final r = MovementStageEstimator.estimate(zeros(300))!;
      expect(r.stages.rem, 0);
      expect(r.stages.deep, lessThanOrEqualTo(40 + 31 + 13));
      expect(r.stages.total, 300);
    });

    test(
      'applyMovement: kaynak movement; günlük yoksa hareketten doldurur',
      () {
        final entry = SleepEntry(
          id: '2026-10-20',
          bedtime: DateTime(2026, 10, 20, 23),
          wake: DateTime(2026, 10, 21, 7),
        );
        final applied = applyMovement(entry, h);
        expect(applied.stageSource, StageSource.movement);
        expect(applied.measuredStages, h.stages);
        expect(applied.latencyMinutes, h.latencyMinutes);
        expect(applied.wasoMinutes, h.wasoMinutes);
        expect(stagesOf(applied), h.stages);

        final diary = applyMovement(
          entry.copyWith(latencyMinutes: 5, wasoMinutes: 0),
          h,
        );
        expect(diary.latencyMinutes, 5);
        expect(diary.wasoMinutes, 0);
      },
    );
  });
}
