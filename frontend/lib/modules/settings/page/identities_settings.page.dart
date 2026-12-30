import 'package:cliq/modules/identities/model/identity_full.model.dart';
import 'package:cliq/modules/identities/provider/identity.provider.dart';
import 'package:cliq/modules/identities/ui/create_or_edit_identity_sheet.dart';
import 'package:cliq/modules/identities/ui/identity_card.dart';
import 'package:cliq/modules/settings/page/abstract_settings_page.dart';
import 'package:cliq/shared/ui/entity_card_view.dart';
import 'package:cliq/shared/utils/commons.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class const IdentitiesSettingsPage({super.key}) extends AbstractSettingsPage {
  @override
  String get title => 'identities.title'.tr();

  @override
  Widget buildBodyWrapper(BuildContext context, WidgetRef ref, Widget body) =>
      body;

  @override
  Widget buildBody(BuildContext context, WidgetRef ref) {
    final identities = ref.watch(identityProvider);

    return EntityCardView<IdentityFull>(
      entities: identities.entities,
      viewTypeKey: .identitiesCardViewType,
      noEntitiesTitle: 'identities.empty.title'.tr(),
      noEntitiesSubtitle: 'identities.empty.subtitle'.tr(),
      addEntityTitle: 'identities.add'.tr(),
      onAddEntity: () => Commons.showResponsiveSheet(
        (_) => const CreateOrEditIdentitySheet.create(),
      ),
      filterableVaultId: (i) => i.vaultId,
      entityCardBuilder: (identity) => IdentityCard(identity: identity),
    );
  }
}
