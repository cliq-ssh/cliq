import 'dart:async';
import 'dart:io';

import 'package:cliq/modules/connections/provider/connection.provider.dart';
import 'package:cliq/modules/session/hook/use_ssh_session.dart';
import 'package:cliq/modules/session/model/session.model.dart';
import 'package:cliq/modules/session/page/generic_session.page.dart';
import 'package:cliq/modules/session/provider/session.provider.dart';
import 'package:cliq/modules/session/worker/file_system_backend.dart';
import 'package:cliq/modules/session/worker/local_fs_handle.dart';
import 'package:cliq/shared/data/store.dart';
import 'package:cliq/shared/hook/use_multi_selection.dart';
import 'package:cliq/shared/model/file_transfer.state.dart';
import 'package:cliq/shared/model/tab.model.dart';
import 'package:cliq/shared/provider/file_transfer.provider.dart';
import 'package:cliq/shared/provider/store.provider.dart';
import 'package:cliq/shared/ui/cliq_tooltip.dart';
import 'package:cliq/shared/ui/context_menu.dart';
import 'package:cliq/shared/ui/table_view.dart';
import 'package:cliq/shared/utils/commons.dart';
import 'package:cliq/shared/utils/constants.dart';
import 'package:cliq/shared/utils/platform_utils.dart';
import 'package:cliq/shared/utils/text_utils.dart';
import 'package:dartssh2/dartssh2.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart' hide LicensePage, Tab;
import 'package:open_app_file/open_app_file.dart';
import 'package:uuid/v7.dart';

enum _SftpColumn {
  name(
    permanent: true,
    valueBuilder: _buildName,
    prefixBuilder: _buildNamePrefix,
  ),
  modified(
    valueBuilder: _buildModified,
    sortableValueBuilder: _buildModifiedSortable,
  ),
  size(valueBuilder: _buildSize, sortableValueBuilder: _buildSizeSortable),
  kind(valueBuilder: _buildKind),
  accessed(
    valueBuilder: _buildAccessed,
    sortableValueBuilder: _buildAccessedSortable,
  ),
  permissions(valueBuilder: _buildPermissions);

  /// Whether this column can be hidden in the context menu
  final bool permanent;
  final String Function(BuildContext, SftpName) valueBuilder;
  final int Function(SftpName)? sortableValueBuilder;
  final Widget Function(SftpName)? prefixBuilder;

  new({
    this.permanent = false,
    required this.valueBuilder,
    this.sortableValueBuilder,
    this.prefixBuilder,
  });

  String getDisplayName(BuildContext context) {
    return 'sftp.row.${this.name}'.tr(context: context);
  }

  static String _buildName(BuildContext context, SftpName file) =>
      file.filename;
  static Widget _buildNamePrefix(SftpName file) {
    if (file.attr.isDirectory) {
      return const Icon(LucideIcons.folder);
    }
    if (file.attr.isSymbolicLink) {
      return const Icon(LucideIcons.fileSymlink);
    }
    return const Icon(LucideIcons.file);
  }

  static String _buildModified(BuildContext context, SftpName file) =>
      _buildTimestamp(file.attr.modifyTime);

  static int _buildModifiedSortable(SftpName file) => file.attr.modifyTime ?? 0;

  static String _buildSize(BuildContext context, SftpName file) {
    if (file.attr.isDirectory) {
      return '--';
    }
    return TextUtils.formatBytes(file.attr.size) ?? '--';
  }

  static int _buildSizeSortable(SftpName file) => file.attr.size ?? 0;

  static String _buildKind(BuildContext context, SftpName file) {
    if (file.attr.isDirectory) {
      return 'sftp.kind.directory'.tr(context: context);
    }
    if (file.attr.isSymbolicLink) {
      return 'sftp.kind.symlink'.tr(context: context);
    }
    return 'sftp.kind.file'.tr(context: context);
  }

  static String _buildAccessed(BuildContext context, SftpName file) =>
      _buildTimestamp(file.attr.accessTime);

  static int _buildAccessedSortable(SftpName file) => file.attr.accessTime ?? 0;

  static String _buildPermissions(BuildContext context, SftpName file) {
    final perms = file.attr.mode;
    if (perms == null) return '--';

    final isDir = file.attr.isDirectory;
    return (StringBuffer()
          ..write(isDir ? 'd' : '-')
          ..write(perms.userRead ? 'r' : '-')
          ..write(perms.userWrite ? 'w' : '-')
          ..write(perms.userExecute ? 'x' : '-')
          ..write(perms.groupRead ? 'r' : '-')
          ..write(perms.groupWrite ? 'w' : '-')
          ..write(perms.groupExecute ? 'x' : '-')
          ..write(perms.otherRead ? 'r' : '-')
          ..write(perms.otherWrite ? 'w' : '-')
          ..write(perms.otherExecute ? 'x' : '-'))
        .toString();
  }

  static String _buildTimestamp(int? timestamp) {
    if (timestamp == null) return '--';
    return DateTime.fromMillisecondsSinceEpoch(timestamp * 1000).toString();
  }
}

class _SftpDragData {
  final String sessionId;
  final Map<String, _FileData> files;

  const new({required this.sessionId, required this.files});
}

class _FileData {
  final String path;
  final bool isDirectory;

  const new({required this.path, this.isDirectory = false});

  String get fileName => path.split('/').last;

  String getFileId(String sessionId) => '$sessionId:$path';
}

