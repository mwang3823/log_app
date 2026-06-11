import 'dart:async';
import 'package:flutter/foundation.dart';

/// Logger in-memory cho overlay debug nổi ([DebugLogOverlayView]).
///
/// Gọi `DebugLogger.instance.log('...')` hoặc shorthand [dlog] ở bất kỳ đâu;
/// overlay và mọi listener của [stream] nhận log realtime.
class DebugLogger {
  DebugLogger._internal();
  static final DebugLogger _instance = DebugLogger._internal();
  static DebugLogger get instance => _instance;

  /// Số dòng tối đa giữ trong RAM (dòng cũ nhất bị bỏ trước).
  int maxEntries = 300;

  /// In mỗi entry ra console bằng [debugPrint].
  bool mirrorToConsole = true;

  final List<String> _logs = [];
  final StreamController<List<String>> _controller =
      StreamController<List<String>>.broadcast();

  Stream<List<String>> get stream => _controller.stream;
  List<String> get logs => List.unmodifiable(_logs);

  void log(String message) {
    final t = DateTime.now();
    final ts = '${_pad2(t.hour)}:${_pad2(t.minute)}:${_pad2(t.second)}';
    final entry = '[$ts] $message';
    _logs.add(entry);
    while (_logs.length > maxEntries) {
      _logs.removeAt(0);
    }
    if (!_controller.isClosed) _controller.add(List.unmodifiable(_logs));
    if (mirrorToConsole) debugPrint(entry);
  }

  void clear() {
    _logs.clear();
    if (!_controller.isClosed) _controller.add(const []);
  }

  static String _pad2(int v) => v.toString().padLeft(2, '0');
}

/// Shorthand cho `DebugLogger.instance.log(message)`.
void dlog(String message) => DebugLogger.instance.log(message);
