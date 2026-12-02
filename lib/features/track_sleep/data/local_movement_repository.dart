import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';
import 'package:uyku/features/track_sleep/domain/movement_repository.dart';

/// Hareket verisini `movement.<gece>` anahtarlarında JSON olarak saklar;
/// süren oturum `movement.live`.
class LocalMovementRepository implements MovementRepository {
  LocalMovementRepository(this._prefs);

  static const prefix = 'movement.';

  final SharedPreferences _prefs;

  @override
  Future<MovementNight?> load(String nightKey) async {
    final raw = _prefs.getString('$prefix$nightKey');
    if (raw == null) return null;
    try {
      return MovementNight.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      // Bozuk kayıt tahmini engellemez; eski tahmine düşülür.
      return null;
    }
  }

  @override
  Future<void> save(String nightKey, MovementNight night) =>
      _prefs.setString('$prefix$nightKey', jsonEncode(night.toJson()));

  @override
  Future<void> saveAll(Map<String, MovementNight> nights) async {
    for (final e in nights.entries) {
      await save(e.key, e.value);
    }
  }

  @override
  Future<void> delete(String nightKey) => _prefs.remove('$prefix$nightKey');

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
    final oldest = addDays(dateOnly(today), -MovementRepository.keepNights);
    for (final k in _keys) {
      final suffix = k.substring(prefix.length);
      if (suffix == MovementRepository.liveKey) continue;
      final night = DateTime.tryParse(suffix);
      if (night == null || night.isBefore(oldest)) await _prefs.remove(k);
    }
  }
}
