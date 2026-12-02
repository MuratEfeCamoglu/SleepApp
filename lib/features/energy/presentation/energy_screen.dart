import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uyku/core/providers/core_providers.dart';
import 'package:uyku/core/strings/app_strings.dart';
import 'package:uyku/core/theme/app_motion.dart';
import 'package:uyku/core/theme/app_radius.dart';
import 'package:uyku/core/theme/app_sizes.dart';
import 'package:uyku/core/theme/app_spacing.dart';
import 'package:uyku/core/theme/app_theme.dart';
import 'package:uyku/core/theme/sleep_stage_colors.dart';
import 'package:uyku/core/utils/formatters.dart';
import 'package:uyku/core/widgets/app_icon.dart';
import 'package:uyku/core/widgets/full_page.dart';
import 'package:uyku/core/widgets/motion.dart';
import 'package:uyku/core/widgets/screen_header.dart';
import 'package:uyku/core/widgets/state_views.dart';
import 'package:uyku/features/energy/domain/energy_curve.dart';
import 'package:uyku/features/energy/presentation/energy_providers.dart';
import 'package:uyku/features/energy/presentation/energy_ui.dart';
import 'package:uyku/features/premium/presentation/premium_gate.dart';
import 'package:uyku/features/sleep_log/presentation/sleep_log_providers.dart';

/// `/energy` — bugünün enerji eğrisi ve saat çizelgesi. Grafik ve çizelge
/// premium; ücretsizde sıradaki pencere kartı görünür.
class EnergyScreen extends ConsumerWidget {
  const EnergyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = AppStrings.of(context);
    final energy = ref.watch(energyTodayProvider);
    const disclaimer = _Disclaimer();

    return FullPage(
      eyebrow: strings.energy_eyebrow,
      title: strings.energy_title,
      children: energy.when(
        loading: () => const [
          SkeletonBlock(height: AppSizes.skeletonRow),
          SkeletonBlock(height: AppSizes.skeletonCard),
          SkeletonBlock(height: AppSizes.skeletonMedium),
        ],
        error: (_, _) => [
          ErrorState(
            onRetry: () => ref.read(sleepLogProvider.notifier).retry(),
          ),
        ],
        data: (data) => [
          if (data.fromDefaults) const _DefaultsNote(),
          PremiumGate(
            title: strings.energy_lockTitle,
            message: strings.energy_lockBody,
            preview: const EnergyNextCard(linked: false),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ChartCard(curve: data.curve),
                const SizedBox(height: AppSpacing.lgPlus),
                _Schedule(curve: data.curve),
              ],
            ),
          ),
          disclaimer,
        ],
      ),
    );
  }
}

class _DefaultsNote extends StatelessWidget {
  const _DefaultsNote();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surfaceMuted,
        borderRadius: AppRadius.lgAll,
      ),
      child: Text(
        AppStrings.of(context).energy_defaultsNote,
        style: context.text.bodySmall.copyWith(color: colors.textPrimary),
      ),
    );
  }
}

class _ChartCard extends ConsumerWidget {
  const _ChartCard({required this.curve});

  final EnergyCurve curve;

  /// Eksende gösterilen ara saat sayısı (uyanış ve yatış hariç).
  static const _middleLabels = 1;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = AppStrings.of(context);
    final colors = context.colors;
    final text = context.text;
    final now = ref.watch(clockProvider).now();
    final c = curve;

    double x(DateTime t) => t.difference(c.wake).inMinutes.toDouble();
    final maxX = x(c.bedtime);
    final showNow = !now.isBefore(c.wake) && !now.isAfter(c.bedtime);
    final semantic = strings.energy_chartSemantic(
      formatClockOf(c.wake),
      formatClockOf(c.bedtime),
      c.peaks.map((p) => energyRange(strings, p)).join(strings.energy_and),
      energyRange(strings, c.dip),
    );
    final axis = text.navLabel.copyWith(color: colors.textSecondary);
    final span = c.bedtime.difference(c.wake);
    final ticks = [
      for (var i = 0; i <= _middleLabels + 1; i++)
        c.wake.add(span * (i / (_middleLabels + 1))),
    ];

