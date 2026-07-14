import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'debug_logger.dart';
import 'log_config.dart';
import 'log_entry.dart';
import 'log_storage.dart';
import 'log_viewer_screen.dart';

/// Điểm vào chính của thư viện. Singleton qua [LoggerManager.instance].
///
/// ```dart
/// await LoggerManager.instance.init();              // 1 lần lúc khởi động
/// LoggerManager.instance.info('Login ok', category: 'Auth');
/// ```
class LoggerManager {
  static final LoggerManager instance = LoggerManager._();
  LoggerManager._();

  static const bool isEnabled = LogConfig.enabled;

  /// Che dữ liệu nhạy cảm trong log API (mặc định bật). Có thể đổi lúc chạy.
  bool maskSensitive = true;

  /// Timer dọn log quá hạn định kỳ khi app đang chạy.
  Timer? _cleanupTimer;

  // ── AES-256-CBC  key = WAO_IS_DA_BEST padded ────────────────────────────────
  static const _rawKey = 'WAO123';
  static final _aesKey = enc.Key.fromUtf8(_rawKey.padRight(32, '0'));
  static final _aesIV = enc.IV.fromUtf8(_rawKey.padRight(16, '0'));
  static final _cipher = enc.Encrypter(enc.AES(_aesKey, mode: enc.AESMode.cbc));

  static const _sensitiveKeys = {
    'password', 'passwd', 'pwd', 'secret',
    'token', 'access_token', 'accesstoken',
    'refresh_token', 'refreshtoken',
    'authorization', 'auth',
    'otp', 'pin', 'cvv',
    'cccd', 'cmnd',
    'account_number', 'accountnumber',
    'card_number', 'cardnumber',
    'bank_account',
  };

  /// Khởi tạo: dọn log cũ + bắt mọi lỗi chưa xử lý (FlutterError + Platform).
  /// Gọi 1 lần trong `main()` trước `runApp`.
  Future<void> init({
    bool maskSensitive = true,
    int? maxLogs,
    int? retentionDays,
    int? cleanupIntervalMinutes,
  }) async {
    this.maskSensitive = maskSensitive;
    if (maxLogs != null) LogStorage.maxLogs = maxLogs;
    if (retentionDays != null) LogStorage.retentionDays = retentionDays;
    if (cleanupIntervalMinutes != null) {
      LogStorage.cleanupIntervalMinutes = cleanupIntervalMinutes;
    }
    if (!isEnabled) return;
    // Dọn ngay lúc mở app (quá hạn + vượt quota), rồi bắt đầu ghi log mới.
    unawaited(LogStorage.instance.cleanup());
    // Dọn quá hạn định kỳ khi app đang chạy (retention). Quota đã ép realtime ở insert().
    _cleanupTimer?.cancel();
    if (LogStorage.cleanupIntervalMinutes > 0) {
      _cleanupTimer = Timer.periodic(
        Duration(minutes: LogStorage.cleanupIntervalMinutes),
        (_) => LogStorage.instance.cleanup(),
      );
    }
    FlutterError.onError = (details) {
      exception(details.exception, details.stack ?? StackTrace.empty,
          category: 'FlutterError');
      FlutterError.presentError(details);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      exception(error, stack, category: 'PlatformError');
      return false;
    };
  }

  // ── Ghi log ───────────────────────────────────────────────────────────────────

  /// API cấp thấp — thường dùng các shortcut [info]/[warning]/[error] bên dưới.
  Future<void> log(
    LogLevel level,
    String message, {
    String? data,
    String? stackTrace,
    String category = '',
  }) async {
    if (!isEnabled) return;
    final prefix = category.isEmpty ? '' : '$category — ';
    dlog('[${level.name.toUpperCase()}] $prefix$message'
        '${data != null ? ' | $data' : ''}');
    try {
      await LogStorage.instance.insert(LogEntry(
        timestamp: DateTime.now(),
        level: level,
        category: category,
        message: message,
        data: data,
        stackTrace: stackTrace,
      ));
    } catch (_) {}
  }

  Future<void> info(String message, {String? data, String category = ''}) =>
      log(LogLevel.info, message, data: data, category: category);

  Future<void> warning(String message, {String? data, String category = ''}) =>
      log(LogLevel.warning, message, data: data, category: category);

  Future<void> error(String message, {String? data, String category = ''}) =>
      log(LogLevel.error, message, data: data, category: category);

