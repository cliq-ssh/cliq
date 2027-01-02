import 'dart:convert';

import 'package:cliq/modules/settings/model/settings_importer/settings_importer.dart';
import 'package:cliq/modules/settings/model/theme_parser/terminal_theme_parser.dart';
import 'package:cliq/shared/model/localized_exception.dart';
import 'package:cliq/shared/model/router.model.dart';
import 'package:cliq/shared/ui/horizontal_dialog.dart';
import 'package:cliq/shared/ui/responsive_sheet.dart';
import 'package:cliq/shared/utils/constants.dart';
import 'package:cliq/shared/utils/platform_utils.dart';
import 'package:cliq/shared/utils/text_utils.dart';
import 'package:cliq_api/cliq_api.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart' hide Router;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

final class const Commons._() {
  static XTypeGroup getCustomTerminalThemeGroup(BuildContext context) {
    return XTypeGroup(
      label: 'files.groups.terminal_theme'.tr(context: context),
      uniformTypeIdentifiers: TerminalThemeParser.values
          .map(
            (e) => Constants.extensionToUniformTypeIdentifier[e.fileExtension]!,
          )
          .toList(growable: false),
      extensions: TerminalThemeParser.values
          .map((e) => e.fileExtension)
          .toList(growable: false),
    );
  }

  static XTypeGroup getSettingsGroup(BuildContext context) {
    return XTypeGroup(
      label: 'files.groups.settings_export'.tr(context: context),
      uniformTypeIdentifiers: SettingsImporter.values
          .map(
            (e) => Constants.extensionToUniformTypeIdentifier[e.fileExtension]!,
          )
          .toList(growable: false),
      extensions: SettingsImporter.values
          .map((e) => e.fileExtension ?? '')
          .toList(growable: false),
    );
  }

  static XTypeGroup getKeyGroup(BuildContext context) {
    return XTypeGroup(
      label: 'files.groups.ssh_key'.tr(context: context),
      uniformTypeIdentifiers: const [],
      extensions: const [],
    );
  }

  static Future<T?> showResponsiveSheet<T>(
    WidgetBuilder builder, {
    bool dismissable = true,
  }) {
    return showFSheet(
      useRootNavigator: true,
      context: Router.focused!.shellNavigatorKey.currentContext!,
      side: FLayout.rtl,
      mainAxisMaxRatio: 1,
      draggable: false,
      barrierDismissible: dismissable,
      builder: (context) => ResponsiveSheet(child: builder(context)),
    );
  }

  /// Shows a common confirmation dialog.
  static Future<T?> showConfirmationDialog<T>({
    required List<InlineSpan> Function(
      BuildContext,
      FDialogStyle,
      Animation<double>,
    )
    children,
    VoidCallback? onConfirm,
    BuildContext? context,
    String? title,
    Widget? content,
    String? confirmButtonText,
  }) {
    return showFDialog(
      context: (Router.focused?.rootNavigatorKey.currentContext ?? context)!,
      builder: (context, style, animation) {
        final text = RichText(
          text: TextSpan(children: children(context, style, animation)),
        );

        return HorizontalDialog(
          style: style,
          animation: animation,
          title: title != null ? Text(title) : null,
          body: content == null
              ? text
              : Column(
                  spacing: 16,
                  crossAxisAlignment: .start,
                  mainAxisSize: .min,
                  children: [text, content],
                ),
          actions: [
            FButton(
              variant: .outline,
              child: Text('dialogs.cancel'.tr(context: context)),
              onPress: () => Navigator.of(context).pop(false),
            ),
            FButton(
              variant: .destructive,
              child: confirmButtonText != null
                  ? Text(confirmButtonText)
                  : Text('dialogs.confirm'.tr(context: context)),
              onPress: () {
                onConfirm?.call();
                Navigator.of(context).pop(true);
              },
            ),
          ],
        );
      },
    );
  }

