import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uyku/features/coach/data/local_coach_repository.dart';
import 'package:uyku/features/coach/domain/coach_plan.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';

/// 23:00–07:00 (480 dk) gecesi; [latency] verilirse verim
/// `round((480 − latency) / 480 · 100)`.
SleepEntry _night(int index, {int? latency, int minutes = 480}) {
  final night = addDays(DateTime(2026, 10), index);
  final bed = night.add(const Duration(hours: 23));
  return SleepEntry(
    id: nightKey(night),
    bedtime: bed,
    wake: bed.add(Duration(minutes: minutes)),
    latencyMinutes: latency,
  );
}

/// [latency] gecikmeli 7 gece.
List<SleepEntry> _week(int? latency) => [
  for (var i = 0; i < 7; i++) _night(i, latency: latency),
];

CoachWeekReview _review(
  List<SleepEntry> nights, {
  int current = 420,
  int goal = 480,
}) => reviewWeek(
  lastNights: nights,
  currentWindowMinutes: current,
  goalMinutes: goal,
);

void main() {
  group('reviewWeek', () {
    test('verim %90 → +15 dk', () {
      expect(_night(0, latency: 48).efficiencyPercent, 90);
      final r = _review(_week(48));
      expect(r.decision, CoachDecision.widen);
      expect(r.averageEfficiency, 90);
      expect(r.newWindowMinutes, 435);
    });

    test('verim %89 → aynı', () {
      expect(_night(0, latency: 53).efficiencyPercent, 89);
      final r = _review(_week(53));
      expect(r.decision, CoachDecision.keep);
      expect(r.newWindowMinutes, 420);
    });

    test('verim %85 → aynı', () {
      expect(_night(0, latency: 72).efficiencyPercent, 85);
      final r = _review(_week(72));
      expect(r.decision, CoachDecision.keep);
      expect(r.newWindowMinutes, 420);
    });

    test('verim %84 → −15 dk', () {
      expect(_night(0, latency: 77).efficiencyPercent, 84);
      final r = _review(_week(77));
      expect(r.decision, CoachDecision.narrow);
      expect(r.newWindowMinutes, 405);
    });

    test('alt sınır 360 dk (6 sa)', () {
      final r = _review(_week(120), current: 360);
      expect(r.decision, CoachDecision.narrow);
      expect(r.newWindowMinutes, 360);
      expect(_review(_week(120), current: 370).newWindowMinutes, 360);
    });

    test('üst sınır hedef süre', () {
      final r = _review(_week(0), current: 480);
      expect(r.decision, CoachDecision.widen);
      expect(r.newWindowMinutes, 480);
      expect(_review(_week(0), current: 470).newWindowMinutes, 480);
    });

    test("verimli gece 5'ten azsa öneri yok", () {
      final nights = [
        for (var i = 0; i < 7; i++) _night(i, latency: i < 4 ? 10 : null),
      ];
      final r = _review(nights);
      expect(r.decision, CoachDecision.insufficientData);
      expect(r.hasSuggestion, isFalse);
      expect(r.nightsWithData, 4);
      expect(r.averageEfficiency, isNull);
      expect(r.newWindowMinutes, 420);
    });

    test('tam 5 verimli gece yeterli; yalnız son 7 gece sayılır', () {
      final nights = [
        // Eski ve çok verimsiz geceler sayılmaz.
        for (var i = 0; i < 3; i++) _night(i, latency: 200),
        for (var i = 3; i < 10; i++) _night(i, latency: i < 8 ? 10 : null),
      ];
      final r = _review(nights);
      expect(r.nightsWithData, 5);
      expect(r.decision, CoachDecision.widen);
    });
  });

  group('startingWindow', () {
    test("ortalama toplam uyku 15 dk'ya yuvarlanır", () {
      final nights = [
        _night(0, minutes: 400),
        _night(1, minutes: 410),
        _night(2, minutes: 420),
      ];
      // Ortalama 410 → 405.
      expect(startingWindow(lastNights: nights, goalMinutes: 480), 405);
      expect(
        startingWindow(lastNights: [_night(0, minutes: 413)], goalMinutes: 480),
        420,
      );
    });

    test('sabah günlüğü varsa toplam uyku (TST) kullanılır', () {
      expect(
        startingWindow(lastNights: [_night(0, latency: 60)], goalMinutes: 480),
        420,
      );
    });

    test('360 altına ve hedef üstüne çıkmaz', () {
      expect(
        startingWindow(lastNights: [_night(0, minutes: 300)], goalMinutes: 480),
        360,
      );
      expect(
        startingWindow(lastNights: [_night(0, minutes: 560)], goalMinutes: 480),
        480,
      );
      expect(startingWindow(lastNights: const [], goalMinutes: 450), 450);
    });
  });

  group('CoachPlan', () {
    final plan = CoachPlan(
      startDate: DateTime(2026, 10),
      wakeMinute: 7 * 60,
      windowHistory: const [420],
    );

    test('önerilen yatış = sabit uyanış − pencere (gece yarısı sarması)', () {
      expect(plan.bedtimeMinute, 0);
      expect(plan.withNextWindow(405).bedtimeMinute, 15);
      expect(plan.withNextWindow(435).bedtimeMinute, 23 * 60 + 45);
    });

    test('hafta dolunca değerlendirme; 6 hafta sonunda tamamlandı', () {
      expect(plan.reviewDue(DateTime(2026, 10, 7)), isFalse);
      expect(plan.daysUntilReview(DateTime(2026, 10, 7)), 1);
      expect(plan.reviewDue(DateTime(2026, 10, 8)), isTrue);
      var p = plan;
      for (var i = 0; i < 5; i++) {
        p = p.withNextWindow(420);
      }
      expect(p.week, 6);
      expect(p.reviewDue(DateTime(2026, 11, 20)), isFalse);
      expect(p.completed(DateTime(2026, 11, 11)), isFalse);
      expect(p.completed(DateTime(2026, 11, 12)), isTrue);
    });

    test('JSON gidiş-dönüş', () {
      final p = plan.withNextWindow(405);
      expect(CoachPlan.tryFromJson(p.toJson()), p);
    });
  });

  group('LocalCoachRepository', () {
    Future<LocalCoachRepository> repo(Map<String, Object> values) async {
      SharedPreferences.setMockInitialValues(values);
      return LocalCoachRepository(await SharedPreferences.getInstance());
    }

    test('kaydet, oku, temizle', () async {
      final r = await repo({});
      expect(r.load(), isNull);
      final plan = CoachPlan(
        startDate: DateTime(2026, 10),
        wakeMinute: 420,
        windowHistory: const [420, 435],
      );
      await r.save(plan);
      expect(r.load(), plan);
      await r.clear();
      expect(r.load(), isNull);
    });

    for (final raw in [
      'bozuk{',
      '[]',
      '42',
      jsonEncode({'start': '2026-10-01'}),
      jsonEncode({
        'start': 'dün',
        'wake': 420,
        'windows': [420],
      }),
      jsonEncode({'start': '2026-10-01', 'wake': 420, 'windows': <int>[]}),
      jsonEncode({
        'start': '2026-10-01',
        'wake': 420,
        'windows': ['x'],
      }),
    ]) {
      test('bozuk veri null döner: $raw', () async {
        final r = await repo({LocalCoachRepository.storageKey: raw});
        expect(r.load(), isNull);
      });
    }
  });
}
