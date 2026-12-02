import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';
import 'package:uyku/features/sleep_log/presentation/sleep_log_providers.dart';

/// Kaydet ekranındaki taslak. Saatler yalnızca Uyku modundan gelir ve
/// değiştirilemez; kullanıcı yalnızca uyanış hissini ve etkenleri ekler.
@immutable
class LogDraft {
  const LogDraft({
    required this.entry,
    required this.mood,
    required this.factors,
    this.note = '',
    this.dreamKind,
    this.dreamEmotions = const {},
    this.latencyMinutes,
    this.awakenings,
    this.wasoMinutes,
  });

  factory LogDraft.fromEntry(SleepEntry e) => LogDraft(
    entry: e,
    mood: e.mood,
    factors: {...e.factors},
    note: e.note,
    dreamKind: e.dreamKind,
    dreamEmotions: {...e.dreamEmotions},
    latencyMinutes: e.latencyMinutes,
    awakenings: e.awakenings,
    wasoMinutes: e.wasoMinutes,
  );

  /// Sabah günlüğü sınırları ve adımları (ISKELET F11a).
  static const latencyMax = 180;
  static const latencyStep = 5;
  static const awakeningsMax = 10;
  static const awakeningsStep = 1;
  static const wasoMax = 240;
  static const wasoStep = 5;

  /// Uyku modunun kaydettiği gece.
  final SleepEntry entry;
  final WakeMood mood;
  final Set<SleepFactor> factors;
  final String note;
  final DreamKind? dreamKind;
  final Set<DreamEmotion> dreamEmotions;

  /// Sabah günlüğü; null = girilmedi.
  final int? latencyMinutes;
  final int? awakenings;
  final int? wasoMinutes;

  DateTime get night => entry.night;

  bool get hasAnyDiary =>
      latencyMinutes != null || awakenings != null || wasoMinutes != null;

  /// Günlük alanları kayıttakinden farklı mı (kullanıcı düzenledi mi)?
  bool get _diaryEdited =>
      latencyMinutes != entry.latencyMinutes ||
      awakenings != entry.awakenings ||
      wasoMinutes != entry.wasoMinutes;

  /// Ölçülen/hareketten kaynak korunur; değilse günlük girildiyse `diary`,
  /// girilmediyse `duration` (eski davranış). Hareketten doldurulmuş
  /// değerler düzenlenince ya da temizlenince artık kullanıcınındır.
  SleepEntry toEntry() {
    final next = entry.copyWith(
      diaryFromMovement:
          entry.diaryFromMovement && !_diaryEdited && hasAnyDiary,
      mood: mood,
      factors: SleepFactor.values.where(factors.contains).toList(),
      note: note.trim(),
      dreamKind: dreamKind,
      dreamEmotions: DreamEmotion.values.where(dreamEmotions.contains).toList(),
      latencyMinutes: latencyMinutes,
      awakenings: awakenings,
      wasoMinutes: wasoMinutes,
    );
    return switch (next.stageSource) {
      StageSource.movement || StageSource.health => next,
      StageSource.duration || StageSource.diary => next.copyWith(
        stageSource: next.hasDiary ? StageSource.diary : StageSource.duration,
      ),
    };
  }

  static const _unset = Object();

  /// [dreamKind] ve sabah günlüğü alanları için `null` vermek seçimi
  /// kaldırır; vermemek korur.
  LogDraft copyWith({
    WakeMood? mood,
    Set<SleepFactor>? factors,
    String? note,
    Object? dreamKind = _unset,
    Set<DreamEmotion>? dreamEmotions,
    Object? latencyMinutes = _unset,
    Object? awakenings = _unset,
    Object? wasoMinutes = _unset,
  }) => LogDraft(
    entry: entry,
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
  );

  /// Kayıtla aynı içerikte mi? ("Kaydedildi" durumu)
  bool matches(SleepEntry? e) => e != null && e == toEntry();

  /// Bekleyen rüya taslağını not alanına koyar; tür boşsa taslağınki,
  /// duygu mevcutlara eklenir.
  LogDraft withPendingDream(PendingDreamDraft p) => copyWith(
    note: p.note,
    dreamKind: dreamKind ?? p.kind,
    dreamEmotions: {...dreamEmotions, ?p.emotion},
  );
}

/// Rüya yorumundan gelen, henüz bir geceye bağlanamamış not (dün gecenin
/// uyku kaydı yoktu). Yalnızca bellekte tutulur; Kaydet ekranında notu boş
/// ilk gecenin not alanına dolar ve o gece kaydedilince temizlenir.
@immutable
class PendingDreamDraft {
  const PendingDreamDraft({required this.note, this.kind, this.emotion});

