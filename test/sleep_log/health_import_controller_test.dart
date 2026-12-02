import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uyku/core/providers/core_providers.dart';
import 'package:uyku/core/strings/app_strings.dart';
import 'package:uyku/core/theme/app_theme.dart';
import 'package:uyku/features/settings/presentation/settings_screen.dart';
import 'package:uyku/features/sleep_log/data/health_sleep_source.dart';
import 'package:uyku/features/sleep_log/data/local_sleep_repository.dart';
import 'package:uyku/features/sleep_log/domain/health_sleep_import.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';
import 'package:uyku/features/sleep_log/presentation/health_import_controller.dart';
import 'package:uyku/features/sleep_log/presentation/sleep_log_providers.dart';

import '../track_sleep/movement_fakes.dart';

const AppStrings _s = AppStrings.instance;

final _now = DateTime(2026, 10, 21, 9);

class FakeHealthSource implements HealthSleepSource {
  FakeHealthSource({
    this.availabilityValue = HealthAvailability.available,
    this.granted = true,
    this.segments = const [],
    this.fails = false,
  });

  HealthAvailability availabilityValue;
  bool granted;
  List<HealthSleepSegment> segments;
  bool fails;
  int permissionRequests = 0;
  int installs = 0;
  (DateTime, DateTime)? fetched;

  @override
  HealthPlatform get platform => HealthPlatform.healthConnect;

  @override
  Future<HealthAvailability> availability() async => availabilityValue;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return granted;
  }

  @override
  Future<List<HealthSleepSegment>> fetch(DateTime from, DateTime to) async {
    fetched = (from, to);
    if (fails) throw StateError('okuma hatası');
    return segments;
  }

  @override
  Future<void> install() async => installs++;
}

HealthSleepSegment _seg(DateTime start, int minutes, HealthSleepKind kind) =>
    HealthSleepSegment(
      start: start,
      end: start.add(Duration(minutes: minutes)),
      kind: kind,
    );

/// 18, 19 ve 20 Ekim geceleri (evreli).
final List<HealthSleepSegment> _segments = [
  for (final day in [18, 19, 20]) ...[
    _seg(DateTime(2026, 10, day, 23), 120, HealthSleepKind.light),
    _seg(DateTime(2026, 10, day + 1, 1), 90, HealthSleepKind.deep),
    _seg(DateTime(2026, 10, day + 1, 2, 30), 15, HealthSleepKind.awake),
    _seg(DateTime(2026, 10, day + 1, 2, 45), 200, HealthSleepKind.rem),
  ],
];

final _manual = SleepEntry(
  id: '2026-10-19',
  bedtime: DateTime(2026, 10, 19, 22),
  wake: DateTime(2026, 10, 20, 6),
  mood: WakeMood.great,
  note: 'Uçuyordum',
);

final _movement = SleepEntry(
  id: '2026-10-20',
  bedtime: DateTime(2026, 10, 20, 22, 30),
  wake: DateTime(2026, 10, 21, 6, 30),
  stageSource: StageSource.movement,
  measuredStages: const SleepStages(deep: 60, rem: 90, light: 300),
);

Future<Map<String, Object>> _prefs(List<SleepEntry> entries) async => {
  LocalSleepRepository.storageKey: jsonEncode([
    for (final e in entries) e.toJson(),
  ]),
};

