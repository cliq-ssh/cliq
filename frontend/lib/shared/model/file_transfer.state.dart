import 'dart:io';

import 'package:cliq/modules/session/page/sftp_session.page.dart';

enum SftpTransferType { localToRemote, remoteToLocal, remoteToRemote }

class FileTransferItem {
  final QueuedFileData file;
  final int startTime;
  FileProgressData progressData;

  /// Cancels the running transfer
  Future<void> Function()? cancel;
  File? tempFile;
  int? endTime;
  String? error;

  new({required this.file, required this.progressData})
    : startTime = DateTime.now().millisecondsSinceEpoch;

  bool get isInProgress => endTime == null && error == null;
}

class FileTransferState {
  final Map<String, FileTransferItem> pending;

  new initial() : pending = const {};

  new({required this.pending});

  bool isPending(String id) => pending[id]?.isInProgress == true;

  /// Whether a running transfer writes to the file with [fileId]
  bool isIncoming(String fileId) => pending.values.any(
    (item) => item.isInProgress && item.file.destinationId == fileId,
  );

  bool get isAnyPending => pending.values.any((item) => item.isInProgress);

  bool get isEmpty => pending.isEmpty;
  bool get isNotEmpty => pending.isNotEmpty;

  FileTransferState copyWith({Map<String, FileTransferItem>? pending}) {
    return FileTransferState(pending: pending ?? this.pending);
  }
}

class FileProgressData {
  final int currentBytes;
  final int totalBytes;
  final String? error;
  final double? bytesPerSecond;

  const new({
    required this.currentBytes,
    required this.totalBytes,
    this.error,
    this.bytesPerSecond,
  });

  int? get estimatedSecondsRemaining {
    if (bytesPerSecond == null || bytesPerSecond! <= 0) return null;
    final remainingBytes = totalBytes - currentBytes;
    return (remainingBytes / bytesPerSecond!).ceil();
  }

  const new completed({this.totalBytes = 1})
    : currentBytes = totalBytes,
      error = null,
      bytesPerSecond = null;

  const new zero()
    : currentBytes = 0,
      totalBytes = 1,
      error = null,
      bytesPerSecond = null;

  const new error(this.error)
    : currentBytes = 0,
      totalBytes = 1,
      bytesPerSecond = null;

  double get progress => totalBytes == 0 ? 0 : currentBytes / totalBytes;

  FileProgressData copyWith({
    int? currentBytes,
    int? totalBytes,
    String? error,
    double? bytesPerSecond,
  }) {
    return FileProgressData(
      currentBytes: currentBytes ?? this.currentBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      error: error ?? this.error,
      bytesPerSecond: bytesPerSecond ?? this.bytesPerSecond,
    );
  }
}
