import 'dart:collection';
import 'dart:math';
import 'dart:typed_data';

import 'package:flterm/flterm.dart';
import 'package:flutter/scheduler.dart';

/// Max bytes per terminal write
const _drainSlice = 8 * 1024;

/// A process the terminal talks to, e.g. a remote SSH shell or a local PTY
abstract interface class TerminalBackend {
  void write(List<int> input);
  void resize(int cols, int rows);
  void dispose();
}

/// Writes queued output to the [controller] once per frame, with a time budget,
/// so a flood slows the terminal down instead of freezing the UI
mixin TerminalOutputQueue {
  TerminalController get controller;
  bool get isDisposed;

  final _queue = Queue<Uint8List>();
  int _head = 0; // read offset into _queue.first
  bool _drainScheduled = false;

  /// Called with the number of bytes written to the terminal in one drain
  void onConsumed(int bytes) {}

  /// Queues [data] to be written to the terminal
  void queueOutput(Uint8List data) {
    _queue.add(data);
    _scheduleDrain();
  }

  /// Writes all queued output at once
  void flushOutput() {
    var offset = _head;
    for (final chunk in _queue) {
      controller.write(.sublistView(chunk, offset));
      offset = 0;
    }
    _queue.clear();
    _head = 0;
  }

  void _scheduleDrain() {
    if (_drainScheduled || isDisposed) return;
    _drainScheduled = true;
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      _drainScheduled = false;
      _drain();
    });
  }

  /// Drains queued output to the terminal, with a time budget of 4ms per frame.
  /// If the queue is still not empty, schedules another drain for the next frame.
  void _drain() {
    if (isDisposed) return;
    final sw = Stopwatch()..start();
    var consumed = 0;

    while (_queue.isNotEmpty && sw.elapsedMicroseconds < 4000) {
      final chunk = _queue.first;
      final end = min(_head + _drainSlice, chunk.length);
      controller.write(.sublistView(chunk, _head, end));
      consumed += end - _head;
      if (end == chunk.length) {
        _queue.removeFirst();
        _head = 0;
      } else {
        _head = end;
      }
    }

    if (consumed > 0) onConsumed(consumed);
    if (_queue.isNotEmpty) _scheduleDrain();
  }
}
