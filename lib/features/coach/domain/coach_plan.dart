import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';

/// Uyku penceresi koçu kuralları (ISKELET.md F13).
abstract final class CoachRules {
  /// Program süresi (hafta).
  static const programWeeks = 6;
  static const daysPerWeek = 7;

  /// Değerlendirilen gece sayısı.
  static const reviewNights = 7;

  /// Öneri için verimi girilmiş en az gece.
  static const minDiaryNights = 5;

  /// Ortalama verim bu ve üstündeyse pencere genişler.
  static const widenAt = 90;

  /// Ortalama verim bu ve üstündeyse (ve [widenAt] altında) pencere aynı kalır.
  static const keepAt = 85;

  /// Haftalık değişim (dk).
  static const stepMinutes = 15;

  /// Pencere alt sınırı (dk): 6 saat.
  static const minWindowMinutes = 360;
}

/// 6 haftalık program durumu. [windowHistory] her haftanın yatakta kalma
/// penceresidir (dk); son öğe bu haftanınkidir.
@immutable
class CoachPlan {
  const CoachPlan({
    required this.startDate,
    required this.wakeMinute,
    required this.windowHistory,
    this.active = true,
  });

  /// Bozuk veya eksik veride null.
  static CoachPlan? tryFromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final start = json['start'];
    final wake = json['wake'];
    final windows = json['windows'];
    final active = json['active'];
    if (start is! String || wake is! num || windows is! List<dynamic>) {
      return null;
    }
    final date = DateTime.tryParse(start);
    final history = <int>[
      for (final w in windows)
        if (w is num && w > 0) w.toInt(),
    ];
    if (date == null || history.isEmpty || history.length != windows.length) {
      return null;
    }
    return CoachPlan(
      startDate: dateOnly(date),
      wakeMinute: wake.toInt() % (24 * 60),
      windowHistory: List.unmodifiable(history),
      active: active is! bool || active,
    );
  }

  /// Programın başladığı gün.
  final DateTime startDate;

  /// Sabit uyanış (gün içi dakika).
  final int wakeMinute;

  /// Haftalık pencereler (dk); boş değildir.
  final List<int> windowHistory;
  final bool active;

  /// Bu haftanın penceresi (dk).
  int get windowMinutes => windowHistory.last;

  /// Önerilen yatış = sabit uyanış − pencere (gün içi dakika).
  int get bedtimeMinute =>
      ((wakeMinute - windowMinutes) % (24 * 60) + 24 * 60) % (24 * 60);

  /// Kaçıncı haftada (1…6).
  int get week => math.min(windowHistory.length, CoachRules.programWeeks);

  /// Başlangıçtan [today]'e geçen gün.
  int daysSinceStart(DateTime today) =>
      DateTime.utc(today.year, today.month, today.day)
          .difference(
            DateTime.utc(startDate.year, startDate.month, startDate.day),
          )
          .inDays;

  /// Bu haftanın 7 günü doldu mu?
  bool weekEnded(DateTime today) =>
      daysSinceStart(today) >= windowHistory.length * CoachRules.daysPerWeek;

  /// Haftalık değerlendirme zamanı geldi mi (son haftada değil)?
  bool reviewDue(DateTime today) =>
      active &&
      windowHistory.length < CoachRules.programWeeks &&
      weekEnded(today);

  /// 6. hafta da bittiyse program tamamlandı.
  bool completed(DateTime today) =>
      windowHistory.length >= CoachRules.programWeeks && weekEnded(today);

  /// Değerlendirmeye kalan gün (0 = bugün).
  int daysUntilReview(DateTime today) => math.max(
    0,
    windowHistory.length * CoachRules.daysPerWeek - daysSinceStart(today),
  );

  /// Haftalık değerlendirmenin sonucunu yeni hafta olarak ekler.
  CoachPlan withNextWindow(int minutes) =>
      copyWith(windowHistory: List.unmodifiable([...windowHistory, minutes]));

  Map<String, dynamic> toJson() => <String, dynamic>{
    'start': nightKey(startDate),
    'wake': wakeMinute,
    'windows': windowHistory,
    'active': active,
  };

  CoachPlan copyWith({
    DateTime? startDate,
    int? wakeMinute,
    List<int>? windowHistory,
    bool? active,
  }) => CoachPlan(
    startDate: startDate ?? this.startDate,
    wakeMinute: wakeMinute ?? this.wakeMinute,
    windowHistory: windowHistory ?? this.windowHistory,
    active: active ?? this.active,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CoachPlan &&
          other.startDate == startDate &&
          other.wakeMinute == wakeMinute &&
          listEquals(other.windowHistory, windowHistory) &&
          other.active == active;

  @override
  int get hashCode =>
      Object.hash(startDate, wakeMinute, Object.hashAll(windowHistory), active);

  @override
  String toString() =>
      'CoachPlan($startDate, wake: $wakeMinute, windows: $windowHistory, '
      'active: $active)';
}

