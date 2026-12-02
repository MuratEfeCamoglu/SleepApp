import 'package:flutter/foundation.dart';
import 'package:uyku/features/energy/domain/energy_curve.dart';
import 'package:uyku/features/health/domain/health_snapshot.dart';
import 'package:uyku/features/settings/domain/user_settings.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';

/// Bugünün enerji eğrisi ve girdilerin nereden geldiği.
@immutable
class EnergyToday {
  const EnergyToday({required this.curve, required this.fromDefaults});

  final EnergyCurve curve;

  /// Dün gecenin kaydı yoktu; uyanış ve süre hedeflerden alındı.
  final bool fromDefaults;

  @override
  bool operator ==(Object other) =>
      other is EnergyToday &&
      other.curve == curve &&
      other.fromDefaults == fromDefaults;

  @override
  int get hashCode => Object.hash(curve, fromDefaults);
}

/// [day] günündeki gün içi [minute]; 12:00'den önceki saatler (ör. 00:30
/// yatış) ertesi güne düşer. `DateTime(y, m, d + 1)` yaz saatinden etkilenmez.
DateTime eveningClock(DateTime day, int minute) => DateTime(
  day.year,
  day.month,
  day.day + (minute < 12 * 60 ? 1 : 0),
  minute ~/ 60,
  minute % 60,
);

/// [today] için eğri girdileri: dün gecenin kaydı varsa uyanış ve toplam
/// uyku ondan, yoksa hedef uyanış ve hedef süre; uyku borcu son 14 geceden;
/// hedef yatış bu akşamın hedefidir.
EnergyToday energyForToday({
  required List<SleepEntry> entries,
  required UserSettings settings,
  required DateTime today,
}) {
  final day = dateOnly(today);
  final lastNight = addDays(day, -1);
  final key = nightKey(lastNight);
  SleepEntry? entry;
  for (final e in entries) {
    if (e.id == key) entry = e;
  }
  final wakeMinute = settings.wakeFor(lastNight);
  final wake =
      entry?.wake ??
      DateTime(day.year, day.month, day.day, wakeMinute ~/ 60, wakeMinute % 60);
  final debt = computeSleepDebt(
    entriesInWindow(entries, day, HealthRules.scoreNights),
    settings.goalMinutes,
  );
  final curve = computeEnergyCurve(
    wake: wake,
    targetBedtime: eveningClock(day, settings.bedtimeFor(day)),
    sleepDebtMinutes: debt,
    lastSleepMinutes: entry?.totalSleepMinutes ?? settings.goalMinutes,
    goalMinutes: settings.goalMinutes,
  );
  return EnergyToday(curve: curve, fromDefaults: entry == null);
}