  Future<void> exception(Object err, StackTrace stack, {String category = ''}) =>
      log(LogLevel.exception, err.toString(),
          stackTrace: stack.toString(), category: category);

  /// Log một API request — `data` lưu dưới dạng lệnh `curl` (đã che dữ liệu nhạy cảm).
  Future<void> apiRequest({
    required String method,
    required String url,
    Map<String, dynamic>? headers,
    Map<String, dynamic>? body,
  }) =>
      log(
        LogLevel.api,
        '$method $url',
        data: _buildCurl(method: method, url: url, headers: headers, body: body),
        category: 'API_REQUEST',
      );

  /// Log một API response — `data` lưu dưới dạng JSON (đã che dữ liệu nhạy cảm).
  Future<void> apiResponse({
    required String url,
    required int statusCode,
    Map<String, dynamic>? body,
    Duration? duration,
  }) =>
      log(
        LogLevel.api,
        '$statusCode $url',
        data: jsonEncode({
          'statusCode': statusCode,
          if (body != null) 'body': _maskMap(body),
          if (duration != null) 'durationMs': duration.inMilliseconds,
        }),
        category: 'API_RESPONSE',
      );

  /// Xóa toàn bộ log đã lưu.
  Future<void> clearAll() async {
    if (!isEnabled) return;
    await LogStorage.instance.deleteAll();
  }

  // ── Mở màn hình xem log ───────────────────────────────────────────────────────

  /// Mở [LogViewerScreen] — chỉ khi [LogConfig.enableLogView] = true.
  /// Dùng cho lối vào ẩn trên production (vd qua [LogTriggerWidget]).
  void openViewer(BuildContext context) {
    if (!LogConfig.enableLogView) return;
    _push(context);
  }

  /// Mở [LogViewerScreen] không kiểm tra cờ — dùng khi app đã tự kiểm soát
  /// quyền truy cập (màn hình developer, sau xác thực role ADMIN/QA...).
  void pushViewer(BuildContext context) => _push(context);

