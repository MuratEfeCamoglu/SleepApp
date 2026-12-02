import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:uyku/core/providers/core_providers.dart';
import 'package:uyku/features/sleep_log/data/health_sleep_source.dart';
import 'package:uyku/features/sleep_log/data/local_health_night_repository.dart';
import 'package:uyku/features/sleep_log/domain/health_sleep_import.dart';
import 'package:uyku/features/sleep_log/domain/movement_stages.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';
import 'package:uyku/features/sleep_log/presentation/sleep_log_providers.dart';

/// Varsayılan no-op (web, test); `main` Android/iOS'ta paket kaynağıyla
/// override eder.
final healthSleepSourceProvider = Provider<HealthSleepSource>(
  (ref) => const NoopHealthSleepSource(),
);

final healthNightRepositoryProvider = Provider<HealthNightRepository>(
  (ref) => LocalHealthNightRepository(ref.watch(sharedPreferencesProvider)),
);

/// İçe aktarma durumu.
sealed class HealthImportState {
  const HealthImportState();
}

class HealthImportIdle extends HealthImportState {
  const HealthImportIdle();
}

/// Health Connect yüklü değil ya da güncellenmeli.
class HealthImportUnavailable extends HealthImportState {
  const HealthImportUnavailable({this.updateRequired = false});

  final bool updateRequired;
}

class HealthImportDenied extends HealthImportState {
  const HealthImportDenied();
}

class HealthImportImporting extends HealthImportState {
  const HealthImportImporting();
}

class HealthImportFailed extends HealthImportState {
  const HealthImportFailed();
}

@immutable
class HealthImportDone extends HealthImportState {
  const HealthImportDone({required this.count, required this.skipped});

  /// Yazılan gece sayısı.
  final int count;

  /// Kullanıcı üzerine yazmayı reddettiği için atlanan gece sayısı.
  final int skipped;

  @override
  bool operator ==(Object other) =>
      other is HealthImportDone &&
      other.count == count &&
      other.skipped == skipped;

  @override
  int get hashCode => Object.hash(count, skipped);
}

/// Çakışan gece sayısıyla sorulur; true ise mevcut kayıtların üzerine
/// yazılır.
typedef ConfirmOverwrite = Future<bool> Function(int conflicts);

final NotifierProvider<HealthImportController, HealthImportState>
healthImportControllerProvider =
    NotifierProvider.autoDispose<HealthImportController, HealthImportState>(
      HealthImportController.new,
    );

class HealthImportController extends Notifier<HealthImportState> {
  /// Son bu kadar gece içe aktarılır.
  static const nights = 30;

  @override
  HealthImportState build() => const HealthImportIdle();

  HealthSleepSource get _source => ref.read(healthSleepSourceProvider);

  /// İzin ister (kurulum adımı); Health Connect yoksa false.
  Future<bool> requestPermission() async {
    if (await _source.availability() != HealthAvailability.available) {
      return false;
    }
    return await _source.requestPermission();
  }

  Future<void> install() => _source.install();

  /// Son [nights] geceyi içe aktarır. Elle girilmiş veya hareketten
  /// tahmini kayıtların üzerine yazmadan önce [confirm] ile sorar; hayır
  /// denirse yalnız kaydı olmayan (ve daha önce sağlıktan gelen) geceler
  /// yazılır.
  Future<HealthImportState> run({required ConfirmOverwrite confirm}) async {
    if (state is HealthImportImporting) return state;
    final availability = await _source.availability();
    if (availability != HealthAvailability.available) {
      return state = HealthImportUnavailable(
        updateRequired: availability == HealthAvailability.updateRequired,
      );
    }
    if (!await _source.requestPermission()) {
      return state = const HealthImportDenied();
    }
    state = const HealthImportImporting();
    try {
      final now = ref.read(clockProvider).now();
      final today = dateOnly(now);
      final oldest = addDays(today, -nights);
      // İlk gecenin akşamından (öğlen) bugüne.
      final from = oldest.add(const Duration(hours: 12));
      final segments = await _source.fetch(from, now);
      final imported = healthNightsFromSegments(
        segments,
      ).where((n) => !n.entry.night.isBefore(oldest)).toList();

      final existing = await ref.read(sleepLogProvider.future);
      final byId = {for (final e in existing) e.id: e};
      final conflicts = imported
          .where(
            (n) =>
                byId[n.id] != null && needsOverwriteConfirmation(byId[n.id]!),
          )
          .length;
      final overwrite = conflicts == 0 || await confirm(conflicts);
      final write = [
        for (final n in imported)
          if (overwrite ||
              byId[n.id] == null ||
              !needsOverwriteConfirmation(byId[n.id]!))
            n,
      ];
      if (write.isNotEmpty) {
        final repo = ref.read(healthNightRepositoryProvider);
        await repo.saveAll({for (final n in write) n.id: n.segments});
        await repo.prune(today);
        await ref.read(sleepLogProvider.notifier).saveAll([
          for (final n in write) mergeHealthEntry(byId[n.id], n.entry),
        ]);
      }
      return state = HealthImportDone(
        count: write.length,
        skipped: imported.length - write.length,
      );
    } on Object {
      return state = const HealthImportFailed();
    }
  }
}

/// Sağlık kaynaklı bir gecenin hipnogramı.
@immutable
class HealthNightStages {
  const HealthNightStages({
    required this.start,
    required this.minutes,
    required this.stages,
  });

  final DateTime start;
  final List<SleepStage?> minutes;
  final SleepStages stages;
}

/// Gece anahtarına göre sağlık hipnogramı; kayıt sağlıktan değilse, evre
/// toplamı yoksa ya da segment saklanmadıysa null.
final FutureProviderFamily<HealthNightStages?, String> healthNightProvider =
    FutureProvider.autoDispose.family<HealthNightStages?, String>((
      ref,
      key,
    ) async {
      final entries = await ref.watch(sleepLogProvider.future);
      SleepEntry? entry;
      for (final e in entries) {
        if (e.id == key) entry = e;
      }
      final stages = entry?.measuredStages;
      if (entry == null ||
          entry.stageSource != StageSource.health ||
          stages == null) {
        return null;
      }
      final segments = await ref.watch(healthNightRepositoryProvider).load(key);
      if (segments == null || segments.isEmpty) return null;
      final start = segments.first.start;
      return HealthNightStages(
        start: start,
        minutes: hypnogramFromSegments(
          segments,
          start: start,
          minutes: segments.last.end.difference(start).inMinutes,
        ),
        stages: stages,
      );
    });
