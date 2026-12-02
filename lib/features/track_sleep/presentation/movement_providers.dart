import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:uyku/core/providers/core_providers.dart';
import 'package:uyku/features/sleep_log/domain/movement_stages.dart';
import 'package:uyku/features/sleep_log/presentation/sleep_log_providers.dart';
import 'package:uyku/features/track_sleep/data/local_movement_repository.dart';
import 'package:uyku/features/track_sleep/data/movement_recorder.dart';
import 'package:uyku/features/track_sleep/domain/movement_repository.dart';

/// Varsayılan sensörsüz; `main` web dışında gerçek ivmeölçerle override
/// eder (testlerde sahte akış verilir).
final movementSensorProvider = Provider<MovementSensor>(
  (ref) => const NoopMovementSensor(),
);

/// Varsayılan no-op; `main` web dışında `WakelockScreenWake` verir.
final screenWakeProvider = Provider<ScreenWake>(
  (ref) => const NoopScreenWake(),
);

final movementRepositoryProvider = Provider<MovementRepository>(
  (ref) => LocalMovementRepository(ref.watch(sharedPreferencesProvider)),
);

/// Uyku modu oturumu boyunca tek kaydedici; kapanırken kesin durur.
final movementRecorderProvider = Provider<MovementRecorder>((ref) {
  final recorder = MovementRecorder(
    sensor: ref.watch(movementSensorProvider),
    wake: ref.watch(screenWakeProvider),
    repository: ref.watch(movementRepositoryProvider),
    clock: ref.watch(clockProvider),
  );
  ref.onDispose(recorder.stop);
  return recorder;
});

/// Bir gecenin hareket verisi ve ondan çıkan hipnogram.
@immutable
class NightMovement {
  const NightMovement({required this.data, required this.hypnogram});

  final MovementNight data;
  final Hypnogram hypnogram;
}

/// Gece anahtarına göre hipnogram; veri yoksa ya da yetersizse null.
/// Kayıtlar değişince (ör. örnek veri) yeniden okunur.
final FutureProviderFamily<NightMovement?, String> nightMovementProvider =
    FutureProvider.autoDispose.family<NightMovement?, String>((ref, key) async {
      ref.watch(sleepLogProvider);
      final data = await ref.watch(movementRepositoryProvider).load(key);
      if (data == null) return null;
      final hypnogram = MovementStageEstimator.estimate(data.counts);
      return hypnogram == null
          ? null
          : NightMovement(data: data, hypnogram: hypnogram);
    });
