# 📋 log_app

> **Bộ công cụ logging cho Flutter** — log bền vững (Hive), che dữ liệu nhạy cảm, màn hình xem log, share file log mã hóa AES-256-CBC, và overlay debug nổi trên màn hình. Nhúng vào app bất kỳ trong vài phút.

Tài liệu này viết để **đọc-và-nhúng trực tiếp**: làm tuần tự từ trên xuống, copy nguyên các block code, không cần đọc source.

---

## 📑 Mục lục

1. [Tổng quan & yêu cầu](#1-tổng-quan--yêu-cầu)
2. [Cài đặt](#2-cài-đặt)
3. [Tích hợp tối thiểu (copy 1 lần)](#3-tích-hợp-tối-thiểu-copy-1-lần)
4. [Ghi log](#4-ghi-log)
5. [Màn hình xem log](#5-màn-hình-xem-log)
6. [Share & mã hóa log](#6-share--mã-hóa-log)
7. [Overlay debug nổi](#7-overlay-debug-nổi)
8. [Cờ cấu hình](#8-cờ-cấu-hình)
9. [Tham chiếu API đầy đủ](#9-tham-chiếu-api-đầy-đủ)
10. [Công thức nhúng cho AI (checklist)](#10-công-thức-nhúng-cho-ai-checklist)
11. [Cấu trúc source](#11-cấu-trúc-source)
12. [Troubleshooting](#12-troubleshooting)

---

## 1. Tổng quan & yêu cầu

| Yêu cầu | Giá trị |
|---|---|
| Dart SDK | `^3.11.4` (hoạt động với Dart 3.x) |
| Flutter | mọi nền tảng (iOS / Android / web*/ desktop) |
| Import duy nhất | `import 'package:log_app/log_app.dart';` |

\* Hive hỗ trợ web; `share_plus`/`path_provider` hành vi khác nhau theo nền tảng (xem [§12](#12-troubleshooting)).

**Phụ thuộc kéo theo** (đã khai báo sẵn trong package): `hive_flutter`, `share_plus`, `path_provider`, `encrypt`.

---

## 2. Cài đặt

### 2.1 Thêm dependency

Trong `pubspec.yaml` của app:

```yaml
dependencies:
  log_app:
    path: ../log_app        # đường dẫn local tới package này
    # hoặc git:
    # log_app:
    #   git:
    #     url: https://github.com/<org>/log_app.git
    #     ref: main
```

### 2.2 Lấy package

```bash
flutter pub get
```

> Không cần cấu hình native/permission nào cho luồng cơ bản. Hive tự khởi tạo qua `path_provider`; share dùng thư mục tạm của hệ thống.

---

## 3. Tích hợp tối thiểu (copy 1 lần)

Đây là bộ khung **đủ dùng**: khởi tạo logger, bắt lỗi toàn cục, nhúng overlay debug. Dán đè `main.dart` (hoặc ghép vào app sẵn có).

```dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:log_app/log_app.dart';

void main() {
  // runZonedGuarded để bắt cả lỗi async chưa xử lý.
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      await LoggerManager.instance.init();   // (1) bắt buộc, gọi 1 lần
      runApp(const MyApp());
    },
    (error, stack) =>
        LoggerManager.instance.exception(error, stack, category: 'ZoneError'),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      // (2) overlay debug nổi — chỉ hiện ở debug mode (kDebugMode).
      builder: (context, child) => DebugLogOverlayHost(child: child),
      home: const HomePage(),
    );
  }
}
```

Chỉ **2 điểm bắt buộc/khuyến nghị**:
1. `await LoggerManager.instance.init();` trước `runApp` — dọn log cũ + cài bắt lỗi toàn cục.
2. `DebugLogOverlayHost` trong `MaterialApp.builder` — tùy chọn, để có overlay nổi.

Xong. Giờ gọi log ở bất kỳ đâu.

---

## 4. Ghi log

```dart
final log = LoggerManager.instance;

// 4 mức cơ bản — tham số: message, {data, category}
log.info('Login success: user_42', category: 'Auth');
log.warning('Cache miss: profile_42', category: 'Cache');
log.error('Validate phone failed', category: 'Form', data: 'value=abc');

// Exception kèm stacktrace
try {
  riskyCall();
} catch (e, s) {
  log.exception(e, s, category: 'Checkout');
}
```

### 4.1 Log API (tự che dữ liệu nhạy cảm)

`apiRequest` lưu request dưới dạng **lệnh `curl`** copy-paste được; `apiResponse` lưu JSON. Cả hai **tự mask** các key nhạy cảm.

```dart
final sw = Stopwatch()..start();

await log.apiRequest(
  method: 'POST',
  url: 'https://api.example.com/v1/login',
  headers: {'Content-Type': 'application/json'},
  body: {'username': 'demo', 'password': 'secret', 'otp': '123456'},
  //                          └── password, otp → "***" trong log
);

final res = await http.post(...);
sw.stop();

await log.apiResponse(
  url: 'https://api.example.com/v1/login',
  statusCode: res.statusCode,
  body: {'access_token': '...', 'user': {'id': 42}},  // access_token → "***"
  duration: sw.elapsed,
);
```

**Key bị mask** (không phân biệt hoa/thường, áp dụng cả map lồng nhau):
`password, passwd, pwd, secret, token, access_token, refresh_token, authorization, auth, otp, pin, cvv, cccd, cmnd, account_number, card_number, bank_account`.

Tắt mask lúc chạy (vd môi trường dev): `LoggerManager.instance.maskSensitive = false;`

### 4.2 Tự động bắt lỗi

Sau `init()`, các lỗi sau được log tự động (category `FlutterError` / `PlatformError`), không cần làm gì thêm:
- `FlutterError.onError` (lỗi build/render).
- `PlatformDispatcher.instance.onError` (lỗi chưa bắt ở tầng engine).
- Lỗi trong zone nếu bạn dùng `runZonedGuarded` như [§3](#3-tích-hợp-tối-thiểu-copy-1-lần).

---

## 5. Màn hình xem log

`LogViewerScreen` có thống kê, tìm kiếm, lọc theo mức, xem chi tiết, copy. Hai cách dùng:

### 5.1 Mở full-screen

```dart
// Luôn mở (app tự kiểm soát quyền — vd màn hình developer):
LoggerManager.instance.pushViewer(context);

// Mở có điều kiện cờ ENABLE_LOG_VIEW (an toàn cho production):
LoggerManager.instance.openViewer(context);
```

### 5.2 Nhúng làm 1 tab/trang

```dart
LogViewerScreen(
  embedded: true,
  onShare: LoggerManager.instance.shareLog,   // nút share trên thanh
  onClear: LoggerManager.instance.clearAll,   // nút clear trên thanh
)
```

### 5.3 Lối vào ẩn (tap 7×)

Bọc widget bất kỳ bằng `LogTriggerWidget`; tap 7 lần trong 3 giây → gọi `openViewer` (tự kiểm tra cờ, an toàn để giữ trên production):

```dart
AppBar(
  actions: [
    LogTriggerWidget(
      child: const Padding(
        padding: EdgeInsets.all(12),
        child: Icon(Icons.radar),
      ),
    ),
  ],
)
```

---

## 6. Share & mã hóa log

Xuất toàn bộ log ra file `.txt` **mã hóa AES-256-CBC** rồi mở share sheet:

```dart
await LoggerManager.instance.shareLog();
```

Cần preview/verify ciphertext **trong app** (không qua share sheet):

```dart
// Tạo chuỗi đã mã hóa (header + ciphertext); null nếu chưa có log.
final String? export = await LoggerManager.instance.buildEncryptedExport();

// Giải mã ngược lại để kiểm chứng round-trip:
if (export != null) {
  final String plaintext = LoggerManager.instance.decryptExport(export);
  // plaintext == nội dung log gốc
}
```

> ⚠️ Mã hóa dùng key/IV cố định cô-đơn trong code — đây là **lớp che cơ bản** khi truyền file log, **không** thay cho bảo mật phía server. Đổi key tại `LoggerManager._rawKey` nếu cần.

### 6.1 Giải mã bằng CyberChef

Dán ciphertext vào [CyberChef](https://gchq.github.io/CyberChef/) với recipe sau:

```
From_Base64('A-Za-z0-9+/=',true,false)
AES_Decrypt({'option':'UTF8','string':'WAO_IS_DA_BEST000000000000000000'},{'option':'Hex','string':''},16,'CBC','Raw','',{'option':'Hex','string':''},{'option':'undefined','string':'undefined'},'From start')
```

---

## 7. Overlay debug nổi

Nút bug 🐞 kéo-thả, bấm để bung panel log realtime ngay trên thiết bị (không cần cắm máy xem console).

### 7.1 Bật mặc định (debug-only)

```dart
MaterialApp(
  builder: (context, child) => DebugLogOverlayHost(child: child),
);
```

`DebugLogOverlayHost` chỉ hiện khi `kDebugMode` (mặc định). Mọi log qua `LoggerManager` tự động xuất hiện trong overlay.

### 7.2 Tùy biến / ép bật ở release

```dart
DebugLogOverlayHost(
  enabled: true, // ép hiện cả ở release (null = theo kDebugMode)
  overlay: const DebugLogOverlayView(
    title: 'APP LOG',
    accentColor: Color(0xFF00E5FF),
    initialPosition: Offset(16, 120),
    panelHeightFactor: 0.6,
    highlightKeywords: ['token', 'noti', 'error'], // dòng chứa keyword được tô nhấn
  ),
  child: child,
);
```

### 7.3 Đẩy dòng thủ công vào overlay

```dart
dlog('FCM token: $token');                 // shorthand
DebugLogger.instance.log('raw payload...'); // tương đương
DebugLogger.instance.clear();               // xóa buffer overlay
```

---

## 8. Cờ cấu hình

### 8.1 Compile-time (`--dart-define`)

| Cờ | Mặc định | Ý nghĩa |
|---|---|---|
| `ENABLE_LOG` | `true` | Bật/tắt **toàn bộ** việc ghi log. |
| `ENABLE_LOG_VIEW` | `false` | Cho phép `openViewer` mở màn hình log (lối vào ẩn). |

```bash
flutter run --dart-define=ENABLE_LOG_VIEW=true     # bật lối vào viewer
flutter build apk --dart-define=ENABLE_LOG=false   # tắt hẳn log ở release
```

### 8.2 Runtime (đổi trong code)

| Thuộc tính | Mặc định | Ý nghĩa |
|---|---|---|
| `LoggerManager.instance.maskSensitive` | `true` | Che dữ liệu nhạy cảm trong log API. |
| `DebugLogger.instance.mirrorToConsole` | `true` | In mỗi entry overlay ra `debugPrint`. |
| `DebugLogger.instance.maxEntries` | `300` | Số dòng overlay giữ trong RAM. |
| `DebugLogOverlayHost(enabled: ...)` | `kDebugMode` | Hiện/ẩn overlay. |

### 8.3 Hằng số lưu trữ (`LogConfig`)

`maxLogs = 1000` (quota Hive) · `retentionDays = 2` (số ngày giữ log).

---

## 9. Tham chiếu API đầy đủ

> Tất cả truy cập qua `import 'package:log_app/log_app.dart';`

### `LoggerManager` — singleton `LoggerManager.instance`

```dart
Future<void> init();
Future<void> log(LogLevel level, String message,
    {String? data, String? stackTrace, String category = ''});
Future<void> info(String message,    {String? data, String category = ''});
Future<void> warning(String message, {String? data, String category = ''});
Future<void> error(String message,   {String? data, String category = ''});
Future<void> exception(Object err, StackTrace stack, {String category = ''});
Future<void> apiRequest({required String method, required String url,
    Map<String, dynamic>? headers, Map<String, dynamic>? body});
Future<void> apiResponse({required String url, required int statusCode,
    Map<String, dynamic>? body, Duration? duration});
Future<void> clearAll();
Future<String?> buildEncryptedExport();   // header + ciphertext, null nếu rỗng
String decryptExport(String export);      // ciphertext → plaintext
Future<void> shareLog();                  // mã hóa + mở share sheet
void openViewer(BuildContext context);    // chỉ khi ENABLE_LOG_VIEW
void pushViewer(BuildContext context);    // luôn mở
bool maskSensitive;                        // get/set, mặc định true
static const bool isEnabled;               // = LogConfig.enabled
```

### `DebugLogger` — singleton `DebugLogger.instance`

```dart
void log(String message);   // tự gắn timestamp [HH:mm:ss]
void clear();
Stream<List<String>> get stream;
List<String> get logs;
int maxEntries;             // mặc định 300
bool mirrorToConsole;       // mặc định true
// top-level: void dlog(String message);
```

### Widget

```dart
DebugLogOverlayHost({required Widget? child, bool? enabled,
    DebugLogOverlayView overlay});
DebugLogOverlayView({String title, Color accentColor, Offset initialPosition,
    double panelHeightFactor, List<String> highlightKeywords});
LogViewerScreen({Future<void> Function()? onShare,
    Future<void> Function()? onClear, bool embedded});
LogTriggerWidget({required Widget child});
```

### Model & storage

```dart
enum LogLevel { info, warning, error, exception, api }

class LogEntry {
  final DateTime timestamp; final LogLevel level; final String category;
  final String message; final String? data; final String? stackTrace;
  String get levelLabel; String toText();
  factory LogEntry.fromMap(Map<String, dynamic>); Map<String, dynamic> toMap();
}

// LogStorage.instance
Future<void> insert(LogEntry entry);
Future<List<LogEntry>> queryAll();   // mới nhất ở đầu
Future<int> count();
Future<void> deleteAll();
Future<void> cleanup();              // dọn quá hạn + vượt quota

// LogConfig (const)
LogConfig.enabled; LogConfig.enableLogView; LogConfig.maxLogs; LogConfig.retentionDays;
```

---

## 10. Công thức nhúng cho AI (checklist)

Khi tích hợp `log_app` vào một app Flutter có sẵn, thực hiện đúng các bước:

1. **Dependency** — thêm `log_app` (path/git) vào `pubspec.yaml` → `flutter pub get`.
2. **Khởi tạo** — trong `main()`: `WidgetsFlutterBinding.ensureInitialized();` rồi `await LoggerManager.instance.init();` **trước** `runApp`. Bọc bằng `runZonedGuarded(..., (e, s) => LoggerManager.instance.exception(e, s, category: 'ZoneError'))` để bắt lỗi async.
3. **Overlay (tùy chọn)** — thêm `builder: (context, child) => DebugLogOverlayHost(child: child)` vào `MaterialApp` đang dùng. KHÔNG đặt overlay ngoài `MaterialApp` (cần `Directionality`/`MediaQuery`).
4. **Thay log hiện có** — đổi `print`/`debugPrint` thành `LoggerManager.instance.info/warning/error(...)`; đổi log gọi API thành cặp `apiRequest`/`apiResponse`.
5. **Lối vào viewer** — thêm `LogTriggerWidget` (tap 7×) hoặc một nút gọi `pushViewer(context)`; hoặc nhúng `LogViewerScreen(embedded: true, onShare:..., onClear:...)` làm 1 tab.
6. **Share** — nối nút "Gửi log" tới `LoggerManager.instance.shareLog()`.
7. **Production** — nếu cần tắt log khi release: build với `--dart-define=ENABLE_LOG=false`; viewer ẩn: để `ENABLE_LOG_VIEW=false` (mặc định).

Ràng buộc quan trọng:
- `init()` chỉ gọi **một lần**.
- Mọi widget của thư viện phải nằm **dưới** `MaterialApp`.
- `openViewer` không mở nếu `ENABLE_LOG_VIEW=false`; dùng `pushViewer` khi muốn luôn mở.

Snippet nhúng tối thiểu: xem [§3](#3-tích-hợp-tối-thiểu-copy-1-lần).

---

## 11. Cấu trúc source

```
log_app/
├── lib/
│   ├── log_app.dart               # 📦 barrel — export API public (import file này)
│   ├── main.dart                  # 🧪 example app (chạy để verify mọi chức năng)
│   └── src/
│       ├── log_config.dart        # cấu hình & cờ build
│       ├── log_entry.dart         # LogLevel + LogEntry
│       ├── log_storage.dart       # lưu trữ Hive
│       ├── logger_manager.dart    # API ghi log + mask + share/mã hóa + viewer
│       ├── debug_logger.dart      # buffer overlay + dlog()
│       ├── debug_log_overlay.dart # overlay nổi (View + Host)
│       └── log_viewer_screen.dart # màn hình xem log
└── README.md
```

**Chạy example để verify:**

```bash
flutter run --dart-define=ENABLE_LOG_VIEW=true
```

Tab **Bảng điều khiển** có công tắc bật/tắt (overlay, mirror console, mask, gate viewer) và nút trigger cho từng nhóm chức năng (INFO/WARNING/ERROR/EXCEPTION/API/overlay/share). Tab **Logs** xem kết quả.

---

## 12. Troubleshooting

| Triệu chứng | Nguyên nhân & cách xử lý |
|---|---|
| Overlay không hiện | Đặt `DebugLogOverlayHost` **trong** `MaterialApp.builder`, không phải ngoài. Ở release phải set `enabled: true`. |
| `openViewer` không làm gì | Cờ `ENABLE_LOG_VIEW=false`. Chạy với `--dart-define=ENABLE_LOG_VIEW=true` hoặc dùng `pushViewer`. |
| Log không được lưu | Cờ `ENABLE_LOG=false`, hoặc quên `await ...init()`. |
| Dữ liệu nhạy cảm vẫn hiện | Key không nằm trong danh sách mask ([§4.1](#41-log-api-tự-che-dữ-liệu-nhạy-cảm)) — đặt đúng tên key, hoặc kiểm tra `maskSensitive`. |
| `shareLog` không mở gì | Chưa có log nào (`buildEncryptedExport` trả `null`). Tạo vài log trước. |
| Web: share/đường dẫn lỗi | `share_plus`/`path_provider` hành vi khác trên web — luồng share file có thể không khả dụng; phần lưu Hive & viewer vẫn chạy. |

---

<div align="center">

**log_app** · Flutter logging toolkit · Hive · AES-256-CBC · Debug overlay

</div>
