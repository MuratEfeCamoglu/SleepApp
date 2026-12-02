import 'package:flutter_test/flutter_test.dart';
import 'package:uyku/features/energy/domain/energy_curve.dart';
import 'package:uyku/features/energy/domain/energy_today.dart';
import 'package:uyku/features/settings/domain/user_settings.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';

EnergyCurve _curve({
  DateTime? wake,
  DateTime? bedtime,
  int debt = 0,
  int lastSleep = 480,
  int goal = 480,
}) => computeEnergyCurve(
  wake: wake ?? DateTime(2026, 10, 22, 7),
  targetBedtime: bedtime ?? DateTime(2026, 10, 22, 23),
  sleepDebtMinutes: debt,
  lastSleepMinutes: lastSleep,
  goalMinutes: goal,
);

void main() {
  group('computeEnergyCurve', () {
    test('deterministik: aynı girdi aynı çıktı', () {
      final a = _curve(debt: 90, lastSleep: 400);
      final b = _curve(debt: 90, lastSleep: 400);
      expect(a, b);
      expect(a.points.map((p) => p.value), b.points.map((p) => p.value));
    });

    test('15 dk adımlı, uyanıştan hedef yatışa, 0–100', () {
      final c = _curve();
      expect(c.points.first.time, DateTime(2026, 10, 22, 7));
      expect(c.points.last.time, DateTime(2026, 10, 22, 23));
      expect(c.points, hasLength(16 * 4 + 1));
      for (var i = 1; i < c.points.length; i++) {
        expect(
          c.points[i].time.difference(c.points[i - 1].time),
          const Duration(minutes: 15),
        );
      }
      expect(c.points.every((p) => p.value >= 0 && p.value <= 100), isTrue);
    });

    test('uyku borcu arttıkça gün içi ortalama enerji düşer', () {
      final none = _curve().average;
      final some = _curve(debt: 120).average;
      final more = _curve(debt: 360).average;
      expect(some, lessThan(none));
      expect(more, lessThan(some));
    });

    test('kısa son gece de ortalamayı düşürür', () {
      expect(_curve(lastSleep: 300).average, lessThan(_curve().average));
    });

    test('son kafein = hedef yatış − 8 sa', () {
      expect(_curve().lastCaffeine, DateTime(2026, 10, 22, 15));
    });

    test('son kafein gece yarısını aşan yatışta (00:30) önceki gün 16:30', () {
      final c = _curve(bedtime: DateTime(2026, 10, 23, 0, 30));
      expect(c.bedtime, DateTime(2026, 10, 23, 0, 30));
      expect(c.lastCaffeine, DateTime(2026, 10, 22, 16, 30));
    });

    test('şekerleme düşüş penceresinin başında, en çok 20 dk', () {
      final c = _curve(debt: 90);
      expect(c.nap.start, c.dip.start);
      expect(c.nap.end.difference(c.nap.start), const Duration(minutes: 20));
      expect(c.nap.end.isAfter(c.dip.end), isFalse);
      expect(c.napRecommended, isTrue);
      expect(_curve(debt: 59).napRecommended, isFalse);
    });

    test('düşüş öğleden sonra: uyanıştan 4–10 sa sonra başlar', () {
      final c = _curve();
      final start = c.dip.start.difference(c.wake).inMinutes;
      expect(start, inInclusiveRange(4 * 60, 10 * 60));
      expect(c.dip.end.difference(c.dip.start), const Duration(hours: 2));
    });

    test('zirve uyanıştan önce olamaz; düşüşten yüksektir', () {
      for (final debt in [0, 120, 600]) {
        final c = _curve(debt: debt);
        expect(c.peaks, isNotEmpty);
        expect(c.peaks.length, lessThanOrEqualTo(2));
        for (final p in c.peaks) {
          expect(p.start.isBefore(c.wake), isFalse);
          expect(p.end.isAfter(c.bedtime), isFalse);
          expect(p.end.difference(p.start), const Duration(hours: 2));
        }
      }
      // Dinlenmiş günde sabah ve akşam iki zirve.
      final rested = _curve();
      expect(rested.peaks, hasLength(2));
      expect(rested.peaks.first.end.isAfter(rested.dip.start), isFalse);
      expect(rested.peaks.last.start.isBefore(rested.dip.end), isFalse);
    });

    test('erken/geç uyanışla eğri aynı farkla kayar', () {
      final early = _curve(
        wake: DateTime(2026, 10, 22, 6),
        bedtime: DateTime(2026, 10, 22, 22),
      );
      final late = _curve(
        wake: DateTime(2026, 10, 22, 8),
        bedtime: DateTime(2026, 10, 23),
      );
      const shift = Duration(hours: 2);
      expect(late.dip.start.difference(early.dip.start), shift);
      for (var i = 0; i < early.peaks.length; i++) {
        expect(late.peaks[i].start.difference(early.peaks[i].start), shift);
      }
      expect(late.points.map((p) => p.value), early.points.map((p) => p.value));
    });

    test('sakinleşme = hedef yatış − 2 sa … hedef yatış', () {
      final c = _curve();
      expect(c.windDown.start, DateTime(2026, 10, 22, 21));
      expect(c.windDown.end, DateTime(2026, 10, 22, 23));
    });

    test('yatış uyanıştan önceyse 16 saatlik varsayılan gün', () {
      final c = _curve(bedtime: DateTime(2026, 10, 22, 6));
      expect(c.bedtime, DateTime(2026, 10, 22, 23));
    });

    test('upcoming: süren veya sıradaki pencere, sonra sakinleşme', () {
      final c = _curve();
      expect(c.upcoming(c.wake), c.highlights.first);
      expect(c.upcoming(c.dip.start), c.dip);
      expect(c.upcoming(c.windDown.start), c.windDown);
      expect(c.upcoming(c.bedtime), isNull);
    });
  });

  group('energyForToday', () {
    const settings = UserSettings(onboardingDone: true, bedtimeMinute: 23 * 60);
    final today = DateTime(2026, 10, 22);

    test('kayıt yoksa hedef uyanış ve hedef süreyle hesaplanır', () {
      final e = energyForToday(entries: [], settings: settings, today: today);
      expect(e.fromDefaults, isTrue);
      expect(e.curve.wake, DateTime(2026, 10, 22, 7));
      expect(e.curve.bedtime, DateTime(2026, 10, 22, 23));
    });

    test('dün gecenin kaydı uyanışı belirler', () {
      final e = energyForToday(
        entries: [
          SleepEntry(
            id: '2026-10-21',
            bedtime: DateTime(2026, 10, 21, 23, 30),
            wake: DateTime(2026, 10, 22, 6, 15),
          ),
        ],
        settings: settings,
        today: today,
      );
      expect(e.fromDefaults, isFalse);
      expect(e.curve.wake, DateTime(2026, 10, 22, 6, 15));
    });

    test('00:30 hedef yatış ertesi güne düşer', () {
      final e = energyForToday(
        entries: [],
        settings: settings.copyWith(bedtimeMinute: 30),
        today: today,
      );
      expect(e.curve.bedtime, DateTime(2026, 10, 23, 0, 30));
      expect(e.curve.lastCaffeine, DateTime(2026, 10, 22, 16, 30));
    });
  });
}
