import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:forui_hooks/forui_hooks.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

/// A menu shown by a three-dot [button], and as a [contextMenu] on right click or long press.
class CardMenu {
  final FPopoverController _buttonController;
  final FPopoverController _contextMenuController;

  const new(this._buttonController, this._contextMenuController);

  /// Hides the menu, wherever it was opened.
  Future<void> hide() =>
      Future.wait([_buttonController.hide(), _contextMenuController.hide()]);

  /// The three-dot button that opens [menu].
  Widget button(List<FItemGroupMixin> menu) => FPopoverMenu(
    arrow: .childCenter,
    control: .managed(controller: _buttonController),
    menu: menu,
    builder: (_, controller, _) => FButton.icon(
      onPress: controller.toggle,
      child: const Icon(LucideIcons.ellipsis),
    ),
  );

  /// Opens [menu] on a right click or long press on [child].
  Widget contextMenu({
    required List<FItemGroupMixin> menu,
    required Widget child,
  }) => FContextMenu(
    control: .managed(controller: _contextMenuController),
    menu: menu,
    builder: (_, _, _) => child,
  );
}

CardMenu useCardMenu() =>
    CardMenu(useFPopoverController(), useFPopoverController());
