import 'package:hive_flutter/hive_flutter.dart';
import 'log_config.dart';
import 'log_entry.dart';

/// Lớp lưu trữ log bền vững trên Hive. Singleton qua [LogStorage.instance].
class LogStorage {
  static final LogStorage instance = LogStorage._();
  LogStorage._();

  static const _boxName = 'app_logger_logs';
  static Future<Box>? _openFuture;

  /// Giới hạn số entry giữ trong Hive — app ngoài có thể ghi đè lúc chạy
  /// (vd `LoggerManager.instance.init(maxLogs: 2000)`). Mặc định [LogConfig.maxLogs].
  static int maxLogs = LogConfig.maxLogs;

  /// Số ngày giữ log — app ngoài có thể ghi đè. Mặc định [LogConfig.retentionDays].
  static int retentionDays = LogConfig.retentionDays;

  /// Chu kỳ (phút) dọn log quá hạn khi app đang chạy — app ngoài có thể ghi đè.
  /// `0` = tắt dọn định kỳ. Mặc định [LogConfig.cleanupIntervalMinutes].
  static int cleanupIntervalMinutes = LogConfig.cleanupIntervalMinutes;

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
    // Ép quota realtime: giữ đúng maxLogs entry mới nhất, xóa cũ nhất ngay.
    final excess = box.length - maxLogs;
    if (excess > 0) {
      await box.deleteAll(box.keys.take(excess).toList());
    }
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
        .subtract(Duration(days: retentionDays))
        .millisecondsSinceEpoch;

    final oldKeys = <dynamic>[];
    for (final key in box.keys) {
      final v = box.get(key);
      if (v is Map && ((v['timestamp'] as int?) ?? 0) < cutoff) {
        oldKeys.add(key);
      }
    }
    if (oldKeys.isNotEmpty) await box.deleteAll(oldKeys);

    final excess = box.length - maxLogs;
    if (excess > 0) {
      await box.deleteAll(box.keys.take(excess).toList());
    }
  }
}
