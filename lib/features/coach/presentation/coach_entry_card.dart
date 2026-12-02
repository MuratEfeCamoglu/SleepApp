import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uyku/core/router/app_router.dart';
import 'package:uyku/core/strings/app_strings.dart';
import 'package:uyku/core/theme/app_radius.dart';
import 'package:uyku/core/theme/app_sizes.dart';
import 'package:uyku/core/theme/app_spacing.dart';
import 'package:uyku/core/theme/app_theme.dart';
import 'package:uyku/core/theme/sleep_stage_colors.dart';
import 'package:uyku/core/utils/formatters.dart';
import 'package:uyku/core/widgets/app_icon.dart';
import 'package:uyku/core/widgets/pressable.dart';
import 'package:uyku/core/widgets/screen_header.dart';
import 'package:uyku/features/coach/domain/coach_plan.dart';
import 'package:uyku/features/coach/presentation/coach_providers.dart';

/// Uyku sağlığı ekranındaki giriş kartı → `/coach`.
class CoachEntryCard extends ConsumerWidget {
  const CoachEntryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = AppStrings.of(context);
    final colors = context.colors;
    final text = context.text;
    final plan = ref.watch(coachProvider);
    final body = plan == null
        ? strings.coach_cardBodyOff
        : strings.coach_cardBodyOn(
            strings.coach_week(plan.week, CoachRules.programWeeks),
            formatClockRange(strings, plan.bedtimeMinute, plan.wakeMinute),
          );
    return Pressable(
      onPressed: () => context.push(AppRoutes.coach),
      semanticLabel: '${strings.coach_title}, $body',
      excludeChildSemantics: true,
      child: SurfaceCard(
        radius: AppRadius.lgAll,
        child: Row(
          children: [
            Container(
              width: AppSizes.tipIcon,
              height: AppSizes.tipIcon,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: SleepStageColors.emberDeep,
                shape: BoxShape.circle,
              ),
              child: const AppIcon(
                AppIcons.target,
                color: SleepStageColors.creamIcon,
              ),
            ),
            const SizedBox(width: AppSpacing.mdPlus),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(strings.coach_title, style: text.cardTitle),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    body,
                    style: text.bodySmall.copyWith(color: colors.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            AppIcon(AppIcons.chevronRight, color: colors.textSecondary),
          ],
        ),
      ),
    );
  }
}
