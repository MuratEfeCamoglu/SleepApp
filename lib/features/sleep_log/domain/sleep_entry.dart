import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:uyku/features/sleep_log/domain/dream_tags.dart';
import 'package:uyku/features/sleep_log/domain/sleep_stages.dart';
import 'package:uyku/features/sleep_log/domain/stage_source.dart';

export 'package:uyku/features/sleep_log/domain/dream_tags.dart';
export 'package:uyku/features/sleep_log/domain/sleep_stages.dart';
export 'package:uyku/features/sleep_log/domain/stage_source.dart';

/// Uyanış hissi — Kaydet ekranındaki 5 chip, kötüden iyiye.
enum WakeMood { exhausted, tired, normal, refreshed, great }

/// Uykuyu etkileyen etkenler — Kaydet ekranındaki 7 chip.
enum SleepFactor {
  caffeine,
  alcohol,
  lateMeal,
  exercise,
  screen,
  stress,
  noise;

  /// Uykuyu olumsuz etkileyen etkenler.
  bool get isDisruptive => this != exercise;
}

/// Bir gecenin kaydı. Her geceye tek kayıt düşer; [id] gecenin tarihidir
/// (`2026-09-24`), böylece aynı geceyi yeniden kaydetmek üzerine yazar.
@immutable
class SleepEntry {
  const SleepEntry({
    required this.id,
    required this.bedtime,
    required this.wake,
    this.mood = WakeMood.normal,
    this.factors = const <SleepFactor>[],
    this.note = '',
    this.dreamKind,
    this.dreamEmotions = const <DreamEmotion>[],
    this.latencyMinutes,
    this.awakenings,
    this.wasoMinutes,
    this.stageSource = StageSource.duration,
    this.measuredStages,
    this.diaryFromMovement = false,
  });

  factory SleepEntry.fromJson(Map<String, dynamic> json) => SleepEntry(
    id: json['id'] as String,
    bedtime: DateTime.parse(json['bedtime'] as String),
    wake: DateTime.parse(json['wake'] as String),
    mood: WakeMood.values.asNameMap()[json['mood']] ?? WakeMood.normal,
    // Bilinmeyen değerler (ör. ileri sürümden gelen) sessizce atlanır.
    factors: [
      for (final e in json['factors'] as List<dynamic>? ?? const [])
        ?SleepFactor.values.asNameMap()[e],
    ],
    note: json['note'] as String? ?? '',
    dreamKind: DreamKind.values.asNameMap()[json['dreamKind']],
    dreamEmotions: [
      for (final e in json['dreamEmotions'] as List<dynamic>? ?? const [])
        ?DreamEmotion.values.asNameMap()[e],
    ],
    latencyMinutes: (json['latency'] as num?)?.toInt(),
    awakenings: (json['awakenings'] as num?)?.toInt(),
    wasoMinutes: (json['waso'] as num?)?.toInt(),
    stageSource:
        StageSource.values.asNameMap()[json['stageSource']] ??
        StageSource.duration,
    measuredStages: json['stages'] is Map<String, dynamic>
        ? SleepStages.fromJson(json['stages'] as Map<String, dynamic>)
        : null,
    diaryFromMovement: json['diaryFromMovement'] as bool? ?? false,
  );

  /// Kayıt, yatış ve uyanıştan geceyi hesaplayarak oluşturulur.
  factory SleepEntry.create({
    required DateTime bedtime,
    required DateTime wake,
    WakeMood mood = WakeMood.normal,
    List<SleepFactor> factors = const [],
  }) => SleepEntry(
    id: nightKey(nightOf(wake)),
    bedtime: bedtime,
    wake: wake,
    mood: mood,
    factors: factors,
  );

  final String id;
  final DateTime bedtime;
  final DateTime wake;
  final WakeMood mood;
  final List<SleepFactor> factors;

  /// Rüya günlüğü: sabah yazılan serbest not; boş olabilir.
  final String note;

  /// Rüya türü; seçilmediyse null.
  final DreamKind? dreamKind;

