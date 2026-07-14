/// Cấu hình toàn cục, chỉnh qua `--dart-define`.
class LogConfig {
  LogConfig._();

  /// Bật/tắt toàn bộ việc ghi log. `--dart-define=ENABLE_LOG=false` để tắt.
  static const bool enabled =
      bool.fromEnvironment('ENABLE_LOG', defaultValue: true);

  /// Cho phép `LoggerManager.openViewer` mở màn hình log (production-safe).
  /// `--dart-define=ENABLE_LOG_VIEW=true` để mở.
  static const bool enableLogView =
      bool.fromEnvironment('ENABLE_LOG_VIEW', defaultValue: false);

  /// Số log tối đa giữ trong Hive (log cũ nhất bị dọn khi vượt).
  static const int maxLogs = 1000;

  /// Số ngày giữ log trước khi dọn tự động.
  static const int retentionDays = 2;

  /// Chu kỳ (phút) dọn log quá hạn khi app đang chạy. `0` = tắt (chỉ dọn lúc init).
  static const int cleanupIntervalMinutes = 30;
}
