import 'dart:io';
import 'dart:math';

import 'package:cliq/modules/session/hook/use_ssh_session.dart';
import 'package:cliq/modules/session/provider/session.provider.dart';
import 'package:cliq/modules/settings/model/keyboard_shortcut.model.dart';
import 'package:cliq/shared/hook/use_feature.dart';
import 'package:cliq/shared/hook/use_navigation_theme.dart';
import 'package:cliq/shared/model/app_feature.model.dart';
import 'package:cliq/shared/model/tab.model.dart';
import 'package:cliq/shared/provider/tab.provider.dart';
import 'package:cliq/shared/provider/window_scope.provider.dart';
import 'package:cliq/shared/ui/cliq_tooltip.dart';
import 'package:cliq/shared/ui/file_transfer_queue_button.dart';
import 'package:cliq/shared/ui/navigation/desktop_menu.dart';
import 'package:cliq/shared/ui/shortcut_info.dart';
import 'package:cliq/shared/ui/tab_drag.dart';
import 'package:cliq/shared/ui/tab_pill.dart';
import 'package:cliq/shared/utils/platform_utils.dart';
import 'package:cliq_drag/cliq_drag.dart';
import 'package:cliq_split_view/cliq_split_view.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:forui_hooks/forui_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart' hide Tab;
import 'package:multiview_desktop/multiview_desktop.dart';

const EdgeInsetsGeometry kMacOSNavigationPadding = .only(left: 80);

const _tabGap = 8.0;
const _minTabWidth = 80.0;
const _maxTabWidth = 200.0;
double get _tabHeight => PlatformUtils.isMobile ? 44 : 34;
const _arrowWidth = 28.0;

class NavigationShell extends StatefulHookConsumerWidget {
  final StatefulNavigationShell shell;

  const new({super.key, required this.shell});

  static NavigationShellState of(BuildContext context) =>
      context.findAncestorStateOfType<NavigationShellState>()!;

  @override
  ConsumerState<NavigationShell> createState() => NavigationShellState();
}

