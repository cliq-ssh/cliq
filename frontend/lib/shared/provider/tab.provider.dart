import 'package:cliq/modules/session/model/session.model.dart';
import 'package:cliq/modules/session/provider/session.provider.dart';
import 'package:cliq/shared/model/app_feature.model.dart';
import 'package:cliq/shared/model/tab.model.dart';
import 'package:cliq/shared/model/tab.state.dart';
import 'package:cliq/shared/ui/navigation/navigation_shell.dart';
import 'package:cliq_split_view/cliq_split_view.dart';
import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:multiview_desktop/multiview_desktop.dart';
import 'package:uuid/v7.dart';

final tabProvider = NotifierProvider(TabNotifier.new);

class TabNotifier extends Notifier<TabState> {
  static const UuidV7 v7 = UuidV7();

  @override
  TabState build() => const .initial();

  /// Opens a new tab in the current window and attempts to navigate to it.
  /// Returns the tab id of the newly opened tab or null if the tab already exists.
  String? openNewAndMaybeGo(
    NavigationShellState navigationState,
    int windowId, {
    TabContent content = .newTab,
    SshSession? session,
  }) {
    if (content.isSingleTab && state.tabs.any((t) => t.content == content)) {
      // focus the first tab of this content instead
      final firstTab = state.tabs.firstWhere((t) => t.content == content);

      if (AppFeature.multiWindow.isEnabled) {
        final win = MultiViewDesktop.fromId(firstTab.windowId);
        if (!win.isFocused()) win.focus();
      }
      select(navigationState, firstTab.windowId, firstTab.id);
      return null;
    }

    final newTab = Tab(
      id: v7.generate(),
      windowId: windowId,
      content: content,
      sessionId: session?.id,
    );
    if (session != null) _createSplit(newTab);
    state = state.copyWith(tabs: [...state.tabs, newTab]);

    select(navigationState, windowId, newTab.id);
    return newTab.id;
  }

  /// Switches to a ssh/sftp view with the given connection.
  void goSsh(String tabId, SshSession session) {
    _updateTab(tabId, (tab) {
      tab.sessionId = session.id;
      _createSplit(tab);
      return tab.content = session.type.isFiles ? .sftp : .ssh;
    });
  }

