<div align="center">

# app_logger

**Flutter logging package — lưu, xem, và chia sẻ log trực tiếp trên thiết bị**

![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/platform-Android%20%7C%20iOS-lightgrey)
![License](https://img.shields.io/badge/license-MIT-green)

</div>

---

## Mục lục

- [Cài đặt](#cài-đặt)
- [Khởi động](#khởi-động)
- [API tổng quan](#api-tổng-quan)
- [Lưu log](#lưu-log)
- [Xóa log](#xóa-log)
- [Log Viewer](#log-viewer)
- [Share log](#share-log)
- [Ẩn trên Production](#ẩn-trên-production)
- [Auto-log màn hình](#auto-log-màn-hình)
- [Dio Interceptor](#dio-interceptor)
- [AI Prompt](#ai-prompt)
- [Cấu hình](#cấu-hình)

---

## Cài đặt

**Bước 1** — Copy thư mục `app_logger/` vào workspace:

```
<workspace>/
├── app_logger/       ← package
└── my_app/           ← dự án của bạn
```

**Bước 2** — Khai báo trong `pubspec.yaml`:

```yaml
dependencies:
  flutter:
    sdk: flutter
  app_logger:
    path: ../app_logger
```

```bash
flutter pub get
```

**Bước 3** — Import:

```dart
import 'package:app_logger/app_logger.dart';
```

---

## Khởi động

```dart
void main() {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      await LoggerManager.instance.init();
      runApp(const MyApp());
    },
    (error, stack) =>
        LoggerManager.instance.exception(error, stack, category: 'ZoneError'),
  );
}
```

`init()` tự động thực hiện:

| Hành động | Chi tiết |
|:---|:---|
| Dọn log cũ | Xóa bản ghi cũ hơn **2 ngày** |
| Giới hạn kích thước | Cắt về tối đa **1000 bản ghi** |
| Hook Flutter | `FlutterError.onError` → ghi log lỗi framework |
| Hook Platform | `PlatformDispatcher.onError` → ghi log lỗi platform |

---

## API tổng quan

| Thành phần | API | Mô tả |
|:---|:---|:---|
| **Flag** | `LoggerManager.isEnabled` | Kiểm tra logging có bật không |
| **Lưu log** | `log / info / warning / error / exception` | Ghi log theo level |
| **API log** | `apiRequest / apiResponse` | Log HTTP với format curl |
| **Xóa log** | `clearAll()` | Xóa toàn bộ bản ghi |
| **Viewer** | `openViewer(ctx)` · `pushViewer(ctx)` | Mở giao diện xem log |
| **Share** | `shareLog()` | Xuất file mã hóa AES-256-CBC |

---

## Lưu log

### INFO — hành động người dùng, sự kiện thông thường

```dart
final logger = LoggerManager.instance;

// Auth
logger.info('Login success: $username',   category: 'Auth');
logger.info('Logout',                      category: 'Auth');

// Navigation
logger.info('Open: HomeScreen',            category: 'Navigation');
logger.info('Back: ProfileScreen',         category: 'Navigation');

// Data
logger.info('Load products page=$page',   category: 'Data');
logger.info('Add to cart: id=$id qty=$qty', category: 'Cart');

// UI
logger.info('Submit: RegisterForm', data: 'fields=5', category: 'UI');
logger.info('User tap: Product id=$id',   category: 'UI');
```

### WARNING — bất thường chưa gây lỗi

```dart
logger.warning('Response chậm: ${ms}ms', category: 'Performance',
    data: 'url=$url threshold=500ms');
logger.warning('Cache miss: $key',        category: 'Cache');
logger.warning('Retry attempt $n: $url', category: 'Network');
logger.warning('Token hết hạn sau 5 phút', category: 'Auth');
```

### ERROR — lỗi đã xử lý được

```dart
logger.error('$statusCode $url',          category: 'API', data: responseBody);
logger.error('Parse failed: field=$field', category: 'Parser');
logger.error('Validate: $field — $reason', category: 'Form');
```

### EXCEPTION — exception với stacktrace

```dart
try {
  final result = await repository.fetchData();
} catch (e, stack) {
  await logger.exception(e, stack, category: 'HomeScreen');
  // Xử lý UI fallback...
}
```

### API — log HTTP dạng curl (tự động mask sensitive data)

```dart
final sw = Stopwatch()..start();

// Gọi TRƯỚC request
await logger.apiRequest(
  method:  'POST',
  url:     'https://api.example.com/v1/auth/login',
  headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
  body:    {'username': username, 'password': password, 'otp': otp},
);

final response = await dio.post('/v1/auth/login', data: {...});
sw.stop();

// Gọi SAU khi nhận response
await logger.apiResponse(
  url:        'https://api.example.com/v1/auth/login',
  statusCode: response.statusCode,
  body:       response.data,
  duration:   sw.elapsed,
);
```

Log được lưu dạng curl — có thể copy và chạy trực tiếp:

```bash
curl -X POST \
  'https://api.example.com/v1/auth/login' \
  -H 'Content-Type: application/json' \
  -H 'Authorization: ***' \
  -d '{"username":"demo","password":"***","otp":"***"}'
```

<details>
<summary><strong>Các field tự động bị che <code>***</code></strong></summary>

| Nhóm | Keys |
|:---|:---|
| Mật khẩu | `password`, `passwd`, `pwd`, `secret` |
| Token | `token`, `access_token`, `refresh_token`, `authorization`, `auth` |
| Bảo mật | `otp`, `pin`, `cvv` |
| CCCD | `cccd`, `cmnd` |
| Ngân hàng | `account_number`, `card_number`, `bank_account` |

</details>

---

## Xóa log

```dart
// Khi đăng xuất hoặc đổi tài khoản
await LoggerManager.instance.clearAll();
```

---

## Log Viewer

### `openViewer` — kiểm tra flag `ENABLE_LOG_VIEW` (production-safe)

```dart
// Chỉ mở khi build với --dart-define=ENABLE_LOG_VIEW=true
LoggerManager.instance.openViewer(context);
```

### `pushViewer` — luôn mở, ứng dụng tự kiểm soát quyền

```dart
if (currentUser.role == 'DEVELOPER' || currentUser.role == 'QA') {
  LoggerManager.instance.pushViewer(context);
}
```

**Tính năng của Log Viewer:**

| Tính năng | Chi tiết |
|:---|:---|
| Tìm kiếm | Realtime, in-memory, không query lại DB |
| Filter | Theo level với badge số lượng: `ALL 20 · I 5 · W 2 · E 1 · X 0 · A 12` |
| Pull-to-refresh | Làm mới danh sách |
| Tap | Xem chi tiết — `SelectableText`, bôi đen và copy được |
| Long-press | Copy nhanh toàn bộ entry |
| API detail | Hiển thị dạng curl trong màn hình chi tiết |
| AppBar | Nút Share và Clear |

---

## Share log

```dart
await LoggerManager.instance.shareLog();
```

File xuất ra: `app_logs_20260609_091500.txt`

```
=== APP LOGGER ENCRYPTED LOG ===
Algorithm : AES-256-CBC
Key       : WAO_IS_DA_BEST (padded × 32 with "0")
IV        : WAO_IS_DA_BEST00 (padded × 16 with "0")
Generated : 2026-06-09T09:15:00.000
Entries   : 42
=== BEGIN ENCRYPTED CONTENT ===
[base64 encrypted data]
=== END ENCRYPTED CONTENT ===
```

<details>
<summary><strong>Giải mã bằng Python</strong></summary>

```python
from Crypto.Cipher import AES
from Crypto.Util.Padding import unpad
import base64

key = b'WAO_IS_DA_BEST000000000000000000'  # 32 bytes
iv  = b'WAO_IS_DA_BEST00'                   # 16 bytes

with open('app_logs_xxx.txt', 'r') as f:
    content = f.read()

b64 = content.split('=== BEGIN ENCRYPTED CONTENT ===\n')[1]
b64 = b64.split('\n=== END ENCRYPTED CONTENT ===')[0].strip()

cipher = AES.new(key, AES.MODE_CBC, iv)
plain  = unpad(cipher.decrypt(base64.b64decode(b64)), 16).decode('utf-8')
print(plain)
```

</details>

<details>
<summary><strong>Giải mã bằng Dart</strong></summary>

```dart
import 'package:encrypt/encrypt.dart' as enc;

const rawKey = 'WAO_IS_DA_BEST';
final key    = enc.Key.fromUtf8(rawKey.padRight(32, '0'));
final iv     = enc.IV.fromUtf8(rawKey.padRight(16, '0'));
final cipher = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));

String decrypt(String base64Ciphertext) =>
    cipher.decrypt64(base64Ciphertext, iv: iv);
```

</details>

---

## Ẩn trên Production

### Cách 1 — Build flag `(khuyến nghị)`

Dart compiler tree-shakes toàn bộ `LogViewerScreen` khi `ENABLE_LOG_VIEW=false` — không thể bypass.

```bash
# Dev / QA
flutter run   --dart-define=ENABLE_LOG_VIEW=true
flutter build apk --dart-define=ENABLE_LOG_VIEW=true

# Production (mặc định)
flutter build apk
flutter build ipa
```

```dart
if (LogConfig.enableLogView)
  ListTile(
    title: const Text('Log Viewer'),
    onTap: () => LoggerManager.instance.openViewer(context),
  ),
```

### Cách 2 — Secret gesture

Tap **7 lần** vào bất kỳ widget nào trong vòng **3 giây**:

```dart
LogTriggerWidget(
  child: Image.asset('assets/images/logo.png'),
)
```

> `LogTriggerWidget` gọi `openViewer()` nên vẫn tuân theo `ENABLE_LOG_VIEW`.

### Cách 3 — Role check với `pushViewer`

```dart
if (user.role == 'DEVELOPER' || user.role == 'QA')
  ListTile(
    title: const Text('Developer Logs'),
    onTap: () => LoggerManager.instance.pushViewer(context),
  ),
```

> `pushViewer` không kiểm tra flag — ứng dụng kiểm soát hoàn toàn.

---

## Auto-log màn hình

```dart
class AppLogObserver extends NavigatorObserver {
  @override
  void didPush(Route r, Route? p) =>
      LoggerManager.instance.info('Open: ${r.settings.name}', category: 'Navigation');

  @override
  void didPop(Route r, Route? p) =>
      LoggerManager.instance.info('Back: ${r.settings.name}', category: 'Navigation');
}

// Đăng ký trong MaterialApp
MaterialApp(
  navigatorObservers: [AppLogObserver()],
)
```

---

## Dio Interceptor

```dart
class AppLogInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    LoggerManager.instance.apiRequest(
      method:  options.method,
      url:     options.uri.toString(),
      headers: Map<String, dynamic>.from(options.headers),
      body:    options.data is Map
          ? Map<String, dynamic>.from(options.data as Map)
          : null,
    );
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    LoggerManager.instance.apiResponse(
      url:        response.requestOptions.uri.toString(),
      statusCode: response.statusCode ?? 0,
      body:       response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : null,
    );
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    LoggerManager.instance.error(
      '${err.response?.statusCode ?? "Network"} ${err.requestOptions.path}',
      data: err.message,
      category: 'HTTP',
    );
    handler.next(err);
  }
}

// Gắn vào Dio
final dio = Dio()..interceptors.add(AppLogInterceptor());
```

---

## AI Prompt

Paste prompt sau vào Claude / ChatGPT sau khi đã copy thư mục `app_logger/` vào dự án:

<details>
<summary><strong>Xem prompt</strong></summary>

```
Tôi vừa thêm package `app_logger` vào dự án Flutter này (pubspec.yaml đã có, đã pub get).
Import: import 'package:app_logger/app_logger.dart';
Singleton: LoggerManager.instance (gọi tắt: logger)

Hãy thêm logging vào TOÀN BỘ source code trong thư mục lib/ theo quy tắc sau:

━━━ SETUP ━━━
Trong main():
  - Bọc toàn bộ bằng runZonedGuarded(...)
  - Gọi await LoggerManager.instance.init() trước runApp()
  - Trong error handler của runZonedGuarded: logger.exception(error, stack, category: 'ZoneError')
  - Thêm NavigatorObserver để log màn hình (didPush → info 'Open: name', didPop → info 'Back: name')

━━━ INFO — hành động người dùng ━━━
Dùng: logger.info(message, category: '...')
Áp dụng khi:
  - initState() của mỗi Screen → info('Open: ScreenName', category: 'Navigation')
  - dispose() của mỗi Screen → info('Close: ScreenName', category: 'Navigation')
  - Đăng nhập thành công → info('Login: $username', category: 'Auth')
  - Đăng xuất → info('Logout: $username', category: 'Auth')
  - Load/refresh dữ liệu → info('Load $resource page=$n', category: 'Data')
  - User bấm nút quan trọng → info('Tap: ButtonName', category: 'UI')
  - Submit form → info('Submit: FormName', data: 'result', category: 'UI')
  - Đăng xuất + xóa log: logger.clearAll() sau khi log Logout

━━━ WARNING — bất thường chưa lỗi ━━━
Dùng: logger.warning(message, data: '...', category: '...')
Áp dụng khi:
  - Response time > 500ms → warning('Slow response: ${ms}ms', data: 'url=...', category: 'Performance')
  - Cache miss → warning('Cache miss: $key', category: 'Cache')
  - Retry → warning('Retry $n: $url', category: 'Network')
  - Token/session sắp hết hạn → warning('Token expires in ${min}m', category: 'Auth')
  - Dữ liệu thiếu/không mong đợi nhưng không crash → warning('...', category: 'Data')

━━━ ERROR — lỗi đã xử lý ━━━
Dùng: logger.error(message, data: '...', category: '...')
Áp dụng khi:
  - API trả về HTTP error (4xx/5xx) → error('$status $url', data: body, category: 'API')
  - Parse dữ liệu thất bại → error('Parse: $field', category: 'Parser')
  - Validation thất bại → error('Validate: $field — $reason', category: 'Form')
  - Không tìm thấy resource → error('Not found: $id', category: 'Data')

━━━ EXCEPTION — exception có stacktrace ━━━
Dùng: logger.exception(e, stack, category: '...')
Bắt buộc trong MỌI catch block, đặc biệt:
  - Network/IO operations
  - JSON parse (jsonDecode, fromJson)
  - Platform channel calls
  - Hive / database operations
  Category = tên class hoặc module đang xử lý

━━━ API — PHẢI dùng apiRequest + apiResponse ━━━
Dùng Stopwatch để đo duration.
  TRƯỚC request: logger.apiRequest(method, url, headers, body)
  SAU response:  logger.apiResponse(url, statusCode, body, duration)
  KHÔNG cần mask thủ công — package tự mask các field nhạy cảm.
Áp dụng ở TOÀN BỘ repository/service/datasource có gọi HTTP.

━━━ KHÔNG LOG ━━━
  - Data payload lớn hơn 500 ký tự (tóm tắt thay vì toàn bộ)
  - Log trong vòng lặp (log kết quả, không log từng iteration)

━━━ YÊU CẦU ━━━
  - Giữ nguyên logic hiện tại, chỉ THÊM lệnh log
  - Ưu tiên: main.dart → screens → services/repositories → models
  - Trả về danh sách file đã sửa
```

</details>

---

## Cấu hình

Chỉnh trong `app_logger/lib/src/log_config.dart`:

| Key | Mặc định | Mô tả |
|:---|:---:|:---|
| `ENABLE_LOG` | `true` | Bật/tắt toàn bộ module |
| `ENABLE_LOG_VIEW` | `false` | Bật/tắt Log Viewer |
| `maxLogs` | `1000` | Số bản ghi tối đa |
| `retentionDays` | `2` | Số ngày lưu log |
