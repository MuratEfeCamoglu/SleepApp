import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uyku/core/providers/core_providers.dart';
import 'package:uyku/core/strings/app_strings.dart';
import 'package:uyku/core/theme/app_theme.dart';
import 'package:uyku/core/theme/sleep_stage_colors.dart';
import 'package:uyku/core/utils/formatters.dart';
import 'package:uyku/core/widgets/hypnogram_chart.dart';
import 'package:uyku/features/premium/data/local_premium_repository.dart';
import 'package:uyku/features/premium/presentation/premium_gate.dart';
import 'package:uyku/features/settings/data/local_settings_repository.dart';
import 'package:uyku/features/settings/domain/user_settings.dart';
import 'package:uyku/features/sleep_log/data/local_health_night_repository.dart';
import 'package:uyku/features/sleep_log/data/local_sleep_repository.dart';
import 'package:uyku/features/sleep_log/domain/health_sleep_import.dart';
import 'package:uyku/features/sleep_log/domain/movement_stages.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';
import 'package:uyku/features/sleep_log/presentation/log_screen.dart';
import 'package:uyku/features/sleep_summary/presentation/today_screen.dart';
import 'package:uyku/features/track_sleep/data/movement_recorder.dart';
import 'package:uyku/features/track_sleep/domain/movement_repository.dart';
import 'package:uyku/features/track_sleep/presentation/hypnogram_card.dart';

import 'movement_fakes.dart';

const AppStrings _s = AppStrings.instance;

final _start = DateTime(2026, 10, 20, 23);

Future<void> _pump(
  WidgetTester tester, {
  required Widget screen,
  required List<SleepEntry> entries,
  MovementNight? movement,
  List<HealthSleepSegment>? health,
  double textScale = 1,
  bool dark = false,
  bool premium = false,
  bool reduceMotion = false,
}) async {
  tester.view
    ..physicalSize = const Size(1170, 2532)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    LocalSettingsRepository.storageKey: jsonEncode(
      const UserSettings(onboardingDone: true).toJson(),
    ),
    LocalSleepRepository.storageKey: jsonEncode([
      for (final e in entries) e.toJson(),
    ]),
    if (premium)
      LocalPremiumRepository.storageKey: jsonEncode({
        'active': true,
        'source': 'debug',
      }),
    if (movement != null)
      'movement.${MovementRecorder.keyFor(_start)}': jsonEncode(
        movement.toJson(),
      ),
    if (health != null)
      '${LocalHealthNightRepository.prefix}${MovementRecorder.keyFor(_start)}':
          jsonEncode([for (final s in health) s.toJson()]),
  });
  final prefs = await SharedPreferences.getInstance();
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(body: screen),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(
          MutableClock(DateTime(2026, 10, 21, 9)),
        ),
      ],
      child: MaterialApp.router(
        theme: dark ? AppTheme.dark : AppTheme.light,
        locale: AppStrings.locale,
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: AppStrings.localizationsDelegates,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reduceMotion,
          ),
          child: child!,
        ),
      ),
    ),
  );
  if (reduceMotion) {
    await tester.pump();
    await tester.pump();
  } else {
    await tester.pumpAndSettle();
  }
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) => tester
    .scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);

