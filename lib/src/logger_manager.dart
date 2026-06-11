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

  // ── AES-256-CBC  key = WAO_IS_DA_BEST padded ────────────────────────────────
  static const _rawKey = 'WAO_IS_DA_BEST';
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
  Future<void> init() async {
    if (!isEnabled) return;
    unawaited(LogStorage.instance.cleanup());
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

  /// Xuất toàn bộ log thành chuỗi đã mã hóa AES-256-CBC (header + ciphertext).
  /// Trả về `null` nếu chưa có log. Dùng cho [shareLog] hoặc để preview/verify.
  Future<String?> buildEncryptedExport() async {
    if (!isEnabled) return null;
    final logs = await LogStorage.instance.queryAll();
    if (logs.isEmpty) return null;

    final now = DateTime.now();
    final plaintext = logs.map((e) => e.toText()).join('\n');
    final encrypted = _cipher.encrypt(plaintext, iv: _aesIV).base64;

    return '=== APP LOGGER ENCRYPTED LOG ===\n'
        'Algorithm : AES-256-CBC\n'
        'Key       : $_rawKey (padded × 32 with "0")\n'
        'IV        : ${_rawKey.padRight(16, '0')} (padded × 16 with "0")\n'
        'Generated : ${now.toIso8601String()}\n'
        'Entries   : ${logs.length}\n'
        '$_beginMarker'
        '$encrypted'
        '$_endMarker';
  }

  /// Giải mã chuỗi do [buildEncryptedExport] tạo ra → plaintext gốc.
  /// Dùng để kiểm chứng round-trip (encrypt → decrypt).
  String decryptExport(String export) {
    final s = export.indexOf(_beginMarker);
    final e = export.indexOf(_endMarker);
    final cipher = (s >= 0 && e > s)
        ? export.substring(s + _beginMarker.length, e)
        : export.trim();
    return _cipher.decrypt64(cipher, iv: _aesIV);
  }

  /// Xuất toàn bộ log ra file `.txt` mã hóa AES-256-CBC rồi mở share sheet.
  Future<void> shareLog() async {
    final content = await buildEncryptedExport();
    if (content == null) return;

    final now = DateTime.now();
    final stamp = '${now.year.toString().padLeft(4, '0')}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}'
        '${now.second.toString().padLeft(2, '0')}';

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/app_logs_$stamp.txt');
    await file.writeAsString(content, flush: true);
    await Share.shareXFiles([XFile(file.path)], subject: 'App Logs — $stamp');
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
