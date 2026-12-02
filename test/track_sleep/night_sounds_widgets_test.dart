import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uyku/core/providers/core_providers.dart';
import 'package:uyku/core/strings/app_strings.dart';
import 'package:uyku/core/theme/app_theme.dart';
import 'package:uyku/core/widgets/app_switch.dart';
import 'package:uyku/features/premium/data/local_premium_repository.dart';
import 'package:uyku/features/premium/presentation/premium_gate.dart';
import 'package:uyku/features/settings/data/local_settings_repository.dart';
import 'package:uyku/features/settings/domain/user_settings.dart';
import 'package:uyku/features/settings/presentation/settings_controller.dart';
import 'package:uyku/features/settings/presentation/settings_screen.dart';
import 'package:uyku/features/sleep_log/data/local_sleep_repository.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';
import 'package:uyku/features/sleep_summary/presentation/today_screen.dart';
import 'package:uyku/features/track_sleep/data/local_sound_repository.dart';
import 'package:uyku/features/track_sleep/domain/sound_repository.dart';
import 'package:uyku/features/track_sleep/presentation/night_sounds_card.dart';
import 'package:uyku/features/track_sleep/presentation/sound_providers.dart';
import 'package:uyku/features/track_sleep/presentation/track_screen.dart';

import 'movement_fakes.dart';
import 'sound_fakes.dart';

const AppStrings _s = AppStrings.instance;

final _start = DateTime(2026, 10, 20, 23);

/// 8 saat: sessiz taban -60, 02:00'de 15 dk düzenli orta ses, 04:00'te tek
/// yüksek tepe.
SoundNight _night() {
  final means = List<int?>.filled(480, -60);
  final peaks = List<int?>.filled(480, -58);
  for (var i = 180; i < 195; i++) {
    peaks[i] = -42;
  }
  peaks[300] = -28;
  return SoundNight(start: _start, means: means, peaks: peaks);
}

