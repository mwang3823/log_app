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
7. [Bắt chụp màn hình → chia sẻ log](#7-bắt-chụp-màn-hình--chia-sẻ-log)
8. [Overlay debug nổi](#8-overlay-debug-nổi)
9. [Cờ cấu hình](#9-cờ-cấu-hình)
10. [Dọn log & dung lượng lưu trữ](#10-dọn-log--dung-lượng-lưu-trữ)
11. [Tham chiếu API đầy đủ](#11-tham-chiếu-api-đầy-đủ)
12. [Công thức nhúng cho AI (checklist)](#12-công-thức-nhúng-cho-ai-checklist)
13. [Cấu trúc source](#13-cấu-trúc-source)
14. [Troubleshooting](#14-troubleshooting)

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
1. `await LoggerManager.instance.init();` trước `runApp` — dọn log cũ + cài bắt lỗi toàn cục + bật dọn định kỳ.
2. `DebugLogOverlayHost` trong `MaterialApp.builder` — tùy chọn, để có overlay nổi.

Muốn tùy chỉnh giới hạn lưu trữ ngay tại đây (xem [§9.3](#93-biến-giới-hạn-lưu-trữ-custom-từ-app-ngoài)):

```dart
await LoggerManager.instance.init(
  maxLogs: 2000,                 // giới hạn số entry (mặc định 1000)
  retentionDays: 3,             // số ngày giữ log (mặc định 2)
  cleanupIntervalMinutes: 15,   // chu kỳ dọn quá hạn khi chạy (mặc định 30; 0 = tắt)
);
```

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

Xuất log ra file `.txt` **mã hóa AES-256-CBC** rồi mở share sheet:

```dart
await LoggerManager.instance.shareLog();          // tối đa 1000 entry mới nhất
await LoggerManager.instance.shareLog(maxEntries: 200); // hoặc giới hạn tùy ý
```

> Chỉ share tối đa **1000 entry mới nhất** (`LogConfig.maxLogs`). Mỗi lần share, file `.txt` tạm của lần trước tự bị dọn → không phình dung lượng máy (xem [§10](#10-dung-lượng-lưu-trữ-trên-thiết-bị)).

Cần preview/verify ciphertext **trong app** (không qua share sheet):

```dart
// Tạo chuỗi đã mã hóa (ciphertext base64); null nếu chưa có log.
final String? export = await LoggerManager.instance.buildEncryptedExport();

// Giải mã ngược lại để kiểm chứng round-trip:
if (export != null) {
  final String plaintext = LoggerManager.instance.decryptExport(export);
  // plaintext == nội dung log gốc
}
```

> ⚠️ Mã hóa dùng key/IV cố định trong code — đây là **lớp che cơ bản** khi truyền file log, **không** thay cho bảo mật phía server. Đổi key tại `LoggerManager._rawKey` (mặc định `WAO123`).

### 6.1 Giải mã bằng CyberChef

Dán ciphertext vào [CyberChef](https://gchq.github.io/CyberChef/) với recipe sau (key = `WAO123` pad `0` cho đủ 32 byte, IV = key pad `0` cho đủ 16 byte):

```
From_Base64('A-Za-z0-9+/=',true,false)
AES_Decrypt({'option':'UTF8','string':'WAO12300000000000000000000000000'},{'option':'UTF8','string':'WAO1230000000000'},16,'CBC','Raw','',{'option':'Hex','string':''},{'option':'undefined','string':'undefined'},'From start')
```

---

## 7. Bắt chụp màn hình → chia sẻ log

Khi người dùng chụp màn hình: **ghi 1 dòng đánh dấu vào log** (để có mặt trong file share) rồi **mở bottom sheet** gợi ý chia sẻ log. Không đính kèm ảnh — chỉ log.

### 7.1 Hai API dựng sẵn trong thư viện

```dart
// Ghi entry "📸 Người dùng đã chụp màn hình" (category 'Screenshot') vào log.
await LoggerManager.instance.markScreenshot();

// Mở bottom sheet có nút "Chia sẻ log" → gọi shareLog(). Trả về true nếu đã share.
await LoggerManager.instance.showShareSheet(context);
```

### 7.2 Nối vào sự kiện chụp màn hình

Phần **bắt sự kiện chụp màn hình** nằm ở app chính (native), thêm 1 package:

```yaml
# pubspec.yaml của app
dependencies:
  screenshot_callback: ^3.0.0   # iOS + Android
```

Widget lắng nghe — cần `navigatorKey` để bottom sheet có context dưới `Navigator`:

```dart
import 'package:screenshot_callback/screenshot_callback.dart';
import 'package:log_app/log_app.dart';

final navKey = GlobalKey<NavigatorState>();   // gắn vào MaterialApp bên dưới

class ScreenshotShareListener extends StatefulWidget {
  final Widget child;
  const ScreenshotShareListener({required this.child, super.key});
  @override
  State<ScreenshotShareListener> createState() => _ScreenshotShareListenerState();
}

class _ScreenshotShareListenerState extends State<ScreenshotShareListener> {
  final _cb = ScreenshotCallback();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _cb.addListener(_onShot);
  }

  Future<void> _onShot() async {
    final ctx = navKey.currentContext;
    if (_busy || ctx == null) return;
    _busy = true;
    await LoggerManager.instance.markScreenshot();    // 1) đánh dấu vào log
    await LoggerManager.instance.showShareSheet(ctx); // 2) mở bottom sheet share
    _busy = false;
  }

  @override
  void dispose() {
    _cb.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
```

Gắn vào `MaterialApp` (cùng chỗ `DebugLogOverlayHost`):

```dart
MaterialApp(
  navigatorKey: navKey,
  builder: (context, child) => DebugLogOverlayHost(
    child: ScreenshotShareListener(child: child ?? const SizedBox()),
  ),
  home: const HomePage(),
);
```

> Thứ tự `markScreenshot()` **trước** `showShareSheet()` đảm bảo dòng đánh dấu đã nằm trong log khi tạo file share. Trên Android `screenshot_callback` chỉ phát hiện sự kiện (không đọc ảnh); iOS ổn định hơn.

---

## 8. Overlay debug nổi

Nút bug 🐞 kéo-thả, bấm để bung panel log realtime ngay trên thiết bị (không cần cắm máy xem console).

### 8.1 Bật mặc định (debug-only)

```dart
MaterialApp(
  builder: (context, child) => DebugLogOverlayHost(child: child),
);
```

`DebugLogOverlayHost` chỉ hiện khi `kDebugMode` (mặc định). Mọi log qua `LoggerManager` tự động xuất hiện trong overlay.

### 8.2 Tùy biến / ép bật ở release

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

### 8.3 Đẩy dòng thủ công vào overlay

```dart
dlog('FCM token: $token');                 // shorthand
DebugLogger.instance.log('raw payload...'); // tương đương
DebugLogger.instance.clear();               // xóa buffer overlay
```

---

## 9. Cờ cấu hình

### 9.1 Compile-time (`--dart-define`)

| Cờ | Mặc định | Ý nghĩa |
|---|---|---|
| `ENABLE_LOG` | `true` | Bật/tắt **toàn bộ** việc ghi log. |
| `ENABLE_LOG_VIEW` | `false` | Cho phép `openViewer` mở màn hình log (lối vào ẩn). |

```bash
flutter run --dart-define=ENABLE_LOG_VIEW=true     # bật lối vào viewer
flutter build apk --dart-define=ENABLE_LOG=false   # tắt hẳn log ở release
```

### 9.2 Runtime (đổi trong code)

| Thuộc tính | Mặc định | Ý nghĩa |
|---|---|---|
| `LoggerManager.instance.maskSensitive` | `true` | Che dữ liệu nhạy cảm trong log API. |
| `DebugLogger.instance.mirrorToConsole` | `true` | In mỗi entry overlay ra `debugPrint`. |
| `DebugLogger.instance.maxEntries` | `300` | Số dòng overlay giữ trong RAM. |
| `DebugLogOverlayHost(enabled: ...)` | `kDebugMode` | Hiện/ẩn overlay. |

### 9.3 Biến giới hạn lưu trữ (custom từ app ngoài)

Mặc định lấy từ `LogConfig`, nhưng app ngoài **ghi đè lúc chạy** qua `init()` (không cần sửa source thư viện):

```dart
await LoggerManager.instance.init(
  maxLogs: 2000,                 // giới hạn số entry giữ trong Hive (thay cho 1000)
  retentionDays: 3,             // số ngày giữ log (thay cho 2)
  cleanupIntervalMinutes: 15,   // chu kỳ dọn quá hạn khi app chạy (thay cho 30; 0 = tắt)
);
```

| Biến (ghi đè qua `init()`) | Hằng mặc định (`LogConfig`) | Ý nghĩa |
|---|---|---|
| `maxLogs` | `1000` | Số entry tối đa giữ trong Hive. |
| `retentionDays` | `2` | Số ngày giữ log trước khi dọn. |
| `cleanupIntervalMinutes` | `30` | Chu kỳ (phút) dọn quá hạn khi app đang chạy; `0` = tắt. |

> Giá trị ghi đè lưu ở `LogStorage.maxLogs` / `retentionDays` / `cleanupIntervalMinutes` (static). Gọi `init()` **một lần** lúc khởi động là đủ cho toàn app.

---

## 10. Dọn log & dung lượng lưu trữ

### 10.1 Log được dọn khi nào

| Thời điểm | Dọn gì | Cơ chế |
|---|---|---|
| **Lúc `init()`** (mở app / mở lại sau khi bị kill) | Quá hạn (>`retentionDays`) **+** vượt quota (>`maxLogs`) | `cleanup()` chạy ngay đầu `init()`, **trước** khi ghi log mới |
| **Mỗi lần ghi log** (realtime) | Vượt quota → cắt entry cũ nhất tức thì | `LogStorage.insert()` |
| **Định kỳ khi app đang chạy** | Quá hạn (>`retentionDays`) mỗi `cleanupIntervalMinutes` phút | `Timer.periodic` tạo trong `init()` |

- **App bị kill → mở lại → CÓ dọn.** Khi app bị kill, `Timer` định kỳ chết theo tiến trình; mở lại app, `init()` gọi `cleanup()` ngay → dọn cả quá hạn lẫn vượt quota trước khi ghi log mới, rồi khởi động lại `Timer`.
- Nhờ ép quota realtime ở `insert()`, số entry **không bao giờ vượt** `maxLogs` kể cả session chạy nền rất lâu.

### 10.2 Dung lượng chiếm tối đa

| Nguồn | Cơ chế giới hạn | Ước lượng tối đa |
|---|---|---|
| **Log bền vững (Hive)** | Ép `maxLogs` realtime + dọn `retentionDays` (init + định kỳ). Hive tự nén (compaction). | ~`maxLogs` × 0.5–2 KB ≈ **0.5–2 MB** (mặc định 1000) |
| **Buffer overlay (RAM)** | Vòng đệm `DebugLogger.maxEntries` (300 dòng), dòng cũ bị đẩy ra. **Không** ghi đĩa. | vài chục KB RAM, **0 byte đĩa** |
| **File share tạm (`.txt`)** | Mỗi `shareLog()` tự **dọn hết `app_logs_*.txt`** cũ trước khi ghi file mới. | tối đa **1 file** |

**Kết luận:** dung lượng tăng thêm chặn trần ở mức vài MB (tỉ lệ thuận `maxLogs`), **không** tăng tuyến tính theo thời gian dùng. Muốn nhỏ hơn: đặt `maxLogs`/`retentionDays` thấp hơn qua `init()` (mục [§9.3](#93-biến-giới-hạn-lưu-trữ-custom-từ-app-ngoài)).

---

## 11. Tham chiếu API đầy đủ

> Tất cả truy cập qua `import 'package:log_app/log_app.dart';`

### `LoggerManager` — singleton `LoggerManager.instance`

```dart
Future<void> init({bool maskSensitive = true,
    int? maxLogs, int? retentionDays, int? cleanupIntervalMinutes}); // ghi đè giới hạn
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
Future<String?> buildEncryptedExport({int? maxEntries}); // null → LogStorage.maxLogs
String decryptExport(String export);      // ciphertext → plaintext
Future<void> shareLog({int? maxEntries}); // mã hóa + dọn temp cũ + mở share sheet
Future<void> markScreenshot();            // ghi 1 dòng đánh dấu chụp màn hình vào log
Future<bool> showShareSheet(BuildContext context,
    {String title, String message, int? maxEntries}); // bottom sheet share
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
Future<void> insert(LogEntry entry);   // tự ép quota maxLogs realtime
Future<List<LogEntry>> queryAll();   // mới nhất ở đầu
Future<int> count();
Future<void> deleteAll();
Future<void> cleanup();              // dọn quá hạn + vượt quota

// LogStorage — biến giới hạn runtime (ghi đè qua LoggerManager.init())
static int maxLogs;                  // mặc định LogConfig.maxLogs (1000)
static int retentionDays;            // mặc định LogConfig.retentionDays (2)
static int cleanupIntervalMinutes;   // mặc định LogConfig.cleanupIntervalMinutes (30)

// LogConfig (const — giá trị mặc định)
LogConfig.enabled; LogConfig.enableLogView;
LogConfig.maxLogs; LogConfig.retentionDays; LogConfig.cleanupIntervalMinutes;
```

---

## 12. Công thức nhúng cho AI (checklist)

Khi tích hợp `log_app` vào một app Flutter có sẵn, thực hiện đúng các bước:

1. **Dependency** — thêm `log_app` (path/git) vào `pubspec.yaml` → `flutter pub get`.
2. **Khởi tạo** — trong `main()`: `WidgetsFlutterBinding.ensureInitialized();` rồi `await LoggerManager.instance.init();` **trước** `runApp`. Bọc bằng `runZonedGuarded(..., (e, s) => LoggerManager.instance.exception(e, s, category: 'ZoneError'))` để bắt lỗi async.
3. **Overlay (tùy chọn)** — thêm `builder: (context, child) => DebugLogOverlayHost(child: child)` vào `MaterialApp` đang dùng. KHÔNG đặt overlay ngoài `MaterialApp` (cần `Directionality`/`MediaQuery`).
4. **Thay log hiện có** — đổi `print`/`debugPrint` thành `LoggerManager.instance.info/warning/error(...)`; đổi log gọi API thành cặp `apiRequest`/`apiResponse`.
5. **Lối vào viewer** — thêm `LogTriggerWidget` (tap 7×) hoặc một nút gọi `pushViewer(context)`; hoặc nhúng `LogViewerScreen(embedded: true, onShare:..., onClear:...)` làm 1 tab.
6. **Share** — nối nút "Gửi log" tới `LoggerManager.instance.shareLog()`.
7. **Chụp màn hình (tùy chọn)** — thêm `screenshot_callback` + `ScreenshotShareListener` ([§7](#7-bắt-chụp-màn-hình--chia-sẻ-log)), đặt `navigatorKey` cho `MaterialApp`; trong callback gọi `markScreenshot()` rồi `showShareSheet(context)`.
8. **Production** — nếu cần tắt log khi release: build với `--dart-define=ENABLE_LOG=false`; viewer ẩn: để `ENABLE_LOG_VIEW=false` (mặc định).

Ràng buộc quan trọng:
- `init()` chỉ gọi **một lần**.
- Mọi widget của thư viện phải nằm **dưới** `MaterialApp`.
- `showShareSheet` cần context dưới `Navigator` (dùng `navigatorKey.currentContext`, không dùng context của `MaterialApp.builder`).
- `openViewer` không mở nếu `ENABLE_LOG_VIEW=false`; dùng `pushViewer` khi muốn luôn mở.

Snippet nhúng tối thiểu: xem [§3](#3-tích-hợp-tối-thiểu-copy-1-lần).

---

## 13. Cấu trúc source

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

## 14. Troubleshooting

| Triệu chứng | Nguyên nhân & cách xử lý |
|---|---|
| Overlay không hiện | Đặt `DebugLogOverlayHost` **trong** `MaterialApp.builder`, không phải ngoài. Ở release phải set `enabled: true`. |
| `openViewer` không làm gì | Cờ `ENABLE_LOG_VIEW=false`. Chạy với `--dart-define=ENABLE_LOG_VIEW=true` hoặc dùng `pushViewer`. |
| Log không được lưu | Cờ `ENABLE_LOG=false`, hoặc quên `await ...init()`. |
| Dữ liệu nhạy cảm vẫn hiện | Key không nằm trong danh sách mask ([§4.1](#41-log-api-tự-che-dữ-liệu-nhạy-cảm)) — đặt đúng tên key, hoặc kiểm tra `maskSensitive`. |
| `shareLog` không mở gì | Chưa có log nào (`buildEncryptedExport` trả `null`). Tạo vài log trước. |
| `showShareSheet` báo lỗi context / không mở | Đang dùng context của `MaterialApp.builder`. Dùng `navigatorKey.currentContext` ([§7.2](#72-nối-vào-sự-kiện-chụp-màn-hình)). |
| Không bắt được sự kiện chụp màn hình | `screenshot_callback` trên Android chỉ bắn khi hệ điều hành phát sự kiện; kiểm tra đã `addListener` và widget listener còn `mounted`. |
| File cũ giải mã không ra | Đã đổi key sang `WAO123`; file mã hóa bằng key cũ không giải mã được bằng key mới. |
| Web: share/đường dẫn lỗi | `share_plus`/`path_provider` hành vi khác trên web — luồng share file có thể không khả dụng; phần lưu Hive & viewer vẫn chạy. |

---

<div align="center">

**log_app** · Flutter logging toolkit · Hive · AES-256-CBC · Debug overlay

</div>
