import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uyku/core/providers/core_providers.dart';
import 'package:uyku/features/settings/data/local_settings_repository.dart';
import 'package:uyku/features/settings/domain/user_settings.dart';
import 'package:uyku/features/settings/presentation/settings_controller.dart';
import 'package:uyku/features/sleep_log/data/local_sleep_repository.dart';
import 'package:uyku/features/sleep_log/domain/movement_stages.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';
import 'package:uyku/features/sleep_log/presentation/sleep_log_providers.dart';
import 'package:uyku/features/track_sleep/domain/movement_repository.dart';
import 'package:uyku/features/track_sleep/presentation/movement_providers.dart';
import 'package:uyku/features/track_sleep/presentation/track_controller.dart';

import 'movement_fakes.dart';

final _start = DateTime(2026, 10, 20, 23);
final _wake = DateTime(2026, 10, 21, 7);

void main() {
  late FakeSensor sensor;
  late FakeWake wake;

  Future<ProviderContainer> container({
    bool movementTracking = true,
    List<SleepEntry> entries = const [],
    MovementNight? stored,
    String storedKey = MovementRepository.liveKey,
    Map<String, MovementNight> nights = const {},
  }) async {
    SharedPreferences.setMockInitialValues({
      LocalSettingsRepository.storageKey: jsonEncode(
        UserSettings(
          onboardingDone: true,
          trackingStart: _start,
          movementTracking: movementTracking,
        ).toJson(),
      ),
      LocalSleepRepository.storageKey: jsonEncode([
        for (final e in entries) e.toJson(),
      ]),
      if (stored != null) 'movement.$storedKey': jsonEncode(stored.toJson()),
      for (final e in nights.entries)
        'movement.${e.key}': jsonEncode(e.value.toJson()),
    });
    final prefs = await SharedPreferences.getInstance();
    sensor = FakeSensor();
    wake = FakeWake();
    final c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(MutableClock(_wake)),
        movementSensorProvider.overrideWithValue(sensor),
        screenWakeProvider.overrideWithValue(wake),
      ],
    );
    addTearDown(c.dispose);
    c.listen(trackControllerProvider, (_, _) {});
    await c.read(sleepLogProvider.future);
    return c;
  }

  final night = MovementNight(start: _start, counts: syntheticNight());
  final expected = MovementStageEstimator.estimate(night.counts)!;

  test('bitişte hareket verisi kayda işlenir (movement + günlük)', () async {
    final c = await container(stored: night);
    final result = await c.read(trackControllerProvider.notifier).finish();
    final entry = (result as TrackSaved).entry;
    expect(entry.id, '2026-10-20');
    expect(entry.stageSource, StageSource.movement);
    expect(entry.measuredStages, expected.stages);
    expect(entry.latencyMinutes, expected.latencyMinutes);
    expect(entry.wasoMinutes, expected.wasoMinutes);
    expect(stagesOf(entry), expected.stages);
    expect(c.read(sleepLogProvider).value!.single, entry);
    c.listen(nightMovementProvider(entry.id), (_, _) {});
    final movement = await c.read(nightMovementProvider(entry.id).future);
    expect(movement!.hypnogram, expected);
  });

  test('kullanıcının sabah günlüğü ve rüya alanları korunur', () async {
    final existing = SleepEntry(
      id: '2026-10-20',
      bedtime: DateTime(2026, 10, 20, 22),
      wake: DateTime(2026, 10, 21, 6),
      mood: WakeMood.great,
      note: 'Denizde yüzdüm',
      dreamKind: DreamKind.lucid,
      latencyMinutes: 5,
      wasoMinutes: 10,
      awakenings: 1,
    );
    final c = await container(stored: night, entries: [existing]);
    final entry =
        (await c.read(trackControllerProvider.notifier).finish() as TrackSaved)
            .entry;
    expect(entry.bedtime, _start);
    expect(entry.mood, WakeMood.great);
    expect(entry.dreamKind, DreamKind.lucid);
    expect(entry.latencyMinutes, 5);
    expect(entry.wasoMinutes, 10);
    expect(entry.awakenings, 1);
    expect(entry.stageSource, StageSource.movement);
  });

  test('V9: sağlıktan gelen kayıt hareketle ezilmez; hareket verisi '
      'saklanır', () async {
    final health = SleepEntry(
      id: '2026-10-20',
      bedtime: DateTime(2026, 10, 20, 23, 10),
      wake: DateTime(2026, 10, 21, 6, 50),
      mood: WakeMood.refreshed,
      latencyMinutes: 12,
      awakenings: 2,
      wasoMinutes: 20,
      stageSource: StageSource.health,
      measuredStages: const SleepStages(deep: 80, rem: 100, light: 228),
    );
    final c = await container(stored: night, entries: [health]);
    final result = await c.read(trackControllerProvider.notifier).finish();
    expect((result as TrackSaved).entry, health);
    expect(c.read(sleepLogProvider).value!.single, health);
    final repo = c.read(movementRepositoryProvider);
    expect(await repo.load(health.id), night);
    expect(await repo.load(MovementRepository.liveKey), isNull);
    expect(c.read(settingsControllerProvider).trackingStart, isNull);
    // Domain düzeyinde de: applyMovement sağlık kaydını değiştirmez.
    expect(applyMovement(health, expected), health);
  });

  test('hareket yoksa ya da takip kapalıysa eski tahmine düşer', () async {
    var c = await container();
    var entry =
        (await c.read(trackControllerProvider.notifier).finish() as TrackSaved)
            .entry;
    expect(entry.stageSource, StageSource.duration);
    expect(entry.measuredStages, isNull);
    expect(entry.latencyMinutes, isNull);

    c = await container(movementTracking: false, stored: night);
    entry =
        (await c.read(trackControllerProvider.notifier).finish() as TrackSaved)
            .entry;
    expect(entry.stageSource, StageSource.duration);
    final repo = c.read(movementRepositoryProvider);
    expect(await repo.load(MovementRepository.liveKey), isNull);
    expect(await repo.load(entry.id), isNull);
  });

  test('60 dk altı geçerli veri eski tahmine düşer', () async {
    final c = await container(
      stored: MovementNight(
        start: _start,
        counts: [...List.filled(50, 0), ...List.filled(400, -1)],
      ),
    );
    final entry =
        (await c.read(trackControllerProvider.notifier).finish() as TrackSaved)
            .entry;
    expect(entry.stageSource, StageSource.duration);
  });

  test(
    'Uyandım: kaydedici çalışıyorsa sensör ve ekran kilidi kapanır',
    () async {
      final c = await container();
      await c.read(movementRecorderProvider).start(_start);
      expect(sensor.controller.hasListener, isTrue);
      expect(wake.on, isTrue);
      await c.read(trackControllerProvider.notifier).finish();
      expect(sensor.controller.hasListener, isFalse);
      expect(wake.on, isFalse);
      expect(c.read(movementRecorderProvider).isRecording, isFalse);
    },
  );

  test('aynı gece yeniden takip: hareketten dolan günlük yeniden '
      'hesaplanır', () async {
    // Önceki oturum: hareketten doldurulmuş, çok uzun dalma/uyanık.
    final previous = SleepEntry(
      id: '2026-10-20',
      bedtime: DateTime(2026, 10, 20, 22),
      wake: DateTime(2026, 10, 21, 6),
      mood: WakeMood.refreshed,
      factors: const [SleepFactor.caffeine, SleepFactor.noise],
      note: 'Uçuyordum',
      dreamKind: DreamKind.recurring,
      dreamEmotions: const [DreamEmotion.joy, DreamEmotion.fear],
      latencyMinutes: 90,
      awakenings: 7,
      wasoMinutes: 120,
      stageSource: StageSource.movement,
      measuredStages: const SleepStages(deep: 10, rem: 10, light: 10),
      diaryFromMovement: true,
    );
    final c = await container(stored: night, entries: [previous]);
    final entry =
        (await c.read(trackControllerProvider.notifier).finish() as TrackSaved)
            .entry;
    expect(entry.latencyMinutes, expected.latencyMinutes);
    expect(entry.awakenings, expected.awakenings);
    expect(entry.wasoMinutes, expected.wasoMinutes);
    expect(entry.diaryFromMovement, isTrue);
    expect(entry.measuredStages, expected.stages);
    // Kullanıcı alanlarının tamamı korunur.
    expect(entry.mood, previous.mood);
    expect(entry.factors, previous.factors);
    expect(entry.note, previous.note);
    expect(entry.dreamKind, previous.dreamKind);
    expect(entry.dreamEmotions, previous.dreamEmotions);
    expect(entry.bedtime, _start);
    expect(entry.wake, _wake);
  });

  test('yeniden takipte hareket yetersizse eski hareket değerleri '
      'temizlenir', () async {
    final previous = SleepEntry(
      id: '2026-10-20',
      bedtime: _start,
      wake: _wake,
      latencyMinutes: 90,
      awakenings: 7,
      wasoMinutes: 120,
      stageSource: StageSource.movement,
      measuredStages: const SleepStages(deep: 10, rem: 10, light: 10),
      diaryFromMovement: true,
    );
    final c = await container(
      entries: [previous],
      // Önceki oturumun (22:00) gece anahtarındaki verisi; bu oturumun
      // (23:00) kaydedicisi veri üretmedi.
      nights: {
        '2026-10-20': MovementNight(
          start: DateTime(2026, 10, 20, 22),
          counts: night.counts,
        ),
      },
    );
    final entry =
        (await c.read(trackControllerProvider.notifier).finish() as TrackSaved)
            .entry;
    expect(entry.stageSource, StageSource.duration);
    expect(entry.measuredStages, isNull);
    expect(entry.latencyMinutes, isNull);
    expect(entry.wasoMinutes, isNull);
    expect(entry.awakenings, isNull);
    expect(entry.diaryFromMovement, isFalse);
    // Gecenin eski hareket verisi de geçersiz: hipnogram çizilmez.
    expect(await c.read(movementRepositoryProvider).load(entry.id), isNull);
  });

  test('tamamen hareketli gece kaydı movement yapmaz', () async {
    final c = await container(
      stored: MovementNight(start: _start, counts: List.filled(480, 80)),
    );
    final entry =
        (await c.read(trackControllerProvider.notifier).finish() as TrackSaved)
            .entry;
    expect(entry.stageSource, StageSource.duration);
    expect(entry.measuredStages, isNull);
    expect(entry.latencyMinutes, isNull);
    expect(entry.totalSleepMinutes, entry.durationMinutes);
  });

  test('gece yarısından sonra başlayan oturum aynı geceye yazılır', () async {
    final c = await container();
    final after = DateTime(2026, 10, 21, 0, 30);
    await c.read(settingsControllerProvider.notifier).startTracking(after);
    final counts = syntheticNight().sublist(0, 390);
    await c
        .read(movementRepositoryProvider)
        .save(
          MovementRepository.liveKey,
          MovementNight(start: after, counts: counts),
        );
    final entry =
        (await c.read(trackControllerProvider.notifier).finish() as TrackSaved)
            .entry;
    expect(entry.id, '2026-10-20');
    expect(entry.bedtime, after);
    expect(entry.stageSource, StageSource.movement);
    expect(
      await c.read(movementRepositoryProvider).load('2026-10-20'),
      MovementNight(start: after, counts: counts),
    );
  });

  test('iptal: kaydedici durur ve hareket verisi silinir', () async {
    final c = await container(stored: night);
    await c.read(movementRecorderProvider).start(_start);
    await c.read(trackControllerProvider.notifier).cancel();
    expect(wake.on, isFalse);
    expect(sensor.controller.hasListener, isFalse);
    expect(
      await c.read(movementRepositoryProvider).load(MovementRepository.liveKey),
      isNull,
    );
  });
}
