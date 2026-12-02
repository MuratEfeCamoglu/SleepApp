import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:uyku/core/router/app_router.dart';
import 'package:uyku/core/strings/app_strings.dart';
import 'package:uyku/core/theme/app_motion.dart';
import 'package:uyku/core/theme/app_radius.dart';
import 'package:uyku/core/theme/app_sizes.dart';
import 'package:uyku/core/theme/app_spacing.dart';
import 'package:uyku/core/theme/app_theme.dart';
import 'package:uyku/core/utils/formatters.dart';
import 'package:uyku/core/widgets/app_icon.dart';
import 'package:uyku/core/widgets/app_sheet.dart';
import 'package:uyku/core/widgets/full_page.dart';
import 'package:uyku/core/widgets/motion.dart';
import 'package:uyku/core/widgets/primary_pill_button.dart';
import 'package:uyku/core/widgets/screen_header.dart';
import 'package:uyku/core/widgets/state_views.dart';
import 'package:uyku/features/coach/domain/coach_plan.dart';
import 'package:uyku/features/coach/presentation/coach_providers.dart';
import 'package:uyku/features/premium/presentation/premium_gate.dart';
import 'package:uyku/features/settings/presentation/settings_controller.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';
import 'package:uyku/features/sleep_log/presentation/sleep_log_providers.dart';

/// `/coach` — 6 haftalık uyku penceresi koçu. Tanıtım ve uyarı ücretsiz;
/// programın kendisi premium.
class CoachScreen extends ConsumerWidget {
  const CoachScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = AppStrings.of(context);
    final plan = ref.watch(coachProvider);
    final gate = PremiumGate(
      title: strings.coach_lockTitle,
      message: strings.coach_lockBody,
      child: plan == null ? const _StartCard() : _ActiveProgram(plan: plan),
    );

    if (plan == null) {
      return FullPage(
        eyebrow: strings.coach_eyebrow,
        title: strings.coach_title,
        children: [
          Text(
            strings.coach_lead,
            style: context.text.bodyLarge.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
          const _HowCard(),
          const _WarningCard(),
          gate,
        ],
      );
    }
    return FullPage(
      eyebrow: strings.coach_title,
      title: strings.coach_week(plan.week, CoachRules.programWeeks),
      children: [
        const _WarningCard(),
        gate,
        const _HowCard(),
        OutlinePillButton(
          label: strings.coach_stop,
          onPressed: () async {
            final ok = await confirmSheet(
              context,
              title: strings.coach_stopTitle,
              body: strings.coach_stopBody,
              confirmLabel: strings.coach_stopConfirm,
            );
            if (ok) await ref.read(coachProvider.notifier).stop();
          },
        ),
      ],
    );
  }
}

/// Kart başlığı (bölüm başlığı semantiğiyle).
class _CardTitle extends StatelessWidget {
  const _CardTitle(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(label, style: context.text.cardTitle),
  );
}

class _HowCard extends StatelessWidget {
  const _HowCard();

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = context.colors;
    final text = context.text;
    final steps = [
      strings.coach_how1,
      strings.coach_how2,
      strings.coach_how3,
      strings.coach_how4,
    ];
    return SurfaceCard(
      radius: AppRadius.lgPlusAll,
      padding: const EdgeInsets.all(AppSpacing.lgPlus),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardTitle(strings.coach_howTitle),
          for (var i = 0; i < steps.length; i++) ...[
            const SizedBox(height: AppSpacing.md),
            MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: AppSizes.checkCircle,
                    height: AppSizes.checkCircle,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.surfaceMuted,
                      shape: BoxShape.circle,
                    ),
                    child: Text((i + 1).toString(), style: text.tileLabel),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      steps[i],
                      style: text.bodySmall.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Uyarı her durumda görünür (ücretsizde de).
class _WarningCard extends StatelessWidget {
  const _WarningCard();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.honeyTint,
        borderRadius: AppRadius.lgAll,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIcon(AppIcons.heart, color: colors.honeyText),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              AppStrings.of(context).coach_warning,
              style: context.text.bodySmall.copyWith(color: colors.honeyText),
            ),
          ),
        ],
      ),
    );
  }
}

/// Büyük saatlerle yatış – uyanış penceresi.
class _WindowClocks extends StatelessWidget {
  const _WindowClocks({required this.bedMinute, required this.wakeMinute});