  /// Shows a common delete confirmation dialog.
  /// On desktop, if [canInstantDelete] is true, holding shift while triggering the delete action will skip the dialog and immediately call [onDelete].
  static Future<T?> showDeleteDialog<T>({
    required String entity,
    required VoidCallback onDelete,
    BuildContext? context,
    bool canInstantDelete = true,
    bool mayNeedAppRestart = false,
  }) {
    if (PlatformUtils.isDesktop &&
        canInstantDelete &&
        HardwareKeyboard.instance.isShiftPressed) {
      onDelete.call();
      return Future.value(null);
    }

    return showConfirmationDialog(
      confirmButtonText: 'dialogs.delete_confirm'.tr(context: context),
      title: 'dialogs.delete_title'.tr(context: context),
      onConfirm: onDelete,
      children: (context, _, _) => TextUtils.renderText(
        context,
        '${'dialogs.delete_body'.tr(context: context, args: [entity])}'
        '${PlatformUtils.isDesktop && canInstantDelete ? '\n\n${'dialogs.delete_body_instant_delete'.tr(context: context)}' : ''}'
        '${mayNeedAppRestart ? '\n\n${'dialogs.delete_body_may_need_relaunch'.tr(context: context)}' : ''}',
      ),
    );
  }

  static Future<void> showToast(
    String message, {
    Widget? prefix,
    FToastVariant? variant,
  }) async {
    final context = Router.focused?.rootNavigatorKey.currentContext;
    if (context != null) {
      showFToast(
        variant: variant ?? .primary,
        context: context,
        title: Row(
          spacing: 8,
          mainAxisSize: .min,
          children: [
            if (prefix != null)
              IconTheme.merge(
                data: .new(
                  size: 20,
                  color: variant == .destructive
                      ? context.theme.colors.destructive
                      : null,
                ),
                child: prefix,
              ),
            Flexible(child: Text(message)),
          ],
        ),
      );
    }
  }

  static Future<void> showCliqException(CliqException exception) async {
    return showToast(
      'errors.api_codes.${exception.errorCode}'.tr(),
      prefix: const Icon(LucideIcons.alertCircle),
      variant: .destructive,
    );
  }

  static Future<void> showLocalizedException(
    LocalizedException exception,
  ) async {
    return showToast(
      exception.tr(),
      prefix: const Icon(LucideIcons.alertCircle),
      variant: .destructive,
    );
  }

  static Future<void> copyToClipboard(BuildContext context, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) {
      showFToast(
        context: context,
        title: Text('common.copy_to_clipboard_success'.tr(context: context)),
      );
    }
  }

  /// Saves the given text to a file. Returns true if the file was saved successfully, false otherwise.
  static Future<bool> saveTextToFile(
    String text,
    String suggestedFileName, {
    List<String>? allowedExtensions,
    String mimeType = 'text/plain',
  }) async {
    final FileSaveLocation? result = await getSaveLocation(
      acceptedTypeGroups: allowedExtensions != null
          ? [XTypeGroup(label: 'Allowed', extensions: allowedExtensions)]
          : [],
      suggestedName: suggestedFileName,
    );

    if (result == null) {
      return false;
    }

    final file = XFile.fromData(
      utf8.encode(text),
      mimeType: mimeType,
      name: suggestedFileName,
    );

    await file.saveTo(result.path);
    return true;
  }

  static Future<ShareResult> shareText(String text, {String? subject}) {
    return SharePlus.instance.share(ShareParams(text: text, subject: subject));
  }

  static Future<void> launchGitHubUrl() => _launchUrl(Constants.githubUrl);
  static Future<void> launchGitHubCreateIssueUrl() =>
      _launchUrl(Constants.githubCreateIssueUrl);
  static Future<void> launchWeblateUrl() => _launchUrl(Constants.weblateUrl);
  static Future<void> launchDocsUrl() => _launchUrl(Constants.docsUrl);

  static Future<void> _launchUrl(String url) async {
    if (!await launchUrl(Uri.parse(url))) {
      throw Exception('Could not launch $url');
    }
  }
}