/// Represents a file that is queued for transfer to/from the SFTP server.
class QueuedFileData extends _FileData {
  final SftpTransferType type;

  /// The id of the file the transfer writes to, see [_FileData.getFileId]
  final String? destinationId;

  const new({
    required super.path,
    required this.type,
    this.destinationId,
    super.isDirectory,
  });
}

/// Represents a file that has been modified locally and needs to be confirmed before uploading back to the SFTP server.
class _ModifiedFileData extends _FileData {
  final String tempPath;

  const new({required super.path, required this.tempPath});
}

/// Files that should not shown in the file list.
const _ignoredFilenames = {'.'};

/// Files that should not be selectable, editable, or transferable.
const _ignoredSelectableFilenames = {'.', '..'};

/// Splits an absolute [path] into its parts, the root being `['']`
List<String> _splitPath(String path) => path == '/' ? [''] : path.split('/');

/// A special file name (and thus id) used to represent a new folder being created in the file list.
const _createFolderFileName = '@new-folder';

class const SftpSessionPage({
  super.key,
  required final Tab tab,
  required final String sessionId,
}) extends StatefulHookConsumerWidget {
  @override
  ConsumerState<ConsumerStatefulWidget> createState() =>
      _SftpSessionPageState();
}

class _SftpSessionPageState extends ConsumerState<SftpSessionPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final session = useSshSession(ref, widget.sessionId);
    final sftp = session?.resources?.files;

    // used to trigger a reconnect when the user clicks "Retry" after a connection error
    final attempt = useState(0);

    final isLoading = useState(true);
    final largeDownloadWarning = useStore(.sftpLargeDownloadWarning);
    final directoryNotEmptyWarning = useStore(.sftpDirectoryNotEmptyWarning);

    final backStack = useState<List<List<String>>>([]);
    final forwardStack = useState<List<List<String>>>([]);

    final currentDirectory = useState<List<String>?>([]);
    final currentFiles = useState<List<SftpName>?>(null);
    // reload requested while loading
    final reloadAgain = useRef(false);

    final selectedFilesIds = useMultiSelection<String>();
    final selectedFiles = useValueListenable(selectedFilesIds);

    final fileTransfers = ref.watch(fileTransferProvider);
    // modified file data that needs to be confirmed by the user before writing
    final modifiedFiles = useState<Map<String, _ModifiedFileData>>({});

    // the id of the file that is currently being renamed, if any
    final renameItemId = useState<String?>(null);
    final renameController = useTextEditingController();

    final tempDir = useMemoized(
      () => Constants.sftpTempDirectory.createTempSync('${widget.sessionId}_'),
    );

    final visibleColumns = useState<Set<_SftpColumn>>({
      .name,
      .modified,
      .size,
      .kind,
    });
    final sortColumn = useState<(_SftpColumn, bool)?>(null);
    final showHiddenFiles = useStore(.sftpShowHiddenFiles);
    final isCreatingDirectory = useState(false);

    final isDesktop = PlatformUtils.isDesktop;

    retrySession({bool skipHostKeyVerification = false}) {
      isLoading.value = true;
      ref
          .read(sessionProvider.notifier)
          .reset(
            widget.sessionId,
            skipHostKeyVerification: skipHostKeyVerification,
          );
      attempt.value++;
    }

    // (re)connect whenever a new attempt starts
    useEffect(() {
      bool cancelled = false;

      Future<void> open() async {
        final notifier = ref.read(sessionProvider.notifier);
        final current = notifier.findById(widget.sessionId);
        if (current == null) return;

        isLoading.value = true;

        // reuse the worker if the session is already connected
        final FileSystemBackend? worker =
            sftp ??
            (current.status is! SessionConnecting
                ? null
                : current.type == .localFiles
                ? notifier.connectLocalFiles(current)
                : await notifier.connectSftp(
                    current,
                    ref
                            .read(connectionProvider.notifier)
                            .findById(current.connection!.id) ??
                        current.connection!,
                  ));
        if (worker == null || cancelled || !mounted) return;

        currentDirectory.value = _splitPath(await worker.absolute('.'));
        isLoading.value = false;
      }

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!cancelled && mounted) open();
      });
      return () => cancelled = true;
      // another page may have connected it
    }, [attempt.value, sftp != null]);

    // fetch files in current directory
    useEffect(() {
      if (sftp == null || currentDirectory.value == null) return null;
      if (isLoading.value) {
        // connecting loads the folder anyway
        if (currentFiles.value != null) reloadAgain.value = true;
        return null;
      }

      fetch() async {
        isLoading.value = true;
        try {
          final path = currentDirectory.value!.join('/');
          currentFiles.value = (await sftp.listdir(path.isEmpty ? '/' : path))
              .where((file) => !_ignoredFilenames.contains(file.filename))
              .toList();
        } on SftpStatusError catch (e) {
          if (!context.mounted) return;

          await Commons.showToast(
            'sftp.failed_to_open'.tr(args: [e.message]),
            prefix: const Icon(LucideIcons.folderLock),
            variant: .destructive,
          );

          // remove last path part and try again
          if (currentDirectory.value!.isNotEmpty) {
            final current = [...currentDirectory.value!];
            current.removeLast();
            currentDirectory.value = current;
          }
        } finally {
          isLoading.value = false;
          if (reloadAgain.value) {
            reloadAgain.value = false;
            currentDirectory.value = [...?currentDirectory.value];
          }
        }
      }

      fetch();
      return null;
    }, [currentDirectory.value]);

    fileIdOf(String filename) =>
        '${widget.sessionId}:${[...?currentDirectory.value, filename].join('/')}';

    getFileIdFromSftpName(SftpName file) => fileIdOf(file.filename);

    // placeholders for files being copied here that aren't listed yet
    final folderId = fileIdOf('');
    final listed = {...?currentFiles.value?.map((f) => f.filename)};
    final files = [
      ...?currentFiles.value,
      for (final item in fileTransfers.pending.values)
        if (item.isInProgress &&
            item.file.destinationId?.startsWith(folderId) == true)
          if (item.file.destinationId!.substring(folderId.length)
              case final name
              when !name.contains('/') && !listed.contains(name))
            SftpName(
              filename: name,
              longname: '',
              attr: .new(mode: .value(item.file.isDirectory ? 0x41ED : 0x81A4)),
            ),
    ];

    getFileByIndex(int index) {
      if (currentFiles.value == null) return null;
      if (index < 0 ||
          index >= files.length + (isCreatingDirectory.value ? 1 : 0)) {
        return null;
      }

      if (isCreatingDirectory.value) {
        if (index == 0) {
          return SftpName(
            filename: _createFolderFileName,
            longname: '', // we don't use the longname anyway
            attr: .new(mode: const .value(0x41FF)),
          );
        }
      }

      return files[isCreatingDirectory.value ? index - 1 : index];
    }

    useEffect(() {
      if (renameItemId.value == null) {
        renameController.clear();
      } else {
        final id = renameItemId.value!;
        final file = currentFiles.value
            ?.where((f) => getFileIdFromSftpName(f) == id)
            .firstOrNull;

        if (file != null) {
          renameController.text = file.filename;
          renameController.selection = .new(
            baseOffset: 0,
            extentOffset: file.filename.length,
          );
        }
      }
      return null;
    }, [renameItemId.value]);

    // drop edits whose temp file is gone
    useEffect(() {
      modifiedFiles.value = {
        ...modifiedFiles.value
          ..removeWhere((_, m) => !File(m.tempPath).existsSync()),
      };

      return null;
    }, [fileTransfers.pending]);

    // helper for preventing certain actions while loading
    onAction(VoidCallback func) => isLoading.value ? null : func;

    isDirectoryEmpty(SftpName file) async {
      if (!file.attr.isDirectory) return false;
      final path = [...?currentDirectory.value, file.filename].join('/');
      final entries = await sftp!.listdir(path);
      return !entries.any(
        (e) => !_ignoredSelectableFilenames.contains(e.filename),
      );
    }

    reloadDirectory() {
      currentDirectory.value = [...?currentDirectory.value];
    }

    // errors are shown in the queue, so onDone only runs on success
    track(
      String id,
      Stream<FileProgressData> transfer, {
      VoidCallback? onDone,
    }) {
      final notifier = ref.read(fileTransferProvider.notifier);
      transfer.listen(
        (p) => notifier.setProgress(id, p),
        onError: (Object _) {},
        onDone: onDone,
        cancelOnError: true,
      );
    }

    createDirectory() {
      isCreatingDirectory.value = true;
      renameItemId.value = getFileIdFromSftpName(getFileByIndex(0)!);
    }

    resetRename() {
      renameItemId.value = null;
      isCreatingDirectory.value = false;
    }

    navigateTo(List<String> path) {
      if (currentDirectory.value != null) {
        backStack.value = [...backStack.value, currentDirectory.value!];
      }
      forwardStack.value = [];
      selectedFilesIds.value = {};
      currentDirectory.value = path;
    }

    cleanupModified(SftpName file, String id) async {
      modifiedFiles.value = {...modifiedFiles.value..remove(id)};
      await ref.read(fileTransferProvider.notifier).remove(id);
    }

    openFolder(SftpName file) async {
      if (!file.attr.isDirectory || file.filename.isEmpty) {
        return;
      }
      isLoading.value = true;
      try {
        final path = (await sftp!.absolute(
          [...?currentDirectory.value, file.filename].join('/'),
        )).trim();
        navigateTo(_splitPath(path));
      } on SftpStatusError catch (e) {
        if (!context.mounted) return;

        await Commons.showToast(
          'sftp.failed_to_open'.tr(args: [e.message]),
          prefix: const Icon(LucideIcons.folderLock),
          variant: .destructive,
        );
      } finally {
        isLoading.value = false;
      }
    }

    /// Tells the user that [fileName] could not be opened, unless [result] is done.
    showOpenError(OpenResult result, String fileName) async {
      if (result.type == .done || !context.mounted) return;
      await Commons.showToast(
        'sftp.failed_to_open'.tr(args: [fileName]),
        prefix: const Icon(LucideIcons.fileX),
        variant: .destructive,
      );
    }

    openFile(SftpName file, String id) async {
      if (!isDesktop ||
          file.attr.isDirectory ||
          file.filename.isEmpty ||
          _ignoredSelectableFilenames.contains(file.filename) ||
          // placeholder of a file still being copied
          ref.read(fileTransferProvider).isIncoming(id) ||
          // already downloading
          ref.read(fileTransferProvider).isPending(id)) {
        return;
      }

      // local files are opened in place, there is nothing to download
      if (session!.type == .localFiles) {
        final result = await OpenAppFile.open(
          LocalFsHandle.toOsPath(
            [...?currentDirectory.value, file.filename].join('/'),
          ),
        );
        await showOpenError(result, file.filename);
        return;
      }

      // check file size & warn user if enabled
      if (largeDownloadWarning.value &&
          file.attr.size! > Constants.largeFileSizeThreshold) {
        final shouldContinue = await Commons.showConfirmationDialog(
          title: 'dialogs.large_file_title'.tr(),
          children: (context, _, _) => TextUtils.renderText(
            context,
            'dialogs.large_file_body'.tr(
              namedArgs: {
                'name': file.filename,
                'maxSize': TextUtils.formatBytes(
                  Constants.largeFileSizeThreshold,
                  decimals: 0,
                )!,
                'size': TextUtils.formatBytes(file.attr.size, decimals: 0)!,
              },
            ),
          ),
          confirmButtonText: 'dialogs.large_file_confirm'.tr(),
        );

        if (shouldContinue != true) {
          return;
        }
      }

      final fullPath = [...?currentDirectory.value, file.filename].join('/');
      // own folder, names can repeat across folders. Gone if temp files were cleared
      tempDir.createSync(recursive: true);
      final fileDir = tempDir.createTempSync();
      final fullName =
          '${fileDir.path}${Platform.pathSeparator}${file.filename}';
      final File tempFile = File(fullName);

      ref
          .read(fileTransferProvider.notifier)
          .add(
            id,
            .new(path: tempFile.path, type: .remoteToLocal),
            tempFile: tempFile,
          );

      attemptOpenAndWatch(File toOpen) async {
        File file = toOpen;
        // open with default app
        final result = await OpenAppFile.open(file.path);

        if (result.type == .noAppToOpen || result.type == .error) {
          // add .txt extension and try again
          final withExtension = File('${file.path}.txt');
          await file.rename(withExtension.path);

          final fallbackResult = await OpenAppFile.open(withExtension.path);
          if (fallbackResult.type == .done) {
            file = withExtension;
          }
          await showOpenError(fallbackResult, file.uri.pathSegments.last);
        }

        // some editors save to another file and rename it over this one
        const events =
            FileSystemEvent.modify |
            FileSystemEvent.create |
            FileSystemEvent.move;
        file.parent.watch(events: events).listen((event) async {
          final path = event is FileSystemMoveEvent
              ? event.destination
              : event.path;
          if (path != file.path) return;
          modifiedFiles.value = {
            ...modifiedFiles.value,
            id: .new(path: fullPath, tempPath: file.path),
          };
        });
      }

      final fileTransferNotifier = ref.read(fileTransferProvider.notifier);

      track(
        id,
        fileTransferNotifier.transferSftp(
          id,
          source: session,
          sourcePath: fullPath,
          localPath: tempFile.path,
        ),
        onDone: () => attemptOpenAndWatch(tempFile),
      );
    }

    openSymlink(SftpName file, String id) async {
      if (!file.attr.isSymbolicLink || file.filename.isEmpty) return;
      isLoading.value = true;

      final symlinkPath = [...?currentDirectory.value, file.filename].join('/');
      try {
        final targetAttr = await sftp!.stat(symlinkPath);

        if (targetAttr.isDirectory) {
          final absolutePath = await sftp.absolute(symlinkPath);
          navigateTo(_splitPath(absolutePath));
        } else {
          await openFile(file, id);
        }
      } on SftpStatusError catch (e) {
        // e.g. a broken symlink
        if (!context.mounted) return;

        await Commons.showToast(
          'sftp.failed_to_open'.tr(args: [e.message]),
          prefix: const Icon(LucideIcons.folderLock),
          variant: .destructive,
        );
      } finally {
        isLoading.value = false;
      }
    }

    download(SftpName file, String id, String location) async {
      if (file.filename.isEmpty ||
          _ignoredSelectableFilenames.contains(file.filename) ||
          // a second download would write the same file
          ref.read(fileTransferProvider).isPending(id)) {
        return;
      }

      final fullPath = [...?currentDirectory.value, file.filename].join('/');
      final localFilePath = [
        location,
        file.filename,
      ].join(Platform.pathSeparator);

      ref
          .read(fileTransferProvider.notifier)
          .add(id, .new(path: fullPath, type: .remoteToLocal));

      final fileTransferNotifier = ref.read(fileTransferProvider.notifier);

      track(
        id,
        fileTransferNotifier.transferSftp(
          id,
          source: session,
          sourcePath: fullPath,
          localPath: localFilePath,
        ),
      );
    }

    /// Renames a file/directory or creates a new directory if [isCreatingDirectory] is true.
    renameItemOrCreateDirectory(
      SftpName file,
      String id,
      String newFileName,
    ) async {
      if (_ignoredSelectableFilenames.contains(file.filename)) {
        return;
      }

      final String trimmed = newFileName.trim();
      if (trimmed.isEmpty || trimmed == file.filename) {
        resetRename();
        return;
      }

      final oldPath = [...?currentDirectory.value, file.filename].join('/');
      final newPath = [...?currentDirectory.value, trimmed].join('/');

      try {
        if (isCreatingDirectory.value) {
          await sftp!.mkdir(newPath);
        } else {
          await sftp!.rename(oldPath, newPath);
        }
        resetRename();
        reloadDirectory();
      } on SftpStatusError catch (e) {
        if (!context.mounted) return;

        String message = e.message;
        if (e.code == 4) {
          message = 'sftp.file_already_exists'.tr();
        }

        await Commons.showToast(
          'sftp.failed_to_rename'.tr(args: [message]),
          prefix: const Icon(LucideIcons.pencilOff),
          variant: .destructive,
        );

        resetRename();
      }
    }

    deleteItem(SftpName file, String id, {bool forceRecursive = false}) async {
      if (_ignoredSelectableFilenames.contains(file.filename)) {
        return;
      }

      delete() async {
        isLoading.value = true;
        final fullPath = [...?currentDirectory.value, file.filename].join('/');

        try {
          if (forceRecursive) {
            await sftp!.removeRecursive(fullPath);
          } else if (!file.attr.isDirectory) {
            await sftp!.remove(fullPath);
          } else {
            if (await isDirectoryEmpty(file)) {
              await sftp!.rmdir(fullPath);
            } else {
              // warn user if enabled
              final confirmed =
                  !directoryNotEmptyWarning.value ||
                  await Commons.showConfirmationDialog<bool>(
                        title: 'dialogs.directory_not_empty_title'.tr(),
                        children: (context, _, _) => TextUtils.renderText(
                          context,
                          'dialogs.directory_not_empty_body'.tr(
                            args: [file.filename],
                          ),
                        ),
                        confirmButtonText: 'dialogs.directory_not_empty_confirm'
                            .tr(),
                      ) ==
                      true;
              // declined, keeps the folder and its transfers
              if (!confirmed) return;
              await sftp!.removeRecursive(fullPath);
            }
          }
          await cleanupModified(file, id);
        } on SftpStatusError catch (e) {
          if (!context.mounted) return;
          await Commons.showToast(
            'sftp.failed_to_delete'.tr(args: [e.message]),
            prefix: const Icon(LucideIcons.trash),
            variant: .destructive,
          );
        } finally {
          // the tab may have been closed meanwhile
          if (context.mounted) {
            isLoading.value = false;
            reloadDirectory();
          }
        }
      }

      await Commons.showDeleteDialog(entity: file.filename, onDelete: delete);
    }

    uploadModified(SftpName file, String id) {
      if (_ignoredSelectableFilenames.contains(file.filename)) {
        return;
      }

      final modifiedFile = modifiedFiles.value[id];
      if (modifiedFile == null) return;
      final fileTransferNotifier = ref.read(fileTransferProvider.notifier);
      // to notice saves during the upload
      final savedAt = File(modifiedFile.tempPath).lastModifiedSync();

      fileTransferNotifier.add(
        id,
        .new(path: modifiedFile.tempPath, type: .localToRemote),
      );

      track(
        id,
        fileTransferNotifier.transferSftp(
          id,
          localPath: modifiedFiles.value[id]!.tempPath,
          destination: session,
          destinationPath: [
            ...?currentDirectory.value,
            file.filename,
          ].join('/'),
        ),
        onDone: () async {
          // a newer save keeps its upload button
          final tempFile = File(modifiedFile.tempPath);
          if (tempFile.existsSync() && tempFile.lastModifiedSync() == savedAt) {
            await cleanupModified(file, id);
          }
          reloadDirectory();
        },
      );
    }

    isHiddenFile(SftpName file) {
      if (file.filename.isEmpty || file.filename == '..') return false;
      return file.filename.startsWith('.');
    }

    buildTableHeader(_SftpColumn col) {
      final isSorted = sortColumn.value?.$1 == col;
      final isAscending = sortColumn.value?.$2 ?? true;

      return TableViewCell(
        child: Row(
          spacing: 8,
          children: [
            Flexible(
              child: Text(
                col.getDisplayName(context),
                softWrap: false,
                overflow: .fade,
              ),
            ),
            if (isSorted)
              Icon(
                isAscending ? LucideIcons.arrowUp : LucideIcons.arrowDown,
                size: 12,
              ),
          ],
        ),
      );
    }

    if (session == null) return const SizedBox.shrink();

    return GenericSessionPage(
      session: session,
      onRetry: retrySession,
      tabId: widget.tab.id,
      builder: (context) => SizedBox.expand(
        child: Column(
          spacing: 8,
          children: [
            Padding(
              padding: const .only(top: 8, left: 8, right: 8),
              child: Row(
                spacing: 8,
                children: [
                  FTooltipGroup(
                    child: Row(
                      spacing: 8,
                      children: [
                        CliqTooltip(
                          text: Text('sftp.navigate_back'.tr()),
                          child: FButton.icon(
                            variant: .outline,
                            onPress: backStack.value.isEmpty
                                ? null
                                : onAction(() {
                                    forwardStack.value = [
                                      currentDirectory.value!,
                                      ...forwardStack.value,
                                    ];
                                    currentDirectory.value =
                                        backStack.value.last;
                                    backStack.value = backStack.value.sublist(
                                      0,
                                      backStack.value.length - 1,
                                    );
                                  }),
                            child: const Icon(LucideIcons.arrowLeft),
                          ),
                        ),
                        CliqTooltip(
                          text: Text('sftp.navigate_forward'.tr()),
                          child: FButton.icon(
                            variant: .outline,
                            onPress: forwardStack.value.isEmpty
                                ? null
                                : onAction(() {
                                    backStack.value = [
                                      ...backStack.value,
                                      currentDirectory.value!,
                                    ];
                                    currentDirectory.value =
                                        forwardStack.value.first;
                                    forwardStack.value = forwardStack.value
                                        .sublist(1);
                                  }),
                            child: const Icon(LucideIcons.arrowRight),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: .horizontal,
                      child: FBreadcrumb(
                        children: [
                          for (final (index, part)
                              in currentDirectory.value!.indexed)
                            // if last part
                            if (isLoading.value &&
                                index == currentDirectory.value!.length - 1)
                              const Padding(
                                padding: EdgeInsets.only(left: 4),
                                child: FCircularProgress(),
                              )
                            else
                              FBreadcrumbItem(
                                onPress: onAction(() {
                                  navigateTo(
                                    currentDirectory.value!.sublist(
                                      0,
                                      index + 1,
                                    ),
                                  );
                                }),
                                child: Text(part.isEmpty ? '/' : part),
                              ),
                        ],
                      ),
                    ),
                  ),
                  Row(
                    spacing: 8,
                    children: [
                      FPopoverMenu(
                        arrow: .childCenter,
                        menu: [
                          .group(
                            children: [
                              .item(
                                title: Text('sftp.refresh'.tr()),
                                prefix: const Icon(LucideIcons.refreshCw),
                                onPress: onAction(reloadDirectory),
                              ),
                              .item(
                                title: Text('sftp.new_folder'.tr()),
                                prefix: const Icon(LucideIcons.folderPlus),
                                onPress: onAction(createDirectory),
                              ),
                            ],
                          ),
                          .group(
                            children: [
                              for (final col in _SftpColumn.values)
                                if (!col.permanent)
                                  .item(
                                    title: Text(col.getDisplayName(context)),
                                    prefix: visibleColumns.value.contains(col)
                                        ? const Icon(LucideIcons.check)
                                        : const SizedBox(width: 16),
                                    onPress: () {
                                      if (visibleColumns.value.contains(col)) {
                                        visibleColumns.value = {
                                          ...visibleColumns.value..remove(col),
                                        };
                                      } else {
                                        visibleColumns.value = {
                                          ...visibleColumns.value..add(col),
                                        };
                                      }
                                    },
                                  ),
                            ],
                          ),
                          .group(
                            children: [
                              .item(
                                title: Text('sftp.hidden_files'.tr()),
                                prefix: showHiddenFiles.value
                                    ? const Icon(LucideIcons.check)
                                    : const SizedBox(width: 16),
                                onPress: () => StoreKey.sftpShowHiddenFiles
                                    .write(!showHiddenFiles.value),
                              ),
                            ],
                          ),
                        ],
                        builder: (_, controller, _) {
                          return FButton.icon(
                            variant: .outline,
                            onPress: controller.toggle,
                            child: const Icon(LucideIcons.ellipsis),
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: DragTarget<_SftpDragData>(
                onWillAcceptWithDetails: (details) =>
                    details.data.sessionId != session.id,
                onAcceptWithDetails: (details) async {
                  // folder and source at drop time
                  final directory = [...?currentDirectory.value];
                  final sourceSession = ref
                      .read(sessionProvider.notifier)
                      .findById(details.data.sessionId);
                  if (sourceSession == null) return;
                  for (final fileEntry in details.data.files.values) {
                    // the same file can be dropped more than once
                    final id = const UuidV7().generate();

                    final fileTransferNotifier = ref.read(
                      fileTransferProvider.notifier,
                    );

                    final destinationPath = [
                      ...directory,
                      fileEntry.fileName,
                    ].join('/');
                    final destinationId = '${session.id}:$destinationPath';

                    transfer() async {
                      // replace a copy to the same file that is still running
                      await fileTransferNotifier.cancelIncoming(destinationId);

                      fileTransferNotifier.add(
                        id,
                        .new(
                          path: fileEntry.path,
                          type: .remoteToRemote,
                          destinationId: destinationId,
                          isDirectory: fileEntry.isDirectory,
                        ),
                      );

                      track(
                        id,
                        fileTransferNotifier.transferSftp(
                          id,
                          source: sourceSession,
                          sourcePath: fileEntry.path,
                          destination: session,
                          destinationPath: destinationPath,
                        ),
                        onDone: reloadDirectory,
                      );
                    }

                    // check if file exists
                    try {
                      await sftp!.stat(destinationPath);
                      await Commons.showConfirmationDialog(
                        title: 'dialogs.overwrite_title'.tr(),
                        children: (context, _, _) => TextUtils.renderText(
                          context,
                          'dialogs.overwrite_body'.tr(
                            args: [fileEntry.fileName],
                          ),
                        ),
                        onConfirm: transfer,
                        confirmButtonText: 'dialogs.overwrite_confirm'.tr(),
                      );
                    } on SftpStatusError catch (_) {
                      await transfer();
                    }
                  }
                },
                builder: (context, data, _) {
                  files.sort((a, b) {
                    // directories first
                    if (a.attr.isDirectory && !b.attr.isDirectory) {
                      return -1;
                    }
                    if (!a.attr.isDirectory && b.attr.isDirectory) return 1;

                    if (sortColumn.value != null) {
                      final col = sortColumn.value!.$1;
                      final cmp = col.sortableValueBuilder != null
                          ? col.sortableValueBuilder!(a).compareTo(
                              col.sortableValueBuilder!(b),
                            )
                          : col
                                .valueBuilder(context, a)
                                .compareTo(col.valueBuilder(context, b));
                      if (cmp != 0) return sortColumn.value!.$2 ? cmp : -cmp;
                    }

                    // otherwise just sort by name
                    return a.filename.toLowerCase().compareTo(
                      b.filename.toLowerCase(),
                    );
                  });

                  final fileToIndex = <String, int>{};
                  for (var i = 0; i < files.length; i++) {
                    fileToIndex[getFileIdFromSftpName(getFileByIndex(i)!)] = i;
                  }

                  getFileFromId(String id) {
                    final index = fileToIndex[id];
                    if (index == null) return null;
                    return getFileByIndex(index);
                  }

                  final visibleCols = _SftpColumn.values
                      .where((c) => visibleColumns.value.contains(c))
                      .toList();

                  return Padding(
                    padding: EdgeInsets.all(isDesktop ? 16 : 4),
                    child: TableView.builder(
                      key: ValueKey(currentDirectory.value),
                      actions: [
                        .new(
                          label: 'sftp.refresh'.tr(),
                          icon: LucideIcons.refreshCw,
                          onPress: reloadDirectory,
                        ),
                        .new(
                          label: 'sftp.new_folder'.tr(),
                          icon: LucideIcons.folderPlus,
                          onPress: createDirectory,
                        ),
                      ],
                      columns: _SftpColumn.values
                          .where((c) => visibleColumns.value.contains(c))
                          .map((c) => buildTableHeader(c))
                          .toList(),
                      onColumnTap: (index) {
                        if (sortColumn.value == null ||
                            sortColumn.value!.$1 != visibleCols[index]) {
                          sortColumn.value = (visibleCols[index], true);
                        } else {
                          sortColumn.value = (
                            visibleCols[index],
                            !sortColumn.value!.$2,
                          );
                        }
                        selectedFilesIds.value = {};
                      },
                      rowCount:
                          files.length + (isCreatingDirectory.value ? 1 : 0),
                      selectedRows: selectedFiles
                          .map((id) => fileToIndex[id])
                          .whereType<int>()
                          .toList(growable: false),
                      onRowTap: (index) {
                        if (!isDesktop) return;
                        final file = getFileByIndex(index)!;

                        // ignore non-selectable files
                        if (file.filename.isEmpty ||
                            (_ignoredSelectableFilenames.contains(
                                  file.filename,
                                ) &&
                                files.length > 1)) {
                          selectedFilesIds.value = {};
                          return;
                        }

                        final id = getFileIdFromSftpName(file);

                        // a range only covers rows that are shown and selectable
                        bool isInRange(SftpName f) =>
                            !_ignoredSelectableFilenames.contains(f.filename) &&
                            (showHiddenFiles.value || !isHiddenFile(f));
                        final orderedFileIds =
                            (fileToIndex.entries.toList()
                                  ..sort((a, b) => a.value.compareTo(b.value)))
                                .where(
                                  (e) => isInRange(getFileByIndex(e.value)!),
                                )
                                .map((e) => e.key)
                                .toList();

                        selectedFilesIds.select(
                          id,
                          orderedFileIds,
                          extend: HardwareKeyboard.instance.isShiftPressed,
                          toggle:
                              HardwareKeyboard.instance.isMetaPressed ||
                              HardwareKeyboard.instance.isControlPressed,
                        );
                      },
                      onRowDoubleTap: (index) {
                        final file = getFileByIndex(index)!;
                        final id = getFileIdFromSftpName(file);
                        if (isDesktop) {
                          selectedFilesIds.value = {if (file.attr.isFile) id};
                        }
                        final _ = switch (file.attr.type) {
                          .directory => openFolder(file),
                          .regularFile => openFile(file, id),
                          .symbolicLink => openSymlink(file, id),
                          _ => null,
                        };
                      },
                      rowBuilder: (context, index) {
                        final file = getFileByIndex(index)!;
                        final id = getFileIdFromSftpName(file);

                        final isHidden = isHiddenFile(file);
                        if (isHidden && !showHiddenFiles.value) {
                          return null;
                        }

                        final fileStyle = context.theme.typography.body.sm
                            .copyWith(
                              color: isHidden
                                  ? context.theme.colors.mutedForeground
                                  : null,
                            );

                        buildCell(_SftpColumn col) {
                          final text = Text(
                            col.valueBuilder.call(context, file),
                            overflow: .fade,
                            softWrap: false,
                            style: fileStyle,
                          );

                          final isQueued =
                              fileTransfers.isPending(id) ||
                              fileTransfers.isIncoming(id);
                          final isModified = modifiedFiles.value.containsKey(
                            id,
                          );
                          final isRename =
                              renameItemId.value == id && col == .name;

                          if (isRename) {
                            return CallbackShortcuts(
                              bindings: {
                                const SingleActivator(.escape): resetRename,
                              },
                              child: FTextField(
                                control: .managed(controller: renameController),
                                autofocus: true,
                                onSubmit: (value) =>
                                    renameItemOrCreateDirectory(
                                      file,
                                      id,
                                      value,
                                    ),
                                onTapOutside: (_) =>
                                    renameItemOrCreateDirectory(
                                      file,
                                      id,
                                      renameController.text,
                                    ),
                              ),
                            );
                          } else if (col.prefixBuilder != null) {
                            return Row(
                              spacing: 4,
                              children: [
                                isQueued
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: FCircularProgress(),
                                      )
                                    : col.prefixBuilder!.call(file),
                                Expanded(child: text),
                                if (isModified && !isQueued) ...[
                                  FButton.icon(
                                    onPress: () => uploadModified(file, id),
                                    variant: .primary,
                                    child: const Icon(LucideIcons.upload),
                                  ),
                                  FButton.icon(
                                    onPress: () => cleanupModified(file, id),
                                    variant: .destructive,
                                    child: const Icon(LucideIcons.trash),
                                  ),
                                ],
                              ],
                            );
                          }

                          if (col == .size && isModified) {
                            return FutureBuilder(
                              future: File(modifiedFiles.value[id]!.tempPath)
                                  .length(),
                              builder: (_, snap) => Text.rich(
                                TextSpan(
                                  text: col.valueBuilder.call(context, file),
                                  children: [
                                    if (snap.hasData)
                                      TextSpan(
                                        text:
                                            ' (${TextUtils.formatBytes(snap.data)})',
                                        style: TextStyle(
                                          color: context.theme.colors.primary,
                                        ),
                                      ),
                                  ],
                                ),
                                overflow: .fade,
                                softWrap: false,
                                style: fileStyle,
                              ),
                            );
                          }

                          return text;
                        }

                        buildDragFeedback(Iterable<String> ids) {
                          return SizedBox(
                            width: 200,
                            child: Opacity(
                              opacity: 0.7,
                              child: IgnorePointer(
                                ignoring: true,
                                child: FTileGroup(
                                  children: [
                                    for (final id in ids)
                                      FTile(
                                        title: Text(
                                          getFileFromId(id)?.filename ??
                                              'sftp.file_unknown'.tr(),
                                        ),
                                        prefix: getFileFromId(id) == null
                                            ? null
                                            : _SftpColumn.name.prefixBuilder!
                                                  .call(getFileFromId(id)!),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }

                        return TableViewRow(
                          cells: [
                            for (final col in _SftpColumn.values)
                              if (visibleColumns.value.contains(col))
                                .new(
                                  child: Listener(
                                    onPointerDown: (event) {
                                      if (event.buttons !=
                                              kPrimaryMouseButton &&
                                          !selectedFilesIds.value.contains(
                                            id,
                                          )) {
                                        selectedFilesIds.value = {id};
                                      }
                                    },
                                    child: Builder(
                                      builder: (context) {
                                        // row outside the selection is dragged alone
                                        final dragged =
                                            selectedFilesIds.value.contains(id)
                                            ? selectedFilesIds.value
                                            : {id};
                                        final selected = <String, _FileData>{};
                                        for (final id in dragged) {
                                          final file = getFileFromId(id);
                                          // .. is never dragged
                                          if (file != null &&
                                              !_ignoredSelectableFilenames
                                                  .contains(file.filename)) {
                                            final fullPath = [
                                              ...?currentDirectory.value,
                                              file.filename,
                                            ].join('/');

                                            selected[id] = _FileData(
                                              path: fullPath,
                                              isDirectory:
                                                  file.attr.isDirectory,
                                            );
                                          }
                                        }

                                        return Draggable<_SftpDragData>(
                                          data: _SftpDragData(
                                            sessionId: session.id,
                                            files: selected,
                                          ),
                                          maxSimultaneousDrags:
                                              isDesktop &&
                                                  !_ignoredSelectableFilenames
                                                      .contains(file.filename)
                                              ? 1
                                              : 0,
                                          onDragStarted: () {
                                            final isPartOfSelection =
                                                selectedFilesIds.value.contains(
                                                  id,
                                                );
                                            if (!isPartOfSelection) {
                                              selectedFilesIds.value = {id};
                                            }
                                          },
                                          feedback: buildDragFeedback(dragged),
                                          child: buildCell(col),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                          ],
                        );
                      },
                      rowWrapper: (context, child, index) {
                        final file = getFileByIndex(index)!;
                        final id = getFileIdFromSftpName(file);
                        // placeholder of a file still being copied
                        if (fileTransfers.isIncoming(id)) return child;

                        return CustomContextMenu(
                          actions: [
                            // desktop only
                            if (file.attr.isFile && isDesktop)
                              .new(
                                label: 'sftp.file_open'.tr(),
                                icon: LucideIcons.filePen,
                                onPress: () => openFile(file, id),
                              ),
                            if (file.attr.isDirectory)
                              .new(
                                label: 'sftp.directory_open'.tr(),
                                icon: LucideIcons.folderOpen,
                                onPress: () => openFolder(file),
                              ),
                            if (!_ignoredSelectableFilenames.contains(
                              file.filename,
                            )) ...[
                              .new(
                                label: 'sftp.file_rename'.tr(),
                                icon: LucideIcons.pencilLine,
                                onPress: () => renameItemId.value = id,
                              ),
                              // no folder picker on iOS
                              if (session.type != .localFiles &&
                                  !Platform.isIOS)
                                .new(
                                  label: 'sftp.file_download'.tr(),
                                  icon: LucideIcons.download,
                                  onPress: () async {
                                    final location = await getDirectoryPath();
                                    if (location == null) return;
                                    await download(file, id, location);
                                  },
                                ),
                              .new(
                                label: 'sftp.file_delete'.tr(),
                                icon: LucideIcons.trash,
                                variant: .destructive,
                                onPress: () => deleteItem(file, id),
                              ),
                            ],
                          ],
                          builder: (_) => child,
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
