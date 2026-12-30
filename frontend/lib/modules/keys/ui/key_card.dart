import 'package:cliq/modules/keys/provider/key_service.provider.dart';
import 'package:cliq/modules/keys/ui/create_or_edit_key_sheet.dart';
import 'package:cliq/modules/settings/provider/sync.provider.dart';
import 'package:cliq/shared/data/database.dart';
import 'package:cliq/shared/hook/use_card_menu.dart';
import 'package:cliq/shared/ui/title_card.dart';
import 'package:cliq/shared/utils/commons.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart' hide Key;

class const KeyCard({super.key, required final Key keyEntity})
    extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cardMenu = useCardMenu();

    final hasVaultError = ref.watch(vaultHasErrorProvider(keyEntity.vaultId));

    edit() async {
      await cardMenu.hide();
      if (!context.mounted) return;

      return Commons.showResponsiveSheet(
        (_) => CreateOrEditKeySheet.edit(keyEntity),
      );
    }

    delete() async {
      await cardMenu.hide();
      return Commons.showDeleteDialog(
        entity: keyEntity.label,
        onDelete: () async {
          await ref.read(keyServiceProvider).deleteById(keyEntity.id);
          await ref
              .read(syncProvider.notifier)
              .pullAndPushVault(vaultId: keyEntity.vaultId);
        },
      );
    }

    final menu = <FItemGroupMixin>[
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
    ];

    return cardMenu.contextMenu(
      menu: menu,
      child: TitleCard(
        title: Row(
          spacing: 8,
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
                    child: const Icon(LucideIcons.keyRound, size: 28),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          keyEntity.label,
                          overflow: .fade,
                          softWrap: false,
                          style: context.theme.typography.body.lg,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            cardMenu.button(menu),
          ],
        ),
      ),
    );
  }
}
