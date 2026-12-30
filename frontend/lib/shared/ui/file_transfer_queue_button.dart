import 'package:cliq/shared/model/file_transfer.state.dart';
import 'package:cliq/shared/provider/file_transfer.provider.dart';
import 'package:cliq/shared/ui/cliq_tooltip.dart';
import 'package:cliq/shared/utils/text_utils.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// A floating button that shows the file transfer queue in a popover
class FileTransferQueueButton extends HookConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fileTransfer = ref.watch(fileTransferProvider);
    final rotation = useAnimationController(duration: const .new(seconds: 2));

    useEffect(() {
      if (fileTransfer.isAnyPending) {
        rotation.repeat();
      } else {
        rotation
          ..stop()
          ..reset();
      }
      return null;
    }, [fileTransfer.pending]);

    if (fileTransfer.isEmpty) return const SizedBox.shrink();

    final inProgress = fileTransfer.pending.values
        .where((item) => item.isInProgress)
        .length;

    return FPopover(
      popoverAnchor: .bottomRight,
      childAnchor: .topRight,
      popoverBuilder: (context, _) => const _QueuePopover(),
      builder: (context, controller, _) {
        return CliqTooltip(
          text: Text('sftp.queue.title'.tr()),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: context.theme.style.borderRadius.md,
              boxShadow: const [
                BoxShadow(
                  color: Color(0x26000000),
                  offset: Offset(0, 2),
                  blurRadius: 8,
                ),
              ],
            ),
            child: Stack(
              clipBehavior: .none,
              children: [
                FButton.icon(
                  variant: .secondary,
                  onPress: controller.toggle,
                  child: RotationTransition(
                    turns: rotation,
                    child: const Icon(LucideIcons.refreshCw),
                  ),
                ),
                if (inProgress > 0)
                  Positioned(
                    top: -6,
                    right: -6,
                    child: IgnorePointer(
                      child: Container(
                        constraints: const .new(minWidth: 18, minHeight: 18),
                        padding: const .symmetric(horizontal: 4),
                        alignment: .center,
                        decoration: BoxDecoration(
                          color: context.theme.colors.primary,
                          borderRadius: .circular(9),
                        ),
                        child: Text(
                          '$inProgress',
                          style: context.theme.typography.body.xs.copyWith(
                            color: context.theme.colors.primaryForeground,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _QueuePopover extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(fileTransferProvider);
    final notifier = ref.read(fileTransferProvider.notifier);
    // latest transfer on top
    final items = state.pending.entries.toList()
      ..sort((a, b) => b.value.startTime.compareTo(a.value.startTime));
    // keep opened files and failed uploads of edits
    final clearable = [
      for (final MapEntry(key: id, value: item) in items)
        if (!item.isInProgress &&
            item.tempFile == null &&
            !(item.error != null && item.file.type == .localToRemote))
          id,
    ];
    final divider = SizedBox(
      height: context.theme.style.borderWidth,
      child: ColoredBox(color: context.theme.colors.border),
    );

    return SizedBox(
      width: 320,
      child: ConstrainedBox(
        constraints: const .new(maxHeight: 420),
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          children: [
            Padding(
              padding: const .fromLTRB(12, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'sftp.queue.title'.tr(),
                      style: context.theme.typography.body.sm.copyWith(
                        fontWeight: .w600,
                      ),
                    ),
                  ),
                  if (clearable.isNotEmpty)
                    FButton(
                      variant: .ghost,
                      size: .sm,
                      onPress: () =>
                          Future.wait(clearable.map(notifier.remove)),
                      child: Text('sftp.queue.clear_finished'.tr()),
                    ),
                ],
              ),
            ),
            divider,
            Flexible(
              // no FTileGroup, its tiles paint over the popover border
              child: ListView.separated(
                shrinkWrap: true,
                padding: .zero,
                itemCount: items.length,
                separatorBuilder: (_, _) => divider,
                itemBuilder: (context, i) =>
                    _buildRow(context, notifier, items[i].key, items[i].value),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(
    BuildContext context,
    FileTransferNotifier notifier,
    String id,
    FileTransferItem item,
  ) {
    final progress = item.progressData;
    final mutedXs = context.theme.typography.body.xs.copyWith(
      color: context.theme.colors.mutedForeground,
    );

    Widget buildSubtitle() {
      if (item.isInProgress) {
        final eta = progress.estimatedSecondsRemaining;
        return Padding(
          padding: const .symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: .start,
            spacing: 8,
            children: [
              SizedBox(
                width: double.infinity,
                child: FDeterminateProgress(value: progress.progress),
              ),
              Row(
                spacing: 8,
                mainAxisAlignment: .spaceBetween,
                children: [
                  Text(
                    '${TextUtils.formatBytes(progress.currentBytes) ?? '--'} / ${TextUtils.formatBytes(progress.totalBytes) ?? '--'}',
                  ),
                  if (progress.bytesPerSecond != null)
                    Text(
                      '${eta != null ? '${TextUtils.formatDuration(eta)}, ' : ''}${TextUtils.formatBytes(progress.bytesPerSecond) ?? '--'}/s',
                    ),
                ],
              ),
            ],
          ),
        );
      }

      if (item.error != null) {
        return Text(
          item.error!,
          style: context.theme.typography.body.xs.copyWith(
            color: context.theme.colors.destructive,
          ),
        );
      }

      final seconds = DateTime.fromMillisecondsSinceEpoch(item.endTime!)
          .difference(DateTime.fromMillisecondsSinceEpoch(item.startTime))
          .inSeconds;
      return Text(
        'sftp.queue.completed_in'.tr(args: [TextUtils.formatDuration(seconds)]),
      );
    }

    return Padding(
      padding: const .fromLTRB(12, 8, 8, 8),
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: Text(
                  item.file.fileName,
                  softWrap: false,
                  overflow: .ellipsis,
                  style: context.theme.typography.body.sm,
                ),
              ),
              if (item.isInProgress)
                Text(
                  '${(progress.progress * 100).toStringAsFixed(1)}%',
                  style: mutedXs,
                ),
              FButton.icon(
                variant: item.tempFile != null ? .destructive : .ghost,
                size: .sm,
                onPress: () => item.isInProgress
                    ? notifier.cancel(id)
                    : notifier.remove(id),
                child: Icon(
                  item.tempFile != null ? LucideIcons.trash : LucideIcons.x,
                ),
              ),
            ],
          ),
          DefaultTextStyle.merge(style: mutedXs, child: buildSubtitle()),
        ],
      ),
    );
  }
}