  /// Rüyada hissedilen duygular (enum sırasıyla); boş olabilir.
  final List<DreamEmotion> dreamEmotions;

  /// Sabah günlüğü: uykuya dalma süresi (dk); null = girilmedi.
  final int? latencyMinutes;

  /// Sabah günlüğü: gece kaç kez uyanıldı; null = girilmedi.
  final int? awakenings;

  /// Sabah günlüğü: dalıştan sonra toplam uyanık süre (dk); null = girilmedi.
  final int? wasoMinutes;

  /// Evrelerin kaynağı (bkz. [stagesOf]).
  final StageSource stageSource;

  /// Hareket veya sağlık kaynağından gelen evre toplamları; null ise evreler
  /// [totalSleepMinutes]'tan tahmin edilir.
  final SleepStages? measuredStages;

  /// Sabah günlüğü alanları ([latencyMinutes], [awakenings], [wasoMinutes])
  /// kullanıcıdan değil, Uyku modunun hareket tahmininden mi geldi? Aynı
  /// gece yeniden takip edilince bu değerler yeniden hesaplanır; kullanıcının
  /// girdiği değerler ise korunur.
  final bool diaryFromMovement;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'bedtime': bedtime.toIso8601String(),
    'wake': wake.toIso8601String(),
    'mood': mood.name,
    'factors': factors.map((e) => e.name).toList(),
    if (note.isNotEmpty) 'note': note,
    if (dreamKind != null) 'dreamKind': dreamKind!.name,
    if (dreamEmotions.isNotEmpty)
      'dreamEmotions': dreamEmotions.map((e) => e.name).toList(),
    if (latencyMinutes != null) 'latency': latencyMinutes,
    if (awakenings != null) 'awakenings': awakenings,
    if (wasoMinutes != null) 'waso': wasoMinutes,
    if (stageSource != StageSource.duration) 'stageSource': stageSource.name,
    if (measuredStages != null) 'stages': measuredStages!.toJson(),
    if (diaryFromMovement) 'diaryFromMovement': true,
  };

  static const _unset = Object();

  /// [dreamKind], sabah günlüğü alanları ve [measuredStages] için `null`
  /// vermek alanı temizler; vermemek korur.
  SleepEntry copyWith({
    String? id,
    DateTime? bedtime,
    DateTime? wake,
    WakeMood? mood,
    List<SleepFactor>? factors,
    String? note,
    Object? dreamKind = _unset,
    List<DreamEmotion>? dreamEmotions,
    Object? latencyMinutes = _unset,
    Object? awakenings = _unset,
    Object? wasoMinutes = _unset,
    StageSource? stageSource,
    Object? measuredStages = _unset,
    bool? diaryFromMovement,
  }) => SleepEntry(
    id: id ?? this.id,
    bedtime: bedtime ?? this.bedtime,
    wake: wake ?? this.wake,
    mood: mood ?? this.mood,
    factors: factors ?? this.factors,
    note: note ?? this.note,
    dreamKind: identical(dreamKind, _unset)
        ? this.dreamKind
        : dreamKind as DreamKind?,
    dreamEmotions: dreamEmotions ?? this.dreamEmotions,
    latencyMinutes: identical(latencyMinutes, _unset)
        ? this.latencyMinutes
        : latencyMinutes as int?,
    awakenings: identical(awakenings, _unset)
        ? this.awakenings
        : awakenings as int?,
    wasoMinutes: identical(wasoMinutes, _unset)
        ? this.wasoMinutes
        : wasoMinutes as int?,
    stageSource: stageSource ?? this.stageSource,
    measuredStages: identical(measuredStages, _unset)
        ? this.measuredStages
        : measuredStages as SleepStages?,
    diaryFromMovement: diaryFromMovement ?? this.diaryFromMovement,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SleepEntry &&
          other.id == id &&
          other.bedtime == bedtime &&
          other.wake == wake &&
          other.mood == mood &&
          listEquals(other.factors, factors) &&
          other.note == note &&
          other.dreamKind == dreamKind &&
          listEquals(other.dreamEmotions, dreamEmotions) &&
          other.latencyMinutes == latencyMinutes &&
          other.awakenings == awakenings &&
          other.wasoMinutes == wasoMinutes &&
          other.stageSource == stageSource &&
          other.measuredStages == measuredStages &&
          other.diaryFromMovement == diaryFromMovement;

  @override
  int get hashCode => Object.hash(
    id,
    bedtime,
    wake,
    mood,
    Object.hashAll(factors),
    note,
    dreamKind,
    Object.hashAll(dreamEmotions),
    latencyMinutes,
    awakenings,
    wasoMinutes,
    stageSource,
    measuredStages,
    diaryFromMovement,
  );

  @override
  String toString() =>
      'SleepEntry(id: $id, bedtime: $bedtime, wake: $wake, mood: $mood, '
      'factors: $factors, note: $note, dreamKind: $dreamKind, '
      'dreamEmotions: $dreamEmotions, latencyMinutes: $latencyMinutes, '
      'awakenings: $awakenings, wasoMinutes: $wasoMinutes, '
      'stageSource: $stageSource, measuredStages: $measuredStages, '
      'diaryFromMovement: $diaryFromMovement)';

  /// Yatakta geçen süre (dk): uyanış − yatış.
  int get durationMinutes => wake.difference(bedtime).inMinutes;

  /// Yatakta geçen süre; [durationMinutes] ile aynıdır.
  int get timeInBedMinutes => durationMinutes;

  /// Sabah günlüğünden dalma veya uyanık süresi girildi mi?
  bool get hasDiary => latencyMinutes != null || wasoMinutes != null;

  /// Kullanıcı sabah günlüğünden en az bir alanı kendisi girdi mi?
  /// (Hareketten doldurulan değerler sayılmaz.)
  bool get hasUserDiary =>
      !diaryFromMovement &&
      (latencyMinutes != null || awakenings != null || wasoMinutes != null);

  /// Toplam uyku (TST, dk): yatakta süre − dalma − uyanık; 0'ın altına
  /// inmez. Alanlar girilmediyse yatakta geçen süreye eşittir.
  int get totalSleepMinutes => !hasDiary
      ? durationMinutes
      : math.max(
          0,
          durationMinutes - (latencyMinutes ?? 0) - (wasoMinutes ?? 0),
        );

  /// Uyku verimi (%): TST / yatakta süre · 100, yuvarlanır. Dalma veya
  /// uyanık süre girilmediyse ya da süre 0 ise null.
  int? get efficiencyPercent {
    if (!hasDiary || durationMinutes <= 0) return null;
    return (totalSleepMinutes / durationMinutes * 100).round();
  }

  /// Gecenin başladığı akşamın tarihi ([id]'den).
  DateTime get night => DateTime.parse(id);
}

/// Uyanış anından gecenin (akşamın) tarihini bulur: 07:22 Cuma → Perşembe.
DateTime nightOf(DateTime wake) {
  final shifted = wake.subtract(const Duration(hours: 12));
  return DateTime(shifted.year, shifted.month, shifted.day);
}

/// Yalnızca tarih kısmı.
DateTime dateOnly(DateTime time) => DateTime(time.year, time.month, time.day);

/// `2026-09-24`
String nightKey(DateTime night) {
  final m = night.month.toString().padLeft(2, '0');
  final d = night.day.toString().padLeft(2, '0');
  return '${night.year}-$m-$d';
}

/// [day] tarihine gün ekler; yaz saati geçişlerinden etkilenmez.
DateTime addDays(DateTime day, int days) =>
    DateTime(day.year, day.month, day.day + days);

/// Bir gecenin evreleri — tek giriş noktası. Hareket veya sağlık kaynağından
/// saklanan toplamlar varsa onlar, yoksa toplam uykudan (TST) tahmin.
SleepStages stagesOf(SleepEntry entry) =>
    entry.measuredStages ?? StageEstimator.estimate(entry.totalSleepMinutes);
