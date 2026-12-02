import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uyku/core/strings/app_strings.dart';
import 'package:uyku/core/theme/app_motion.dart';
import 'package:uyku/core/theme/app_radius.dart';
import 'package:uyku/core/theme/app_sizes.dart';
import 'package:uyku/core/theme/app_spacing.dart';
import 'package:uyku/core/theme/app_theme.dart';
import 'package:uyku/core/utils/formatters.dart';
import 'package:uyku/core/widgets/app_icon.dart';
import 'package:uyku/core/widgets/circle_icon_button.dart';
import 'package:uyku/core/widgets/pressable.dart';
import 'package:uyku/core/widgets/screen_header.dart';
import 'package:uyku/core/widgets/state_views.dart';
import 'package:uyku/features/sleep_log/domain/sleep_entry.dart';
import 'package:uyku/features/sleep_log/presentation/log_editor.dart';

/// Kaydet ekranı: katlanabilir "Sabah günlüğü (isteğe bağlı)". Dalma,
/// uyanma sayısı ve uyanık süre; girilince toplam uyku ve verim görünür.
class MorningDiarySection extends ConsumerStatefulWidget {
  const MorningDiarySection({required this.draft, super.key});

  final LogDraft draft;

  @override
  ConsumerState<MorningDiarySection> createState() =>
      _MorningDiarySectionState();
}

class _MorningDiarySectionState extends ConsumerState<MorningDiarySection> {
  late bool _open = widget.draft.hasAnyDiary;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = context.colors;
    final text = context.text;
    final draft = widget.draft;
    final editor = ref.read(logEditorProvider.notifier);
    final preview = draft.toEntry();

    return SurfaceCard(
      radius: AppRadius.lgPlusAll,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lgPlus,
        vertical: AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Pressable(
            semanticLabel: strings.stages_diaryTitle,
            toggled: _open,
            excludeChildSemantics: true,
            onPressed: () => setState(() => _open = !_open),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppSizes.touch),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      strings.stages_diaryTitle,
                      style: text.cardTitle,
                    ),
                  ),
                  AnimatedRotation(
                    turns: _open ? 0.25 : 0,
                    duration: AppMotion.of(context, AppMotion.toggle),
                    child: AppIcon(
                      AppIcons.chevronRight,
                      color: colors.textSecondary,
                      size: AppSizes.iconSmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_open) ...[
            Text(
              preview.diaryFromMovement
                  ? strings.stages_diaryFromMovement
                  : strings.stages_diaryBody,
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
            const SizedBox(height: AppSpacing.sm),
            _DiaryStepper(
              label: strings.stages_latency,
              value: draft.latencyMinutes,
              format: strings.duration_minutes,
              step: LogDraft.latencyStep,
              max: LogDraft.latencyMax,
              onChanged: editor.setLatency,
            ),
            _DiaryStepper(
              label: strings.stages_awakenings,
              value: draft.awakenings,
              format: strings.stages_times,
              step: LogDraft.awakeningsStep,
              max: LogDraft.awakeningsMax,
              onChanged: editor.setAwakenings,
            ),
            _DiaryStepper(
              label: strings.stages_waso,
              value: draft.wasoMinutes,
              format: strings.duration_minutes,
              step: LogDraft.wasoStep,
              max: LogDraft.wasoMax,
              onChanged: editor.setWaso,
            ),
            if (preview.efficiencyPercent != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(height: AppSizes.divider, color: colors.outline),
              const SizedBox(height: AppSpacing.sm),
              SleepEfficiencyRows(entry: preview),
            ],
            if (draft.hasAnyDiary)
              Align(
                alignment: Alignment.centerLeft,
                child: LinkButton(
                  label: strings.stages_clear,
                  onPressed: editor.clearDiary,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// − değer + satırı (hedef süre stepper deseni, küçük ölçüde).
class _DiaryStepper extends StatelessWidget {
  const _DiaryStepper({
    required this.label,
    required this.value,
    required this.format,
    required this.step,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final int? value;
  final String Function(int value) format;
  final int step;
  final int max;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = context.colors;
    final text = context.text;
    final v = value;
    final shown = v == null ? strings.stages_notEntered : format(v);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xsPlus),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              liveRegion: true,
              label: '$label: $shown',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: text.bodyMedium.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    shown,
                    style: v == null
                        ? text.bodyMedium.copyWith(color: colors.textSecondary)
                        : text.valueMedium,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          CircleIconButton(
            icon: AppIcons.minus,
            semanticLabel: strings.stages_decrease(label),
            onPressed: v == null || v <= 0 ? null : () => onChanged(v - step),
          ),
          const SizedBox(width: AppSpacing.sm),
          CircleIconButton(
            icon: AppIcons.plus,
            semanticLabel: strings.stages_increase(label),
            // Girilmemişken ilk dokunuş bir adım yazar.
            onPressed: v != null && v >= max
                ? null
                : () => onChanged(v == null ? step : v + step),
          ),
        ],
      ),
    );
  }
}

/// "Uyuma süresi" ve "Uyku verimi" satırları; verim yoksa hiçbir şey.
class SleepEfficiencyRows extends StatelessWidget {
  const SleepEfficiencyRows({required this.entry, super.key});

  final SleepEntry entry;

  @override
  Widget build(BuildContext context) {
    final efficiency = entry.efficiencyPercent;
    if (efficiency == null) return const SizedBox.shrink();
    final strings = AppStrings.of(context);
    final colors = context.colors;
    final text = context.text;

    Widget row(String label, String value) => MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: text.bodyMedium.copyWith(color: colors.textSecondary),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(value, style: text.valueMedium),
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row(
          strings.stages_asleep,
          formatDuration(strings, entry.totalSleepMinutes),
        ),
        row(strings.stages_efficiencyLabel, strings.stages_percent(efficiency)),
      ],
    );
  }
}
