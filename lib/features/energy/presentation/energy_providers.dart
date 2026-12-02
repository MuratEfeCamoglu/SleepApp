import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uyku/features/energy/domain/energy_today.dart';
import 'package:uyku/features/settings/presentation/settings_controller.dart';
import 'package:uyku/features/sleep_log/presentation/sleep_log_providers.dart';

/// Bugünün enerji eğrisi: kayıtlardan, ayarlardan ve bugünden türer.
final FutureProvider<EnergyToday> energyTodayProvider =
    FutureProvider.autoDispose<EnergyToday>((ref) async {
      final entries = await ref.watch(sleepLogProvider.future);
      return energyForToday(
        entries: entries,
        settings: ref.watch(settingsControllerProvider),
        today: ref.watch(todayProvider),
      );
    });