void main() {
  final counts = syntheticNight();
  final hypnogram = MovementStageEstimator.estimate(counts)!;
  final base = SleepEntry(
    id: '2026-10-20',
    bedtime: _start,
    wake: _start.add(const Duration(hours: 8)),
  );

  testWidgets('Bugün: hareketli gecede hipnogram ve kaynak etiketi', (
    tester,
  ) async {
    await _pump(
      tester,
      screen: const TodayScreen(),
      entries: [applyMovement(base, hypnogram)],
      movement: MovementNight(start: _start, counts: counts),
    );
    expect(find.text(_s.stages_sourceMovement), findsOneWidget);
    await _scrollTo(tester, find.byType(HypnogramChart));
    expect(find.text(_s.stages_hypnoTitle), findsOneWidget);
    expect(find.text(_s.stages_hypnoSource), findsOneWidget);
    // Ücretsiz: temel hipnogram açık, ayrıntı kilitli.
    expect(find.byType(PremiumLockCard), findsOneWidget);
    expect(find.byType(MovementBarsChart), findsNothing);
    // Hareketten doldurulan günlük verim satırını açar.
    expect(find.textContaining(_s.stages_efficiencyLabel), findsOneWidget);
  });

  testWidgets('Bugün: süreden tahmini gecede hipnogram yok', (tester) async {
    await _pump(tester, screen: const TodayScreen(), entries: [base]);
    expect(find.text(_s.stages_sourceDuration), findsOneWidget);
    expect(find.byType(HypnogramChart), findsNothing);
    expect(find.text(_s.stages_efficiencyLabel), findsNothing);
  });

  testWidgets('Kaydet: sabah günlüğü açılır, + verimi gösterir (1,3x)', (
    tester,
  ) async {
    await _pump(
      tester,
      screen: const LogScreen(),
      entries: [base],
      textScale: 1.3,
    );
    await _scrollTo(tester, find.text(_s.stages_diaryTitle));
    await tester.tap(find.text(_s.stages_diaryTitle));
    await tester.pumpAndSettle();
    final plus = find.bySemanticsLabel(_s.stages_increase(_s.stages_latency));
    await _scrollTo(tester, plus);
    await tester.tap(plus);
    await tester.pumpAndSettle();
    expect(find.text(_s.stages_efficiencyLabel), findsOneWidget);
    expect(find.text(_s.stages_percent(99)), findsOneWidget); // 475/480
    await tester.tap(find.text(_s.stages_clear));
    await tester.pumpAndSettle();
    expect(find.text(_s.stages_efficiencyLabel), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bugün: koyu tema, 1,3x metin, premium ayrıntı + özet '
      'Semantics', (tester) async {
    await _pump(
      tester,
      screen: const TodayScreen(),
      entries: [applyMovement(base, hypnogram)],
      movement: MovementNight(start: _start, counts: counts),
      textScale: 1.3,
      dark: true,
      premium: true,
    );
    await _scrollTo(tester, find.byType(MovementBarsChart));
    expect(find.byType(PremiumLockCard), findsNothing);
    expect(find.byType(HypnogramChart), findsOneWidget);
    expect(find.text(_s.stages_hypnoSource), findsOneWidget);
    expect(find.text(_s.stages_hypnoNote), findsOneWidget);
    final awake = hypnogram.minutes.where((m) => m == SleepStage.awake).length;
    final ctx = tester.element(find.byType(HypnogramChart));
    final semantic = _s.stages_hypnoSemantic(
      formatDuration(_s, hypnogram.stages.deep),
      formatDuration(_s, hypnogram.stages.rem),
      formatDuration(_s, hypnogram.stages.light),
      formatDuration(_s, awake),
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == semantic,
      ),
      findsOneWidget,
    );
    expect(
      tester.getSemantics(find.byType(HypnogramChart)).label,
      contains(semantic),
    );
    // Satır renkleri tokenlardan: Uyanık lavender, REM sage, Hafif
    // espressoSoft (tema), Derin ember.
    final rows = hypnogramRows(ctx);
    expect(rows.map((r) => r.color), [
      SleepStageColors.lavender,
      SleepStageColors.sage,
      ctx.colors.espressoSoft,
      SleepStageColors.ember,
    ]);
    // Dokununca dakika balonu.
    final chart = find.byType(HypnogramChart);
    await tester.ensureVisible(chart);
    await tester.pumpAndSettle();
    final plot = find.descendant(of: chart, matching: find.byType(CustomPaint));
    await tester.tapAt(tester.getCenter(plot.first));
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      find.descendant(of: chart, matching: find.textContaining(':')),
      findsWidgets,
    );
    expect(find.textContaining(' · '), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hareket azaltmada grafik anında çizilir (animasyon yok)', (
    tester,
  ) async {
    await _pump(
      tester,
      screen: const Scaffold(body: SizedBox()),
      entries: const [],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            disableAnimations: true,
          ),
          child: Scaffold(
            body: HypnogramChart(
              rows: const [
                HypnogramRow(label: 'a', color: SleepStageColors.sage),
              ],
              minutes: const [0, 0, null, 0],
              start: _start,
              semanticLabel: 'x',
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('Bugün: kaynak etiketi her kaynak için doğru; "cihaz ölçümü" '
      'yalnız sağlık', (tester) async {
    for (final source in StageSource.values) {
      final entry = base.copyWith(
        stageSource: source,
        latencyMinutes: source == StageSource.diary ? 10 : null,
        measuredStages:
            source == StageSource.movement || source == StageSource.health
            ? hypnogram.stages
            : null,
      );
      await _pump(tester, screen: const TodayScreen(), entries: [entry]);
      final label = stageSourceLabel(_s, source);
      expect(find.text(label), findsOneWidget, reason: '$source');
      expect(
        label.contains('cihaz ölçümü'),
        source == StageSource.health,
        reason: '$source',
      );
    }
  });

  testWidgets('Bugün: sağlık gecesi hipnogramı saklanan segmentlerden; '
      'hareket grafiği yok', (tester) async {
    final segs = [
      HealthSleepSegment(
        start: _start,
        end: _start.add(const Duration(minutes: 120)),
        kind: HealthSleepKind.light,
      ),
      HealthSleepSegment(
        start: _start.add(const Duration(minutes: 120)),
        end: _start.add(const Duration(minutes: 240)),
        kind: HealthSleepKind.deep,
      ),
      HealthSleepSegment(
        start: _start.add(const Duration(minutes: 240)),
        end: _start.add(const Duration(minutes: 420)),
        kind: HealthSleepKind.rem,
      ),
    ];
    final night = healthNightsFromSegments(segs).single;
    await _pump(
      tester,
      screen: const TodayScreen(),
      entries: [night.entry],
      health: night.segments,
      premium: true,
    );
    expect(find.text(_s.stages_hypnoSourceHealth), findsOneWidget);
    expect(find.text(_s.stages_sourceHealth), findsOneWidget);
    expect(find.text(_s.stages_hypnoNoteHealth), findsOneWidget);
    expect(find.byType(HypnogramChart), findsOneWidget);
    expect(find.byType(MovementBarsChart), findsNothing);
  });

  testWidgets('Bugün: evresiz sağlık gecesinde hipnogram yok, etiket '
      'tahmini', (tester) async {
    final night = healthNightsFromSegments([
      HealthSleepSegment(
        start: _start,
        end: _start.add(const Duration(hours: 8)),
        kind: HealthSleepKind.asleep,
      ),
    ]).single;
    await _pump(
      tester,
      screen: const TodayScreen(),
      entries: [night.entry],
      health: night.segments,
    );
    expect(find.text(_s.stages_sourceHealthEstimated), findsOneWidget);
    expect(find.byType(HypnogramChart), findsNothing);
  });

  testWidgets('Bugün: hareket verisi olsa da süre/günlük kaynaklı gecede '
      'hipnogram yok', (tester) async {
    await _pump(
      tester,
      screen: const TodayScreen(),
      entries: [
        base.copyWith(latencyMinutes: 10, stageSource: StageSource.diary),
      ],
      movement: MovementNight(start: _start, counts: counts),
    );
    expect(find.byType(HypnogramChart), findsNothing);
    expect(find.text(_s.stages_sourceDiary), findsOneWidget);
  });
}
