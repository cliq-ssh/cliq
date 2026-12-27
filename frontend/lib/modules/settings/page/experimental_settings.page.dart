import 'package:cliq/modules/settings/page/abstract_settings_page.dart';
import 'package:cliq/shared/data/store.dart';
import 'package:cliq/shared/model/app_feature.model.dart';
import 'package:cliq/shared/provider/store.provider.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

/// Switches the toggleable [AppFeature]s this platform and build can have.
class const ExperimentalSettingsPage({super.key}) extends AbstractSettingsPage {
  @override
  String get title => 'settings.experimental.title'.tr();

  @override
  Widget buildBody(BuildContext context, WidgetRef ref) {
    final states = useStore(StoreKey.features);

    return FTileGroup(
      divider: .full,
      children: [
        for (final feature in AppFeature.experimentals)
          FTile(
            prefix: Icon(feature.icon ?? LucideIcons.zap),
            title: Text(feature.title, overflow: .visible),
            subtitle: Text(feature.description, overflow: .visible),
            suffix: FSwitch(
              value: feature.isEnabledIn(states.value),
              onChange: feature.setEnabled,
            ),
          ),
      ],
    );
  }
}