    return SurfaceCard(
      radius: AppRadius.lgPlusAll,
      padding: const EdgeInsets.all(AppSpacing.lgPlus),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(strings.energy_chartTitle, style: text.cardTitle),
          ),
          const SizedBox(height: AppSpacing.md),
          Semantics(
            label: semantic,
            excludeSemantics: true,
            child: SizedBox(
              height: AppSizes.energyChart,
              // İlk açılışta eğri tabandan yükselir (chartMorph).
              child: GrowIn(
                builder: (context, factor) => LineChart(
                  duration: AppMotion.reduced(context)
                      ? Duration.zero
                      : AppMotion.chartMorph,
                  curve: AppMotion.entranceCurve,
                  LineChartData(
                    minX: 0,
                    maxX: maxX,
                    minY: 0,
                    maxY: 100,
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    titlesData: const FlTitlesData(show: false),
                    lineTouchData: const LineTouchData(enabled: false),
                    rangeAnnotations: RangeAnnotations(
                      verticalRangeAnnotations: [
                        for (final w in c.highlights)
                          VerticalRangeAnnotation(
                            x1: x(w.start),
                            x2: x(w.end),
                            color: colors.surfaceMuted,
                          ),
                      ],
                    ),
                    extraLinesData: ExtraLinesData(
                      verticalLines: [
                        if (showNow)
                          VerticalLine(
                            x: x(now),
                            color: colors.goalLine,
                            strokeWidth: AppSizes.goalLineWidth,
                            dashArray: const [
                              AppSizes.goalDash,
                              AppSizes.goalDash,
                            ],
                          ),
                      ],
                    ),
                    lineBarsData: [
                      LineChartBarData(
                        spots: [
                          for (final p in c.points)
                            FlSpot(x(p.time), p.value * factor),
                        ],
                        isCurved: true,
                        curveSmoothness: AppSizes.energyCurveSmoothness,
                        preventCurveOverShooting: true,
                        color: colors.espressoSoft,
                        barWidth: AppSizes.energyLine,
                        isStrokeCapRound: true,
                        dotData: const FlDotData(show: false),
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
                for (var i = 0; i < ticks.length; i++)
                  Expanded(
                    child: Text(
                      formatClockOf(ticks[i]),
                      textAlign: i == 0
                          ? TextAlign.left
                          : i == ticks.length - 1
                          ? TextAlign.right
                          : TextAlign.center,
                      style: axis,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            strings.energy_chartLegend,
            style: text.caption.copyWith(color: colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// Saat çizelgesi: zirve(ler), düşüş, son kafein, şekerleme, sakinleşme;
/// zaman sırasıyla.
class _Schedule extends StatelessWidget {
  const _Schedule({required this.curve});

  final EnergyCurve curve;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = context.colors;
    final c = curve;
    String peakLabel(int i) => c.peaks.length < 2
        ? strings.energy_peak
        : i == 0
        ? strings.energy_peakMorning
        : strings.energy_peakEvening;

    final rows = <(DateTime, _ScheduleRow)>[
      for (var i = 0; i < c.peaks.length; i++)
        (
          c.peaks[i].start,
          _ScheduleRow(
            icon: EnergyWindowKind.peak.icon,
            color: EnergyWindowKind.peak.deepColor(colors),
            title: peakLabel(i),
            value: energyRange(strings, c.peaks[i]),
            body: strings.energy_peakBody,
          ),
        ),
      (
        c.dip.start,
        _ScheduleRow(
          icon: EnergyWindowKind.dip.icon,
          color: EnergyWindowKind.dip.deepColor(colors),
          title: strings.energy_dip,
          value: energyRange(strings, c.dip),
          body: strings.energy_dipBody,
        ),
      ),
      (
        c.nap.start,
        _ScheduleRow(
          icon: EnergyWindowKind.nap.icon,
          color: EnergyWindowKind.nap.deepColor(colors),
          title: strings.energy_nap,
          value: energyRange(strings, c.nap),
          body: c.napRecommended
              ? strings.energy_napBody
              : strings.energy_napNotNeeded,
        ),
      ),
      (
        c.lastCaffeine,
        _ScheduleRow(
          icon: AppIcons.clock,
          color: SleepStageColors.emberDeep,
          title: strings.energy_caffeine,
          value: strings.energy_caffeineValue(formatClockOf(c.lastCaffeine)),
          body: strings.energy_caffeineBody,
        ),
      ),
      (
        c.windDown.start,
        _ScheduleRow(
          icon: EnergyWindowKind.windDown.icon,
          color: EnergyWindowKind.windDown.deepColor(colors),
          title: strings.energy_windDown,
          value: energyRange(strings, c.windDown),
          body: strings.energy_windDownBody,
        ),
      ),
    ];
    // Kararlı sıralama: aynı saatte (şekerleme = düşüş başı) düşüş önce.
    final sorted =
        [for (var i = 0; i < rows.length; i++) (rows[i].$1, i, rows[i].$2)]
          ..sort((a, b) {
            final byTime = a.$1.compareTo(b.$1);
            return byTime != 0 ? byTime : a.$2.compareTo(b.$2);
          });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            strings.energy_scheduleTitle.toUpperCase(),
            style: context.text.label.copyWith(color: colors.textSecondary),
          ),
        ),
        for (final (_, _, row) in sorted) ...[
          const SizedBox(height: AppSpacing.smPlus),
          row,
        ],
      ],
    );
  }
}

class _ScheduleRow extends StatelessWidget {
  const _ScheduleRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.value,
    required this.body,
  });

  final AppIconData icon;
  final Color color;
  final String title;
  final String value;
  final String body;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.text;
    return MergeSemantics(
      child: SurfaceCard(
        radius: AppRadius.lgAll,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            EnergyIconCircle(icon: icon, color: color),
            const SizedBox(width: AppSpacing.mdPlus),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(title, style: text.cardTitle),
                      Text(value, style: text.bodyStrong),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    body,
                    style: text.bodySmall.copyWith(color: colors.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Disclaimer extends StatelessWidget {
  const _Disclaimer();

  @override
  Widget build(BuildContext context) {
    return Text(
      AppStrings.of(context).energy_disclaimer,
      textAlign: TextAlign.center,
      style: context.text.caption.copyWith(color: context.colors.textSecondary),
    );
  }
}