void main() {
  late FakeHealthSource source;

  Future<ProviderContainer> container({
    List<SleepEntry> entries = const [],
  }) async {
    SharedPreferences.setMockInitialValues(await _prefs(entries));
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(MutableClock(_now)),
        healthSleepSourceProvider.overrideWithValue(source),
      ],
    );
    addTearDown(c.dispose);
    c.listen(healthImportControllerProvider, (_, _) {});
    await c.read(sleepLogProvider.future);
    return c;
  }

  Future<bool> never(int _) async => fail('onay sorulmamalıydı');

  test('Health Connect yok: unavailable, izin istenmez, kayıt '
      'değişmez', () async {
    source = FakeHealthSource(
      availabilityValue: HealthAvailability.notInstalled,
      segments: _segments,
    );
    final c = await container(entries: [_manual]);
    final result = await c
        .read(healthImportControllerProvider.notifier)
        .run(confirm: never);
    expect(result, isA<HealthImportUnavailable>());
    expect((result as HealthImportUnavailable).updateRequired, isFalse);
    expect(source.permissionRequests, 0);
    expect(c.read(sleepLogProvider).value, [_manual]);

    source.availabilityValue = HealthAvailability.updateRequired;
    final again = await c
        .read(healthImportControllerProvider.notifier)
        .run(confirm: never);
    expect((again as HealthImportUnavailable).updateRequired, isTrue);

    await c.read(healthImportControllerProvider.notifier).install();
    expect(source.installs, 1);
  });

  test('izin reddi: denied, çökme yok, veri okunmaz', () async {
    source = FakeHealthSource(granted: false, segments: _segments);
    final c = await container(entries: [_manual]);
    final result = await c
        .read(healthImportControllerProvider.notifier)
        .run(confirm: never);
    expect(result, isA<HealthImportDenied>());
    expect(c.read(healthImportControllerProvider), isA<HealthImportDenied>());
    expect(source.fetched, isNull);
    expect(c.read(sleepLogProvider).value, [_manual]);
  });

  test('okuma hatası: failed, kayıt değişmez', () async {
    source = FakeHealthSource(fails: true);
    final c = await container(entries: [_manual]);
    final result = await c
        .read(healthImportControllerProvider.notifier)
        .run(confirm: never);
    expect(result, isA<HealthImportFailed>());
    expect(c.read(sleepLogProvider).value, [_manual]);
  });

  test('çakışma yoksa sormadan yazar; son 30 gece aralığı okunur', () async {
    source = FakeHealthSource(segments: _segments);
    final c = await container();
    final result = await c
        .read(healthImportControllerProvider.notifier)
        .run(confirm: never);
    expect(result, const HealthImportDone(count: 3, skipped: 0));
    final entries = c.read(sleepLogProvider).value!;
    expect(entries.map((e) => e.id), [
      '2026-10-18',
      '2026-10-19',
      '2026-10-20',
    ]);
    expect(entries.every((e) => e.stageSource == StageSource.health), isTrue);
    expect(
      entries.last.measuredStages,
      const SleepStages(deep: 90, rem: 200, light: 120),
    );
    expect(entries.last.wasoMinutes, 15);
    expect(source.fetched!.$1, DateTime(2026, 9, 21, 12));
    expect(source.fetched!.$2, _now);

    // Segmentler saklanır; hipnogram sağlık verisinden.
    c.listen(healthNightProvider('2026-10-20'), (_, _) {});
    final night = await c.read(healthNightProvider('2026-10-20').future);
    expect(night!.start, DateTime(2026, 10, 20, 23));
    expect(night.stages, entries.last.measuredStages);
    expect(night.minutes.length, entries.last.durationMinutes);
  });

  test('onay evet: elle ve hareket kayıtlarının saatleri/evreleri '
      'değişir, uyanış hissi ve not korunur', () async {
    source = FakeHealthSource(segments: _segments);
    final c = await container(entries: [_manual, _movement]);
    int? asked;
    final result = await c
        .read(healthImportControllerProvider.notifier)
        .run(
          confirm: (n) async {
            asked = n;
            return true;
          },
        );
    expect(asked, 2);
    expect(result, const HealthImportDone(count: 3, skipped: 0));
    final entries = c.read(sleepLogProvider).value!;
    final manual = entries.forNight(DateTime(2026, 10, 19))!;
    expect(manual.stageSource, StageSource.health);
    expect(manual.bedtime, DateTime(2026, 10, 19, 23));
    expect(manual.mood, WakeMood.great);
    expect(manual.note, 'Uçuyordum');
    final movement = entries.forNight(DateTime(2026, 10, 20))!;
    expect(movement.stageSource, StageSource.health);
    expect(
      movement.measuredStages,
      const SleepStages(deep: 90, rem: 200, light: 120),
    );
  });

  test('onay hayır: yalnız kaydı olmayan geceler eklenir', () async {
    source = FakeHealthSource(segments: _segments);
    final c = await container(entries: [_manual, _movement]);
    final result = await c
        .read(healthImportControllerProvider.notifier)
        .run(confirm: (_) async => false);
    expect(result, const HealthImportDone(count: 1, skipped: 2));
    final entries = c.read(sleepLogProvider).value!;
    expect(
      entries.forNight(DateTime(2026, 10, 18))!.stageSource,
      StageSource.health,
    );
    expect(entries.forNight(DateTime(2026, 10, 19)), _manual);
    expect(entries.forNight(DateTime(2026, 10, 20)), _movement);
    final repo = c.read(healthNightRepositoryProvider);
    expect(await repo.load('2026-10-19'), isNull);
    expect(await repo.load('2026-10-18'), isNotNull);
  });

  test('daha önce sağlıktan gelen gece sormadan yenilenir', () async {
    source = FakeHealthSource(segments: _segments);
    final previous = _movement.copyWith(
      stageSource: StageSource.health,
      note: 'Rüya',
    );
    final c = await container(entries: [previous]);
    final result = await c
        .read(healthImportControllerProvider.notifier)
        .run(confirm: never);
    expect(result, const HealthImportDone(count: 3, skipped: 0));
    final updated = c
        .read(sleepLogProvider)
        .value!
        .forNight(DateTime(2026, 10, 20))!;
    expect(updated.bedtime, DateTime(2026, 10, 20, 23));
    expect(updated.note, 'Rüya');
  });

  group('Ayarlar satırı', () {
    Future<void> pump(WidgetTester tester, HealthSleepSource src) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final router = GoRouter(
        initialLocation: '/settings',
        routes: [
          GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            healthSleepSourceProvider.overrideWithValue(src),
          ],
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              disableAnimations: true,
            ),
            child: MaterialApp.router(
              theme: AppTheme.light,
              locale: AppStrings.locale,
              localizationsDelegates: AppStrings.localizationsDelegates,
              supportedLocales: AppStrings.supportedLocales,
              routerConfig: router,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('sağlık uygulaması olmayan platformda satır yok', (
      tester,
    ) async {
      await pump(tester, const NoopHealthSleepSource());
      expect(find.text(_s.healthImport_row), findsNothing);
    });

    testWidgets('Android: satır "Health Connect"; izin reddinde açıklama', (
      tester,
    ) async {
      source = FakeHealthSource(granted: false);
      await pump(tester, source);
      await tester.scrollUntilVisible(
        find.text(_s.healthImport_row),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(_s.healthImport_healthConnect), findsOneWidget);
      await tester.tap(find.text(_s.healthImport_row));
      await tester.pumpAndSettle();
      expect(find.text(_s.healthImport_deniedTitle), findsOneWidget);
      expect(
        find.text(_s.healthImport_deniedBody(_s.healthImport_healthConnect)),
        findsOneWidget,
      );
      await tester.tap(find.text(_s.healthImport_ok));
      await tester.pumpAndSettle();
      expect(find.text(_s.healthImport_deniedValue), findsOneWidget);
    });

    testWidgets('çakışmada onay sayfası; "Hayır" yalnız yeni geceleri '
        'ekler ve toast gösterir', (tester) async {
      source = FakeHealthSource(segments: _segments);
      SharedPreferences.setMockInitialValues(await _prefs([_manual]));
      final prefs = await SharedPreferences.getInstance();
      final router = GoRouter(
        initialLocation: '/settings',
        routes: [
          GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            clockProvider.overrideWithValue(MutableClock(_now)),
            healthSleepSourceProvider.overrideWithValue(source),
          ],
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              disableAnimations: true,
            ),
            child: MaterialApp.router(
              theme: AppTheme.light,
              locale: AppStrings.locale,
              localizationsDelegates: AppStrings.localizationsDelegates,
              supportedLocales: AppStrings.supportedLocales,
              routerConfig: router,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(_s.healthImport_row),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text(_s.healthImport_row));
      await tester.pumpAndSettle();
      expect(find.text(_s.healthImport_conflictBody(1)), findsOneWidget);
      await tester.tap(find.text(_s.healthImport_conflictKeep));
      await tester.pumpAndSettle();
      expect(find.text(_s.healthImport_doneSkipped(2, 1)), findsOneWidget);
    });
  });
}
