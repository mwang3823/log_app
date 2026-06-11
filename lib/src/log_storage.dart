import 'package:hive_flutter/hive_flutter.dart';
import 'log_config.dart';
import 'log_entry.dart';

/// Lớp lưu trữ log bền vững trên Hive. Singleton qua [LogStorage.instance].
class LogStorage {
  static final LogStorage instance = LogStorage._();
  LogStorage._();

  static const _boxName = 'app_logger_logs';
  static Future<Box>? _openFuture;

  Future<Box> get _box {
    _openFuture ??= _openBox();
    return _openFuture!;
  }

  Future<Box> _openBox() async {
    await Hive.initFlutter();
    return Hive.openBox(_boxName);
  }

  Future<void> insert(LogEntry entry) async {
    final box = await _box;
    await box.add(entry.toMap());
  }

  /// Tất cả log, mới nhất ở đầu danh sách.
  Future<List<LogEntry>> queryAll() async {
    final box = await _box;
    return box.values
        .whereType<Map>()
        .map((m) => LogEntry.fromMap(Map<String, dynamic>.from(m)))
        .toList()
        .reversed
        .toList();
  }

  Future<int> count() async {
    final box = await _box;
    return box.length;
  }

  Future<void> deleteAll() async {
    final box = await _box;
    await box.clear();
  }

  /// Dọn log quá hạn ([LogConfig.retentionDays]) và vượt quota
  /// ([LogConfig.maxLogs]). Gọi lúc khởi động.
  Future<void> cleanup() async {
    final box = await _box;
    final cutoff = DateTime.now()
        .subtract(const Duration(days: LogConfig.retentionDays))
        .millisecondsSinceEpoch;

    final oldKeys = <dynamic>[];
    for (final key in box.keys) {
      final v = box.get(key);
      if (v is Map && ((v['timestamp'] as int?) ?? 0) < cutoff) {
        oldKeys.add(key);
      }
    }
    if (oldKeys.isNotEmpty) await box.deleteAll(oldKeys);

    final excess = box.length - LogConfig.maxLogs;
    if (excess > 0) {
      await box.deleteAll(box.keys.take(excess).toList());
    }
  }
}
