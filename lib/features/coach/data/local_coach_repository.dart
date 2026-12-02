import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uyku/features/coach/domain/coach_plan.dart';
import 'package:uyku/features/coach/domain/coach_repository.dart';

class LocalCoachRepository implements CoachRepository {
  LocalCoachRepository(this._prefs);

  static const storageKey = 'coach.v1';

  final SharedPreferences _prefs;

  @override
  CoachPlan? load() {
    final raw = _prefs.getString(storageKey);
    if (raw == null) return null;
    // Bozuk veya beklenmeyen biçimli kayıt açılışı çökertmemeli; yok say.
    try {
      return CoachPlan.tryFromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> save(CoachPlan plan) =>
      _prefs.setString(storageKey, jsonEncode(plan.toJson()));

  @override
  Future<void> clear() => _prefs.remove(storageKey);
}
