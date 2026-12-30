import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:forui/forui.dart';

/// Wrapper around [FSlider] for terminal font size selection
class TerminalFontFamilySelect extends StatelessWidget {
  static const List<String> fonts = ['JetBrainsMono', 'SourceCodePro'];

  final String selectedFontFamily;
  final ValueChanged<String>? onChange;
  final bool isDefault;

  const new({
    super.key,
    required this.selectedFontFamily,
    this.onChange,
    this.isDefault = false,
  });

  @override
  Widget build(BuildContext context) {
    return FSelect<String>.rich(
      control: .managed(
        initial: selectedFontFamily,
        onChange: (value) {
          if (value != null) {
            onChange?.call(value);
          }
        },
      ),
      label: Text(
        'settings.terminal.${isDefault ? 'default_font_family' : 'font_family'}'
            .tr(),
      ),
      hint: selectedFontFamily,
      format: (s) => s,
      children: [
        for (final font in fonts)
          FSelectItem(
            title: Text(
              font,
              style: TextStyle(fontFamily: font, fontWeight: .normal),
            ),
            value: font,
          ),
      ],
    );
  }
}