  void _push(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      settings: const RouteSettings(name: 'LogViewerScreen'),
      builder: (_) => LogViewerScreen(onShare: shareLog, onClear: clearAll),
    ));
  }

  static const _beginMarker = '=== BEGIN ENCRYPTED CONTENT ===\n';
  static const _endMarker = '\n=== END ENCRYPTED CONTENT ===';

  /// Xuất log thành ciphertext AES-256-CBC (base64) — không kèm
  /// header/metadata để tránh lộ thuật toán & key. `null` nếu chưa có log.
  ///
  /// Chỉ lấy tối đa [maxEntries] entry mới nhất. `null` → dùng [LogStorage.maxLogs].
  Future<String?> buildEncryptedExport({int? maxEntries}) async {
    if (!isEnabled) return null;
    final logs = await LogStorage.instance.queryAll(); // mới nhất ở đầu
    if (logs.isEmpty) return null;

    final cap = maxEntries ?? LogStorage.maxLogs;
    final limited = logs.length > cap ? logs.take(cap).toList() : logs;
    final plaintext = limited.map((e) => e.toText()).join('\n');
    return _cipher.encrypt(plaintext, iv: _aesIV).base64;
  }

  /// Giải mã chuỗi do [buildEncryptedExport] tạo ra → plaintext gốc.
  /// Vẫn chấp nhận file cũ có khối `BEGIN/END ENCRYPTED CONTENT`.
  String decryptExport(String export) {
    final s = export.indexOf(_beginMarker);
    final e = export.indexOf(_endMarker);
    final cipher = (s >= 0 && e > s)
        ? export.substring(s + _beginMarker.length, e)
        : export.trim();
    return _cipher.decrypt64(cipher, iv: _aesIV);
  }

  /// Xuất log ra file `.txt` mã hóa AES-256-CBC rồi mở share sheet.
  /// Chỉ share tối đa [maxEntries] entry mới nhất (`null` → [LogStorage.maxLogs]).
  Future<void> shareLog({int? maxEntries}) async {
    final content = await buildEncryptedExport(maxEntries: maxEntries);
    if (content == null) return;

    final now = DateTime.now();
    final stamp = '${now.year.toString().padLeft(4, '0')}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}'
        '${now.second.toString().padLeft(2, '0')}';

    final dir = await getTemporaryDirectory();
    // Dọn file log tạm của các lần share trước để không phình dung lượng máy.
    await _cleanupTempExports(dir);
    final file = File('${dir.path}/app_logs_$stamp.txt');
    await file.writeAsString(content, flush: true);
    await Share.shareXFiles([XFile(file.path)], subject: 'App Logs — $stamp');
  }

  /// Xóa mọi file `app_logs_*.txt` tồn dư trong thư mục tạm.
  Future<void> _cleanupTempExports(Directory dir) async {
    try {
      await for (final f in dir.list()) {
        final name = f.path.split(Platform.pathSeparator).last;
        if (f is File && name.startsWith('app_logs_') && name.endsWith('.txt')) {
          await f.delete();
        }
      }
    } catch (_) {}
  }

  /// Ghi một dòng đánh dấu người dùng vừa chụp màn hình — sẽ xuất hiện trong
  /// file share. Không đính kèm ảnh.
  Future<void> markScreenshot() =>
      log(LogLevel.info, '📸 Người dùng đã chụp màn hình',
          category: 'Screenshot');

  /// Mở bottom sheet gợi ý chia sẻ log (đã mã hóa) — tiện gắn vào sự kiện
  /// chụp màn hình. Bấm "Chia sẻ log" sẽ gọi [shareLog]. Trả về `true` nếu
  /// người dùng chọn chia sẻ.
  Future<bool> showShareSheet(
    BuildContext context, {
    String title = 'Bạn vừa chụp màn hình',
    String message = 'Chia sẻ log kèm ảnh để hỗ trợ xử lý sự cố?',
    int? maxEntries,
  }) async {
    if (!isEnabled) return false;
    final shared = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: const Color(0xFF161B22),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 32,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  const Icon(Icons.screenshot_monitor,
                      color: Color(0xFF58A6FF), size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(title,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(message,
                  style: const TextStyle(color: Colors.white54, fontSize: 13)),
              const SizedBox(height: 18),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF58A6FF)),
                icon: const Icon(Icons.ios_share, size: 18),
                label: const Text('Chia sẻ log'),
                onPressed: () => Navigator.pop(ctx, true),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Bỏ qua',
                    style: TextStyle(color: Colors.white38)),
              ),
            ],
          ),
        ),
      ),
    );
    if (shared == true) {
      await shareLog(maxEntries: maxEntries);
      return true;
    }
    return false;
  }

  // ── Helpers ─────────────────────────────────────────────────────────────────

  String _buildCurl({
    required String method,
    required String url,
    Map<String, dynamic>? headers,
    Map<String, dynamic>? body,
  }) {
    final buf = StringBuffer("curl -X $method \\\n  '$url'");
    if (headers != null) {
      _maskMap(headers).forEach((k, v) => buf.write(" \\\n  -H '$k: $v'"));
    }
    if (body != null) {
      buf.write(" \\\n  -d '${jsonEncode(_maskMap(body))}'");
    }
    return buf.toString();
  }

  Map<String, dynamic> _maskMap(Map<String, dynamic> data) {
    if (!maskSensitive) return data;
    return data.map((k, v) {
      if (_sensitiveKeys.contains(k.toLowerCase())) return MapEntry(k, '***');
      if (v is Map<String, dynamic>) return MapEntry(k, _maskMap(v));
      return MapEntry(k, v);
    });
  }
}

/// Bọc một widget bất kỳ — tap 7× trong 3 giây để gọi [LoggerManager.openViewer].
///
/// `openViewer` tự kiểm tra [LogConfig.enableLogView] nên an toàn để giữ lại
/// trên production như một lối vào ẩn.
class LogTriggerWidget extends StatefulWidget {
  final Widget child;
  const LogTriggerWidget({required this.child, super.key});

  @override
  State<LogTriggerWidget> createState() => _LogTriggerWidgetState();
}

class _LogTriggerWidgetState extends State<LogTriggerWidget> {
  int _taps = 0;
  DateTime? _first;

  void _onTap() {
    final now = DateTime.now();
    if (_first == null || now.difference(_first!) > const Duration(seconds: 3)) {
      _first = now;
      _taps = 1;
    } else if (++_taps >= 7) {
      _taps = 0;
      _first = null;
      LoggerManager.instance.openViewer(context);
    }
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: _onTap,
        behavior: HitTestBehavior.opaque,
        child: widget.child,
      );
}
