import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';
import 'package:uyku/features/track_sleep/domain/sound_repository.dart';

/// Ses seviyesi verisini `sound.<gece>` anahtarlarında JSON olarak saklar;
/// süren oturum `sound.live`. Yalnız dakikalık sayılar yazılır.
class LocalSoundRepository implements SoundRepository {
  LocalSoundRepository(this._prefs);

  static const prefix = 'sound.';

  final SharedPreferences _prefs;

  @override
  Future<SoundNight?> load(String nightKey) async {
    final raw = _prefs.getString('$prefix$nightKey');
    if (raw == null) return null;
    try {
      return SoundNight.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      // Bozuk kayıt kartı gizler; uygulamayı bozmaz.
      return null;
    }
  }

  @override
  Future<void> save(String nightKey, SoundNight night) =>
      _prefs.setString('$prefix$nightKey', jsonEncode(night.toJson()));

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
    final oldest = addDays(dateOnly(today), -SoundRepository.keepNights);
    for (final k in _keys) {
      final suffix = k.substring(prefix.length);
      if (suffix == SoundRepository.liveKey) continue;
      final night = DateTime.tryParse(suffix);
      if (night == null || night.isBefore(oldest)) await _prefs.remove(k);
    }
  }
}
