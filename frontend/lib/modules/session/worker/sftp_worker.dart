import 'dart:async';
import 'dart:isolate';

import 'package:cliq/modules/session/worker/file_copy.dart';
import 'package:cliq/modules/session/worker/file_system_backend.dart';
import 'package:cliq/modules/session/worker/worker_core.dart';
import 'package:dartssh2/dartssh2.dart';

/// A base class for SFTP operations that can be executed in a worker isolate.
abstract class const SftpOp(final String path) {
  Future<Object?> run(SftpClient sftp);
}

/// See [SftpClient.listdir]
class const ListDirOp(super.path) extends SftpOp {
  @override
  Future<Object?> run(SftpClient s) => s.listdir(path);
}

/// See [SftpClient.stat]
class const StatOp(super.path) extends SftpOp {
  @override
  Future<Object?> run(SftpClient s) => s.stat(path);
}

/// See [SftpClient.absolute]
class const AbsoluteOp(super.path) extends SftpOp {
  @override
  Future<Object?> run(SftpClient s) => s.absolute(path);
}

/// See [SftpClient.mkdir]
class const MkdirOp(super.path) extends SftpOp {
  @override
  Future<Object?> run(SftpClient s) => s.mkdir(path);
}

/// Creates an empty file, fails if it exists
class const CreateFileOp(super.path) extends SftpOp {
  @override
  Future<Object?> run(SftpClient s) async {
    final file = await s.open(
      path,
      mode:
          SftpFileOpenMode.create |
          SftpFileOpenMode.write |
          SftpFileOpenMode.exclusive,
    );
    await file.close();
    return null;
  }
}

/// See [SftpClient.rename]
class const RenameOp(super.path, final String to) extends SftpOp {
  @override
  Future<Object?> run(SftpClient s) => s.rename(path, to);
}

/// See [SftpClient.remove]
class const RemoveOp(super.path) extends SftpOp {
  @override
  Future<Object?> run(SftpClient s) => s.remove(path);
}

/// See [SftpClient.rmdir]
class const RmdirOp(super.path) extends SftpOp {
  @override
  Future<Object?> run(SftpClient s) => s.rmdir(path);
}

/// Runs in one go inside the worker instead of one round trip per entry.
class const RemoveRecursiveOp(super.path) extends SftpOp {
  @override
  Future<Object?> run(SftpClient s) async {
    await _remove(s, path);
    return null;
  }

  Future<void> _remove(SftpClient s, String path) async {
    if ((await s.stat(path, followLink: false)).isDirectory) {
      for (final e in await s.listdir(path)) {
        if (e.filename == '.' || e.filename == '..') continue;
        await _remove(s, '$path/${e.filename}');
      }
      await s.rmdir(path);
    } else {
      await s.remove(path);
    }
  }
}

/// What a [TransferOp] is given to report its progress and to notice a cancel
class const TransferContext({
  required final CopyProgress onProgress,
  required final bool Function() isCancelled,
  required final Future<void> cancelled,
  required final void Function(SendPort port) onPort,
});

/// A copy that reports its progress and can be cancelled
abstract class const TransferOp() {
  Future<void> run(SftpClient sftp, TransferContext context);
}

/// Copies [path] on the server to [localPath] on this machine
class const DownloadOp(final String path, final String localPath)
    extends TransferOp {
  @override
  Future<void> run(SftpClient sftp, TransferContext c) => copyFiles(
    SftpFiles(sftp),
    path,
    const LocalFiles(),
    localPath,
    onProgress: c.onProgress,
    isCancelled: c.isCancelled,
  );
}

/// Copies [localPath] on this machine to [path] on the server
class const UploadOp(final String localPath, final String path)
    extends TransferOp {
  @override
  Future<void> run(SftpClient sftp, TransferContext c) => copyFiles(
    const LocalFiles(),
    localPath,
    SftpFiles(sftp),
    path,
    onProgress: c.onProgress,
    isCancelled: c.isCancelled,
  );
}

/// Sends [path] on the server to the [ReceiveOp] of another worker
class const SendOp(final String path, final SendPort receiver)
    extends TransferOp {
  @override
  Future<void> run(SftpClient sftp, TransferContext c) async {
    final target = PortFiles(receiver);
    unawaited(c.cancelled.then((_) => target.stop()));
    try {
      await copyFiles(
        SftpFiles(sftp),
        path,
        target,
        '',
        onProgress: c.onProgress,
        isCancelled: c.isCancelled,
      );
      target.close();
    } catch (_) {
      target.close(failed: true);
      rethrow;
    }
  }
}