class NavigationShellState extends ConsumerState<NavigationShell>
    with TickerProviderStateMixin {
  static const _sessionBranchIndex = 0;
  static const _dashboardBranchIndex = 1;

  @override
  Widget build(BuildContext context) {
    final windowId = ref.watch(currentWindowIdProvider);
    final desktopMenuKey = useMemoized(() => GlobalKey<DesktopMenuState>());
    final isDesktop = PlatformUtils.isDesktop;
    // tabs and panes are dragged natively, between windows
    final multiWindow = useFeature(.multiWindow);
    final splitView = useFeature(.splitView);

    // delayed until post frame
    final menuReady = useState(false);

    final tabs = ref.watch(tabProvider);
    final windowTabs = tabs.getTabsByWindowId(windowId);
    final previousTabs = usePrevious(windowTabs.length);

    final selectedTabId = tabs.getSelectedTabIdByWindowId(windowId);
    final selectedTab = tabs.findById(selectedTabId);

    final session = useSshSession(ref, selectedTab?.sessionId);
    final sessions = ref.read(sessionProvider.notifier);
    final isSplit = useListenableSelector(
      selectedTab?.split,
      () => selectedTab?.isSplit ?? false,
    );

    final (headerColor, headerTheme) = useNavigationTheme(
      ref,
      isSessionBranchActive && !isSplit ? session : null,
    );
    final shownSessionId = isSessionBranchActive
        ? selectedTab?.sessionId
        : null;

    final scrollController = useScrollController();
    // the start and end x position of each tab in the tab list
    final tabPositions = useMemoized(() => <String, (double, double)>{});
    final tabExtent = useRef(0.0);
    // the index a dragged tab would get, and where that is in the window
    final dropTarget = useState<(int, double)?>(null);

    // mobile: long press without movement opens menu, otherwise reorder
    final reorderStart = useRef<int?>(null);
    final menuTabId = useState<String?>(null);
    final popoverController = useFPopoverController();

    useEffect(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) menuReady.value = true;
      });
      return null;
    }, const []);

    // scroll to end when tab is opened
    useEffect(() {
      final grew = previousTabs != null && windowTabs.length > previousTabs;
      if (!grew) return;
      // Wait until the new tab is laid out, otherwise maxScrollExtent is stale
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!scrollController.hasClients) return;
        scrollController.animateTo(
          scrollController.position.maxScrollExtent,
          duration: const .new(milliseconds: 200),
          curve: Curves.easeInOut,
        );
      });
      return null;
    }, [windowTabs.length]);

    // the shown session never becomes unread, and is read once shown
    useEffect(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        sessions.setShown(windowId, shownSessionId);
      });
      return () => sessions.setShown(windowId, null);
    }, [shownSessionId]);

    // scroll the selected tab into view
    useEffect(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final position = tabPositions[selectedTabId];
        if (position == null || !scrollController.hasClients) return;

        final (start, end) = position;
        final pos = scrollController.position;

        // on mobile, the selected tab is centered, showing the tabs next to it
        final target = !isDesktop
            ? _centeredOffset(start, end - start, pos.viewportDimension)
            : start < pos.pixels
            ? start
            : end > pos.pixels + pos.viewportDimension
            ? end - pos.viewportDimension
            : null;

        if (target == null) return;

        scrollController.animateTo(
          target.clamp(0.0, pos.maxScrollExtent),
          duration: const .new(milliseconds: 200),
          curve: Curves.easeInOut,
        );
      });
      return null;
    }, [selectedTabId, if (!isDesktop) widget.shell.currentIndex]);

    buildMenuTab() {
      List<FItemGroupMixin> buildMenu() {
        final platformMenu = desktopMenuKey.currentState?.buildMenu() ?? [];
        final List<FItemGroupMixin> menu = [];

        for (final item in platformMenu) {
          if (item is! PlatformMenu) continue;

          final groups = _toGroups(item.menus, popoverController);
          if (groups.isEmpty) continue;

          menu.add(
            FItemGroup(
              children: [.submenu(title: Text(item.label), submenu: groups)],
            ),
          );
        }
        return menu;
      }

      return Padding(
        padding: const .only(right: 8),
        child: FPopoverMenu(
          menuBuilder: (_, _, _) => buildMenu(),
          arrow: .childCenter,
          control: .managed(controller: popoverController),
          builder: (context, controller, _) {
            return FButton.icon(
              variant: .ghost,
              onPress: controller.toggle,
              child: const Icon(LucideIcons.menu),
            );
          },
        ),
      );
    }

    buildNewTabButton() {
      return CliqTooltip(
        text: TextWithShortcutInfo(
          'shortcuts.actions.new_tab'.tr(),
          shortcut: KeyboardShortcut(.keyT, modifiers: {.meta}),
        ),
        child: FButton.icon(
          variant: .ghost,
          child: const Icon(LucideIcons.plus),
          onPress: () =>
              ref.read(tabProvider.notifier).openNewAndMaybeGo(this, windowId),
        ),
      );
    }

    toggleMaximize() {
      final win = MultiViewDesktop.of(context);
      if (win.isMaximized()) {
        win.unmaximize();
      } else {
        win.maximize();
      }
    }

    buildCustomNavigationButtons() {
      final win = MultiViewDesktop.of(context);

      buildButton({
        required VoidCallback onPress,
        required IconData icon,
        bool flipX = false,
      }) {
        return FButton.icon(
          size: .sm,
          variant: .ghost,
          onPress: onPress,
          child: Transform.flip(flipX: true, child: Icon(icon, size: 14)),
        );
      }

      return Padding(
        padding: const .only(left: 8),
        child: Row(
          children: [
            buildButton(onPress: () => win.minimize(), icon: LucideIcons.minus),
            buildButton(
              onPress: () async => await toggleMaximize(),
              icon: LucideIcons.copy,
            ),
            buildButton(
              onPress: () => win.closeWindow(),
              flipX: true,
              icon: LucideIcons.x,
            ),
          ],
        ),
      );
    }

    buildScrollArrow({
      required Function(ScrollPosition) enabledWhen,
      required VoidCallback onPress,
      required Widget icon,
    }) {
      return SizedBox(
        width: _arrowWidth,
        child: ListenableBuilder(
          listenable: scrollController,
          builder: (context, _) {
            final enabled =
                scrollController.positions.length == 1 &&
                scrollController.position.hasContentDimensions &&
                enabledWhen(scrollController.position);

            return FButton.icon(
              size: .xs,
              variant: .ghost,
              onPress: enabled ? onPress : null,
              child: icon,
            );
          },
        ),
      );
    }

    (int, double) dropTargetAt(double x) {
      final position = scrollController.position;
      final list = position.context.storageContext.findRenderObject()!;
      final start =
          (list as RenderBox).localToGlobal(.zero).dx - position.pixels;

      var end = 0.0;
      for (final (index, tab) in windowTabs.indexed) {
        final (tabStart, tabEnd) = tabPositions[tab.id]!;
        if (x - start < (tabStart + tabEnd) / 2) {
          return (index, start + tabStart);
        }
        end = tabEnd;
      }
      return (windowTabs.length, start + end);
    }

    /// Lets a tab be dragged into a split view of this window, see
    /// [_HorizontalDragStartListener].
    Widget buildSplitDraggable(Tab tab, Widget pill) {
      if (!splitView || !tab.content.canSplit || tab.isSplit) {
        return pill;
      }

      return Draggable<Tab>(
        data: tab,
        affinity: .vertical,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: FractionalTranslation(
          translation: const Offset(-0.5, -0.5),
          child: SizedBox(
            width: _maxTabWidth,
            height: _tabHeight,
            child: TabPill(
              tab: tab,
              connectionIconSize: PlatformUtils.isMobile ? 18 : 14,
              selected: true,
            ),
          ),
        ),
        child: pill,
      );
    }

    buildTabList() {
      return Flexible(
        // on mobile, the tabs take all the space between dashboard and new tab
        fit: isDesktop ? .loose : .tight,
        child: SizedBox(
          height: _tabHeight,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final count = max(1, windowTabs.length);
              // on mobile, every tab takes the whole width and is scrolled to
              final fullTabWidth = isDesktop
                  ? (constraints.maxWidth / count - _tabGap).clamp(
                      _minTabWidth,
                      _maxTabWidth,
                    )
                  // slightly narrower if there are more, so the next one peeks in
                  : constraints.maxWidth * (windowTabs.length > 1 ? 0.8 : 1) -
                        _tabGap;
              final overflows =
                  isDesktop &&
                  windowTabs.length * (fullTabWidth + _tabGap) >
                      constraints.maxWidth + 0.5;

              final tabWidth = overflows
                  ? _minTabWidth // overflow only happens once tabs hit the minimum
                  : fullTabWidth;
              final step = (tabWidth + _tabGap) * 3;
              tabExtent.value = tabWidth + _tabGap;

              double extentOf({required bool pinned}) =>
                  pinned && isDesktop ? _maxTabWidth : tabWidth + _tabGap;

              tabPositions.clear();
              var x = 0.0;
              for (final tab in windowTabs) {
                final end = x + extentOf(pinned: tab.pinned);
                tabPositions[tab.id] = (x, end);
                x = end;
              }

              final contentWidth = windowTabs.length * (tabWidth + _tabGap);
              final listWidth = overflows
                  ? constraints.maxWidth - 2 * _arrowWidth
                  : min(constraints.maxWidth, contentWidth);

              void scrollBy(double delta) {
                final pos = scrollController.position;
                scrollController.animateTo(
                  (pos.pixels + delta).clamp(0.0, pos.maxScrollExtent),
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeInOut,
                );
              }

              return Row(
                mainAxisSize: .min,
                children: [
                  if (overflows)
                    buildScrollArrow(
                      icon: const Icon(LucideIcons.chevronLeft),
                      enabledWhen: (pos) => pos.pixels > 0.5,
                      onPress: () => scrollBy(-step),
                    ),
                  SizedBox(
                    key: const ValueKey('tab_list'),
                    width: listWidth,
                    child: ReorderableListView.builder(
                      scrollController: scrollController,
                      scrollDirection: .horizontal,
                      physics: isDesktop
                          ? null
                          : _SnapScrollPhysics(extent: () => tabExtent.value),
                      itemExtentBuilder: (index, _) =>
                          extentOf(pinned: windowTabs[index].pinned),
                      buildDefaultDragHandles: false,
                      proxyDecorator: (child, _, _) => child,
                      itemCount: windowTabs.length,
                      onReorderStart: (index) => reorderStart.value = index,
                      onReorderEnd: (index) {
                        if (!isDesktop && reorderStart.value == index) {
                          menuTabId.value = windowTabs[index].id;
                        }
                        reorderStart.value = null;
                      },
                      onReorderItem: (from, to) => ref
                          .read(tabProvider.notifier)
                          .reorder(windowId, from, to),
                      itemBuilder: (context, index) {
                        final tab = windowTabs[index];
                        final pill = TabPill(
                          tab: tab,
                          connectionIconSize: PlatformUtils.isMobile ? 18 : 14,
                          selected:
                              tab.id == selectedTabId &&
                              widget.shell.currentIndex == _sessionBranchIndex,
                          showMenu: menuTabId.value == tab.id,
                          onMenuShown: () => menuTabId.value = null,
                        );

                        if (multiWindow) {
                          // reordered by the drop region of the header
                          return Padding(
                            key: ValueKey(tab.id),
                            padding: const .only(right: _tabGap),
                            child: TabDragSource(data: tab, child: pill),
                          );
                        }
                        final child = Padding(
                          padding: const .only(right: _tabGap),
                          child: buildSplitDraggable(tab, pill),
                        );
                        // on mobile, a swipe scrolls and a long press reorders
                        if (!isDesktop) {
                          return ReorderableDelayedDragStartListener(
                            key: ValueKey(tab.id),
                            index: index,
                            child: child,
                          );
                        }
                        return _HorizontalDragStartListener(
                          key: ValueKey(tab.id),
                          index: index,
                          child: child,
                        );
                      },
                    ),
                  ),
                  if (overflows)
                    buildScrollArrow(
                      icon: const Icon(LucideIcons.chevronRight),
                      enabledWhen: (pos) =>
                          pos.pixels < pos.maxScrollExtent - 0.5,
                      onPress: () => scrollBy(step),
                    ),
                ],
              );
            },
          ),
        ),
      );
    }

    buildHeaderChild(Color? backgroundColor) {
      bool onMove(Object data, Offset position) {
        final target = dropTargetAt(position.dx);
        if (data is Tab && data.windowId == windowId) {
          // reordered right away
          final from = windowTabs.indexWhere((t) => t.id == data.id);
          final to = target.$1 > from ? target.$1 - 1 : target.$1;
          if (from >= 0 && from != to) {
            ref.read(tabProvider.notifier).reorder(windowId, from, to);
          }
        } else {
          dropTarget.value = target;
        }
        return true;
      }

      void onLeave() => dropTarget.value = null;

      void onDrop(Object data) {
        final index = dropTarget.value?.$1;
        dropTarget.value = null;
        if (index == null) return;

        final tabs = ref.read(tabProvider.notifier);
        if (data is Tab) {
          tabs.moveTab(data.id, windowId, index);
          tabs.select(this, windowId, data.id);
        } else if (data is SplitPaneDragData<String>) {
          tabs.openPaneInNewTab(this, data, windowId: windowId, index: index);
        }
      }

      Widget buildHeaderContent(BuildContext context) {
        return Container(
          constraints: const .new(minHeight: 54 - 16),
          foregroundDecoration: dropTarget.value == null
              ? null
              : BoxDecoration(
                  color: context.theme.colors.primary.withValues(alpha: 0.1),
                ),
          decoration: BoxDecoration(
            color: backgroundColor,
            border: isDesktop
                ? Border(
                    bottom: BorderSide(
                      color: context.theme.colors.border,
                      width: 1,
                    ),
                  )
                : Border(
                    top: BorderSide(
                      color: context.theme.colors.border,
                      width: 1,
                    ),
                  ),
          ),
          child: Stack(
            children: [
              if (dropTarget.value case (_, final x)?)
                Positioned(
                  left: x - _tabGap / 2 - 1,
                  top: _tabGap,
                  bottom: _tabGap,
                  width: 2,
                  child: ColoredBox(color: context.theme.colors.primary),
                ),

              if (PlatformUtils.isDesktop)
                Positioned.fill(
                  child: DragToMoveArea(
                    child: GestureDetector(
                      behavior: .opaque,
                      onDoubleTap: () => toggleMaximize(),
                    ),
                  ),
                ),

              Padding(
                padding:
                    (Platform.isMacOS
                            ? kMacOSNavigationPadding
                            : EdgeInsets.zero)
                        .add(const .all(8)),
                child: FTooltipGroup(
                  child: Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            if (isDesktop && !Platform.isMacOS) buildMenuTab(),
                            Padding(
                              padding: const .only(right: _tabGap),
                              child: CliqTooltip(
                                text: Text('common.dashboard'.tr()),
                                child: FButton.icon(
                                  variant: .ghost,
                                  selected:
                                      widget.shell.currentIndex ==
                                      _dashboardBranchIndex,
                                  onPress: goToDashboardBranch,
                                  child: const Icon(LucideIcons.home),
                                ),
                              ),
                            ),
                            buildTabList(),
                            buildNewTabButton(),
                          ],
                        ),
                      ),
                      if (isDesktop && !Platform.isMacOS)
                        buildCustomNavigationButtons(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      }

      // tabs of other windows and panes can be dropped here
      if (multiWindow) {
        return DropRegion(
          onMove: onMove,
          onLeave: onLeave,
          onDrop: onDrop,
          builder: buildHeaderContent,
        );
      }

      // a pane of a split view dropped here gets its own tab again
      return DragTarget<SplitPaneDragData<String>>(
        // the pane's feedback starts at the pointer
        onMove: (details) => onMove(details.data, details.offset),
        onLeave: (_) => onLeave(),
        onAcceptWithDetails: (details) => onDrop(details.data),
        builder: (context, _, _) => buildHeaderContent(context),
      );
    }

    // [paintBackground] is false when a parent already paints [headerColor],
    // as it is translucent and would otherwise be painted twice
    buildHeader({bool paintBackground = true}) {
      return FTheme(
        key: const ValueKey('navigation_header_theme'),
        data: headerTheme,
        child: buildHeaderChild(paintBackground ? headerColor : null),
      );
    }

    // status bar and navigation bar icons readable on the navigation color
    final systemOverlayStyle = headerTheme.colors.systemOverlayStyle.copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    );

    final Widget body = Stack(
      children: [
        widget.shell,
        const Positioned(
          right: 16,
          bottom: 16,
          child: FileTransferQueueButton(),
        ),
      ],
    );

    return DesktopMenu(
      key: desktopMenuKey,
      child: FScaffold(
        childPad: false,
        resizeToAvoidBottomInset: false,
        // on mobile, the tab bar draws its own top border in the header theme
        scaffoldStyle: isDesktop
            ? const .context()
            : const .delta(footerDecoration: .value(BoxDecoration())),
        // on mobile, the tab bar is at the bottom for easy access
        header: isDesktop ? buildHeader() : null,
        footer: isDesktop
            ? null
            // lifted above the keyboard, so it stays visible while typing.
            // FScaffold's resizeToAvoidBottomInset keeps the footer behind it
            : Builder(
                // the color also fills the area behind the keyboard
                builder: (context) => AnnotatedRegion(
                  value: systemOverlayStyle,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: headerColor),
                    child: Padding(
                      padding: .only(
                        bottom: MediaQuery.viewInsetsOf(context).bottom,
                      ),
                      child: SafeArea(
                        top: false,
                        child: buildHeader(paintBackground: false),
                      ),
                    ),
                  ),
                ),
              ),
        child: isDesktop
            ? body
            : Column(
                children: [
                  // the status bar area takes the navigation color as well
                  AnnotatedRegion(
                    value: systemOverlayStyle,
                    child: Container(
                      height: MediaQuery.paddingOf(context).top,
                      color: headerColor,
                    ),
                  ),
                  Expanded(
                    child: MediaQuery.removePadding(
                      context: context,
                      removeTop: true,
                      child: body,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  bool get isSessionBranchActive =>
      widget.shell.currentIndex == _sessionBranchIndex;

  void goToSessionBranch() => _goToBranch(_sessionBranchIndex);
  void goToDashboardBranch() => _goToBranch(_dashboardBranchIndex);

  /// Jumps to the corresponding [StatefulShellBranch], based on the specified index.
  void _goToBranch(int index) {
    widget.shell.goBranch(
      index,
      initialLocation: widget.shell.currentIndex == index,
    );
  }

  List<FItemGroupMixin> _toGroups(
    List<PlatformMenuItem> items,
    FPopoverController popoverController,
  ) {
    final List<FItemGroupMixin> groups = [];
    final List<PlatformMenuItem> loose = [];

    void flush() {
      final children = _toItems(loose, popoverController);
      loose.clear();
      if (children.isNotEmpty) groups.add(.group(children: children));
    }

    for (final i in items) {
      if (i is PlatformMenuItemGroup) {
        flush();
        loose.addAll(i.members);
        flush();
      } else {
        loose.add(i);
      }
    }
    flush();
    return groups;
  }

  List<FItemMixin> _toItems(
    List<PlatformMenuItem> items,
    FPopoverController popoverController,
  ) {
    return [
      for (final i in items)
        ?switch (i) {
          PlatformProvidedMenuItem() || PlatformMenuItemGroup() => null,
          PlatformMenu() => .submenu(
            title: Text(i.label),
            submenu: _toGroups(i.menus, popoverController),
          ),
          _ => .item(
            title: i.shortcut == null
                ? Text(i.label)
                : TextWithShortcutInfo(
                    i.label,
                    shortcut: .fromSingleActivator(
                      i.shortcut! as SingleActivator,
                    ),
                    spaceBetween: true,
                  ),
            onPress: () {
              popoverController.hide(animated: false);
              i.onSelected?.call();
            },
          ),
        },
    ];
  }
}

/// Starts reordering a tab only by a horizontal drag, so a vertical one can
/// drag it into a split view. Only without [AppFeature.multiWindow], which
/// drags tabs natively instead.
class const _HorizontalDragStartListener({
  super.key,
  required super.index,
  required super.child,
}) extends ReorderableDragStartListener {
  @override
  MultiDragGestureRecognizer createRecognizer() =>
      HorizontalMultiDragGestureRecognizer(debugOwner: this);
}

/// The scroll offset that centers the tab starting at [start] with the given
/// [extent] (which includes the gap after it) in the [viewport].
double _centeredOffset(double start, double extent, double viewport) =>
    start + (extent - _tabGap) / 2 - viewport / 2;

/// Snaps the mobile tab list to a centered tab, like [PageScrollPhysics] but
/// for tabs narrower than the viewport.
class _SnapScrollPhysics extends ScrollPhysics {
  final double Function() extent;

  const new({required this.extent, super.parent});

  @override
  _SnapScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _SnapScrollPhysics(extent: extent, parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if ((velocity <= 0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }

    final tolerance = toleranceFor(position);
    final extent = this.extent();
    final offset = _centeredOffset(0, extent, position.viewportDimension);
    var index = (position.pixels - offset) / extent;
    if (velocity < -tolerance.velocity) {
      index -= 0.5;
    } else if (velocity > tolerance.velocity) {
      index += 0.5;
    }
    final target = (index.roundToDouble() * extent + offset).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((target - position.pixels).abs() < tolerance.distance) return null;

    return ScrollSpringSimulation(
      spring,
      position.pixels,
      target,
      velocity,
      tolerance: tolerance,
    );
  }

  @override
  bool get allowImplicitScrolling => false;
}
