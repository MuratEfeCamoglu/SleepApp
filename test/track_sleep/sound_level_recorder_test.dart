import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uyku/core/providers/core_providers.dart';
import 'package:uyku/features/premium/data/local_premium_repository.dart';
import 'package:uyku/features/settings/data/local_settings_repository.dart';
import 'package:uyku/features/settings/domain/user_settings.dart';
import 'package:uyku/features/sleep_log/presentation/sleep_log_providers.dart';
import 'package:uyku/features/track_sleep/data/local_sound_repository.dart';
import 'package:uyku/features/track_sleep/data/sound_level_recorder.dart';
import 'package:uyku/features/track_sleep/domain/sound_repository.dart';
import 'package:uyku/features/track_sleep/presentation/sound_providers.dart';
import 'package:uyku/features/track_sleep/presentation/track_controller.dart';

import 'movement_fakes.dart';
import 'sound_fakes.dart';

final _start = DateTime(2026, 10, 20, 23);

void main() {
  group('LocalSoundRepository', () {
    late LocalSoundRepository repo;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      repo = LocalSoundRepository(await SharedPreferences.getInstance());
    });

    test('kaydet / oku / sil; null dakikalar korunur', () async {
      final night = SoundNight(
        start: _start,
        means: const [-60, null, -55],
        peaks: const [-58, null, -40],
      );
      await repo.save('2026-10-20', night);
      expect(await repo.load('2026-10-20'), night);
      await repo.delete('2026-10-20');
      expect(await repo.load('2026-10-20'), isNull);
    });

    test('90 geceden eskisi silinir; süren oturum ve yeniler kalır', () async {
      final night = SoundNight(
        start: _start,
        means: const [-60],
        peaks: const [-58],
      );
      final today = DateTime(2026, 10, 21);
      await repo.save('2026-07-22', night); // 91 gece önce
      await repo.save('2026-07-23', night); // tam 90 gece önce
      await repo.save('2026-10-20', night);
      await repo.save(SoundRepository.liveKey, night);
      await repo.prune(today);
      expect(await repo.load('2026-07-22'), isNull);
      expect(await repo.load('2026-07-23'), isNotNull);
      expect(await repo.load('2026-10-20'), isNotNull);
      expect(await repo.load(SoundRepository.liveKey), isNotNull);
    });

    test('clear yalnız sound.* anahtarlarını siler', () async {
      SharedPreferences.setMockInitialValues({'movement.2026-10-20': '{}'});
      final prefs = await SharedPreferences.getInstance();
      repo = LocalSoundRepository(prefs);
      final night = SoundNight(
        start: _start,
        means: const [-60],
        peaks: const [-58],
      );
      await repo.save('2026-10-20', night);
      await repo.save(SoundRepository.liveKey, night);
      await repo.clear();
      expect(prefs.getKeys(), {'movement.2026-10-20'});
    });

    test('bozuk kayıt null döner', () async {
      SharedPreferences.setMockInitialValues({'sound.2026-10-20': '{bozuk'});
      repo = LocalSoundRepository(await SharedPreferences.getInstance());
      expect(await repo.load('2026-10-20'), isNull);
    });
  });

  group('SoundLevelRecorder', () {
    late FakeSoundSource source;
    late MutableClock clock;
    late LocalSoundRepository repo;
    late SharedPreferences prefs;
    var allowed = true;

    SoundLevelRecorder recorder() => SoundLevelRecorder(
      source: source,
      repository: repo,
      clock: clock,
      isAllowed: () => allowed,
    );

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      repo = LocalSoundRepository(prefs);
      source = FakeSoundSource();
      clock = MutableClock(_start.add(const Duration(seconds: 5)));
      allowed = true;
    });

    test('izin yoksa başlamaz; izin burada istenmez', () async {
      source.permission = false;
      final r = recorder();
      expect(await r.start(_start), isFalse);
      expect(source.listens, 0);
      expect(source.permissionRequests, 0);
      expect(r.recording.value, isFalse);
    });

    test(
      'premium değil / ayar kapalı (isAllowed false) ise başlamaz',
      () async {
        allowed = false;
        final r = recorder();
        expect(await r.start(_start), isFalse);
        expect(source.listens, 0);
      },
    );

    test('mikrofonsuz kaynakta başlamaz', () async {
      final r = SoundLevelRecorder(
        source: const NoopSoundLevelSource(),
        repository: repo,
        clock: clock,
        isAllowed: () => true,
      );
      expect(await r.start(_start), isFalse);
      expect(await r.stop(), isNull);
    });

    test('dakikalık ortalama/tepe yazar; stop aboneliği kapatır', () async {
      final r = recorder();
      expect(await r.start(_start), isTrue);
      expect(source.listening, isTrue);
      expect(r.recording.value, isTrue);
      source.controller
        ..add(-60)
        ..add(-50);
      await pumpEventQueue();
      clock.value = _start.add(const Duration(minutes: 2, seconds: 3));
      source.controller.add(-40);
      await pumpEventQueue();
      final live = await repo.load(SoundRepository.liveKey);
      expect(live!.start, _start);
      expect(live.means, [-55, null, -40]);
      expect(live.peaks, [-50, null, -40]);

      clock.value = _start.add(const Duration(minutes: 4));
      final data = await r.stop();
      expect(source.listening, isFalse);
      expect(source.cancels, 1);
      expect(r.recording.value, isFalse);
      expect(r.isRecording, isFalse);
      expect(data!.peaks, [-50, null, -40, null]);
      // Durduktan sonra gelen seviye yazılmaz.
      source.controller.add(-10);
      await pumpEventQueue();
      expect((await repo.load(SoundRepository.liveKey))!.peaks.last, isNull);
    });

    test('iptal hata verse de kaydedici kapanır ve veri döner', () async {
      source = FakeSoundSource(cancelError: true);
      final r = recorder();
      await r.start(_start);
      source.controller.add(-45);
      await pumpEventQueue();
      final data = await r.stop();
      expect(source.listening, isFalse);
      expect(r.isRecording, isFalse);
      expect(r.recording.value, isFalse);
      expect(data!.peaks.first, -45);
    });

    test('başlarken stop çağrılırsa hiç abone olmaz', () async {
      final r = recorder();
      final starting = r.start(_start);
      await r.stop();
      expect(await starting, isFalse);
      expect(source.listens, 0);
      expect(r.recording.value, isFalse);
    });

    test('yeniden açılınca aynı oturumun verisine devam eder', () async {
      await repo.save(
        SoundRepository.liveKey,
        SoundNight(start: _start, means: const [-61], peaks: const [-59]),
      );
      clock.value = _start.add(const Duration(minutes: 1, seconds: 1));
      final r = recorder();
      await r.start(_start);
      source.controller.add(-30);
      await pumpEventQueue();
      final live = await repo.load(SoundRepository.liveKey);
      expect(live!.means, [-61, -30]);
      await r.stop();
    });

    test('diske yalnız seviye sayıları yazılır (ses verisi yok)', () async {
      final r = recorder();
      await r.start(_start);
      for (var i = 0; i < 50; i++) {
        clock.value = _start.add(Duration(seconds: i * 7));
        source.controller.add(-60.0 + i % 9);
        await pumpEventQueue();
      }
      await r.stop();
      expect(prefs.getKeys(), {'sound.${SoundRepository.liveKey}'});
      final json =
          jsonDecode(prefs.getString('sound.${SoundRepository.liveKey}')!)
              as Map<String, dynamic>;
      expect(json.keys.toSet(), {'start', 'mean', 'peak'});
      for (final key in ['mean', 'peak']) {
        for (final v in json[key] as List<dynamic>) {
          expect(v == null || (v is int && v <= 0 && v >= -160), isTrue);
        }
      }
    });
  });

  group('kod incelemesi: gerçek kaynak dosyaya ses yazmaz', () {
    test('yalnız startStream; dosya yolu, dart:io ve File yok', () {
      final src = File(
        'lib/features/track_sleep/data/sound_level_recorder.dart',
      ).readAsStringSync();
      expect(src, contains('startStream('));
      expect(RegExp(r'\.start\(').hasMatch(src), isFalse);
      expect(src.contains('path:'), isFalse);
      expect(src.contains('dart:io'), isFalse);
      expect(src.contains('File('), isFalse);
      expect(src.contains('path_provider'), isFalse);
    });
  });

  group('TrackController ile ses verisi', () {
    late FakeSoundSource source;

    Future<ProviderContainer> container({
      bool premium = true,
      bool nightSounds = true,
    }) async {
      SharedPreferences.setMockInitialValues({
        LocalSettingsRepository.storageKey: jsonEncode(
          UserSettings(
            onboardingDone: true,
            trackingStart: _start,
            nightSounds: nightSounds,
          ).toJson(),
        ),
        if (premium)
          LocalPremiumRepository.storageKey: jsonEncode({
            'active': true,
            'source': 'debug',
          }),
      });
      final prefs = await SharedPreferences.getInstance();
      source = FakeSoundSource();
      final c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(
            MutableClock(_start.add(const Duration(minutes: 1))),
          ),
          soundLevelSourceProvider.overrideWithValue(source),
        ],
      );
      addTearDown(c.dispose);
      c.listen(trackControllerProvider, (_, _) {});
      await c.read(sleepLogProvider.future);
      return c;
    }

    void wakeAt(ProviderContainer c, DateTime t) =>
        (c.read(clockProvider) as MutableClock).value = t;

    test('premium değilse ölçer başlamaz', () async {
      final c = await container(premium: false);
      expect(await c.read(soundLevelRecorderProvider).start(_start), isFalse);
      expect(source.listens, 0);
    });

    test('ayar kapalıysa ölçer başlamaz', () async {
      final c = await container(nightSounds: false);
      expect(await c.read(soundLevelRecorderProvider).start(_start), isFalse);
    });

    test('Uyandım: veri gece anahtarına taşınır, mikrofon kapanır', () async {
      final c = await container();
      expect(await c.read(soundLevelRecorderProvider).start(_start), isTrue);
      source.controller.add(-50);
      await pumpEventQueue();
      wakeAt(c, DateTime(2026, 10, 21, 7));
      await c.read(trackControllerProvider.notifier).finish();
      expect(source.listening, isFalse);
      final repo = c.read(soundRepositoryProvider);
      expect(await repo.load(SoundRepository.liveKey), isNull);
      final night = await repo.load('2026-10-20');
      expect(night!.peaks[1], -50);
      c.listen(nightSoundsProvider('2026-10-20'), (_, _) {});
      final sounds = await c.read(nightSoundsProvider('2026-10-20').future);
      expect(sounds, isNotNull);
    });

    test('iptal: mikrofon kapanır, oturum verisi silinir', () async {
      final c = await container();
      await c.read(soundLevelRecorderProvider).start(_start);
      source.controller.add(-50);
      await pumpEventQueue();
      await c.read(trackControllerProvider.notifier).cancel();
      expect(source.listening, isFalse);
      final repo = c.read(soundRepositoryProvider);
      expect(await repo.load(SoundRepository.liveKey), isNull);
      expect(await repo.load('2026-10-20'), isNull);
    });

    test('çok kısa oturum: veri tutulmaz', () async {
      final c = await container();
      await c.read(soundLevelRecorderProvider).start(_start);
      source.controller.add(-50);
      await pumpEventQueue();
      wakeAt(c, _start.add(const Duration(minutes: 5)));
      final result = await c.read(trackControllerProvider.notifier).finish();
      expect(result, isA<TrackTooShort>());
      expect(source.listening, isFalse);
      final repo = c.read(soundRepositoryProvider);
      expect(await repo.load(SoundRepository.liveKey), isNull);
      expect(await repo.load('2026-10-20'), isNull);
    });
  });
}