/// Writes what a [SendOp] sends to [path] on the server
class const ReceiveOp(final String path) extends TransferOp {
  @override
  Future<void> run(SftpClient sftp, TransferContext c) {
    final port = ReceivePort();
    c.onPort(port.sendPort);
    unawaited(c.cancelled.then((_) => port.close()));
    return receiveFiles(SftpFiles(sftp), path, port);
  }
}

class const SftpRequestCommand(final int id, final SftpOp operation)
    extends WorkerCommand;

class const SftpTransferCommand(final int id, final TransferOp operation)
    extends WorkerCommand;

class const SftpCancelCommand(final int id) extends WorkerCommand;

/// Either [result] or [error] is set. [statusCode] is set for status errors
class const SftpResponseEvent(
  final int id, {
  final Object? result,
  final String? error,
  final int? statusCode,
}) extends WorkerEvent;

class const SftpProgressEvent(final int id, final int done, final int total)
    extends WorkerEvent;

/// The port a [ReceiveOp] receives on
class const SftpPortEvent(final int id, final SendPort port)
    extends WorkerEvent;

Future<void> sftpWorkerMain(WorkerInit init) => SftpWorker(init).run();

class SftpWorker(super.init) extends WorkerBase<WorkerInit> {
  static const _progressInterval = Duration(milliseconds: 100);

  SftpClient? _sftp;
  final _cancels = <int, Completer<void>>{};

  @override
  Future<void> onConnected(SSHClient client) async =>
      _sftp = await client.sftp();

  @override
  void onCommand(WorkerCommand command) {
    switch (command) {
      case final SftpRequestCommand r:
        _respond(r.id, () => r.operation.run(_sftp!));
      case final SftpTransferCommand t:
        _respond(t.id, () => _transfer(t));
      case final SftpCancelCommand c:
        if (_cancels[c.id] case final cancel? when !cancel.isCompleted) {
          cancel.complete();
        }
    }
  }

  Future<void> _transfer(SftpTransferCommand t) async {
    final watch = Stopwatch()..start();
    final cancel = _cancels[t.id] = Completer();
    try {
      await t.operation.run(
        _sftp!,
        TransferContext(
          onProgress: (done, total) {
            if (done < total && watch.elapsed < _progressInterval) return;
            watch.reset();
            emit(SftpProgressEvent(t.id, done, total));
          },
          isCancelled: () => cancel.isCompleted,
          cancelled: cancel.future,
          onPort: (port) => emit(SftpPortEvent(t.id, port)),
        ),
      );
    } finally {
      _cancels.remove(t.id);
    }
  }

  Future<void> _respond(int id, Future<Object?> Function() run) async {
    try {
      emit(SftpResponseEvent(id, result: await run()));
    } on SftpStatusError catch (e) {
      emit(SftpResponseEvent(id, error: e.message, statusCode: e.code));
    } catch (e) {
      emit(SftpResponseEvent(id, error: '$e'));
    }
  }
}

/// Mirrors the parts of [SftpClient] the UI uses, so the page code barely changes.
class SftpWorkerHandle extends WorkerHandle implements FileSystemBackend {
  final Map<int, Completer<Object?>> _pending = {};
  final Map<int, StreamController<(int, int)>> _transfers = {};
  final Map<int, void Function(SendPort)> _ports = {};
  int _nextId = 0;

  @override
  Future<Isolate> spawn(SendPort events, SshConnectParams params) {
    return Isolate.spawn(
      sftpWorkerMain,
      WorkerInit(events, params),
      onExit: events,
    );
  }

  @override
  void onEvent(WorkerEvent event) {
    switch (event) {
      case final SftpProgressEvent p:
        _transfers[p.id]?.add((p.done, p.total));
      case final SftpPortEvent p:
        _ports.remove(p.id)?.call(p.port);
      case final SftpResponseEvent r:
        final c = _pending.remove(r.id);
        if (c == null) return;
        if (r.error == null) {
          c.complete(r.result);
        } else if (r.statusCode != null) {
          c.completeError(SftpStatusError(r.statusCode!, r.error!));
        } else {
          c.completeError(Exception(r.error));
        }
    }
  }

