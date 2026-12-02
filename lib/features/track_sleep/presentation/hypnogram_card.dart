import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uyku/core/strings/app_strings.dart';
import 'package:uyku/core/theme/app_radius.dart';
import 'package:uyku/core/theme/app_spacing.dart';
import 'package:uyku/core/theme/app_theme.dart';
import 'package:uyku/core/theme/sleep_stage_colors.dart';
import 'package:uyku/core/utils/formatters.dart';
import 'package:uyku/core/widgets/hypnogram_chart.dart';
import 'package:uyku/core/widgets/screen_header.dart';
import 'package:uyku/features/premium/presentation/premium_gate.dart';
import 'package:uyku/features/sleep_log/domain/movement_stages.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';
import 'package:uyku/features/sleep_log/presentation/health_import_controller.dart';
import 'package:uyku/features/track_sleep/presentation/movement_providers.dart';

/// Hipnogram satırları: renk eşlemesi Bugün halkalarıyla aynı (REM sage,
/// derin ember, hafif espressoSoft); uyanık lavender.
extension SleepStageUi on SleepStage {
  /// Grafikte yukarıdan aşağı sıra.
  int get row => switch (this) {
    SleepStage.awake => 0,
    SleepStage.rem => 1,
    SleepStage.light => 2,
    SleepStage.deep => 3,
  };

  String label(AppStrings strings) => switch (this) {
    SleepStage.awake => strings.stages_awake,
    SleepStage.rem => strings.stage_rem,
    SleepStage.light => strings.stage_light,
    SleepStage.deep => strings.stage_deep,
  };
}

/// `SleepStageUi.row` sırasıyla satırlar.
List<HypnogramRow> hypnogramRows(BuildContext context) {
  final strings = AppStrings.of(context);
  return [
    HypnogramRow(label: strings.stages_awake, color: SleepStageColors.lavender),
    HypnogramRow(label: strings.stage_rem, color: SleepStageColors.sage),
    HypnogramRow(
      label: strings.stage_light,
      color: context.colors.espressoSoft,
    ),
    HypnogramRow(label: strings.stage_deep, color: SleepStageColors.ember),
  ];
}

/// Evre kaynağının kullanıcı metni (ISKELET §9.1).
String stageSourceLabel(AppStrings strings, StageSource source) =>
    switch (source) {
      StageSource.duration => strings.stages_sourceDuration,
      StageSource.diary => strings.stages_sourceDiary,
      StageSource.movement => strings.stages_sourceMovement,
      StageSource.health => strings.stages_sourceHealth,
    };

/// Kaydın kaynak metni: sağlıktan gelen ama evresi olmayan gecede süre
/// sağlıktan, evreler toplam uykudan tahminidir.
String entryStageSourceLabel(AppStrings strings, SleepEntry entry) =>
    entry.stageSource == StageSource.health && entry.measuredStages == null
    ? strings.stages_sourceHealthEstimated
    : stageSourceLabel(strings, entry.stageSource);

/// Bugün: hareketten tahmini ya da sağlık uygulamasından ölçülen gecenin
/// hipnogramı. Temel grafik ücretsiz; dokunarak dakika dakika ayrıntı (ve
/// hareket gecesinde hareket grafiği) premium. Veri yoksa hiçbir şey
/// çizmez.
class HypnogramCard extends ConsumerWidget {
  const HypnogramCard({required this.entry, super.key});

  final SleepEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (entry.stageSource == StageSource.health) {
      final health = ref.watch(healthNightProvider(entry.id)).value;
      if (health == null) return const SizedBox.shrink();
      return HypnogramPanel(
        start: health.start,
        minutes: health.minutes,
        stages: health.stages,
        source: StageSource.health,
      );
    }
    final movement = ref.watch(nightMovementProvider(entry.id)).value;
    if (movement == null) return const SizedBox.shrink();
    return HypnogramPanel.movement(movement: movement);
  }
}

/// Kart gövdesi; galeride de kullanılır.
class HypnogramPanel extends StatelessWidget {
  const HypnogramPanel({
    required this.start,
    required this.minutes,
    required this.stages,
    required this.source,
    this.counts,
    super.key,
  });

  HypnogramPanel.movement({required NightMovement movement, Key? key})
    : this(
        start: movement.data.start,
        minutes: movement.hypnogram.minutes,
        stages: movement.hypnogram.stages,
        source: StageSource.movement,
        counts: movement.data.counts,
        key: key,
      );

  final DateTime start;

  /// Dakika başına evre; null çizilmez.
  final List<SleepStage?> minutes;
  final SleepStages stages;

  /// `movement` ya da `health`; alt başlık ve not buna göre.
  final StageSource source;

  /// Dakikalık hareket sayıları (yalnız hareket gecesi).
  final List<int>? counts;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = context.colors;
    final text = context.text;
    final health = source == StageSource.health;
    final rows = hypnogramRows(context);
    final rowOf = [for (final m in minutes) m?.row];
    final awake = minutes.where((m) => m == SleepStage.awake).length;
    final semantic =
        (health
        ? strings.stages_hypnoSemanticHealth
        : strings.stages_hypnoSemantic)(
          formatDuration(strings, stages.deep),
          formatDuration(strings, stages.rem),
          formatDuration(strings, stages.light),
          formatDuration(strings, awake),
        );
    final counts = this.counts;
    final peak = counts?.fold<int>(0, (m, c) => c > m ? c : m) ?? 0;

    String tooltip(int i) {
      final stage = i < minutes.length ? minutes[i] : null;
      return strings.stages_tooltip(
        formatClockOf(start.add(Duration(minutes: i))),
        stage == null ? strings.stages_unknown : stage.label(strings),
      );
    }

    return SurfaceCard(
      radius: AppRadius.lgPlusAll,
      padding: const EdgeInsets.all(AppSpacing.lgPlus),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(strings.stages_hypnoTitle, style: text.cardTitle),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            health
                ? strings.stages_hypnoSourceHealth
                : strings.stages_hypnoSource,
            style: text.caption.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.lg),
          PremiumGate(
            title: strings.stages_detailTitle,
            message: counts == null
                ? strings.stages_detailBodyHealth
                : strings.stages_detailBody,
            preview: HypnogramChart(
              rows: rows,
              minutes: rowOf,
              start: start,
              semanticLabel: semantic,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HypnogramChart(
                  rows: rows,
                  minutes: rowOf,
                  start: start,
                  semanticLabel: semantic,
                  tooltipFor: tooltip,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  strings.stages_detailHint,
                  style: text.caption.copyWith(color: colors.textSecondary),
                ),
                if (counts != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  Text(strings.stages_movementTitle, style: text.bodyStrong),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    strings.stages_movementBody,
                    style: text.caption.copyWith(color: colors.textSecondary),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  MovementBarsChart(
                    counts: counts,
                    color: colors.espressoSoft,
                    semanticLabel: strings.stages_movementSemantic(
                      counts.length,
                      peak,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            health ? strings.stages_hypnoNoteHealth : strings.stages_hypnoNote,
            style: text.caption.copyWith(color: colors.textSecondary),
          ),
        ],
      ),
    );
  }
}
