/// log_app — Flutter logging toolkit.
///
/// Một thư viện log gọn, nhúng 1 dòng vào bất kỳ app Flutter nào:
/// lưu log bền vững (Hive), che dữ liệu nhạy cảm, màn hình xem log,
/// share log mã hóa AES, và overlay debug nổi trên màn hình.
///
/// Chỉ cần import duy nhất file này:
/// ```dart
/// import 'package:log_app/log_app.dart';
/// ```
library;

// ── Cấu hình & model ──────────────────────────────────────────────────────────
export 'src/log_config.dart';
export 'src/log_entry.dart';
export 'src/log_storage.dart';

// ── API ghi log chính ─────────────────────────────────────────────────────────
export 'src/logger_manager.dart' show LoggerManager, LogTriggerWidget;

// ── Overlay debug nổi ─────────────────────────────────────────────────────────
export 'src/debug_logger.dart' show DebugLogger, dlog;
export 'src/debug_log_overlay.dart' show DebugLogOverlayHost, DebugLogOverlayView;

// ── Màn hình xem log ──────────────────────────────────────────────────────────
export 'src/log_viewer_screen.dart' show LogViewerScreen;