void main() {
  late FakeSoundSource source;
  late ProviderContainer container;
  late SharedPreferences prefs;

  Future<void> pump(
    WidgetTester tester, {
    required Widget screen,
    bool premium = false,
    bool dark = false,
    double textScale = 1,
    UserSettings? settings,
    bool withData = true,
    DateTime? now,
    bool permission = true,
    bool settle = true,
  }) async {
    tester.view
      ..physicalSize = const Size(1170, 2532)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      LocalSettingsRepository.storageKey: jsonEncode(
        (settings ?? const UserSettings(onboardingDone: true)).toJson(),
      ),
      LocalSleepRepository.storageKey: jsonEncode([
        SleepEntry(
          id: '2026-10-20',
          bedtime: _start,
          wake: _start.add(const Duration(hours: 8)),
        ).toJson(),
      ]),
      if (premium)
        LocalPremiumRepository.storageKey: jsonEncode({
          'active': true,
          'source': 'debug',
        }),
      if (withData)
        '${LocalSoundRepository.prefix}2026-10-20': jsonEncode(
          _night().toJson(),
        ),
    });
    prefs = await SharedPreferences.getInstance();
    source = FakeSoundSource(permission: permission);
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(
          MutableClock(now ?? DateTime(2026, 10, 21, 9)),
        ),
        soundLevelSourceProvider.overrideWithValue(source),
      ],
    );
    addTearDown(container.dispose);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(body: screen),
        ),
        GoRoute(
          path: '/premium',
          builder: (_, _) => const Scaffold(body: Text('premium-route')),
        ),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: dark ? AppTheme.dark : AppTheme.light,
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
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      // Uyku modu saniyelik zamanlayıcı kullanır: pumpAndSettle bitmez.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  group('NightSoundsCard (Bugün)', () {
    testWidgets('premium değilse kilitli; not görünür', (tester) async {
      await pump(tester, screen: const TodayScreen());
      final card = find.byType(NightSoundsPanel);
      await tester.scrollUntilVisible(
        card,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(card, findsOneWidget);
      expect(
        find.descendant(of: card, matching: find.byType(PremiumGate)),
        findsOneWidget,
      );
      expect(find.text(_s.nightSounds_lockTitle), findsOneWidget);
      expect(find.text(_s.nightSounds_note), findsOneWidget);
    });

    testWidgets('premium: olay ve horlama olabilir özeti', (tester) async {
      await pump(tester, screen: const TodayScreen(), premium: true);
      final card = find.byType(NightSoundsPanel);
      await tester.scrollUntilVisible(
        card,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(_s.nightSounds_lockTitle), findsNothing);
      expect(find.text(_s.nightSounds_events(1)), findsOneWidget);
      expect(find.text(_s.nightSounds_snoring('15dk')), findsOneWidget);
      expect(find.text(_s.nightSounds_legendSnoring), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is SoundLevelChart &&
              w.semanticLabel == _s.nightSounds_semantic(480, 1, 15),
        ),
        findsOneWidget,
      );
    });

    testWidgets('ses verisi yoksa kart yok', (tester) async {
      await pump(tester, screen: const TodayScreen(), withData: false);
      expect(find.byType(NightSoundsPanel), findsNothing);
      expect(find.text(_s.nightSounds_title), findsNothing);
    });

    for (final dark in [false, true]) {
      testWidgets('1,3x metin, ${dark ? 'koyu' : 'açık'} tema: taşma yok', (
        tester,
      ) async {
        await pump(
          tester,
          screen: const TodayScreen(),
          premium: true,
          dark: dark,
          textScale: 1.3,
        );
        final card = find.byType(NightSoundsPanel);
        await tester.scrollUntilVisible(
          card,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(card, findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('Uyku modu göstergesi', () {
    final tracking = UserSettings(
      onboardingDone: true,
      trackingStart: _start,
      nightSounds: true,
    );

    Future<void> leave(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }

    Future<void> pumpTrackSafe(
      WidgetTester tester, {
      bool premium = true,
      bool permission = true,
      double textScale = 1,
    }) => pump(
      tester,
      screen: const TrackScreen(),
      premium: premium,
      settings: tracking,
      withData: false,
      textScale: textScale,
      now: _start.add(const Duration(hours: 2)),
      permission: permission,
      settle: false,
    );

    testWidgets('açık + premium + izin: ölçer çalışır, gösterge görünür; '
        'ekran kapanınca mikrofon kapanır', (tester) async {
      await pumpTrackSafe(tester);
      expect(source.listening, isTrue);
      expect(find.text(_s.nightSounds_measuring), findsOneWidget);
      await leave(tester);
      expect(source.listening, isFalse);
    });

    testWidgets('izin reddedilmişse ölçmez, gösterge yok, ekran çalışır', (
      tester,
    ) async {
      await pumpTrackSafe(tester, permission: false);
      expect(source.listens, 0);
      expect(find.text(_s.nightSounds_measuring), findsNothing);
      expect(find.text(_s.track_wake), findsOneWidget);
      await leave(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('premium değilse ölçmez ve gösterge yok', (tester) async {
      await pumpTrackSafe(tester, premium: false);
      expect(source.listens, 0);
      expect(find.text(_s.nightSounds_measuring), findsNothing);
      await leave(tester);
    });

    testWidgets('takip sırasında ayar kapatılınca mikrofon kapanır', (
      tester,
    ) async {
      await pumpTrackSafe(tester);
      expect(source.listening, isTrue);
      await container
          .read(settingsControllerProvider.notifier)
          .setNightSounds(enabled: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(source.listening, isFalse);
      expect(find.text(_s.nightSounds_measuring), findsNothing);
      await leave(tester);
    });

    testWidgets('1,3x metinde gösterge ile taşma yok', (tester) async {
      await pumpTrackSafe(tester, textScale: 1.3);
      expect(find.text(_s.nightSounds_measuring), findsOneWidget);
      expect(tester.takeException(), isNull);
      await leave(tester);
    });
  });

  group('Ayarlar satırı', () {
    Future<Finder> toggle(WidgetTester tester) async {
      final label = find.byWidgetPredicate(
        (w) => w is AppSwitch && w.semanticLabel == _s.nightSounds_settingRow,
      );
      await tester.scrollUntilVisible(
        label,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      return label;
    }

    testWidgets('premium değilse kilitli; dokununca /premium', (tester) async {
      await pump(tester, screen: const SettingsScreen(), withData: false);
      final label = find.text(_s.nightSounds_settingRow);
      await tester.scrollUntilVisible(
        label,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (w) => w is AppSwitch && w.semanticLabel == _s.nightSounds_settingRow,
        ),
        findsNothing,
      );
      expect(find.text(_s.nightSounds_settingLocked), findsWidgets);
      await tester.tap(label);
      await tester.pumpAndSettle();
      expect(find.text('premium-route'), findsOneWidget);
    });

    testWidgets('açıklama + izin verildi: ayar açılır', (tester) async {
      await pump(
        tester,
        screen: const SettingsScreen(),
        premium: true,
        withData: false,
      );
      expect(container.read(settingsControllerProvider).nightSounds, isFalse);
      await tester.tap(await toggle(tester));
      await tester.pumpAndSettle();
      expect(find.text(_s.nightSounds_introBody), findsOneWidget);
      await tester.tap(find.text(_s.nightSounds_introConfirm));
      await tester.pumpAndSettle();
      expect(source.permissionRequests, 1);
      expect(container.read(settingsControllerProvider).nightSounds, isTrue);
    });

    testWidgets('izin reddedilirse ayar kapalı kalır, açıklama gösterilir', (
      tester,
    ) async {
      await pump(
        tester,
        screen: const SettingsScreen(),
        premium: true,
        withData: false,
      );
      source.permission = false;
      await tester.tap(await toggle(tester));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_s.nightSounds_introConfirm));
      await tester.pumpAndSettle();
      expect(container.read(settingsControllerProvider).nightSounds, isFalse);
      expect(find.text(_s.nightSounds_denied), findsOneWidget);
    });

    testWidgets('Verileri sil ses verisini de siler', (tester) async {
      await pump(tester, screen: const SettingsScreen());
      final clear = find.text(_s.settings_clear);
      await tester.scrollUntilVisible(
        clear,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(clear);
      await tester.pumpAndSettle();
      await tester.tap(clear);
      await tester.pumpAndSettle();
      await tester.tap(find.text(_s.settings_clearConfirm));
      await tester.pumpAndSettle();
      expect(
        prefs.getKeys().where((k) => k.startsWith(LocalSoundRepository.prefix)),
        isEmpty,
      );
    });
  });

  test('UserSettings.nightSounds varsayılan kapalı ve JSON uyumlu', () {
    expect(const UserSettings().nightSounds, isFalse);
    expect(UserSettings.fromJson(const {}).nightSounds, isFalse);
    final on = const UserSettings().copyWith(nightSounds: true);
    expect(UserSettings.fromJson(on.toJson()), on);
    expect(SoundRepository.keepNights, 90);
  });
}