  Future<T> _request<T>(SftpOp op) {
    if (isDisposed) return Future.error(StateError('SFTP session closed'));
    final completer = Completer<Object?>();

    final id = _nextId++;
    _pending[id] = completer;
    send(SftpRequestCommand(id, op));
    return completer.future.then((v) => v as T);
  }

  @override
  Future<List<SftpName>> listdir(String path) async =>
      .from(await _request<List<dynamic>>(ListDirOp(path)));
  @override
  Future<SftpFileAttrs> stat(String path) => _request(StatOp(path));
  @override
  Future<String> absolute(String path) => _request(AbsoluteOp(path));
  @override
  Future<void> mkdir(String path) => _request<void>(MkdirOp(path));
  @override
  Future<void> createFile(String path) => _request<void>(CreateFileOp(path));
  @override
  Future<void> rename(String from, String to) =>
      _request<void>(RenameOp(from, to));
  @override
  Future<void> remove(String path) => _request<void>(RemoveOp(path));
  @override
  Future<void> rmdir(String path) => _request<void>(RmdirOp(path));
  @override
  Future<void> removeRecursive(String path) =>
      _request<void>(RemoveRecursiveOp(path));

  /// Copies the file or folder at [path] to [localPath] on this machine.
  /// Emits the bytes copied so far and in total, cancelling the subscription cancels the copy
  Stream<(int, int)> download(String path, String localPath) =>
      _transfer(DownloadOp(path, localPath));

  /// Copies the file or folder at [localPath] on this machine to [path], like [download]
  Stream<(int, int)> upload(String localPath, String path) =>
      _transfer(UploadOp(localPath, path));

  /// Copies the file or folder at [path] to [targetPath] on the server of [target], like [download].
  /// The data goes straight from this worker to the other one, not through this isolate or the disk
  Stream<(int, int)> copyTo(
    String path,
    SftpWorkerHandle target,
    String targetPath,
  ) async* {
    final port = Completer<SendPort>();
    final receiving = target
        ._transfer(ReceiveOp(targetPath), onPort: port.complete)
        .listen(null);
    final received = receiving.asFuture<void>()..ignore();
    try {
      final receiver = await Future.any([
        port.future,
        received.then<SendPort>((_) => throw StateError('SFTP session closed')),
      ]);
      late final StreamSubscription<(int, int)> sending;
      final progress = StreamController<(int, int)>(
        onCancel: () => sending.cancel(),
      );
      sending = _transfer(SendOp(path, receiver)).listen(
        (p) => progress.isClosed ? null : progress.add(p),
        onError: (Object e) => progress.isClosed ? null : progress.addError(e),
        onDone: progress.close,
      );
      // otherwise the send waits forever if the target closes
      unawaited(
        received.catchError((Object e) {
          if (progress.isClosed) return;
          progress.addError(e);
          unawaited(progress.close());
        }),
      );
      yield* progress.stream;
      await received;
    } finally {
      await receiving.cancel();
    }
  }

  Stream<(int, int)> _transfer(
    TransferOp op, {
    void Function(SendPort port)? onPort,
  }) {
    if (isDisposed) return Stream.error(StateError('SFTP session closed'));
    final id = _nextId++;
    final completer = Completer<Object?>();
    final controller = StreamController<(int, int)>(
      // waits for the worker, so it can remove what it didn't finish
      onCancel: () {
        if (completer.isCompleted) return null;
        send(SftpCancelCommand(id));
        // kill worker if it doesnt answer
        return completer.future
            .timeout(
              const Duration(seconds: 5),
              onTimeout: () {
                dispose();
                return null;
              },
            )
            .then<void>((_) {}, onError: (_) {});
      },
    );
    _pending[id] = completer;
    _transfers[id] = controller;
    if (onPort != null) _ports[id] = onPort;
    send(SftpTransferCommand(id, op));
    completer.future
        .then<void>((_) {}, onError: controller.addError)
        .whenComplete(() {
          _transfers.remove(id);
          _ports.remove(id);
          return controller.close();
        });
    return controller.stream;
  }

  @override
  void onDispose() {
    for (final c in _pending.values) {
      c.completeError(StateError('SFTP session closed'));
    }
    _pending.clear();
  }
}
