import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uyku/features/sleep_log/domain/health_sleep_import.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';

/// Sağlık segmentlerini `healthsleep.<gece>` anahtarlarında JSON olarak
/// saklar.
class LocalHealthNightRepository implements HealthNightRepository {
  LocalHealthNightRepository(this._prefs);

  static const prefix = 'healthsleep.';

  final SharedPreferences _prefs;

  @override
  Future<List<HealthSleepSegment>?> load(String nightKey) async {
    final raw = _prefs.getString('$prefix$nightKey');
    if (raw == null) return null;
    try {
      return [
        for (final s in jsonDecode(raw) as List<dynamic>)
          HealthSleepSegment.fromJson(s as Map<String, dynamic>),
      ];
    } on Object {
      // Bozuk kayıt hipnogramı gizler; kayıt yine okunur.
      return null;
    }
  }

  @override
  Future<void> saveAll(Map<String, List<HealthSleepSegment>> nights) async {
    for (final e in nights.entries) {
      await _prefs.setString(
        '$prefix${e.key}',
        jsonEncode([for (final s in e.value) s.toJson()]),
      );
    }
  }

  Iterable<String> get _keys =>
      _prefs.getKeys().where((k) => k.startsWith(prefix)).toList();

  @override
  Future<void> clear() async {
    for (final k in _keys) {
      await _prefs.remove(k);
    }
  }

  @override
  Future<void> prune(DateTime today) async {
    final oldest = addDays(dateOnly(today), -HealthSleepRules.keepNights);
    for (final k in _keys) {
      final night = DateTime.tryParse(k.substring(prefix.length));
      if (night == null || night.isBefore(oldest)) await _prefs.remove(k);
    }
  }
}
