import 'dart:io';

import 'package:cliq/main.dart';
import 'package:cliq/modules/session/page/sftp_session.page.dart';
import 'package:cliq/modules/session/provider/terminal_zoom.provider.dart';
import 'package:cliq/modules/settings/model/keyboard_shortcuts.model.dart';
import 'package:cliq/shared/hook/use_feature.dart';
import 'package:cliq/shared/model/app_feature.model.dart';
import 'package:cliq/shared/model/tab.model.dart';
import 'package:cliq/shared/provider/store.provider.dart';
import 'package:cliq/shared/provider/tab.provider.dart';
import 'package:cliq/shared/provider/window_scope.provider.dart';
import 'package:cliq/shared/ui/navigation/navigation_shell.dart';
import 'package:cliq/shared/utils/constants.dart';
import 'package:cliq/shared/utils/platform_utils.dart';
import 'package:cliq_split_view/cliq_split_view.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flterm/flterm.dart' show CopyIntent, PasteIntent, TerminalView;
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:multiview_desktop/multiview_desktop.dart';

class const DesktopMenu({super.key, required final Widget child})
    extends StatefulHookConsumerWidget {
  static DesktopMenuState of(BuildContext context) =>
      context.findAncestorStateOfType<DesktopMenuState>()!;

  @override
  ConsumerState<DesktopMenu> createState() => DesktopMenuState();
}

class DesktopMenuState extends ConsumerState<DesktopMenu> {
  static bool get _isMac => Platform.isMacOS;

  late final int _windowId;
  late final NavigationShellState _navigationShell;
  late final TabNotifier _tabNotifier;

  KeyboardShortcuts _shortcuts = .platformDefaults;
  FocusNode? _lastEditableFocus;

  /// The focused terminal, or null when a text field was focused more recently.
  FocusNode? _lastTerminalFocus;

  bool get _isTerminalFocused =>
      _lastTerminalFocus?.context != null && _getSelectedSshTab() != null;

  /// Whether the current menu was built for a focused terminal.
  bool _menuShowsTerminal = false;

