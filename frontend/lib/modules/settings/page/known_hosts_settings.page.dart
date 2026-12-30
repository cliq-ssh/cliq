import 'package:cliq/modules/settings/model/known_host_full.model.dart';
import 'package:cliq/modules/settings/page/abstract_settings_page.dart';
import 'package:cliq/modules/settings/provider/known_host.provider.dart';
import 'package:cliq/modules/settings/ui/known_host_card.dart';
import 'package:cliq/shared/ui/entity_card_view.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class const KnownHostsSettingsPage({super.key}) extends AbstractSettingsPage {
  @override
  String get title => 'known_hosts.title'.tr();

  @override
  Widget buildBodyWrapper(BuildContext context, WidgetRef ref, Widget body) =>
      body;

  @override
  Widget buildBody(BuildContext context, WidgetRef ref) {
    final knownHosts = ref.watch(knownHostProvider);

    return EntityCardView<KnownHostFull>(
      entities: knownHosts.entities,
      entityCardBuilder: (knownHost) => KnownHostCard(knownHost: knownHost),
      viewTypeKey: .knownHostsCardViewType,
      noEntitiesTitle: 'known_hosts.empty.title'.tr(),
      noEntitiesSubtitle: 'known_hosts.empty.subtitle'.tr(),
      filterableVaultId: (k) => k.vaultId,
    );
  }
}
