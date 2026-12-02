import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uyku/core/providers/core_providers.dart';
import 'package:uyku/core/strings/app_strings.dart';
import 'package:uyku/core/theme/app_theme.dart';
import 'package:uyku/features/energy/presentation/energy_screen.dart';
import 'package:uyku/features/energy/presentation/energy_ui.dart';
import 'package:uyku/features/premium/data/local_premium_repository.dart';
import 'package:uyku/features/settings/data/local_settings_repository.dart';
import 'package:uyku/features/settings/domain/user_settings.dart';
import 'package:uyku/features/sleep_log/data/local_sleep_repository.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';

const AppStrings _s = AppStrings.instance;

class _FixedClock extends Clock {
  const _FixedClock(this.time);

  final DateTime time;

  @override
  DateTime now() => time;
}

final _lastNight = SleepEntry(
  id: '2026-10-21',
  bedtime: DateTime(2026, 10, 21, 23),
  wake: DateTime(2026, 10, 22, 7),
);

Future<void> _pump(
  WidgetTester tester, {
  required bool premium,
  List<SleepEntry> entries = const [],
  Widget child = const EnergyScreen(),
  ThemeMode mode = ThemeMode.light,
  double textScale = 1,
}) async {
  tester.view
    ..physicalSize = const Size(1170, 2532)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    LocalSettingsRepository.storageKey: jsonEncode(
      const UserSettings(onboardingDone: true, bedtimeMinute: 23 * 60).toJson(),
    ),
    LocalSleepRepository.storageKey: jsonEncode([
      for (final e in entries) e.toJson(),
    ]),
    if (premium)
      LocalPremiumRepository.storageKey: jsonEncode({
        'active': true,
        'source': 'debug',
      }),
  });
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(
          _FixedClock(DateTime(2026, 10, 22, 7, 30)),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        locale: AppStrings.locale,
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: AppStrings.localizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Tembel listede öğeyi kaydırarak görünür yapar.
Future<Finder> _reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  return finder;
}

void main() {
  testWidgets('ücretsiz: sıradaki pencere önizlemesi + kilit, grafik yok', (
    tester,
  ) async {
    await _pump(tester, premium: false, entries: [_lastNight]);
    expect(find.byType(EnergyNextCard), findsOneWidget);
    expect(find.textContaining('Sıradaki: '), findsOneWidget);
    expect(find.text(_s.energy_lockTitle), findsOneWidget);
    expect(find.byType(LineChart), findsNothing);
    expect(find.text(_s.energy_caffeine), findsNothing);
    expect(
      await _reveal(tester, find.text(_s.energy_disclaimer)),
      findsOneWidget,
    );
    expect(find.text(_s.energy_defaultsNote), findsNothing);
  });

  testWidgets('premium: grafik ve çizelge, son kafein 15:00', (tester) async {
    await _pump(tester, premium: true, entries: [_lastNight]);
    expect(find.byType(LineChart), findsOneWidget);
    expect(find.text(_s.energy_lockTitle), findsNothing);
    final caffeine = find.text(_s.energy_caffeineValue('15:00'));
    expect(await _reveal(tester, caffeine), findsOneWidget);
    expect(
      await _reveal(tester, find.text(_s.energy_windDown)),
      findsOneWidget,
    );
    expect(
      await _reveal(tester, find.text(_s.energy_disclaimer)),
      findsOneWidget,
    );
  });

  testWidgets('kayıt yoksa varsayılanlarla hesaplandığını söyler', (
    tester,
  ) async {
    await _pump(tester, premium: true);
    expect(find.text(_s.energy_defaultsNote), findsOneWidget);
    expect(find.byType(LineChart), findsOneWidget);
  });

  testWidgets('koyu tema ve 1.3 metin ölçeğinde taşma yok', (tester) async {
    await _pump(
      tester,
      premium: true,
      entries: [_lastNight],
      mode: ThemeMode.dark,
      textScale: 1.3,
    );
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bugün kartı: sıradaki zirve veya düşüş', (tester) async {
    await _pump(
      tester,
      premium: false,
      entries: [_lastNight],
      child: const EnergyNextCard(),
    );
    expect(find.textContaining('Sıradaki: '), findsOneWidget);
    expect(find.text(_s.energy_cardBody), findsOneWidget);
  });
}
