import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uyku/core/providers/core_providers.dart';
import 'package:uyku/core/router/app_router.dart';
import 'package:uyku/core/strings/app_strings.dart';
import 'package:uyku/core/theme/app_colors.dart';
import 'package:uyku/core/theme/app_radius.dart';
import 'package:uyku/core/theme/app_sizes.dart';
import 'package:uyku/core/theme/app_spacing.dart';
import 'package:uyku/core/theme/app_theme.dart';
import 'package:uyku/core/theme/sleep_stage_colors.dart';
import 'package:uyku/core/utils/formatters.dart';
import 'package:uyku/core/widgets/app_icon.dart';
import 'package:uyku/core/widgets/pressable.dart';
import 'package:uyku/core/widgets/screen_header.dart';
import 'package:uyku/features/energy/domain/energy_curve.dart';
import 'package:uyku/features/energy/presentation/energy_providers.dart';

extension EnergyWindowKindUi on EnergyWindowKind {
  String label(AppStrings strings) => switch (this) {
    EnergyWindowKind.peak => strings.energy_peak,
    EnergyWindowKind.dip => strings.energy_dip,
    EnergyWindowKind.nap => strings.energy_nap,
    EnergyWindowKind.windDown => strings.energy_windDown,
  };

  String body(AppStrings strings) => switch (this) {
    EnergyWindowKind.peak => strings.energy_peakBody,
    EnergyWindowKind.dip => strings.energy_dipBody,
    EnergyWindowKind.nap => strings.energy_napBody,
    EnergyWindowKind.windDown => strings.energy_windDownBody,
  };

  AppIconData get icon => switch (this) {
    EnergyWindowKind.peak => AppIcons.sun,
    EnergyWindowKind.dip => AppIcons.arrowDown,
    EnergyWindowKind.nap => AppIcons.moon,
    EnergyWindowKind.windDown => AppIcons.breath,
  };

  /// Dolu ikon dairesi için deep ton (krem ikon yalnız deep tonlara konur).
  Color deepColor(AppColors colors) => switch (this) {
    EnergyWindowKind.peak => SleepStageColors.honeyDeep,
    EnergyWindowKind.dip => colors.espressoDeep,
    EnergyWindowKind.nap => SleepStageColors.sageDeep,
    EnergyWindowKind.windDown => SleepStageColors.lavenderDeep,
  };
}

/// `10:30 – 12:30`
String energyRange(AppStrings strings, EnergyWindow w) =>
    formatClockRange(strings, minuteOfDayOf(w.start), minuteOfDayOf(w.end));

/// Deep ton daire + krem ikon.
class EnergyIconCircle extends StatelessWidget {
  const EnergyIconCircle({required this.icon, required this.color, super.key});

  final AppIconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppSizes.tipIcon,
      height: AppSizes.tipIcon,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: AppIcon(icon, color: SleepStageColors.creamIcon),
    );
  }
}

/// Sıradaki (veya süren) zirve/düşüş penceresi. Bugün'de dokununca
/// `/energy` açılır ([linked]); `/energy`'de ücretsiz önizlemedir.
class EnergyNextCard extends ConsumerWidget {
  const EnergyNextCard({this.linked = true, super.key});

  final bool linked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(energyTodayProvider).value;
    if (data == null) return const SizedBox.shrink();
    final strings = AppStrings.of(context);
    final colors = context.colors;
    final text = context.text;
    final now = ref.watch(clockProvider).now();
    final window = data.curve.upcoming(now);
    if (window == null && linked) return const SizedBox.shrink();

    final String title;
    final String body;
    if (window == null) {
      title = strings.energy_dayOver;
      body = strings.energy_disclaimer;
    } else {
      final kind = window.kind.label(strings);
      final range = energyRange(strings, window);
      title = window.start.isAfter(now)
          ? strings.energy_next(kind, range)
          : strings.energy_nowWindow(kind, range);
      body = linked ? strings.energy_cardBody : window.kind.body(strings);
    }
    final kind = window?.kind ?? EnergyWindowKind.windDown;

    final card = SurfaceCard(
      radius: AppRadius.lgAll,
      child: Row(
        children: [
          EnergyIconCircle(icon: kind.icon, color: kind.deepColor(colors)),
          const SizedBox(width: AppSpacing.mdPlus),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.cardTitle),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  body,
                  style: text.bodySmall.copyWith(color: colors.textSecondary),
                ),
              ],
            ),
          ),
          if (linked) ...[
            const SizedBox(width: AppSpacing.sm),
            AppIcon(AppIcons.chevronRight, color: colors.textSecondary),
          ],
        ],
      ),
    );
    if (!linked) return MergeSemantics(child: card);
    return Pressable(
      onPressed: () => context.push(AppRoutes.energy),
      semanticLabel: '$title, $body',
      excludeChildSemantics: true,
      child: card,
    );
  }
}
