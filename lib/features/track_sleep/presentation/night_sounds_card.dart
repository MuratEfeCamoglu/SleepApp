import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uyku/core/strings/app_strings.dart';
import 'package:uyku/core/theme/app_radius.dart';
import 'package:uyku/core/theme/app_sizes.dart';
import 'package:uyku/core/theme/app_spacing.dart';
import 'package:uyku/core/theme/app_theme.dart';
import 'package:uyku/core/theme/sleep_stage_colors.dart';
import 'package:uyku/core/utils/formatters.dart';
import 'package:uyku/core/widgets/legend_dot.dart';
import 'package:uyku/core/widgets/screen_header.dart';
import 'package:uyku/features/premium/presentation/premium_gate.dart';
import 'package:uyku/features/track_sleep/domain/sound_events.dart';
import 'package:uyku/features/track_sleep/presentation/sound_providers.dart';

/// Bugün: Gece sesleri (F14). Yalnız ses seviyesi verisi olan gecede
/// görünür; içeriğin tamamı premium.
class NightSoundsCard extends ConsumerWidget {
  const NightSoundsCard({required this.nightId, super.key});

  final String nightId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sounds = ref.watch(nightSoundsProvider(nightId)).value;
    if (sounds == null) return const SizedBox.shrink();
    return NightSoundsPanel(sounds: sounds);
  }
}

/// Kart gövdesi; galeride ve testlerde de kullanılır.
class NightSoundsPanel extends StatelessWidget {
  const NightSoundsPanel({required this.sounds, super.key});

  final NightSounds sounds;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = context.colors;
    final text = context.text;
    final data = sounds.data;
    final summary = sounds.summary;
    final end = data.start.add(Duration(minutes: data.length));
    return SurfaceCard(
      radius: AppRadius.lgPlusAll,
      padding: const EdgeInsets.all(AppSpacing.lgPlus),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(strings.nightSounds_title, style: text.cardTitle),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            strings.nightSounds_source,
            style: text.caption.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.lg),
          PremiumGate(
            title: strings.nightSounds_lockTitle,
            message: strings.nightSounds_lockBody,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SoundLevelChart(
                  sounds: sounds,
                  semanticLabel: strings.nightSounds_semantic(
                    data.length,
                    summary.eventCount,
                    summary.snoringMinutes,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Text(
                      formatClockOf(data.start),
                      style: text.navLabel.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      formatClockOf(end),
                      style: text.navLabel.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.lgPlus,
                  runSpacing: AppSpacing.smPlus,
                  children: [
                    LegendDot(
                      label: strings.nightSounds_legendEvent,
                      color: SleepStageColors.ember,
                    ),
                    LegendDot(
                      label: strings.nightSounds_legendSnoring,
                      color: SleepStageColors.honey,
                    ),
                    LegendDot(
                      label: strings.nightSounds_legendQuiet,
                      color: colors.surfaceMuted,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  strings.nightSounds_events(summary.eventCount),
                  style: text.bodyStrong,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  summary.snoringMinutes > 0
                      ? strings.nightSounds_snoring(
                          formatDurationShort(strings, summary.snoringMinutes),
                        )
                      : strings.nightSounds_noSnoring,
                  style: text.bodyMedium,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            strings.nightSounds_note,
            style: text.caption.copyWith(color: colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// Dakikalık tepe seviyesi çubukları (tabanın üstündeki dB). Olay dakikaları
/// `ember`, horlama olabilir `honey`, diğerleri `surfaceMuted`; renk
/// lejantla birlikte okunur.
class SoundLevelChart extends StatelessWidget {
  const SoundLevelChart({
    required this.sounds,
    required this.semanticLabel,
    super.key,
  });

  final NightSounds sounds;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: semanticLabel,
      excludeSemantics: true,
      child: SizedBox(
        height: AppSizes.movementChart,
        width: double.infinity,
        child: CustomPaint(
          painter: _SoundBarsPainter(
            sounds: sounds,
            quiet: colors.surfaceMuted,
            base: colors.outline,
          ),
        ),
      ),
    );
  }
}

class _SoundBarsPainter extends CustomPainter {
  _SoundBarsPainter({
    required this.sounds,
    required this.quiet,
    required this.base,
  });

  final NightSounds sounds;
  final Color quiet;
  final Color base;

  /// Çubuk tavanı: tabanın bu kadar dB üstü tam yüksekliktir.
  static const rangeDb = 40.0;

  @override
  void paint(Canvas canvas, Size size) {
    final peaks = sounds.data.peaks;
    final n = peaks.length;
    if (n == 0) return;
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      Paint()
        ..color = base
        ..strokeWidth = 1,
    );
    final floor = soundFloor(sounds.data.means) ?? SoundEventRules.minDb;
    final step = size.width / n;
    final paint = Paint();
    for (var i = 0; i < n; i++) {
      final p = peaks[i];
      if (p == null) continue;
      final ratio = ((p - floor) / rangeDb).clamp(0.0, 1.0);
      final h = math.max(1, ratio * size.height).toDouble();
      paint.color = switch (sounds.kindAt(i)) {
        SoundEventKind.possibleSnoring => SleepStageColors.honey,
        SoundEventKind.loud || SoundEventKind.other => SleepStageColors.ember,
        null => quiet,
      };
      canvas.drawRect(
        Rect.fromLTWH(i * step, size.height - h, math.max(step, 1), h),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_SoundBarsPainter old) =>
      old.sounds != sounds || old.quiet != quiet || old.base != base;
}
