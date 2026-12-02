import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:uyku/core/providers/core_providers.dart';
import 'package:uyku/features/premium/presentation/premium_providers.dart';
import 'package:uyku/features/settings/presentation/settings_controller.dart';
import 'package:uyku/features/sleep_log/presentation/sleep_log_providers.dart';
import 'package:uyku/features/track_sleep/data/local_sound_repository.dart';
import 'package:uyku/features/track_sleep/data/sound_level_recorder.dart';
import 'package:uyku/features/track_sleep/domain/sound_events.dart';
import 'package:uyku/features/track_sleep/domain/sound_repository.dart';

/// Varsayılan mikrofonsuz; `main` web dışında `RecordSoundLevelSource`
/// verir (testlerde sahte kaynak).
final soundLevelSourceProvider = Provider<SoundLevelSource>(
  (ref) => const NoopSoundLevelSource(),
);

final soundRepositoryProvider = Provider<SoundRepository>(
  (ref) => LocalSoundRepository(ref.watch(sharedPreferencesProvider)),
);

/// Uyku modu oturumu boyunca tek ölçer; kapanırken kesin durur. Ayar ve
/// premium başlarken okunur.
final soundLevelRecorderProvider = Provider<SoundLevelRecorder>((ref) {
  final recorder = SoundLevelRecorder(
    source: ref.watch(soundLevelSourceProvider),
    repository: ref.watch(soundRepositoryProvider),
    clock: ref.watch(clockProvider),
    isAllowed: () =>
        ref.read(settingsControllerProvider).nightSounds &&
        ref.read(isPremiumProvider),
  );
  ref.onDispose(recorder.stop);
  return recorder;
});

/// Bir gecenin ses seviyesi verisi ve ondan çıkan olaylar.
@immutable
class NightSounds {
  NightSounds({required this.data, required this.events})
    : summary = SoundSummary.of(events);

  final SoundNight data;
  final List<SoundEvent> events;
  final SoundSummary summary;

  /// Dakikanın içinde bulunduğu olayın türü; olay değilse null.
  SoundEventKind? kindAt(int minute) {
    for (final e in events) {
      if (e.contains(minute)) {
        // Horlama bölümü içindeki ayrı yüksek ses önceliklidir.
        if (e.kind != SoundEventKind.possibleSnoring) return e.kind;
      }
    }
    for (final e in events) {
      if (e.contains(minute)) return e.kind;
    }
    return null;
  }
}

/// Gece anahtarına göre ses verisi; ölçüm yoksa null.
final FutureProviderFamily<NightSounds?, String> nightSoundsProvider =
    FutureProvider.autoDispose.family<NightSounds?, String>((ref, key) async {
      ref.watch(sleepLogProvider);
      final data = await ref.watch(soundRepositoryProvider).load(key);
      if (data == null || !data.hasData) return null;
      return NightSounds(
        data: data,
        events: detectSoundEvents(data.peaks, data.means),
      );
    });
