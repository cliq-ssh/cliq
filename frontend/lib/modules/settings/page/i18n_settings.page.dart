import 'package:cliq/modules/settings/page/abstract_settings_page.dart';
import 'package:cliq/shared/utils/commons.dart';
import 'package:cliq/shared/utils/constants.dart';
import 'package:cupertino_ui/cupertino_ui.dart' hide Router;
import 'package:easy_localization/easy_localization.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

class const I18nSettingsPage({super.key}) extends AbstractSettingsPage {
  @override
  String get title => 'settings.language.title'.tr();

  @override
  Widget buildBody(BuildContext context, WidgetRef ref) {
    return Column(
      mainAxisAlignment: .center,
      spacing: 16,
      children: [
        FSelectTileGroup(
          control: .lifted(
            value: {context.locale},
            onChange: (value) async {
              if (value.isNotEmpty) {
                await context.setLocale(value.last);
              }
            },
          ),
          children: [
            for (final localeEntry in Constants.supportedLocales.entries)
              .tile(
                value: localeEntry.value,
                title: Text(localeEntry.key),
                subtitle: Text(localeEntry.value.toLanguageTag()),
              ),
          ],
        ),
        FTileGroup(
          children: [
            .tile(
              title: Text('settings.language.help_translate.title'.tr()),
              subtitle: Text(
                'settings.language.help_translate.subtitle'.tr(),
                overflow: .visible,
              ),
              prefix: const Icon(LucideIcons.languages),
              suffix: const Icon(LucideIcons.externalLink),
              onPress: () => Commons.launchWeblateUrl(),
            ),
          ],
        ),
      ],
    );
  }
}
