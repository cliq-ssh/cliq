import 'package:cliq/modules/identities/model/identity_full.model.dart';
import 'package:cliq/modules/identities/provider/identity_service.provider.dart';
import 'package:cliq/modules/identities/ui/create_or_edit_identity_sheet.dart';
import 'package:cliq/modules/settings/provider/sync.provider.dart';
import 'package:cliq/shared/ui/title_card.dart';
import 'package:cliq/shared/utils/commons.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:forui/forui.dart';
import 'package:forui_hooks/forui_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

class const IdentityCard({super.key, required final IdentityFull identity})
    extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final popoverController = useFPopoverController();

    final hasVaultError = ref.watch(vaultHasErrorProvider(identity.vault.id));

    edit() async {
      await popoverController.hide();
      if (!context.mounted) return;

      return Commons.showResponsiveSheet(
        (_) => CreateOrEditIdentitySheet.edit(identity),
      );
    }

    delete() async {
      await popoverController.hide();
      return Commons.showDeleteDialog(
        entity: identity.label,
        onDelete: () async {
          await ref
              .read(identityServiceProvider)
              .deleteById(identity.id, identity.credentialIds);
          await ref
              .read(syncProvider.notifier)
              .pullAndPushVault(vaultId: identity.vaultId);
        },
      );
    }

    return TitleCard(
      title: Row(
        spacing: 8,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Row(
              spacing: 16,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: context.theme.colors.border,
                    borderRadius: .circular(16),
                  ),
                  child: const Icon(LucideIcons.users, size: 28),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        identity.label,
                        overflow: .fade,
                        softWrap: false,
                        style: context.theme.typography.body.lg,
                      ),
                      Text(
                        identity.username,
                        style: context.theme.typography.body.xs.copyWith(
                          color: context.theme.colors.mutedForeground,
                        ),
                      ),
                      if (identity.credentialIds.isNotEmpty)
                        Text(
                          'identities.credential_amount',
                          style: context.theme.typography.body.xs.copyWith(
                            color: context.theme.colors.mutedForeground,
                            fontWeight: .normal,
                          ),
                        ).plural(identity.credentialIds.length),
                    ],
                  ),
                ),
              ],
            ),
          ),
          FPopoverMenu(
            arrow: .childCenter,
            control: .managed(controller: popoverController),
            menu: [
              FItemGroup(
                children: [
                  FItem(
                    prefix: const Icon(LucideIcons.pencil),
                    title: Text('common.edit'.tr()),
                    enabled: !hasVaultError,
                    onPress: hasVaultError ? null : edit,
                  ),
                  FItem(
                    variant: .destructive,
                    prefix: const Icon(LucideIcons.trash),
                    title: Text('common.delete'.tr()),
                    enabled: !hasVaultError,
                    onPress: hasVaultError ? null : delete,
                  ),
                ],
              ),
            ],
            builder: (_, controller, _) => FButton.icon(
              onPress: controller.toggle,
              child: const Icon(LucideIcons.ellipsis),
            ),
          ),
        ],
      ),
    );
  }
}
