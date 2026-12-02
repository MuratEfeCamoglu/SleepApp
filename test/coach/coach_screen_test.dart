import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uyku/core/providers/core_providers.dart';
import 'package:uyku/core/strings/app_strings.dart';
import 'package:uyku/core/theme/app_theme.dart';
import 'package:uyku/features/coach/data/local_coach_repository.dart';
import 'package:uyku/features/coach/domain/coach_plan.dart';
import 'package:uyku/features/coach/presentation/coach_screen.dart';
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

final _today = DateTime(2026, 10, 22);

/// Son 7 gece, 23:00–07:00, 10 dk dalma (verim %98).
final List<SleepEntry> _nights = [
  for (var i = 1; i <= 7; i++)
    SleepEntry(
      id: nightKey(addDays(_today, -i)),
      bedtime: addDays(_today, -i).add(const Duration(hours: 23)),
      wake: addDays(_today, -i + 1).add(const Duration(hours: 7)),
      latencyMinutes: 10,
    ),
];

Future<SharedPreferences> _pump(
  WidgetTester tester, {
  required bool premium,
  CoachPlan? plan,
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
      for (final e in _nights) e.toJson(),
    ]),
    if (plan != null) LocalCoachRepository.storageKey: jsonEncode(plan),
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
          _FixedClock(_today.add(const Duration(hours: 9))),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        locale: AppStrings.locale,
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: AppStrings.localizationsDelegates,
        home: const CoachScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return prefs;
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

/// Liste başına (başlığa) döner.
Future<void> _toTop(WidgetTester tester) async {
  await tester.drag(find.byType(Scrollable).first, const Offset(0, 4000));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final finder = await _reveal(tester, find.text(label));
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('ücretsiz: tanıtım ve uyarı görünür, program kilitli', (
    tester,
  ) async {
    await _pump(tester, premium: false);
    expect(find.text(_s.coach_lead), findsOneWidget);
    expect(await _reveal(tester, find.text(_s.coach_warning)), findsOneWidget);
    expect(
      await _reveal(tester, find.text(_s.coach_lockTitle)),
      findsOneWidget,
    );
  });

  testWidgets('premium: program başlar; pencere ortalama uykudan', (
    tester,
  ) async {
    final prefs = await _pump(tester, premium: true);
    await _tap(tester, _s.coach_start);
    await _toTop(tester);
    expect(find.text(_s.coach_week(1, 6)), findsOneWidget);
    expect(await _reveal(tester, find.text(_s.coach_warning)), findsOneWidget);
    final saved = CoachPlan.tryFromJson(
      jsonDecode(prefs.getString(LocalCoachRepository.storageKey)!),
    )!;
    // Ortalama toplam uyku 470 dk → 465, hedef 480 içinde.
    expect(saved.windowHistory, [465]);
    expect(saved.wakeMinute, 7 * 60);
    expect(saved.startDate, _today);
  });

  testWidgets('hafta dolunca değerlendir ve uygula → Hafta 2/6', (
    tester,
  ) async {
    await _pump(
      tester,
      premium: true,
      plan: CoachPlan(
        startDate: addDays(_today, -7),
        wakeMinute: 7 * 60,
        windowHistory: const [420],
      ),
    );
    expect(find.text(_s.coach_week(1, 6)), findsOneWidget);
    await _tap(tester, _s.coach_review);
    expect(
      await _reveal(
        tester,
        find.text(_s.coach_reviewWiden('98', '23:45 – 07:00')),
      ),
      findsOneWidget,
    );
    await _tap(tester, _s.coach_apply);
    await _toTop(tester);
    expect(find.text(_s.coach_week(2, 6)), findsOneWidget);
  });

  testWidgets('Programı durdur onayla siler', (tester) async {
    final prefs = await _pump(
      tester,
      premium: true,
      plan: CoachPlan(
        startDate: _today,
        wakeMinute: 7 * 60,
        windowHistory: const [420],
      ),
    );
    await _tap(tester, _s.coach_stop);
    await _tap(tester, _s.coach_stopConfirm);
    expect(prefs.getString(LocalCoachRepository.storageKey), isNull);
    expect(find.text(_s.coach_start), findsOneWidget);
  });
}