  /// Opens the session of a pane in a new tab, of the same window by default.
  void openPaneInNewTab(
    NavigationShellState navigationState,
    SplitPaneDragData<String> data, {
    int? windowId,
    int? index,
  }) {
    final tab = state.tabs.where((t) => t.split == data.controller).firstOrNull;
    final session = ref.read(sessionProvider.notifier).findById(data.item);
    if (tab == null || session == null || !tab.isSplit) return;

    data.controller.remove(data.item);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final newTabId = openNewAndMaybeGo(
        navigationState,
        windowId ?? tab.windowId,
        content: session.type.isFiles ? .sftp : .ssh,
        session: session,
      );
      // the name of the pane becomes the name of its tab
      if (newTabId != null && (session.customLabel?.isNotEmpty ?? false)) {
        rename(newTabId, session.customLabel);
      }
      if (newTabId != null && index != null) {
        moveTab(newTabId, windowId ?? tab.windowId, index);
      }
    });
  }

  /// Closes the session with the given id, and with it its tab once it shows
  /// no other session. The session may have moved to another tab meanwhile.
  void closeSession(String sessionId) {
    final tab = state.tabs
        .where((t) => t.sessionIds.contains(sessionId))
        .firstOrNull;
    if (tab == null) return;
    if (!tab.isSplit) return close(tab.id);

    tab.split!.remove(sessionId);
    ref.read(sessionProvider.notifier).remove(sessionId);
    // the tab may show a single session again, e.g. its pill can be dragged
    state = state.copyWith();
  }

  /// Selects the tab with the given id.
  void select(
    NavigationShellState navigationState,
    int windowId,
    String tabId,
  ) {
    // navigate to session branch
    navigationState.goToSessionBranch();

    final newSelectedTabs = Map.of(state.selectedTabs);
    newSelectedTabs[windowId] = tabId;
    state = state.copyWith(selectedTabs: newSelectedTabs);
  }

  /// Selects the tab at the given index in the current window.
  void selectByIndex(
    NavigationShellState navigationState,
    int windowId,
    int index,
  ) {
    final tabs = state.getTabsByWindowId(windowId);
    if (index < 0 || index >= tabs.length) return;
    select(navigationState, windowId, tabs[index].id);
  }

  /// Selects the last tab in the current window.
  void selectLast(NavigationShellState navigationState, int windowId) {
    final tabs = state.getTabsByWindowId(windowId);
    if (tabs.isEmpty) return;
    select(navigationState, windowId, tabs.last.id);
  }

  /// Unselects the tab with the given id.
  void unselect(String tabId) {
    final newSelectedTabs = Map.of(state.selectedTabs);
    newSelectedTabs.removeWhere((_, id) => id == tabId);
    state = state.copyWith(selectedTabs: newSelectedTabs);
  }

  /// Pins the tab with the given id.
  /// Unpins the tab if [unpin] is true.
  ///
  /// This also re-orders the tab to be in the front (index 0), or behind the
  /// remaining pinned tabs when unpinning.
  void pin(String tabId, {bool unpin = false}) {
    _updateTab(tabId, (tab) => tab.pinned = !unpin);

    final tab = state.findById(tabId)!;
    final tabs = state.getTabsByWindowId(tab.windowId);
    reorder(
      tab.windowId,
      tabs.indexOf(tab),
      unpin ? tabs.where((t) => t.pinned).length : 0,
    );
  }

  /// Renames the tab with the given id.
  /// Set [newLabel] to null to remove the custom label.
  void rename(String tabId, String? newLabel) {
    _updateTab(tabId, (tab) => tab.customLabel = newLabel);
  }

  /// Moves a tab of the given window from the old index to the new index.
  void reorder(int windowId, int oldIndex, int newIndex) {
    final windowTabs = state.getTabsByWindowId(windowId);
    windowTabs.insert(newIndex, windowTabs.removeAt(oldIndex));
    state = state.copyWith(
      tabs: [...state.tabs.where((t) => t.windowId != windowId), ...windowTabs],
    );
  }

  /// Moves the tab to [index] of the given window, without closing its session.
  void moveTab(String tabId, int windowId, int index) {
    final tab = state.findById(tabId);
    if (tab == null) return;
    if (tab.windowId != windowId) unselect(tabId);

    tab.windowId = windowId;
    final windowTabs = state.getTabsByWindowId(windowId)..remove(tab);
    windowTabs.insert(index, tab);
    state = state.copyWith(
      tabs: [...state.tabs.where((t) => t.windowId != windowId), ...windowTabs],
    );
  }

  /// Closes all tabs of the given window.
  void closeAll(int windowId) {
    for (final tab in state.getTabsByWindowId(windowId)) {
      close(tab.id);
    }
  }

  /// Closes the tab with the given id.
  /// Its sessions stay open if [keepSessions] is true, e.g. when they moved to another tab.
  void close(String tabId, {bool keepSessions = false}) {
    unselect(tabId);
    final tab = state.tabs.firstWhere((t) => t.id == tabId);

    /// Dispose sessions
    if (!keepSessions) {
      for (final sessionId in tab.sessionIds) {
        ref.read(sessionProvider.notifier).remove(sessionId);
      }
    }
    tab.split?.dispose();

    final newTabs = List.of(state.tabs);
    newTabs.removeWhere((t) => t.id == tabId);
    state = state.copyWith(tabs: newTabs);
  }

  /// Shows the session of [tab] in a new split view.
  void _createSplit(Tab tab) {
    tab.split?.dispose();
    tab.split = SplitController(
      tab.sessionId!,
      // a session dropped in from another tab moves here
      onAdded: (sessionId) {
        final from = state.tabs
            .where((t) => t.id != tab.id && t.sessionIds.contains(sessionId))
            .firstOrNull;
        if (from == null) return;
        if (from.isSplit) {
          from.split!.remove(sessionId);
        } else {
          // the name of the tab becomes the name of its pane
          if (from.customLabel case final label? when label.isNotEmpty) {
            ref.read(sessionProvider.notifier).rename(sessionId, label);
          }
          close(from.id, keepSessions: true);
        }
      },
    )..addListener(() => _onSplitChanged(tab.id));
  }

  void _onSplitChanged(String tabId) {
    final tab = state.findById(tabId);
    final focused = tab?.split?.focused;
    if (tab == null || focused == null || focused == tab.sessionId) return;

    final session = ref.read(sessionProvider.notifier).findById(focused);
    if (session == null) return;
    _updateTab(tabId, (tab) {
      tab.sessionId = session.id;
      return tab.content = session.type.isFiles ? .sftp : .ssh;
    });
  }

  int _getIndexByTabId(String tabId) =>
      state.tabs.indexWhere((t) => t.id == tabId);

  /// Reactively updates the tab by applying the [update] function and then updating the state.
  void _updateTab(String tabId, Function(Tab) update) {
    final index = _getIndexByTabId(tabId);
    final newTabs = List.of(state.tabs);
    update(newTabs[index]);
    state = state.copyWith(tabs: newTabs);
  }
}