  final String note;
  final DreamKind? kind;
  final DreamEmotion? emotion;

  @override
  bool operator ==(Object other) =>
      other is PendingDreamDraft &&
      other.note == note &&
      other.kind == kind &&
      other.emotion == emotion;

  @override
  int get hashCode => Object.hash(note, kind, emotion);
}

/// Kısa ömürlü: autoDispose değildir ki yorum ekranı kapanınca da kalsın;
/// diske yazılmaz.
final NotifierProvider<PendingDreamDraftNotifier, PendingDreamDraft?>
pendingDreamDraftProvider =
    NotifierProvider<PendingDreamDraftNotifier, PendingDreamDraft?>(
      PendingDreamDraftNotifier.new,
    );

class PendingDreamDraftNotifier extends Notifier<PendingDreamDraft?> {
  @override
  PendingDreamDraft? build() => null;

  /// Boş not (ve tür/duygu yoksa) taslak bırakmaz.
  void set(PendingDreamDraft draft) {
    final note = draft.note.trim();
    if (note.isEmpty && draft.kind == null && draft.emotion == null) return;
    state = PendingDreamDraft(
      note: note,
      kind: draft.kind,
      emotion: draft.emotion,
    );
  }

  void clear() => state = null;
}

/// Kaydedilen gece; varsayılan dün akşam.
final NotifierProvider<LogNight, DateTime> logNightProvider =
    NotifierProvider.autoDispose<LogNight, DateTime>(LogNight.new);

class LogNight extends Notifier<DateTime> {
  @override
  DateTime build() => addDays(ref.watch(todayProvider), -1);

  void select(DateTime night) => state = dateOnly(night);
}

/// Seçili gecenin taslağı; o gece Uyku modu kullanılmadıysa null.
final NotifierProvider<LogEditor, LogDraft?> logEditorProvider =
    NotifierProvider.autoDispose<LogEditor, LogDraft?>(LogEditor.new);

class LogEditor extends Notifier<LogDraft?> {
  /// Taslak bekleyen rüya notuyla mı kuruldu (kaydedince temizlenir).
  bool _usesPending = false;

  @override
  LogDraft? build() {
    final night = ref.watch(logNightProvider);
    final stored = ref.watch(
      sleepLogProvider.select((v) => v.value?.forNight(night)),
    );
    final pending = ref.watch(pendingDreamDraftProvider);
    _usesPending = false;
    if (stored == null) return null;
    final draft = LogDraft.fromEntry(stored);
    // Notu olan geceyi ezmez; taslak notu boş bir geceyi bekler.
    if (pending == null || stored.note.trim().isNotEmpty) return draft;
    _usesPending = true;
    return draft.withPendingDream(pending);
  }

  void setMood(WakeMood mood) => state = state?.copyWith(mood: mood);

  void setNote(String note) => state = state?.copyWith(note: note);

  /// Tek seçim; seçili türe yeniden dokunmak seçimi kaldırır.
  void toggleDreamKind(DreamKind kind) {
    final draft = state;
    if (draft == null) return;
    state = draft.copyWith(dreamKind: draft.dreamKind == kind ? null : kind);
  }

  void toggleDreamEmotion(DreamEmotion emotion) {
    final draft = state;
    if (draft == null) return;
    final next = {...draft.dreamEmotions};
    if (!next.remove(emotion)) next.add(emotion);
    state = draft.copyWith(dreamEmotions: next);
  }

  /// Sabah günlüğü: değerler sınırlara kırpılır; null alanı temizler.
  void setLatency(int? minutes) => state = state?.copyWith(
    latencyMinutes: minutes?.clamp(0, LogDraft.latencyMax),
  );

  void setAwakenings(int? count) => state = state?.copyWith(
    awakenings: count?.clamp(0, LogDraft.awakeningsMax),
  );

  void setWaso(int? minutes) =>
      state = state?.copyWith(wasoMinutes: minutes?.clamp(0, LogDraft.wasoMax));

  void clearDiary() => state = state?.copyWith(
    latencyMinutes: null,
    awakenings: null,
    wasoMinutes: null,
  );

  void toggleFactor(SleepFactor factor) {
    final draft = state;
    if (draft == null) return;
    final next = {...draft.factors};
    if (!next.remove(factor)) next.add(factor);
    state = draft.copyWith(factors: next);
  }

  Future<void> save() async {
    final draft = state;
    if (draft == null) return;
    final usedPending = _usesPending;
    await ref.read(sleepLogProvider.notifier).save(draft.toEntry());
    if (usedPending && ref.mounted) {
      ref.read(pendingDreamDraftProvider.notifier).clear();
    }
  }
}
