import 'dart:async';
import 'dart:math';

import 'package:cliq/modules/connections/provider/connection.provider.dart';
import 'package:cliq/modules/session/hook/use_ssh_session.dart';
import 'package:cliq/modules/session/model/session.model.dart';
import 'package:cliq/modules/session/page/generic_session.page.dart';
import 'package:cliq/modules/session/provider/session.provider.dart';
import 'package:cliq/modules/session/provider/terminal_zoom.provider.dart';
import 'package:cliq/modules/session/ui/terminal_accessory_bar.dart';
import 'package:cliq/modules/session/worker/terminal_backend.dart';
import 'package:cliq/modules/settings/extension/custom_terminal_theme.extension.dart';
import 'package:cliq/modules/settings/model/keyboard_shortcuts.model.dart';
import 'package:cliq/modules/settings/provider/custom_terminal_theme.provider.dart';
import 'package:cliq/shared/model/tab.model.dart';
import 'package:cliq/shared/provider/store.provider.dart';
import 'package:cliq/shared/provider/tab.provider.dart';
import 'package:cliq/shared/provider/window_scope.provider.dart';
import 'package:cliq/shared/utils/platform_utils.dart';
import 'package:flterm/flterm.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart' hide LicensePage, Tab;

/// The padding around the terminal view in the session page.
const kShellSessionPagePadding = EdgeInsets.symmetric(
  horizontal: 8,
  vertical: 4,
);

const kBottomNavigationBarHeight = 80.0;

class const SshSessionPage({
  super.key,
  required final Tab tab,
  required final String sessionId,
}) extends StatefulHookConsumerWidget {
  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _SshSessionPageState();
}

