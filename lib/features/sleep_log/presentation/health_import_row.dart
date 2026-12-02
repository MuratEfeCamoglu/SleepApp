import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uyku/core/strings/app_strings.dart';
import 'package:uyku/core/theme/app_spacing.dart';
import 'package:uyku/core/theme/app_theme.dart';
import 'package:uyku/core/theme/sleep_stage_colors.dart';
import 'package:uyku/core/widgets/app_icon.dart';
import 'package:uyku/core/widgets/app_sheet.dart';
import 'package:uyku/core/widgets/primary_pill_button.dart';
import 'package:uyku/core/widgets/settings_group.dart';
import 'package:uyku/features/sleep_log/data/health_sleep_source.dart';
import 'package:uyku/features/sleep_log/presentation/health_import_controller.dart';

/// Ayarlar → Veri: "Sağlık uygulamasından içe aktar". Yalnız Android ve
/// iOS'ta gösterilir (çağıran platformu denetler).
class HealthImportRow extends ConsumerWidget {
  const HealthImportRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = AppStrings.of(context);
    final state = ref.watch(healthImportControllerProvider);
    final platform = ref.watch(healthSleepSourceProvider).platform;
    final app = platform == HealthPlatform.appleHealth
        ? strings.healthImport_appleHealth
        : strings.healthImport_healthConnect;
    final importing = state is HealthImportImporting;
    return SettingsRow(
      icon: AppIcons.heart,
      iconColor: SleepStageColors.lavenderDeep,
      label: strings.healthImport_row,
      value: switch (state) {
        HealthImportImporting() => strings.healthImport_importing,
        HealthImportDenied() => strings.healthImport_deniedValue,
        HealthImportUnavailable() => strings.healthImport_missingValue,
        _ => app,
      },
      onPressed: importing ? null : () => _run(context, ref, app),
    );
  }

  Future<void> _run(BuildContext context, WidgetRef ref, String app) async {
    final strings = AppStrings.of(context);
    final controller = ref.read(healthImportControllerProvider.notifier);
    final result = await controller.run(
      confirm: (conflicts) => confirmSheet(
        context,
        title: strings.healthImport_conflictTitle,
        body: strings.healthImport_conflictBody(conflicts),
        confirmLabel: strings.healthImport_conflictConfirm,
        cancelLabel: strings.healthImport_conflictKeep,
      ),
    );
    if (!context.mounted) return;
    switch (result) {
      case HealthImportDone(:final count, :final skipped):
        showAppToast(
          context,
          skipped > 0
              ? strings.healthImport_doneSkipped(count, skipped)
              : strings.healthImport_done(count),
        );
      case HealthImportFailed():
        showAppToast(context, strings.healthImport_failed);
      case HealthImportDenied():
        await _info(
          context,
          strings.healthImport_deniedTitle,
          strings.healthImport_deniedBody(app),
        );
      case HealthImportUnavailable(:final updateRequired):
        final install = await confirmSheet(
          context,
          title: strings.healthImport_missingTitle,
          body: updateRequired
              ? strings.healthImport_updateBody
              : strings.healthImport_missingBody,
          confirmLabel: strings.healthImport_install,
        );
        if (install) await controller.install();
      case HealthImportIdle() || HealthImportImporting():
        break;
    }
  }

  Future<void> _info(BuildContext context, String title, String body) =>
      showAppSheet<void>(
        context,
        builder: (context) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: context.text.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Text(
              body,
              style: context.text.bodyMedium.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            PrimaryPillButton(
              label: AppStrings.of(context).healthImport_ok,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      );
}