  @override
  void initState() {
    super.initState();

    FocusManager.instance.addListener(_trackFocus);

    _windowId = ref.read(currentWindowIdProvider);
    _navigationShell = NavigationShell.of(context);
    _tabNotifier = ref.read(tabProvider.notifier);

    if (AppFeature.keyboardShortcuts.isEnabled && !_isMac) {
      HardwareKeyboard.instance.addHandler(_handleKeyEvent);
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_trackFocus);
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    Future(() => _tabNotifier.closeAll(_windowId));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shortcuts = useStore(.shortcuts);
    // the menus are rebuilt below, the dock menu here
    final multiWindow = useFeature(.multiWindow);
    useEffect(() {
      if (!PlatformUtils.isDesktop) return null;
      MultiViewDesktop.setMenuItems([
        if (multiWindow)
          .new(
            title: 'shortcuts.actions.new_window'.tr(),
            onPressed: _openNewWindow,
          ),
        .new(title: 'shortcuts.actions.new_tab'.tr(), onPressed: _openNewTab),
      ]);
      return null;
    }, [multiWindow]);
    // rebuild when switching tabs
    ref.watch(tabProvider);

    _shortcuts = KeyboardShortcuts.merge(.platformDefaults, shortcuts.value);
    _menuShowsTerminal = _isTerminalFocused;

    if (_isMac) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          WidgetsBinding.instance.platformMenuDelegate.setMenus(
            buildMacOSMenu(),
          );
        }
      });
    }

    return widget.child;
  }

  List<PlatformMenuItem> buildMenu() {
    return [
      _buildFileMenu(prefix: _buildTabsMenuItems()),
      _buildEditMenu(),
      _buildViewMenu(),
    ];
  }

  /// Builds the macOS-specific menu which integrates some more [PlatformProvidedMenuItem]s.
  List<PlatformMenuItem> buildMacOSMenu() {
    return [
      PlatformMenu(
        label: Constants.defaultTitle,
        menus: [
          const PlatformMenuItemGroup(
            members: [PlatformProvidedMenuItem(type: .about)],
          ),
          _buildTabsMenuItems(),
          if (PlatformProvidedMenuItem.hasMenu(.servicesSubmenu))
            const PlatformMenuItemGroup(
              members: [PlatformProvidedMenuItem(type: .servicesSubmenu)],
            ),
          const PlatformMenuItemGroup(
            members: [
              PlatformProvidedMenuItem(type: .hide),
              PlatformProvidedMenuItem(type: .hideOtherApplications),
              PlatformProvidedMenuItem(type: .showAllApplications),
            ],
          ),
          const PlatformMenuItemGroup(
            members: [PlatformProvidedMenuItem(type: .quit)],
          ),
        ],
      ),
      _buildFileMenu(),
      _buildEditMenu(),
      _buildViewMenu(showPlatformProvidedItems: true),
      PlatformMenu(
        label: 'menus.desktop.window'.tr(),
        menus: const [
          PlatformProvidedMenuItem(type: .minimizeWindow),
          PlatformProvidedMenuItem(type: .zoomWindow),
          PlatformProvidedMenuItem(type: .arrangeWindowsInFront),
        ],
      ),
    ];
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return false;

    // Only the focused window should act
    if (_getFocusedWindowId() != _windowId) return false;

    for (final item in _flatten(buildMenu())) {
      // The terminal handles its own shortcuts
      if (item is _ShortcutMenuItem && item.type.group == .terminal) continue;

      // skip panes shortcuts if there is a splitview
      if (item is _ShortcutMenuItem &&
          item.type.group == .panes &&
          _getSelectedSplit() == null) {
        continue;
      }

      // Text fields handle these themselves
      if (item is _ShortcutMenuItem &&
          const <KeyboardShortcutType>[
            .undo,
            .cut,
            .copy,
            .paste,
            .selectAll,
          ].contains(item.type) &&
          _shortcuts.shortcuts[item.type] ==
              defaultShortcuts.shortcuts[item.type]) {
        continue;
      }

      final shortcut = item.shortcut;
      if (shortcut is SingleActivator && _accepts(shortcut, event)) {
        item.onSelected?.call();
        return true;
      }
    }
    return false;
  }

  /// Like [SingleActivator.accepts], but also matches the typed character,
  /// so keys that need Shift on some layouts, like '+', still work
  bool _accepts(SingleActivator shortcut, KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (shortcut.accepts(event, keyboard)) return true;
    // the character holds the Shift state, lowercase so Shift+A isn't 'a'.
    // Shift shortcuts would match without Shift, e.g. Ctrl+T for Ctrl+Shift+T
    if (shortcut.shift) return false;
    return CharacterActivator(
      shortcut.trigger.keyLabel.toLowerCase(),
      alt: shortcut.alt,
      control: shortcut.control,
      meta: shortcut.meta,
    ).accepts(event, keyboard);
  }

  /// Flattens a nested list of [PlatformMenuItem]s into a single list.
  Iterable<PlatformMenuItem> _flatten(Iterable<PlatformMenuItem> items) sync* {
    for (final item in items) {
      if (item is PlatformMenu) {
        yield* _flatten(item.menus);
      } else if (item is PlatformMenuItemGroup) {
        yield* _flatten(item.members);
      } else {
        yield item;
      }
    }
  }

  /// Opens a new tab in the currently focused window.
  /// See [TabNotifier.openNewAndMaybeGo] for more details.
  void _openNewTab() {
    ref
        .read(tabProvider.notifier)
        .openNewAndMaybeGo(
          _navigationShell,
          _getFocusedWindowId() ?? _windowId,
        );
  }

  /// Closes the currently selected tab in the currently focused window, or
  /// only its focused session if it is split.
  /// See [TabNotifier.closeSession] for more details.
  void _closeTab() {
    // the dashboard hides the selected tab
    if (!_navigationShell.isSessionBranchActive) return;
    final tabState = ref.read(tabProvider);
    final tab = tabState.findById(
      tabState.getSelectedTabIdByWindowId(_getFocusedWindowId() ?? _windowId),
    );
    if (tab == null) return;

    if (tab.sessionId case final sessionId?) {
      ref.read(tabProvider.notifier).closeSession(sessionId);
    } else {
      ref.read(tabProvider.notifier).close(tab.id);
    }
  }

  /// Opens a new window with the current [windowRoot] as its root widget.
  void _openNewWindow() => openWindow((_, viewId) => windowRoot(viewId));

  /// Closes the currently focused window.
  void _closeWindow() =>
      MultiViewDesktop.fromId(_getFocusedWindowId() ?? _windowId).closeWindow();

  /// Gets the currently focused window id, or null if no window is focused.
  int? _getFocusedWindowId() {
    if (!PlatformUtils.isDesktop) return null;
    for (final e in MultiViewDesktop.allWindowViewIds) {
      if (MultiViewDesktop.fromId(e).isFocused()) return e;
    }
    return null;
  }

  void _trackFocus() {
    final node = FocusManager.instance.primaryFocus;
    final ctx = node?.context;
    if (ctx?.findAncestorWidgetOfExactType<TerminalView>() != null) {
      _lastTerminalFocus = node;
    } else if (ctx?.findAncestorStateOfType<EditableTextState>() != null ||
        // the file list copies and pastes files
        ctx?.findAncestorWidgetOfExactType<SftpSessionPage>() != null) {
      _lastEditableFocus = node;
      _lastTerminalFocus = null;
    }

    final terminalFocused = _isTerminalFocused;
    if (mounted && terminalFocused != _menuShowsTerminal) {
      setState(() => _menuShowsTerminal = terminalFocused);
    }
  }

  /// Safely invokes an [Intent] on the last focused text field, or on [node].
  void _invoke(Intent intent, {FocusNode? node}) {
    final target = node ?? _lastEditableFocus;
    if (target == null || target.context == null) return;
    target.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = target.context;
      if (ctx != null) Actions.maybeInvoke(ctx, intent);
    });
  }

  /// Gets the selected tab of the focused window if it is a shown SSH session.
  Tab? _getSelectedSshTab() {
    // the dashboard hides the selected tab without deselecting it
    if (!_navigationShell.isSessionBranchActive) return null;

    final tabState = ref.read(tabProvider);
    final tabId = tabState.getSelectedTabIdByWindowId(
      _getFocusedWindowId() ?? _windowId,
    );
    final tab = tabState.tabs.where((t) => t.id == tabId).firstOrNull;

    if (tab == null || tab.content != .ssh || tab.sessionId == null) {
      return null;
    }
    return tab;
  }

  /// Gets the split view of the selected tab, if it shows more than one session.
  SplitController<String>? _getSelectedSplit() {
    if (!_navigationShell.isSessionBranchActive) return null;

    final tabState = ref.read(tabProvider);
    final tab = tabState.findById(
      tabState.getSelectedTabIdByWindowId(_getFocusedWindowId() ?? _windowId),
    );
    return (tab?.isSplit ?? false) ? tab!.split : null;
  }

  void _zoom(void Function(TerminalZoomNotifier n, String sessionId) action) {
    final tab = _getSelectedSshTab();
    if (tab == null) return;
    action(ref.read(terminalZoomProvider.notifier), tab.sessionId!);
  }

  PlatformMenuItem _buildTabsMenuItems() {
    return PlatformMenuItemGroup(
      members: [
        _buildShortcutItem(
          type: .settings,
          onSelected: () => ref
              .read(tabProvider.notifier)
              .openNewAndMaybeGo(
                _navigationShell,
                _windowId,
                content: .settings,
              ),
        ),
        _buildShortcutItem(
          type: .home,
          onSelected: () => _navigationShell.goToDashboardBranch(),
        ),
      ],
    );
  }

  PlatformMenuItem _buildTabSelectionMenu() {
    final List<(int, KeyboardShortcutType)> selectTabTypes = [
      (0, .selectTab1),
      (1, .selectTab2),
      (2, .selectTab3),
      (3, .selectTab4),
      (4, .selectTab5),
      (5, .selectTab6),
      (6, .selectTab7),
      (7, .selectTab8),
      (8, .selectTabLast),
    ];

    return PlatformMenu(
      label: 'shortcuts.groups.tabs'.tr(),
      menus: [
        for (final type in selectTabTypes)
          _buildShortcutItem(
            type: type.$2,
            onSelected: () {
              final notifier = ref.read(tabProvider.notifier);
              if (type.$1 == 8) {
                notifier.selectLast(_navigationShell, _windowId);
              } else {
                notifier.selectByIndex(_navigationShell, _windowId, type.$1);
              }
            },
          ),
      ],
    );
  }

  PlatformMenuItem _buildFileMenu({PlatformMenuItem? prefix}) {
    return PlatformMenu(
      label: 'menus.desktop.file'.tr(),
      menus: [
        ?prefix,
        PlatformMenuItemGroup(
          members: [
            _buildShortcutItem(type: .newTab, onSelected: _openNewTab),
            _buildShortcutItem(type: .closeTab, onSelected: _closeTab),
          ],
        ),
        if (AppFeature.multiWindow.isEnabled)
          PlatformMenuItemGroup(
            members: [
              _buildShortcutItem(type: .newWindow, onSelected: _openNewWindow),
              _buildShortcutItem(type: .closeWindow, onSelected: _closeWindow),
            ],
          ),
      ],
    );
  }

  PlatformMenuItem _buildEditMenu() {
    if (_isTerminalFocused) {
      return PlatformMenu(
        label: 'menus.desktop.edit'.tr(),
        menus: [
          PlatformMenuItemGroup(
            members: [
              _buildShortcutItem(
                type: .terminalCopy,
                onSelected: () =>
                    _invoke(const CopyIntent(), node: _lastTerminalFocus),
              ),
              _buildShortcutItem(
                type: .terminalPaste,
                onSelected: () =>
                    _invoke(const PasteIntent(), node: _lastTerminalFocus),
              ),
            ],
          ),
        ],
      );
    }

    return PlatformMenu(
      label: 'menus.desktop.edit'.tr(),
      menus: [
        PlatformMenuItemGroup(
          members: [
            _buildShortcutItem(
              type: .undo,
              onSelected: () => _invoke(const UndoTextIntent(.keyboard)),
            ),
            _buildShortcutItem(
              type: .redo,
              onSelected: () => _invoke(const RedoTextIntent(.keyboard)),
            ),
          ],
        ),
        PlatformMenuItemGroup(
          members: [
            _buildShortcutItem(
              type: .cut,
              onSelected: () =>
                  _invoke(const CopySelectionTextIntent.cut(.keyboard)),
            ),
            _buildShortcutItem(
              type: .copy,
              onSelected: () => _invoke(CopySelectionTextIntent.copy),
            ),
            _buildShortcutItem(
              type: .paste,
              onSelected: () => _invoke(const PasteTextIntent(.keyboard)),
            ),
            _buildShortcutItem(
              type: .selectAll,
              onSelected: () => _invoke(const SelectAllTextIntent(.keyboard)),
            ),
          ],
        ),
      ],
    );
  }

  PlatformMenuItem _buildViewMenu({bool showPlatformProvidedItems = false}) {
    return PlatformMenu(
      label: 'menus.desktop.view'.tr(),
      menus: [
        if (showPlatformProvidedItems)
          const PlatformProvidedMenuItem(type: .toggleFullScreen),
        PlatformMenuItemGroup(
          members: [
            _buildShortcutItem(
              type: .zoomIn,
              onSelected: () => _zoom((n, id) => n.zoomIn(id)),
            ),
            _buildShortcutItem(
              type: .zoomOut,
              onSelected: () => _zoom((n, id) => n.zoomOut(id)),
            ),
            _buildShortcutItem(
              type: .zoomReset,
              onSelected: () => _zoom((n, id) => n.reset(id)),
            ),
          ],
        ),
        // only while the selected tab shows a split view
        if (_getSelectedSplit() != null)
          PlatformMenuItemGroup(
            members: [
              for (final (type, direction) in const [
                (KeyboardShortcutType.focusPaneLeft, AxisDirection.left),
                (KeyboardShortcutType.focusPaneRight, AxisDirection.right),
                (KeyboardShortcutType.focusPaneUp, AxisDirection.up),
                (KeyboardShortcutType.focusPaneDown, AxisDirection.down),
              ])
                _buildShortcutItem(
                  type: type,
                  onSelected: () =>
                      _getSelectedSplit()?.focusInDirection(direction),
                ),
            ],
          ),
        PlatformMenuItemGroup(members: [_buildTabSelectionMenu()]),
      ],
    );
  }

  PlatformMenuItem _buildShortcutItem({
    required KeyboardShortcutType type,
    required VoidCallback onSelected,
  }) {
    return _ShortcutMenuItem(
      type: type,
      label: type.getDisplayName(),
      shortcut: _shortcuts.shortcuts[type]?.toActivator(),
      onSelected: onSelected,
    );
  }
}

/// A [PlatformMenuItem] that remembers which shortcut it was built from.
class const _ShortcutMenuItem({
  required final KeyboardShortcutType type,
  required super.label,
  super.shortcut,
  super.onSelected,
}) extends PlatformMenuItem;
