import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:flterm/flterm.dart';
import 'package:flutter/foundation.dart';

/// Max bytes per terminal write
const _drainSlice = 8 * 1024;

/// Pauses the producer above [_highWater] bytes and resumes it below [_lowWater].
/// Report bytes with [outputProduced] and [outputConsumed].
mixin OutputFlowControl {
  static const _highWater = 512 * 1024;
  static const _lowWater = 128 * 1024;

  int _inFlight = 0;
  bool _outputPaused = false;

  bool get isOutputPaused => _outputPaused;

  void pauseOutput();
  void resumeOutput();

  /// [bytes] that  were read from the producer
  void outputProduced(int bytes) {
    _inFlight += bytes;
    if (!_outputPaused && _inFlight > _highWater) {
      _outputPaused = true;
      pauseOutput();
    }
  }

  /// [bytes] that were written to the terminal
  void outputConsumed(int bytes) {
    _inFlight -= bytes;
    if (_outputPaused && _inFlight < _lowWater) {
      _outputPaused = false;
      resumeOutput();
    }
  }
}

/// A process the terminal talks to, e.g. a remote SSH shell or a local PTY
abstract interface class TerminalBackend {
  void write(Uint8List input);
  void resize(int cols, int rows);
  void dispose();
}

/// Writes queued output to the [controller] in time-budgeted slices, yielding to the event loop
/// in between, so a flood slows the terminal down instead of freezing the UI
mixin TerminalOutputQueue {
  TerminalController get controller;
  bool get isDisposed;

  /// Called whenever output is queued, e.g. to mark the session as unread.
  VoidCallback? get onOutput;

  final _queue = Queue<Uint8List>();
  int _head = 0; // read offset into _queue.first
  bool _drainScheduled = false;

  /// Called with the number of bytes written to the terminal in one drain
  void onConsumed(int bytes) {}

  /// Queues [data] to be written to the terminal
  void queueOutput(Uint8List data) {
    onOutput?.call();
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
    Timer.run(() {
      _drainScheduled = false;
      _drain();
    });
  }

  /// Drains queued output to the terminal, with a time budget of 4ms per slice.
  /// If the queue is still not empty, schedules another slice.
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