class _SshSessionPageState extends ConsumerState<SshSessionPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final windowId = ref.watch(currentWindowIdProvider);
    final session = useSshSession(ref, widget.sessionId);

    final focusedTab = ref
        .watch(tabProvider)
        .getSelectedTabIdByWindowId(windowId);
    final focusNode = useFocusNode();

    final defaultTerminalTheme = useStore(.defaultTerminalThemeId);
    final defaultTypography = useStore(.defaultTerminalTypography);

    final themes = ref.watch(terminalThemeProvider);
    final scrollbackSize = useStore(.sshScrollbackSize);
    final bellSound = useStore(.terminalBellSound);

    final shortcuts = useStore(.shortcuts);
    // unset shortcuts fall back to the platform defaults
    final terminalShortcuts = KeyboardShortcuts.merge(
      .platformDefaults,
      shortcuts.value,
    );

    // a multi-character activator never matches, which keeps unset shortcuts
    // unbound instead of falling back to the defaults of the terminal
    ShortcutActivator activatorOf(KeyboardShortcutType type) =>
        terminalShortcuts.shortcuts[type]?.toActivator() ??
        CharacterActivator(type.name);

    final terminalController = session?.resources?.terminalController;

    final isFocusedPane = widget.tab.sessionId == widget.sessionId;
    final isConnected = session?.status is SessionConnected;

    final terminalCursorShape = useStore(.terminalCursorShape);
    final terminalCursorBlinkInterval = useStore(.terminalCursorBlinkInterval);

    final zoom = ref.watch(
      terminalZoomProvider.select((m) => m[widget.sessionId] ?? 0),
    );

    final attempt = useState(0);

    final isInitialResize = useRef(true);

    final resizeIndicator = useState<(int, int)?>(null);
    final resizeIndicatorTimer = useRef<Timer?>(null);
    useEffect(
      () =>
          () => resizeIndicatorTimer.value?.cancel(),
      const [],
    );

    bindTerminalController(TerminalController controller) {
      controller.onBell = () async {
        if (!bellSound.value) return;
        await SystemSound.play(.alert);
      };

      controller.onTitleChanged = () {
        if (!PlatformUtils.isDesktop) return;
        // final title = controller.title;
        // TODO: set window title
      };

      controller.onResize = (cols, rows) {
        ref
            .read(sessionProvider.notifier)
            .findById(widget.sessionId)
            ?.resources
            ?.terminal
            ?.resize(cols, rows);

        if (isInitialResize.value) {
          isInitialResize.value = false;
          return;
        }

        // called during layout, so the indicator is shown after it
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          resizeIndicator.value = (cols, rows);

          resizeIndicatorTimer.value?.cancel();
          resizeIndicatorTimer.value = Timer(
            const Duration(milliseconds: 500),
            () {
              if (mounted) resizeIndicator.value = null;
            },
          );
        });
      };
    }

    buildTerminalController() {
      final controller = TerminalController(
        config: .new(scrollbackMaxLines: scrollbackSize.value),
      );
      bindTerminalController(controller);
      return controller;
    }

    // take over the terminal of a session that was shown by another page
    useEffect(() {
      if (terminalController != null) {
        bindTerminalController(terminalController);
      }
      return null;
    }, [terminalController]);

    retrySession({bool skipHostKeyVerification = false}) {
      isInitialResize.value = true;
      ref
          .read(sessionProvider.notifier)
          .reset(
            widget.sessionId,
            skipHostKeyVerification: skipHostKeyVerification,
          );
      attempt.value++;
    }

    useEffect(() {
      if (focusedTab != widget.tab.id || !isFocusedPane) return null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        focusNode.requestFocus();
      });
      return null;
    }, [focusedTab, isFocusedPane, isConnected]);

    // (re)connect whenever a new attempt starts
    useEffect(() {
      bool cancelled = false;

      Future<void> open() async {
        final notifier = ref.read(sessionProvider.notifier);
        final current = notifier.findById(widget.sessionId);
        // already connected
        if (current == null || current.status is! SessionConnecting) return;

        final controller = buildTerminalController();
        // not bound to this page, the session may have moved to another tab
        final tabs = ref.read(tabProvider.notifier);
        closeTab() => tabs.closeSession(widget.sessionId);

        final TerminalBackend? backend;
        if (current.type == .localTerminal) {
          backend = notifier.connectLocalTerminal(
            current,
            controller,
            onExit: closeTab,
          );
        } else {
          final connection =
              ref
                  .read(connectionProvider.notifier)
                  .findById(current.connection!.id) ??
              current.connection!;
          backend = await notifier.connectSsh(
            current,
            connection,
            controller,
            onExit: closeTab,
          );
        }

        if (backend == null) {
          controller.dispose();
          return;
        }
        controller.onOutput = backend.write;
      }

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!cancelled && mounted) open();
      });
      return () => cancelled = true;
    }, [attempt.value]);

    if (session == null) return const SizedBox.shrink();

    final effectiveTerminalTheme = session.getEffectiveTerminalTheme(
      themes,
      defaultTerminalTheme.value,
    );

    final baseTheme = effectiveTerminalTheme.toTerminalTheme(
      shape: terminalCursorShape.value,
      blinkInterval: Duration(milliseconds: terminalCursorBlinkInterval.value),
    );

    final typography =
        session.connection?.terminalTypographyOverride ??
        defaultTypography.value;

    return GenericSessionPage(
      session: session,
      tabId: widget.tab.id,
      onRetry: retrySession,
      builder: (context) {
        final controller = session.resources?.terminalController;
        if (controller == null) return const SizedBox.shrink();

        final fontSize = max(1.0, typography.fontSize + zoom);

        buildResizeIndicator((int, int) size) {
          final (cols, rows) = size;
          final zoomPercent = (fontSize / typography.fontSize * 100).round();
          return IgnorePointer(
            child: Center(
              child: Container(
                color: context.theme.colors.background,
                padding: const .symmetric(horizontal: 12, vertical: 8),
                child: Column(
                  mainAxisSize: .min,
                  children: [
                    Text(
                      '$cols x $rows',
                      style: context.theme.typography.body.md,
                    ),
                    Text(
                      '$zoomPercent%',
                      style: context.theme.typography.body.sm.copyWith(
                        color: context.theme.colors.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final Widget terminal = Stack(
          fit: .expand,
          children: [
            TerminalView(
              shortcuts: {
                activatorOf(.terminalCopy): const CopyIntent(),
                activatorOf(.terminalPaste): const PasteIntent(),
              },
              controller: controller,
              focusNode: focusNode,
              theme: baseTheme.copyWith(
                fontFamily: typography.fontFamily,
                fontSize: fontSize,
              ),
              contextMenuBuilder: PlatformUtils.isMobile
                  ? (context, anchors, items) =>
                        AdaptiveTextSelectionToolbar.buttonItems(
                          anchors: anchors,
                          buttonItems: items,
                        )
                  : null,
            ),
            if (resizeIndicator.value case final size?)
              buildResizeIndicator(size),
          ],
        );

        return SizedBox.expand(
          child: ColoredBox(
            color: effectiveTerminalTheme.background,
            child: PlatformUtils.isMobile
                ? Column(
                    children: [
                      Expanded(child: terminal),
                      TerminalAccessoryBar(
                        controller: controller,
                        focusNode: focusNode,
                        backgroundColor: effectiveTerminalTheme.background,
                      ),
                    ],
                  )
                : terminal,
          ),
        );
      },
    );
  }
}
