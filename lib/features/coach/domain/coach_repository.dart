import 'package:uyku/features/coach/domain/coach_plan.dart';

/// Uyku penceresi koçu programının kalıcı durumu.
abstract interface class CoachRepository {
  /// Kayıtlı program; yoksa veya bozuksa null.
  CoachPlan? load();

  Future<void> save(CoachPlan plan);

  Future<void> clear();
}
