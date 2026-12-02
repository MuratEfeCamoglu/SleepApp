import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uyku/core/providers/core_providers.dart';
import 'package:uyku/core/strings/app_strings.dart';
import 'package:uyku/core/theme/app_theme.dart';
import 'package:uyku/features/settings/data/local_settings_repository.dart';
import 'package:uyku/features/settings/domain/user_settings.dart';
import 'package:uyku/features/settings/presentation/settings_controller.dart';
import 'package:uyku/features/settings/presentation/settings_screen.dart';
import 'package:uyku/features/sleep_log/data/local_sleep_repository.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';
import 'package:uyku/features/track_sleep/data/local_movement_repository.dart';
import 'package:uyku/features/track_sleep/domain/movement_repository.dart';
import 'package:uyku/features/track_sleep/presentation/movement_providers.dart';
import 'package:uyku/features/track_sleep/presentation/track_screen.dart';

import 'movement_fakes.dart';

const AppStrings _s = AppStrings.instance;

final _start = DateTime(2026, 10, 20, 23);

/// Uyku modu ekranının çıkış yollarında sensör aboneliği ve ekran kilidi
/// (sahte sensör/wakelock ile). Testçi, F11b.
void main() {
  late FakeSensor sensor;
  late FakeWake wake;
  late ProviderContainer container;

  Future<void> pumpTrack(
    WidgetTester tester, {
    bool movementTracking = true,
    Map<String, Object> extra = const {},
    double textScale = 1,
  }) async {
    tester.view
      ..physicalSize = const Size(1170, 2532)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      LocalSettingsRepository.storageKey: jsonEncode(
        UserSettings(
          onboardingDone: true,
          trackingStart: _start,
          movementTracking: movementTracking,
        ).toJson(),
      ),
      ...extra,
    });
    final prefs = await SharedPreferences.getInstance();
    sensor = FakeSensor();
    wake = FakeWake();
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(
          MutableClock(_start.add(const Duration(hours: 2))),
        ),
        movementSensorProvider.overrideWithValue(sensor),
        screenWakeProvider.overrideWithValue(wake),
      ],
    );
    addTearDown(container.dispose);
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => const TrackScreen())],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.light,
          locale: AppStrings.locale,
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: AppStrings.localizationsDelegates,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  testWidgets('ekran açılınca kayıt başlar; ekran kapanınca (dispose) '
      'abonelik ve kilit kapanır', (tester) async {
    await pumpTrack(tester);
    expect(sensor.controller.hasListener, isTrue);
    expect(wake.on, isTrue);
    expect(find.text(_s.stages_trackTip), findsOneWidget);
    await leave(tester);
    expect(sensor.controller.hasListener, isFalse);
    expect(wake.on, isFalse);
  });

  testWidgets('yerleşim ipucu kartıyla 390×844, 1,3x metinde taşma yok', (
    tester,
  ) async {
    await pumpTrack(tester, textScale: 1.3);
    expect(find.text(_s.stages_trackTip), findsOneWidget);
    expect(tester.takeException(), isNull);
    await leave(tester);
  });

  testWidgets('takip sırasında ayar kapatılınca kayıt durur, açılınca '
      'yeniden başlar', (tester) async {
    await pumpTrack(tester);
    final settings = container.read(settingsControllerProvider.notifier);
    await settings.setMovementTracking(enabled: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(sensor.controller.hasListener, isFalse);
    expect(wake.on, isFalse);
    expect(find.text(_s.stages_trackTip), findsNothing);

    await settings.setMovementTracking(enabled: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(sensor.controller.hasListener, isTrue);
    expect(wake.on, isTrue);
    await leave(tester);
    expect(sensor.controller.hasListener, isFalse);
    expect(wake.on, isFalse);
  });

  testWidgets('takip kapalıyken hiç abone olunmaz; çıkış hatasız', (
    tester,
  ) async {
    await pumpTrack(tester, movementTracking: false);
    expect(sensor.controller.hasListener, isFalse);
    expect(wake.enabled, 0);
    await leave(tester);
    expect(tester.takeException(), isNull);
    expect(wake.on, isFalse);
  });

  testWidgets('uygulama yeniden açılınca aynı oturumun verisine devam eder '
      've çıkışta kilit kapanır', (tester) async {
    final live = MovementNight(start: _start, counts: const [3, 4, 5]);
    await pumpTrack(
      tester,
      extra: {
        '${LocalMovementRepository.prefix}${MovementRepository.liveKey}':
            jsonEncode(live.toJson()),
      },
    );
    expect(sensor.controller.hasListener, isTrue);
    expect(wake.on, isTrue);
    // Yeni örnek diske yazılır; önceki dakikalar korunur.
    sensor.controller.add(9.8);
    await tester.pump();
    final stored = await container
        .read(movementRepositoryProvider)
        .load(MovementRepository.liveKey);
    expect(stored!.start, _start);
    expect(stored.counts.take(3), [3, 4, 5]);
    expect(stored.counts, hasLength(121));
    await leave(tester);
    expect(wake.on, isFalse);
  });

  testWidgets('Ayarlar → Verileri sil hareket verisini de siler', (
    tester,
  ) async {
    final data = MovementNight(start: _start, counts: const [1, 2]);
    SharedPreferences.setMockInitialValues({
      LocalSleepRepository.storageKey: jsonEncode([
        SleepEntry(
          id: '2026-10-20',
          bedtime: _start,
          wake: _start.add(const Duration(hours: 8)),
        ).toJson(),
      ]),
      '${LocalMovementRepository.prefix}2026-10-20': jsonEncode(data.toJson()),
      '${LocalMovementRepository.prefix}${MovementRepository.liveKey}':
          jsonEncode(data.toJson()),
    });
    final prefs = await SharedPreferences.getInstance();
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => const SettingsScreen())],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: MaterialApp.router(
          theme: AppTheme.light,
          locale: AppStrings.locale,
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: AppStrings.localizationsDelegates,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final row = find.text(_s.settings_clear);
    await tester.scrollUntilVisible(
      row,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // Satır önbellek alanında bulunabilir ama ekran dışında kalabilir.
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(find.text(_s.settings_clearConfirm));
    await tester.pumpAndSettle();
    expect(
      prefs.getKeys().where(
        (k) => k.startsWith(LocalMovementRepository.prefix),
      ),
      isEmpty,
    );
  });

  test('90 gece temizliği süren oturumu (live) silmez', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = LocalMovementRepository(await SharedPreferences.getInstance());
    final data = MovementNight(start: DateTime(2026), counts: const [1]);
    await repo.saveAll({MovementRepository.liveKey: data, '2020-01-01': data});
    await repo.prune(DateTime(2026, 10, 21));
    expect(await repo.load(MovementRepository.liveKey), data);
    expect(await repo.load('2020-01-01'), isNull);
  });
}
