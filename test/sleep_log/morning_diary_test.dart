import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uyku/core/providers/core_providers.dart';
import 'package:uyku/features/health/domain/health_snapshot.dart';
import 'package:uyku/features/sleep_log/data/local_sleep_repository.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';
import 'package:uyku/features/sleep_log/domain/sleep_quality.dart';
import 'package:uyku/features/sleep_log/presentation/log_editor.dart';
import 'package:uyku/features/sleep_log/presentation/sleep_log_providers.dart';
import 'package:uyku/features/sleep_summary/domain/today_summary.dart';

class _FixedClock extends Clock {
  const _FixedClock(this.value);

  final DateTime value;

  @override
  DateTime now() => value;
}

/// 8 saat yatakta (23:00 → 07:00).
final _base = SleepEntry(
  id: '2026-10-20',
  bedtime: DateTime(2026, 10, 20, 23),
  wake: DateTime(2026, 10, 21, 7),
);

void main() {
  group('SleepEntry sabah günlüğü (F11a)', () {
    test('eski JSON okunur; yeni alanlar null ve kaynak duration', () {
      final e = SleepEntry.fromJson(const {
        'id': '2026-10-20',
        'bedtime': '2026-10-20T23:00:00.000',
        'wake': '2026-10-21T07:00:00.000',
        'mood': 'great',
        'factors': ['caffeine'],
      });
      expect(e.latencyMinutes, isNull);
      expect(e.awakenings, isNull);
      expect(e.wasoMinutes, isNull);
      expect(e.stageSource, StageSource.duration);
      expect(e.measuredStages, isNull);
    });

    test('alanlar boşken JSON eski biçimdedir (yeni anahtar yok)', () {
      final json = _base.toJson();
      for (final k in ['latency', 'awakenings', 'waso', 'stageSource']) {
        expect(json.containsKey(k), isFalse, reason: k);
      }
      expect(json.containsKey('stages'), isFalse);
    });

    test('dolu alanlar ve ölçülen evreler JSON gidiş-dönüşünde korunur', () {
      final e = _base.copyWith(
        latencyMinutes: 20,
        awakenings: 2,
        wasoMinutes: 35,
        stageSource: StageSource.movement,
        measuredStages: const SleepStages(deep: 80, rem: 90, light: 255),
      );
      final back = SleepEntry.fromJson(
        jsonDecode(jsonEncode(e.toJson())) as Map<String, dynamic>,
      );
      expect(back, e);
      expect(back.hashCode, e.hashCode);
    });

    test('alanlar boşken TST = süre, verim null (eski davranış)', () {
      expect(_base.timeInBedMinutes, 480);
      expect(_base.totalSleepMinutes, 480);
      expect(_base.efficiencyPercent, isNull);
      // Yalnız uyanma sayısı verimi açmaz.
      expect(_base.copyWith(awakenings: 3).efficiencyPercent, isNull);
    });

    test('TST = süre − dalma − uyanık; verim yuvarlanmış tamsayı', () {
      final e = _base.copyWith(latencyMinutes: 20, wasoMinutes: 37);
      expect(e.totalSleepMinutes, 423);
      expect(e.efficiencyPercent, 88); // 423 / 480 = 88,1
      expect(_base.copyWith(latencyMinutes: 0).efficiencyPercent, 100);
    });

    test("TST 0'ın altına inmez; süre 0 ise verim null", () {
      final e = _base.copyWith(latencyMinutes: 180, wasoMinutes: 400);
      expect(e.totalSleepMinutes, 0);
      expect(e.efficiencyPercent, 0);
      final zero = _base.copyWith(wake: _base.bedtime, latencyMinutes: 10);
      expect(zero.efficiencyPercent, isNull);
    });

    test('copyWith null ile alanları temizler, vermemek korur', () {
      final e = _base.copyWith(
        latencyMinutes: 15,
        awakenings: 1,
        wasoMinutes: 10,
        measuredStages: const SleepStages(deep: 1, rem: 1, light: 1),
      );
      expect(e.copyWith(note: 'x').latencyMinutes, 15);
      final cleared = e.copyWith(
        latencyMinutes: null,
        awakenings: null,
        wasoMinutes: null,
        measuredStages: null,
      );
      expect(cleared.latencyMinutes, isNull);
      expect(cleared.awakenings, isNull);
      expect(cleared.wasoMinutes, isNull);
      expect(cleared.measuredStages, isNull);
    });

    test('stagesOf: ölçülen evreler > TST tahmini > süre tahmini', () {
      const measured = SleepStages(deep: 70, rem: 100, light: 250);
      expect(stagesOf(_base.copyWith(measuredStages: measured)), measured);
      final diary = _base.copyWith(latencyMinutes: 30, wasoMinutes: 30);
      expect(stagesOf(diary), StageEstimator.estimate(420));
      expect(stagesOf(diary).total, diary.totalSleepMinutes);
      expect(stagesOf(_base), StageEstimator.estimate(480));
    });

    test(
      'kalite ve sağlık hesapları alanlar boşken değişmez, doluyken TST',
      () {
        const goal = 480;
        expect(
          QualityClassifier.score(_base, goal),
          // 60·1 + normal(2)·10
          80,
        );
        final short = _base.copyWith(latencyMinutes: 120, wasoMinutes: 90);
        // TST 270 < 300 → uykusuz; süre 480 olsa da.
        expect(
          QualityClassifier.classify(short, goal),
          QualityCategory.sleepless,
        );
        expect(computeSleepDebt([_base], goal), 0);
        expect(computeSleepDebt([short], goal), 210);
      },
    );

    test('Bugün özeti evreleri stagesOf ile alır', () {
      final e = _base.copyWith(latencyMinutes: 30, wasoMinutes: 30);
      final s = TodaySummary.fromEntries(
        entries: [e],
        goalMinutes: 480,
        targetBedFor: (_) => 23 * 60,
        today: DateTime(2026, 10, 21),
      );
      expect(s.stages, StageEstimator.estimate(420));
    });
  });

  group('LogEditor sabah günlüğü', () {
    Future<ProviderContainer> container(SleepEntry stored) async {
      SharedPreferences.setMockInitialValues({
        LocalSleepRepository.storageKey: jsonEncode([stored.toJson()]),
      });
      final prefs = await SharedPreferences.getInstance();
      final c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(
            _FixedClock(DateTime(2026, 10, 21, 9)),
          ),
        ],
      );
      addTearDown(c.dispose);
      c.listen(logEditorProvider, (_, _) {});
      await c.read(sleepLogProvider.future);
      return c;
    }

    test('değerler sınırlara kırpılır, kaydedilince diary kaynağı', () async {
      final c = await container(_base);
      c.read(logEditorProvider.notifier)
        ..setLatency(500)
        ..setAwakenings(-3)
        ..setWaso(45);
      final draft = c.read(logEditorProvider)!;
      expect(draft.latencyMinutes, LogDraft.latencyMax);
      expect(draft.awakenings, 0);
      expect(draft.wasoMinutes, 45);

      final stored = c.read(sleepLogProvider).value!.single;
      expect(draft.matches(stored), isFalse);
      await c.read(logEditorProvider.notifier).save();
      final saved = c.read(sleepLogProvider).value!.single;
      expect(saved.stageSource, StageSource.diary);
      expect(saved.latencyMinutes, LogDraft.latencyMax);
      expect(c.read(logEditorProvider)!.matches(saved), isTrue);
    });

    test('Temizle alanları null yapar ve kaynak duration döner', () async {
      final c = await container(
        _base.copyWith(
          latencyMinutes: 10,
          wasoMinutes: 5,
          stageSource: StageSource.diary,
        ),
      );
      c.read(logEditorProvider.notifier).clearDiary();
      final entry = c.read(logEditorProvider)!.toEntry();
      expect(entry.latencyMinutes, isNull);
      expect(entry.wasoMinutes, isNull);
      expect(entry.stageSource, StageSource.duration);
    });

    test('hareket kaynağı günlük düzenlenince korunur', () async {
      final c = await container(
        _base.copyWith(
          latencyMinutes: 18,
          wasoMinutes: 22,
          stageSource: StageSource.movement,
          measuredStages: const SleepStages(deep: 90, rem: 100, light: 250),
        ),
      );
      final editor = c.read(logEditorProvider.notifier)..setLatency(25);
      expect(editor.state!.toEntry().stageSource, StageSource.movement);
      // Hiç değiştirilmemiş kayıt "Kaydedildi" görünür.
      editor.setLatency(18);
      expect(
        c
            .read(logEditorProvider)!
            .matches(c.read(sleepLogProvider).value!.single),
        isTrue,
      );
    });
    group('hareketten dolan günlük (kural)', () {
      final fromMovement = _base.copyWith(
        latencyMinutes: 18,
        awakenings: 2,
        wasoMinutes: 22,
        stageSource: StageSource.movement,
        measuredStages: const SleepStages(deep: 90, rem: 100, light: 250),
        diaryFromMovement: true,
      );

      test('dokunmadan kaydetmek değerleri hareketin sayar', () async {
        final c = await container(fromMovement);
        final editor = c.read(logEditorProvider.notifier)
          ..setMood(WakeMood.great);
        await editor.save();
        final saved = c.read(sleepLogProvider).value!.single;
        expect(saved.diaryFromMovement, isTrue);
        expect(saved.hasUserDiary, isFalse);
        expect(saved.mood, WakeMood.great);
      });

      test('düzenleyip kaydetmek değerleri kullanıcının yapar; kaynak ve '
          'ölçülen evreler korunur', () async {
        final c = await container(fromMovement);
        final editor = c.read(logEditorProvider.notifier)..setLatency(25);
        await editor.save();
        final saved = c.read(sleepLogProvider).value!.single;
        expect(saved.diaryFromMovement, isFalse);
        expect(saved.hasUserDiary, isTrue);
        expect(saved.latencyMinutes, 25);
        expect(saved.awakenings, 2);
        expect(saved.stageSource, StageSource.movement);
        expect(saved.measuredStages, fromMovement.measuredStages);
        expect(stagesOf(saved), fromMovement.measuredStages);
      });

      test(
        'Temizle hareket değerlerini siler; kaynak movement kalır',
        () async {
          final c = await container(fromMovement);
          final editor = c.read(logEditorProvider.notifier)..clearDiary();
          await editor.save();
          final saved = c.read(sleepLogProvider).value!.single;
          expect(saved.latencyMinutes, isNull);
          expect(saved.diaryFromMovement, isFalse);
          expect(saved.stageSource, StageSource.movement);
          expect(saved.toJson().containsKey('diaryFromMovement'), isFalse);
        },
      );

      test('JSON gidiş-dönüşü işareti korur; eski JSON false', () {
        expect(SleepEntry.fromJson(fromMovement.toJson()), fromMovement);
        expect(_base.toJson().containsKey('diaryFromMovement'), isFalse);
        expect(SleepEntry.fromJson(_base.toJson()).diaryFromMovement, isFalse);
      });
    });
  });
}