  final int bedMinute;
  final int wakeMinute;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = context.colors;
    final text = context.text;
    final window = wrapMinute(wakeMinute - bedMinute);
    Widget clock(String label, int minute) => Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: text.tileLabel.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(formatClock(minute), style: text.clockValue),
          ),
        ],
      ),
    );
    return Semantics(
      label: strings.coach_windowSemantic(
        formatClock(bedMinute),
        formatClock(wakeMinute),
        formatDuration(strings, window),
      ),
      excludeSemantics: true,
      child: Column(
        children: [
          Row(
            children: [
              clock(strings.coach_bed, bedMinute),
              AppIcon(AppIcons.arrowRight, color: colors.textSecondary),
              clock(strings.coach_wake, wakeMinute),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            strings.coach_windowLength(formatDuration(strings, window)),
            style: text.bodyStrong.copyWith(color: colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _StartCard extends ConsumerWidget {
  const _StartCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = AppStrings.of(context);
    final colors = context.colors;
    final text = context.text;
    final settings = ref.watch(settingsControllerProvider);
    final nights = ref.watch(coachLastNightsProvider).value;
    final window = startingWindow(
      lastNights: nights ?? const [],
      goalMinutes: settings.goalMinutes,
    );
    final wake = settings.wakeMinute;
    return SurfaceCard(
      radius: AppRadius.lgPlusAll,
      padding: const EdgeInsets.all(AppSpacing.lgPlus),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardTitle(strings.coach_startTitle),
          const SizedBox(height: AppSpacing.md),
          _WindowClocks(bedMinute: wrapMinute(wake - window), wakeMinute: wake),
          const SizedBox(height: AppSpacing.md),
          Text(
            strings.coach_startBody,
            style: text.bodySmall.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.lg),
          PrimaryPillButton(
            label: strings.coach_start,
            icon: AppIcons.arrowRight,
            onPressed: nights == null
                ? null
                : () => ref
                      .read(coachProvider.notifier)
                      .start(windowMinutes: window, wakeMinute: wake),
          ),
        ],
      ),
    );
  }
}

class _ActiveProgram extends ConsumerWidget {
  const _ActiveProgram({required this.plan});

  final CoachPlan plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = AppStrings.of(context);
    final today = ref.watch(todayProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SurfaceCard(
          radius: AppRadius.lgPlusAll,
          padding: const EdgeInsets.all(AppSpacing.lgPlus),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CardTitle(strings.coach_windowTitle),
              const SizedBox(height: AppSpacing.md),
              _WindowClocks(
                bedMinute: plan.bedtimeMinute,
                wakeMinute: plan.wakeMinute,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lgPlus),
        if (plan.completed(today))
          _CompleteCard(plan: plan)
        else
          _CheckCard(plan: plan),
        const SizedBox(height: AppSpacing.lgPlus),
        const _EfficiencyCard(),
      ],
    );
  }
}

/// Haftalık kontrol: hafta dolunca "Haftayı değerlendir" → öneri → uygula.
class _CheckCard extends ConsumerStatefulWidget {
  const _CheckCard({required this.plan});

  final CoachPlan plan;

  @override
  ConsumerState<_CheckCard> createState() => _CheckCardState();
}

class _CheckCardState extends ConsumerState<_CheckCard> {
  CoachWeekReview? _review;

  @override
  void didUpdateWidget(_CheckCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.plan != widget.plan) _review = null;
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = context.colors;
    final text = context.text;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final plan = widget.plan;
    final today = ref.watch(todayProvider);
    final goal = ref.watch(settingsControllerProvider).goalMinutes;
    final nights = ref.watch(coachLastNightsProvider).value;
    final review = _review;

    String windowLabel(int minutes) => formatClockRange(
      strings,
      wrapMinute(plan.wakeMinute - minutes),
      plan.wakeMinute,
    );

    final String body;
    Widget? action;
    if (!plan.reviewDue(today)) {
      body = strings.coach_checkIn(plan.daysUntilReview(today));
    } else if (review == null) {
      body = strings.coach_checkReady;
      action = PrimaryPillButton(
        label: strings.coach_review,
        onPressed: nights == null
            ? null
            : () => setState(
                () => _review = reviewWeek(
                  lastNights: nights,
                  currentWindowMinutes: plan.windowMinutes,
                  goalMinutes: goal,
                ),
              ),
      );
    } else {
      final avg = review.averageEfficiency == null
          ? ''
          : NumberFormat('0.#', locale).format(review.averageEfficiency);
      final window = windowLabel(review.newWindowMinutes);
      final atLimit =
          review.newWindowMinutes == review.currentWindowMinutes &&
          review.decision != CoachDecision.keep;
      body = switch (review.decision) {
        CoachDecision.insufficientData => strings.coach_reviewInsufficient(
          review.nightsWithData,
        ),
        _ when atLimit => strings.coach_reviewLimit(avg, window),
        CoachDecision.widen => strings.coach_reviewWiden(avg, window),
        CoachDecision.keep => strings.coach_reviewKeep(avg, window),
        CoachDecision.narrow => strings.coach_reviewNarrow(avg, window),
      };
      action = PrimaryPillButton(
        label: strings.coach_apply,
        icon: AppIcons.arrowRight,
        onPressed: () => ref.read(coachProvider.notifier).applyReview(review),
      );
    }

    return SurfaceCard(
      radius: AppRadius.lgPlusAll,
      padding: const EdgeInsets.all(AppSpacing.lgPlus),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardTitle(strings.coach_checkTitle),
          const SizedBox(height: AppSpacing.xs),
          Text(
            body,
            style: text.bodySmall.copyWith(color: colors.textSecondary),
          ),
          if (action != null) ...[
            const SizedBox(height: AppSpacing.lg),
            action,
          ],
        ],
      ),
    );
  }
}

