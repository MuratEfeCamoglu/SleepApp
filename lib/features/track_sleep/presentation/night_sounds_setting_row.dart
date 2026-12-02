import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uyku/core/router/app_router.dart';
import 'package:uyku/core/strings/app_strings.dart';
import 'package:uyku/core/theme/sleep_stage_colors.dart';
import 'package:uyku/core/widgets/app_icon.dart';
import 'package:uyku/core/widgets/app_sheet.dart';
import 'package:uyku/core/widgets/app_switch.dart';
import 'package:uyku/core/widgets/settings_group.dart';
import 'package:uyku/features/premium/presentation/premium_providers.dart';
import 'package:uyku/features/settings/presentation/settings_controller.dart';
import 'package:uyku/features/track_sleep/presentation/sound_providers.dart';

/// Ayarlar → Uyku: "Gece sesleri (ses seviyesi)". Premium değilse kilitli
/// satır `/premium`a gider. Açarken önce açıklama, sonra mikrofon izni;
/// izin verilmezse ayar kapalı kalır.
class NightSoundsSettingRow extends ConsumerWidget {
  const NightSoundsSettingRow({super.key});

  Future<void> _enable(BuildContext context, WidgetRef ref) async {
    final strings = AppStrings.of(context);
    final ok = await confirmSheet(
      context,
      title: strings.nightSounds_introTitle,
      body: strings.nightSounds_introBody,
      confirmLabel: strings.nightSounds_introConfirm,
    );
    if (!ok) return;
    final granted = await ref
        .read(soundLevelSourceProvider)
        .hasPermission(request: true);
    if (!granted) {
      if (context.mounted) showAppToast(context, strings.nightSounds_denied);
      return;
    }
    await ref
        .read(settingsControllerProvider.notifier)
        .setNightSounds(enabled: true);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = AppStrings.of(context);
    final premium = ref.watch(isPremiumProvider);
    final on = ref.watch(
      settingsControllerProvider.select((s) => s.nightSounds),
    );
    if (!premium) {
      return SettingsRow(
        icon: AppIcons.lock,
        iconColor: SleepStageColors.honeyDeep,
        label: strings.nightSounds_settingRow,
        value: strings.nightSounds_settingLocked,
        onPressed: () => context.push(AppRoutes.premium),
      );
    }
    return SettingsRow(
      icon: AppIcons.mic,
      iconColor: SleepStageColors.honeyDeep,
      label: strings.nightSounds_settingRow,
      trailing: AppSwitch(
        value: on,
        semanticLabel: strings.nightSounds_settingRow,
        onChanged: (v) => v
            ? _enable(context, ref)
            : ref
                  .read(settingsControllerProvider.notifier)
                  .setNightSounds(enabled: false),
      ),
    );
  }
}
