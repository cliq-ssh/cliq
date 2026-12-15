import 'package:cliq/modules/settings/model/app_theme/app_theme.model.dart';
import 'package:cliq/modules/settings/page/abstract_settings_page.dart';
import 'package:cliq/shared/data/store.dart';
import 'package:cliq/shared/provider/store.provider.dart';
import 'package:cliq/shared/ui/custom_toggle_tile.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

class const AppearanceSettingsPage({super.key}) extends AbstractSettingsPage {
  @override
  String get title => 'settings.appearance.title'.tr();

  @override
  Widget buildBody(BuildContext context, WidgetRef ref) {
    final currentBaseColors = useStore(.appearanceBaseColors);
    final currentPrimaryColor = useStore(.appearancePrimaryColor);

    final themeMode = useStore(.themeMode);
    final applyTerminalThemeColorToNavigation = useStore(
      .applyTerminalThemeColorToNavigation,
    );

    getThemeModeDisplayName(ThemeMode mode) {
      return switch (mode) {
        ThemeMode.system => 'settings.appearance.theme_mode.system'.tr(),
        ThemeMode.light => 'settings.appearance.theme_mode.light'.tr(),
        ThemeMode.dark => 'settings.appearance.theme_mode.dark'.tr(),
      };
    }

    buildAppearanceSelect<T extends PresetColors>({
      required String title,
      required IconData prefix,
      required String subtitle,
      required T initial,
      required StoreKey<T> key,
      required List<T> all,
      required Color Function(T) getPreviewColor,
    }) {
      return FSelectMenuTile<T>(
        title: Text(title),
        prefix: Icon(prefix),
        subtitle: Text(subtitle),
        selectControl: .managedRadio(
          initial: initial,
          onChange: (value) => key.write(value.first),
        ),
        detailsBuilder: (context, value, _) {
          if (value.isEmpty) return const SizedBox.shrink();
          return Text(value.first.getDisplayName(context));
        },
        maxHeight: 300,
        menu: [
          for (T t in all) ...[
            .tile(
              title: Text(t.getDisplayName(context)),
              suffix: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: .circle,
                  color: getPreviewColor(t),
                  border: Border.all(
                    color: context.theme.colors.border,
                    width: 1,
                  ),
                ),
              ),
              value: t,
            ),
          ],
        ],
      );
    }

    return Column(
      spacing: 20,
      children: [
        FTileGroup(
          children: [
            FSelectMenuTile<ThemeMode>(
              title: Text('settings.appearance.theme_mode.title'.tr()),
              prefix: const Icon(LucideIcons.sunMoon),
              subtitle: Text('settings.appearance.theme_mode.subtitle'.tr()),
              selectControl: .managedRadio(
                initial: themeMode.value,
                onChange: (value) => StoreKey.themeMode.write(value.first),
              ),
              detailsBuilder: (context, value, _) {
                if (value.isEmpty) return const SizedBox.shrink();
                return Text(getThemeModeDisplayName(value.first));
              },
              menu: [
                for (ThemeMode mode in ThemeMode.values) ...[
                  .tile(
                    title: Text(getThemeModeDisplayName(mode)),
                    value: mode,
                  ),
                ],
              ],
            ),
          ],
        ),
        FTileGroup(
          children: [
            buildAppearanceSelect<PresetBaseColors>(
              title: 'settings.appearance.base_colors.title'.tr(),
              prefix: LucideIcons.paintBucket,
              subtitle: 'settings.appearance.base_colors.subtitle'.tr(),
              initial: currentBaseColors.value,
              key: .appearanceBaseColors,
              all: PresetBaseColors.values,
              getPreviewColor: (baseColors) =>
                  Color(baseColors.getByThemeMode(themeMode.value).card),
            ),
            buildAppearanceSelect<PresetPrimaryColor>(
              title: 'settings.appearance.primary_color.title'.tr(),
              prefix: LucideIcons.paintbrush,
              subtitle: 'settings.appearance.primary_color.subtitle'.tr(),
              initial: currentPrimaryColor.value,
              key: .appearancePrimaryColor,
              all: PresetPrimaryColor.values,
              getPreviewColor: (primaryColor) =>
                  Color(primaryColor.getByThemeMode(themeMode.value).primary),
            ),
          ],
        ),
        FTileGroup(
          children: [
            CustomToggleTile(
              title: 'settings.appearance.apply_terminal_theme_color_to_navigation.title',
              subtitle: 'settings.appearance.apply_terminal_theme_color_to_navigation.subtitle',
              prefix: const Icon(LucideIcons.paintBucket),
              storeKey: .applyTerminalThemeColorToNavigation,
              value: applyTerminalThemeColorToNavigation.value,
            ),
          ],
        ),
      ],
    );
  }
}
