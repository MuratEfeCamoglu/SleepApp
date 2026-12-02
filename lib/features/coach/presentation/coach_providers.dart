import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uyku/core/providers/core_providers.dart';
import 'package:uyku/features/coach/data/local_coach_repository.dart';
import 'package:uyku/features/coach/domain/coach_plan.dart';
import 'package:uyku/features/coach/domain/coach_repository.dart';
import 'package:uyku/features/health/domain/health_snapshot.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';
import 'package:uyku/features/sleep_log/presentation/sleep_log_providers.dart';

final coachRepositoryProvider = Provider<CoachRepository>(
  (ref) => LocalCoachRepository(ref.watch(sharedPreferencesProvider)),
);

/// Uyku penceresi koçu programı; başlatılmadıysa null.
final coachProvider = NotifierProvider<CoachController, CoachPlan?>(
  CoachController.new,
);

class CoachController extends Notifier<CoachPlan?> {
  CoachRepository get _repo => ref.read(coachRepositoryProvider);

  @override
  CoachPlan? build() => ref.watch(coachRepositoryProvider).load();

  /// Programı bugünden başlatır.
  Future<void> start({
    required int windowMinutes,
    required int wakeMinute,
  }) async {
    final plan = CoachPlan(
      startDate: ref.read(todayProvider),
      wakeMinute: wakeMinute,
      windowHistory: List.unmodifiable([windowMinutes]),
    );
    state = plan;
    await _repo.save(plan);
  }

  /// Haftalık değerlendirmeyi uygular: önerilen pencereyle yeni hafta başlar.
  Future<void> applyReview(CoachWeekReview review) async {
    final plan = state;
    if (plan == null) return;
    final next = plan.withNextWindow(review.newWindowMinutes);
    state = next;
    await _repo.save(next);
  }

  Future<void> stop() async {
    state = null;
    await _repo.clear();
  }
}

/// Bugünden önceki 7 gecenin kayıtları (değerlendirme ve başlangıç).
final FutureProvider<List<SleepEntry>> coachLastNightsProvider =
    FutureProvider.autoDispose<List<SleepEntry>>((ref) async {
      final entries = await ref.watch(sleepLogProvider.future);
      return entriesInWindow(
        entries,
        ref.watch(todayProvider),
        CoachRules.reviewNights,
      );
    });
