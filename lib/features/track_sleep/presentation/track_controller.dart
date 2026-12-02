import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uyku/core/providers/core_providers.dart';
import 'package:uyku/features/settings/presentation/settings_controller.dart';
import 'package:uyku/features/sleep_log/domain/movement_stages.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';
import 'package:uyku/features/sleep_log/presentation/sleep_log_providers.dart';
import 'package:uyku/features/track_sleep/data/movement_recorder.dart';
import 'package:uyku/features/track_sleep/data/sound_level_recorder.dart';
import 'package:uyku/features/track_sleep/domain/movement_repository.dart';
import 'package:uyku/features/track_sleep/domain/sound_repository.dart';
import 'package:uyku/features/track_sleep/presentation/movement_providers.dart';
import 'package:uyku/features/track_sleep/presentation/sound_providers.dart';

/// Uyku modunun sonucu.
sealed class TrackResult {
  const TrackResult();
}

class TrackSaved extends TrackResult {
  const TrackSaved(this.entry);

  final SleepEntry entry;
}

class TrackTooShort extends TrackResult {
  const TrackTooShort();
}

/// Uyku modunu başlatır/bitirir. Başlangıç anı ayarlarda saklanır; uygulama
/// kapansa da sürer.
final NotifierProvider<TrackController, TrackResult?> trackControllerProvider =
    NotifierProvider.autoDispose<TrackController, TrackResult?>(
      TrackController.new,
    );

class TrackController extends Notifier<TrackResult?> {
  static const minMinutes = 20;

  @override
  TrackResult? build() => null;

  Future<void> start() => ref
      .read(settingsControllerProvider.notifier)
      .startTracking(ref.read(clockProvider).now());

  /// Oturumu kaydetmeden bitirir; hareket ve ses verisi de silinir.
  Future<void> cancel() async {
    await ref.read(movementRecorderProvider).stop();
    await ref.read(soundLevelRecorderProvider).stop();
    await ref
        .read(soundRepositoryProvider)
        .delete(SoundLevelRecorder.sessionKey);
    // Yalnız bu oturumun verisi silinir; gecenin önceki kaydı kalır.
    await ref
        .read(movementRepositoryProvider)
        .delete(MovementRecorder.sessionKey);
    await ref.read(settingsControllerProvider.notifier).stopTracking();
  }

  Future<TrackResult> finish() async {
    final start = ref.read(settingsControllerProvider).trackingStart;
    final now = ref.read(clockProvider).now();
    final settings = ref.read(settingsControllerProvider.notifier);
    final recorded = await ref.read(movementRecorderProvider).stop();
    final recordedSound = await ref.read(soundLevelRecorderProvider).stop();
    final soundRepo = ref.read(soundRepositoryProvider);
    if (start == null || now.difference(start).inMinutes < minMinutes) {
      // Kayıt açılmaz; bu oturumun hareket verisi de tutulmaz.
      await ref
          .read(movementRepositoryProvider)
          .delete(MovementRecorder.sessionKey);
      await soundRepo.delete(SoundLevelRecorder.sessionKey);
      await settings.stopTracking();
      return state = const TrackTooShort();
    }
    final night = nightOf(now);
    final log = ref.read(sleepLogProvider.notifier);
    final existing = (await ref.read(sleepLogProvider.future)).forNight(night);
    final repo = ref.read(movementRepositoryProvider);
    if (existing != null && existing.stageSource == StageSource.health) {
      // ISKELET V9: sağlık uygulamasının ölçtüğü gece hareket tahminiyle
      // ezilmez; hareket verisi yine saklanır, kayıt olduğu gibi kalır.
      final movement = await _movementFor(start, recorded);
      if (movement != null) await repo.save(existing.id, movement);
      await repo.delete(MovementRecorder.sessionKey);
      await _moveSound(start, recordedSound, existing.id);
      await settings.stopTracking();
      return state = TrackSaved(existing);
    }
    // Aynı gecenin önceki kaydı varsa uyanış hissi, etkenler, rüya ve
    // kullanıcının girdiği sabah günlüğü korunur; evreler ve önceki
    // oturumun hareketinden doldurulmuş günlük değerleri yeniden hesaplanır.
    final previous = existing == null || !existing.diaryFromMovement
        ? existing
        : existing.copyWith(
            latencyMinutes: null,
            awakenings: null,
            wasoMinutes: null,
            diaryFromMovement: false,
          );
    var entry =
        previous?.copyWith(
          bedtime: start,
          wake: now,
          stageSource: previous.hasDiary
              ? StageSource.diary
              : StageSource.duration,
          measuredStages: null,
        ) ??
        SleepEntry(id: nightKey(night), bedtime: start, wake: now);

    final movement = await _movementFor(start, recorded);
    final hypnogram =
        movement != null &&
            ref.read(settingsControllerProvider).movementTracking
        ? MovementStageEstimator.estimate(movement.counts)
        : null;
    // Gecenin önceki oturumdan kalan verisi artık geçersizdir: yenisiyle
    // değişir ya da (yetersiz veride) silinir.
    if (movement != null && hypnogram != null) {
      entry = applyMovement(entry, hypnogram);
      await repo.save(entry.id, movement);
    } else {
      await repo.delete(entry.id);
    }
    await repo.delete(MovementRecorder.sessionKey);
    await _moveSound(start, recordedSound, entry.id);
    await log.save(entry);
    await settings.stopTracking();
    return state = TrackSaved(entry);
  }

  /// Bu oturumun ses seviyesi verisini gece kimliğine taşır. Oturumda ölçüm
  /// yoksa gecenin önceki oturumdan kalan verisi de silinir (artık bu
  /// yatış/uyanışa ait değildir).
  Future<void> _moveSound(
    DateTime start,
    SoundNight? recorded,
    String nightId,
  ) async {
    final repo = ref.read(soundRepositoryProvider);
    final begin = SoundLevelRecorder.truncateToMinute(start);
    SoundNight? sound;
    for (final data in [
      recorded,
      await repo.load(SoundLevelRecorder.sessionKey),
    ]) {
      if (data != null && data.start == begin && data.hasData) {
        sound = data;
        break;
      }
    }
    if (sound != null) {
      await repo.save(nightId, sound);
    } else {
      await repo.delete(nightId);
    }
    await repo.delete(SoundLevelRecorder.sessionKey);
  }

  /// Kaydedicinin döndürdüğü ya da (uygulama yeniden açıldıysa) diskteki
  /// bu oturuma ait hareket verisi.
  Future<MovementNight?> _movementFor(
    DateTime start,
    MovementNight? recorded,
  ) async {
    final repo = ref.read(movementRepositoryProvider);
    final begin = MovementCounter.truncateToMinute(start);
    for (final data in [
      recorded,
      await repo.load(MovementRecorder.sessionKey),
      // Güncellemeden önce başlamış oturum gece anahtarında olabilir.
      await repo.load(MovementRecorder.keyFor(start)),
    ]) {
      if (data != null && data.start == begin) return data;
    }
    return null;
  }
}