class _CompleteCard extends StatelessWidget {
  const _CompleteCard({required this.plan});

  final CoachPlan plan;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = context.colors;
    final text = context.text;
    final window = formatClockRange(
      strings,
      plan.bedtimeMinute,
      plan.wakeMinute,
    );
    final weeks = plan.windowHistory
        .map((m) => formatDurationShort(strings, m))
        .join(' · ');
    return MergeSemantics(
      child: SurfaceCard(
        radius: AppRadius.lgPlusAll,
        padding: const EdgeInsets.all(AppSpacing.lgPlus),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _CardTitle(strings.coach_completeTitle),
            const SizedBox(height: AppSpacing.xs),
            Text(
              strings.coach_completeBody(window),
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(strings.coach_history(weeks), style: text.bodyMedium),
          ],
        ),
      ),
    );
  }
}

/// Son 7 gecenin verim çubukları; eksik sabah günlüğü için Kaydet bağlantısı.
class _EfficiencyCard extends ConsumerWidget {
  const _EfficiencyCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = AppStrings.of(context);
    final colors = context.colors;
    final text = context.text;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final today = ref.watch(todayProvider);
    final entries = ref.watch(coachLastNightsProvider).value;
    if (entries == null) {
      return const SkeletonBlock(height: AppSizes.skeletonCard);
    }
    final byKey = {for (final e in entries) e.id: e};
    final nights = [
      for (var i = CoachRules.reviewNights; i >= 1; i--) addDays(today, -i),
    ];
    final values = [
      for (final n in nights) byKey[nightKey(n)]?.efficiencyPercent,
    ];
    final known = [for (final v in values) ?v];
    final missing = [
      for (var i = 0; i < nights.length; i++)
        if (values[i] == null) nights[i],
    ];
    final avg = known.isEmpty
        ? null
        : NumberFormat(
            '0.#',
            locale,
          ).format(known.reduce((a, b) => a + b) / known.length);
    final axis = text.navLabel.copyWith(color: colors.textSecondary);

    return SurfaceCard(
      radius: AppRadius.lgPlusAll,
      padding: const EdgeInsets.all(AppSpacing.lgPlus),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardTitle(strings.coach_effTitle),
          const SizedBox(height: AppSpacing.xs),
          Text(
            avg == null
                ? strings.coach_effEmpty
                : strings.coach_effAverage(avg, known.length),
            style: text.bodySmall.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.md),
          Semantics(
            label: avg == null
                ? strings.coach_effEmpty
                : strings.coach_effSemantic(avg, known.length),
            excludeSemantics: true,
            child: SizedBox(
              height: AppSizes.coachChart,
              child: GrowIn(
                builder: (context, factor) => BarChart(
                  duration: AppMotion.reduced(context)
                      ? Duration.zero
                      : AppMotion.chartMorph,
                  curve: AppMotion.entranceCurve,
                  BarChartData(
                    minY: 0,
                    maxY: 100,
                    alignment: BarChartAlignment.spaceAround,
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    titlesData: const FlTitlesData(show: false),
                    barTouchData: const BarTouchData(enabled: false),
                    barGroups: [
                      for (var i = 0; i < values.length; i++)
                        BarChartGroupData(
                          x: i,
                          barRods: [
                            BarChartRodData(
                              toY: (values[i] ?? 0) * factor,
                              width: AppSizes.coachBar,
                              borderRadius: AppRadius.smAll,
                              color: colors.espressoSoft,
                              backDrawRodData: BackgroundBarChartRodData(
                                show: true,
                                toY: 100,
                                color: colors.surfaceMuted,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          ExcludeSemantics(
            child: Row(
              children: [
                for (final n in nights)
                  Expanded(
                    child: Text(
                      DateFormat('E', locale).format(n),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: axis,
                    ),
                  ),
              ],
            ),
          ),
          if (missing.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              strings.coach_missingDiary(missing.length),
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: LinkButton(
                label: strings.coach_fillDiary,
                onPressed: () =>
                    context.go(AppRoutes.logNight(nightKey(missing.last))),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
