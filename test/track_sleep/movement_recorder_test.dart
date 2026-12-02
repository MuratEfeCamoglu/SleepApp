import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uyku/features/track_sleep/data/local_movement_repository.dart';
import 'package:uyku/features/track_sleep/data/movement_recorder.dart';
import 'package:uyku/features/track_sleep/domain/movement_repository.dart';

import 'movement_fakes.dart';

Future<LocalMovementRepository> _repo([
  Map<String, Object> initial = const {},
]) async {
  SharedPreferences.setMockInitialValues(initial);
  return LocalMovementRepository(await SharedPreferences.getInstance());
}

void main() {
  group('LocalMovementRepository', () {
    test('kaydet / oku / sil gidiş-dönüş', () async {
      final repo = await _repo();
      final night = MovementNight(
        start: DateTime(2026, 10, 20, 23, 5),
        counts: const [0, 3, -1, 12],
      );
      await repo.save('2026-10-20', night);
      expect(await repo.load('2026-10-20'), night);
      await repo.delete('2026-10-20');
      expect(await repo.load('2026-10-20'), isNull);
    });

    test(
      '90 geceden eski hareket verisi silinir, diğer anahtarlar kalır',
      () async {
        final repo = await _repo({'user_settings_v1': '{}'});
        final data = MovementNight(start: DateTime(2026), counts: const [1]);
        await repo.saveAll({
          '2026-10-20': data,
          '2026-07-23': data, // tam 90 gece önce: kalır
          '2026-07-22': data, // 91 gece: silinir
          '2025-01-01': data,
        });
        await repo.prune(DateTime(2026, 10, 21, 8));
        expect(await repo.load('2026-10-20'), isNotNull);
        expect(await repo.load('2026-07-23'), isNotNull);
        expect(await repo.load('2026-07-22'), isNull);
        expect(await repo.load('2025-01-01'), isNull);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('user_settings_v1'), '{}');

        await repo.clear();
        expect(prefs.getKeys(), {'user_settings_v1'});
      },
    );

    test('bozuk kayıt null döner', () async {
      final repo = await _repo({'movement.2026-10-20': 'bozuk'});
      expect(await repo.load('2026-10-20'), isNull);
    });
  });

  group('MovementCounter', () {
    test('eşik üstü büyüklük farkları dakikasına sayılır; boş dakika -1', () {
      final start = DateTime(2026, 10, 20, 23, 0, 40);
      final c = MovementCounter(start);
      expect(c.start, DateTime(2026, 10, 20, 23));
      final t0 = DateTime(2026, 10, 20, 23, 0, 50);
      c
        ..add(t0, 9.8)
        ..add(t0.add(const Duration(milliseconds: 100)), 10.3) // +0,5 sayılır
        ..add(t0.add(const Duration(milliseconds: 200)), 10.35) // eşik altı
        ..add(DateTime(2026, 10, 20, 23, 2, 1), 9) // boşluk: fark alınmaz
        ..add(DateTime(2026, 10, 20, 23, 2, 1, 100), 9.5);
      expect(c.snapshot(DateTime(2026, 10, 20, 23, 4)), [1, -1, 1, -1]);
    });
  });

  group('MovementRecorder', () {
    late FakeSensor sensor;
    late FakeWake wake;
    late MutableClock clock;
    late LocalMovementRepository repo;
    late MovementRecorder recorder;
    final start = DateTime(2026, 10, 20, 23);

    setUp(() async {
      sensor = FakeSensor();
      wake = FakeWake();
      clock = MutableClock(start);
      repo = await _repo();
      recorder = MovementRecorder(
        sensor: sensor,
        wake: wake,
        repository: repo,
        clock: clock,
      );
    });

    Future<void> sample(DateTime at, double value) async {
      clock.value = at;
      sensor.controller.add(value);
      await pumpEventQueue();
    }

    test(
      'başlayınca ekranı açık tutar ve dinler; stop ikisini kapatır',
      () async {
        await recorder.start(start);
        expect(recorder.isRecording, isTrue);
        expect(wake.on, isTrue);
        expect(sensor.controller.hasListener, isTrue);

        await sample(start.add(const Duration(seconds: 1)), 9.8);
        await sample(
          start.add(const Duration(seconds: 1, milliseconds: 100)),
          11,
        );
        await sample(start.add(const Duration(minutes: 2, seconds: 1)), 9.8);
        clock.value = start.add(const Duration(minutes: 3));
        final result = await recorder.stop();

        expect(recorder.isRecording, isFalse);
        expect(wake.on, isFalse);
        expect(sensor.controller.hasListener, isFalse);
        expect(result!.counts, [1, -1, 0]);
        expect(await repo.load(MovementRepository.liveKey), result);
        // İkinci stop zararsızdır.
        expect(await recorder.stop(), isNull);
        expect(wake.disabled, 1);
      },
    );

    test('uygulama yeniden açılınca aynı oturuma devam eder', () async {
      await repo.save(
        MovementRepository.liveKey,
        MovementNight(start: start, counts: const [4, 5]),
      );
      await recorder.start(start);
      await sample(start.add(const Duration(minutes: 3, seconds: 1)), 9.8);
      clock.value = start.add(const Duration(minutes: 4));
      final result = await recorder.stop();
      expect(result!.counts, [4, 5, -1, 0]);
    });

    test(
      'başlarken durdurulursa abone olmaz, ekran kilidi açık kalmaz',
      () async {
        final starting = recorder.start(start);
        await recorder.stop();
        await starting;
        expect(sensor.controller.hasListener, isFalse);
        expect(wake.on, isFalse);
      },
    );

    test('sensör yoksa hiç başlamaz', () async {
      final none = MovementRecorder(
        sensor: const NoopMovementSensor(),
        wake: wake,
        repository: repo,
        clock: clock,
      );
      await none.start(start);
      expect(none.isRecording, isFalse);
      expect(wake.enabled, 0);
    });
  });
}
