import 'dart:async';
import 'dart:io';

import 'package:cliq/modules/settings/provider/log_service.provider.dart';
import 'package:cliq/modules/settings/provider/sync.provider.dart';
import 'package:cliq/shared/data/database.dart';
import 'package:cliq/shared/data/store.dart';
import 'package:cliq/shared/model/localized_exception.dart';
import 'package:cliq/shared/model/router.model.dart';
import 'package:cliq/shared/provider/router.provider.dart';
import 'package:cliq/shared/provider/store.provider.dart';
import 'package:cliq/shared/provider/window_scope.provider.dart';
import 'package:cliq/shared/ui/cliq_tooltip.dart';
import 'package:cliq/shared/ui/error_sheet.dart';
import 'package:cliq/shared/utils/commons.dart';
import 'package:cliq/shared/utils/constants.dart';
import 'package:cliq/shared/utils/password_cipher.dart';
import 'package:cliq/shared/utils/platform_utils.dart';
import 'package:cupertino_ui/cupertino_ui.dart' as cupertino_ui;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:macos_window_utils/macos_window_utils.dart';
import 'package:material_ui/material_ui.dart' hide Router;
import 'package:multiview_desktop/multiview_desktop.dart';
import 'package:shared_preferences/shared_preferences.dart';

const windowMinWidth = 720.0;
const windowMinHeight = 450.0;
const windowMinSize = Size(windowMinWidth, windowMinHeight);

/// Root for every new window.
ProviderScope windowRoot(int viewId) => ProviderScope(
  overrides: [
    currentWindowIdProvider.overrideWithValue(viewId),
    routerProvider.overrideWith((ref) => Router(ref)),
  ],
  child: const CliqApp(),
);

void main() async {
  await runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();

    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      // TODO: macos throws lifecycle errors on focus; remove once fixed
      if (Platform.isMacOS &&
          details.exceptionAsString().contains(
            'Invalid state transition from AppLifecycleState.hidden to AppLifecycleState.resumed',
          )) {
        return;
      }
      _handleError(details.exception, details.stack ?? StackTrace.empty);
    };

    SharedPreferences.setPrefix('cliq.');
    await EasyLocalization.ensureInitialized();
    await KeyValueStore.init();
    await CliqDatabase.initializeEncryption();
    await PasswordCipher.init();

    final ProviderContainer container = ProviderContainer();
    _initLogger(container);

    globalScope(Widget child) => EasyLocalization(
      path: 'assets/translations',
      supportedLocales: Constants.supportedLocales.values.toList(),
      fallbackLocale: Constants.supportedLocales.values.first,
      child: UncontrolledProviderScope(container: container, child: child),
    );

    if (kIsWeb) throw UnsupportedError('Web is not supported');
    if (PlatformUtils.isMobile) {
      runApp(globalScope(windowRoot(0)));
      return;
    }

    // TODO: find out why this even runs twice and why we need this (on macos)
    bool windowManipulatorInitialized = false;

    runMultiApp(
      home: (_, viewId) {
        WidgetsBinding.instance.endOfFrame.then((_) async {
          final win = MultiViewDesktop.fromId(viewId);
          win.setTitleBarStyle(.hidden);
          win.completeShow();

          if (Platform.isMacOS && !windowManipulatorInitialized) {
            windowManipulatorInitialized = true;
            await WindowManipulator.initialize();
            await _configureMacOSTrafficLights();
          }
        });
        return windowRoot(viewId);
      },
      globalScope: globalScope,
      config: MultiAppConfig(
        generalParams: const MultiPlatformParams(
          // ignore: experimental_member_use
          closeMode: .none,
          enableDynamicAnchor: true,
          closeAppAfterLastWindowClosed: true,
        ),
        mainWindowOptions: const WindowOptions(
          size: Size(1200, 800),
          minimumSize: windowMinSize,
          showOnInit: false,
          title: Constants.defaultTitle,
          titleBarStyle: .hidden,
          windowButtonVisibility: true,
        ),
        globalWindowOptions: const WindowOptions(
          size: Size(1000, 700),
          minimumSize: windowMinSize,
          showOnInit: true,
          title: Constants.defaultTitle,
          titleBarStyle: .hidden,
          windowButtonVisibility: true,
        ),
      ),
    );
  }, _handleError);
}

