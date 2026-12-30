import 'package:cliq/modules/connections/model/connection_full.model.dart';
import 'package:cliq/modules/connections/provider/connection.provider.dart';
import 'package:cliq/modules/connections/ui/connection_card.dart';
import 'package:cliq/modules/connections/ui/create_or_edit_connection_sheet.dart';
import 'package:cliq/shared/model/page_path.model.dart';
import 'package:cliq/shared/provider/tab.provider.dart';
import 'package:cliq/shared/provider/window_scope.provider.dart';
import 'package:cliq/shared/ui/entity_card_view.dart';
import 'package:cliq/shared/ui/navigation/navigation_shell.dart';
import 'package:cliq/shared/utils/commons.dart';
import 'package:cliq/shared/utils/platform_utils.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart' hide Router;

class ConnectionsPage extends StatefulHookConsumerWidget {
  static const PagePathBuilder pagePath = PagePathBuilder('/');

  const new({super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() =>
      _ConnectionsPageState();
}

class _ConnectionsPageState extends ConsumerState<ConnectionsPage> {
  @override
  Widget build(BuildContext context) {
    final connections = ref.watch(connectionProvider);
    final groupedConnections = useState<Map<String, List<ConnectionFull>>>({});

    useEffect(() {
      final Map<String, List<ConnectionFull>> grouped = {};
      for (final connection in connections.entities) {
        final group = connection.groupName ?? 'connections.ungrouped'.tr();
        grouped.putIfAbsent(group, () => []);
        grouped[group]!.add(connection);
      }
      groupedConnections.value = grouped;

      return null;
    }, [connections]);

    return Padding(
      padding: const .only(top: 16),
      child: EntityCardView<ConnectionFull>.grouped(
        groupedEntities: groupedConnections.value,
        viewTypeKey: .connectionsCardViewType,
        entityCardBuilder: (connection) =>
            ConnectionCard(connection: connection),
        noEntitiesTitle: 'connections.empty.title'.tr(),
        noEntitiesSubtitle: 'connections.empty.subtitle'.tr(),
        addEntityTitle: 'connections.add'.tr(),
        filterableVaultId: (c) => c.vaultId,
        onAddEntity: () => Commons.showResponsiveSheet(
          (_) => const CreateOrEditConnectionSheet.create(),
        ),
        actions: [
          if (PlatformUtils.isMobile)
            FButton.icon(
              variant: .outline,
              onPress: () => ref
                  .read(tabProvider.notifier)
                  .openNewAndMaybeGo(
                    NavigationShell.of(context),
                    ref.read(currentWindowIdProvider),
                    content: .settings,
                  ),
              child: const Icon(LucideIcons.settings),
            ),
        ],
      ),
    );
  }
}