enum CoachDecision { widen, keep, narrow, insufficientData }

/// Haftalık değerlendirme sonucu.
@immutable
class CoachWeekReview {
  const CoachWeekReview({
    required this.decision,
    required this.nightsWithData,
    required this.averageEfficiency,
    required this.currentWindowMinutes,
    required this.newWindowMinutes,
  });

  final CoachDecision decision;

  /// Son 7 gecede verimi girilmiş gece sayısı.
  final int nightsWithData;

  /// Ortalama verim (%); veri yetersizse null.
  final double? averageEfficiency;
  final int currentWindowMinutes;

  /// Sınırlara kırpılmış yeni pencere; veri yetersizse mevcut pencere.
  final int newWindowMinutes;

  bool get hasSuggestion => decision != CoachDecision.insufficientData;

  @override
  bool operator ==(Object other) =>
      other is CoachWeekReview &&
      other.decision == decision &&
      other.nightsWithData == nightsWithData &&
      other.averageEfficiency == averageEfficiency &&
      other.currentWindowMinutes == currentWindowMinutes &&
      other.newWindowMinutes == newWindowMinutes;

  @override
  int get hashCode => Object.hash(
    decision,
    nightsWithData,
    averageEfficiency,
    currentWindowMinutes,
    newWindowMinutes,
  );

  @override
  String toString() =>
      'CoachWeekReview($decision, nights: $nightsWithData, '
      'avg: $averageEfficiency, $currentWindowMinutes → $newWindowMinutes)';
}

/// Pencereyi [CoachRules.minWindowMinutes]…[goalMinutes] aralığına kırpar.
/// Hedef 6 saatin altındaysa üst sınır hedeftir.
int clampWindow(int minutes, int goalMinutes) {
  final upper = goalMinutes;
  final lower = math.min(CoachRules.minWindowMinutes, upper);
  return minutes.clamp(lower, upper);
}

/// Son 7 gecenin ortalama verimine göre öneri: ≥ %90 → +15 dk, %85–89 →
/// aynı, < %85 → −15 dk; 360 dk ile [goalMinutes] arasına kırpılır. Verimi
/// olan gece 5'ten azsa öneri yok.
CoachWeekReview reviewWeek({
  required List<SleepEntry> lastNights,
  required int currentWindowMinutes,
  required int goalMinutes,
}) {
  final sorted = [...lastNights]..sort((a, b) => a.night.compareTo(b.night));
  final recent = sorted.length > CoachRules.reviewNights
      ? sorted.sublist(sorted.length - CoachRules.reviewNights)
      : sorted;
  final values = [
    for (final e in recent)
      if (e.efficiencyPercent != null) e.efficiencyPercent!,
  ];
  if (values.length < CoachRules.minDiaryNights) {
    return CoachWeekReview(
      decision: CoachDecision.insufficientData,
      nightsWithData: values.length,
      averageEfficiency: null,
      currentWindowMinutes: currentWindowMinutes,
      newWindowMinutes: currentWindowMinutes,
    );
  }
  final average = values.reduce((a, b) => a + b) / values.length;
  final decision = average >= CoachRules.widenAt
      ? CoachDecision.widen
      : average >= CoachRules.keepAt
      ? CoachDecision.keep
      : CoachDecision.narrow;
  final delta = switch (decision) {
    CoachDecision.widen => CoachRules.stepMinutes,
    CoachDecision.narrow => -CoachRules.stepMinutes,
    _ => 0,
  };
  return CoachWeekReview(
    decision: decision,
    nightsWithData: values.length,
    averageEfficiency: average,
    currentWindowMinutes: currentWindowMinutes,
    newWindowMinutes: clampWindow(currentWindowMinutes + delta, goalMinutes),
  );
}

/// Başlangıç penceresi: son gecelerin ortalama toplam uykusu, 15 dk'ya
/// yuvarlanıp 360…[goalMinutes] aralığına kırpılır. Kayıt yoksa hedef.
int startingWindow({
  required List<SleepEntry> lastNights,
  required int goalMinutes,
}) {
  if (lastNights.isEmpty) return clampWindow(goalMinutes, goalMinutes);
  final total = lastNights.fold<int>(0, (sum, e) => sum + e.totalSleepMinutes);
  final average = total / lastNights.length;
  final rounded =
      (average / CoachRules.stepMinutes).round() * CoachRules.stepMinutes;
  return clampWindow(rounded, goalMinutes);
}