Future<void> _configureMacOSTrafficLights() async {
  const offset = Offset(16, 18);
  const buttonGap = 23.0;

  await WindowManipulator.overrideStandardWindowButtonPosition(
    buttonType: .closeButton,
    offset: offset,
  );
  await WindowManipulator.overrideStandardWindowButtonPosition(
    buttonType: .miniaturizeButton,
    offset: offset + const Offset(buttonGap, 0),
  );
  await WindowManipulator.overrideStandardWindowButtonPosition(
    buttonType: .zoomButton,
    offset: offset + const Offset(buttonGap * 2, 0),
  );
}

void _handleError(Object error, StackTrace stackTrace) {
  debugPrint(stackTrace.toString());

  String errorMessage = error is LocalizedException
      ? error.tr(context: Router.focused?.rootNavigatorKey.currentContext)
      : error.toString();
  if (errorMessage.length > 150) {
    errorMessage = '${errorMessage.substring(0, 150)}...';
  }

  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (Router.focused == null) return;
    showFToast(
      context: Router.focused!.rootNavigatorKey.currentContext!,
      variant: .destructive,
      title: Text(errorMessage),
      suffixBuilder: (context, entry) {
        return CliqTooltip(
          // TODO: i18n
          text: const Text('View error details'),
          child: GestureDetector(
            onTap: () async {
              entry.dismiss();
              await Commons.showResponsiveSheet(
                (_) => ErrorSheet(error: error, stackTrace: stackTrace),
              );
            },
            child: Icon(
              LucideIcons.squareArrowOutUpRight,
              color: context.theme.colors.destructive,
              size: 20,
            ),
          ),
        );
      },
      duration: const .new(seconds: 5),
    );
  });
}

void _initLogger(ProviderContainer ref) {
  final logService = ref.read(logServiceProvider);

  String getColorFromLevel(Level level) {
    if (level >= Level.SEVERE) return '\x1B[1;31m';
    if (level >= Level.WARNING) return '\x1B[33m';
    if (level >= Level.INFO) return '\x1B[32m';
    if (level >= Level.CONFIG) return '\x1B[36m';
    if (level == Level.FINE) return '\x1B[37m';
    if (level == Level.FINER) return '\x1B[90m';
    if (level == Level.FINEST) return '\x1B[2;90m';

    return '\x1B[90m';
  }

  Logger.root.level = Level.ALL;
  Logger.root.onRecord.listen((record) {
    final color = getColorFromLevel(record.level);
    const reset = '\x1B[0m';
    final timeString = record.time.toIso8601String().substring(11, 23);

    if (kDebugMode) {
      print(
        '$color${record.level.name.padRight(7)}  ${record.loggerName.padRight(24)}  $timeString: ${record.message}$reset',
      );
    }

    const ignoredLoggers = ['Repository', 'Notifier'];

    if (ignoredLoggers.any((logger) => record.loggerName.startsWith(logger))) {
      return;
    }

    logService.create(
      logLevel: record.level.value,
      loggerName: record.loggerName.trim(),
      message: record.message.trim(),
      createdAt: record.time,
    );
  });
}

class CliqApp extends StatefulHookConsumerWidget {
  const new({super.key});

  @override
  ConsumerState<CliqApp> createState() => _CliqAppState();
}

class _CliqAppState extends ConsumerState<CliqApp> {
  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(systemNavigationBarColor: Colors.transparent),
    );

    ref.read(syncProvider.notifier).attemptRecovery();
  }

  @override
  Widget build(BuildContext context) {
    final appearanceBaseColors = useStore(.appearanceBaseColors);
    final appearancePrimaryColor = useStore(.appearancePrimaryColor);

    final themeMode = useStore(.themeMode);
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      routerConfig: router.goRouter,
      debugShowCheckedModeBanner: false,
      localizationsDelegates: [
        ...context.localizationDelegates,
        GlobalMaterialLocalizations.delegate,
        cupertino_ui.GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: context.supportedLocales,
      locale: context.locale,
      themeMode: themeMode.value,
      theme: ThemeData(brightness: Brightness.light),
      darkTheme: ThemeData(brightness: Brightness.dark),
      builder: (context, child) {
        return FTheme(
          data: appearanceBaseColors.value.withPrimaryAndMode(
            primaryColor: appearancePrimaryColor.value,
            mode: themeMode.value,
            isTouch: PlatformUtils.isMobile,
          ),
          child: FToaster(child: child ?? Container()),
        );
      },
    );
  }
}
