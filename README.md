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
  - [Cách 1 — Copy vào source](#cách-1--copy-vào-source)
  - [Cách 2 — Git dependency](#cách-2--git-dependency)
- [Khởi động](#khởi-động)
- [API Reference](#api-reference)
  - [info](#info)
  - [warning](#warning)
  - [error](#error)
  - [exception](#exception)
  - [apiRequest / apiResponse](#apirequest--apiresponse)
  - [clearAll](#clearall)
  - [openViewer](#openviewer)
  - [pushViewer](#pushviewer)
  - [shareLog](#sharelog)
- [Recipes](#recipes)
  - [Auto-log màn hình](#auto-log-màn-hình)
  - [Dio Interceptor](#dio-interceptor)
  - [Ẩn trên Production](#ẩn-trên-production)
- [AI Prompt](#ai-prompt)
- [Cấu hình](#cấu-hình)

---

## Cài đặt

### Cách 1 — Copy vào source

Phù hợp khi muốn chỉnh sửa trực tiếp package hoặc không dùng Git.

**1.** Copy thư mục `app_logger/` vào workspace cùng cấp với dự án:

```
<workspace>/
├── app_logger/        ← package (copy vào đây)
└── my_app/            ← dự án Flutter của bạn
    └── pubspec.yaml
```

**2.** Khai báo `path` dependency trong `my_app/pubspec.yaml`:

```yaml
dependencies:
  flutter:
    sdk: flutter
  app_logger:
    path: ../app_logger   # đường dẫn tương đối đến thư mục package
```

**3.** Chạy:

```bash
flutter pub get
```

---

### Cách 2 — Git dependency

Phù hợp khi package được host trên GitHub, không cần copy thủ công. Mỗi lần có cập nhật chỉ cần chạy `flutter pub upgrade`.

**Lấy từ nhánh `1.0.0`:**

```yaml
dependencies:
  flutter:
    sdk: flutter
  app_logger:
    git:
      url: https://github.com/<your-org>/app_logger.git
      ref: 1.0.0
```

**Ghim một commit cụ thể (khuyến nghị cho production):**

```yaml
dependencies:
  flutter:
    sdk: flutter
  app_logger:
    git:
      url: https://github.com/<your-org>/app_logger.git
      ref: a1b2c3d4   # commit hash
```

**Nếu package nằm trong subdirectory của mono-repo:**

```yaml
dependencies:
  app_logger:
    git:
      url: https://github.com/<your-org>/monorepo.git
      path: packages/app_logger
      ref: 1.0.0
```

Chạy:

```bash
flutter pub get
# Để cập nhật lên commit mới nhất:
flutter pub upgrade app_logger
```

---

**Import (giống nhau cho cả 2 cách):**

```dart
import 'package:app_logger/app_logger.dart';

// Singleton dùng xuyên suốt app
final logger = LoggerManager.instance;
```

---

## Khởi động

Gọi `init()` một lần duy nhất trong `main()`, trước `runApp()`:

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

`init()` tự động:

| | Hành động |
|:---:|:---|
| **Dọn dẹp** | Xóa log cũ hơn **2 ngày**, cắt về tối đa **1000 bản ghi** |
| **Flutter hook** | `FlutterError.onError` → ghi toàn bộ lỗi framework |
| **Platform hook** | `PlatformDispatcher.onError` → ghi lỗi native |

---

## API Reference

### `info`

Dùng cho hành động người dùng và sự kiện thông thường.

```dart
// Signature
logger.info(String message, {String? data, String? category});
```

```dart
// Demo — Auth
logger.info('Login success: john_doe',        category: 'Auth');
logger.info('Logout',                          category: 'Auth');

// Demo — Navigation
logger.info('Open: HomeScreen',                category: 'Navigation');
logger.info('Back: ProfileScreen',             category: 'Navigation');

// Demo — Data
logger.info('Load products: page=2 count=20', category: 'Data');
logger.info('Add to cart: id=42 qty=3',        category: 'Cart');

// Demo — UI
logger.info('Tap: CheckoutButton',             category: 'UI');
logger.info('Submit: RegisterForm',
    data: 'fields=5 valid=true',              category: 'UI');
```

---

### `warning`

Dùng cho tình huống bất thường nhưng chưa gây lỗi.

```dart
// Signature
logger.warning(String message, {String? data, String? category});
```

```dart
// Demo — Performance
logger.warning('Response chậm: 820ms',
    data: 'url=/api/products threshold=500ms', category: 'Performance');

// Demo — Network
logger.warning('Retry attempt 2/3',
    data: 'url=/api/orders',                  category: 'Network');

// Demo — Auth
logger.warning('Token hết hạn sau 5 phút',   category: 'Auth');

// Demo — Cache
logger.warning('Cache miss: user_profile_42', category: 'Cache');

// Demo — Data
logger.warning('Trường `discount` bị null — dùng fallback 0',
    data: 'orderId=99',                        category: 'Data');
```

---

### `error`

Dùng cho lỗi đã được bắt và xử lý (không có stacktrace).

```dart
// Signature
logger.error(String message, {String? data, String? category});
```

```dart
// Demo — API
logger.error('404 GET /api/products/999',
    data: '{"message":"Not found"}',          category: 'API');
logger.error('500 POST /api/orders',
    data: '{"message":"Internal server error"}', category: 'API');

// Demo — Parser
logger.error('Parse failed: field=createdAt',
    data: 'value="not-a-date"',               category: 'Parser');

// Demo — Form
logger.error('Validate: email — sai định dạng', category: 'Form');
logger.error('Validate: phone — thiếu 10 số',   category: 'Form');

// Demo — Data
logger.error('Not found: productId=999',      category: 'Data');
```

---

### `exception`

Dùng trong `catch` block — tự động lưu kèm stacktrace đầy đủ.

```dart
// Signature
logger.exception(Object error, StackTrace stack, {String? category});
```

```dart
// Demo — Network
Future<List<Product>> fetchProducts() async {
  try {
    final response = await dio.get('/api/products');
    return (response.data as List).map(Product.fromJson).toList();
  } catch (e, stack) {
    await logger.exception(e, stack, category: 'ProductRepository');
    return [];
  }
}

// Demo — JSON parse
Future<User?> parseUser(String json) async {
  try {
    return User.fromJson(jsonDecode(json));
  } catch (e, stack) {
    await logger.exception(e, stack, category: 'UserParser');
    return null;
  }
}

// Demo — Database
Future<void> saveOrder(Order order) async {
  try {
    await db.insert('orders', order.toMap());
  } catch (e, stack) {
    await logger.exception(e, stack, category: 'OrderDao');
    rethrow;
  }
}
```

---

### `apiRequest` / `apiResponse`

Log HTTP request/response dưới dạng curl. **Tự động mask** các field nhạy cảm — không cần xử lý thủ công.

```dart
// Signature
logger.apiRequest({
  required String method,
  required String url,
  Map<String, dynamic>? headers,
  Map<String, dynamic>? body,
});

logger.apiResponse({
  required String url,
  required int statusCode,
  dynamic body,
  Duration? duration,
});
```

```dart
// Demo — Login
Future<void> login(String username, String password) async {
  final sw = Stopwatch()..start();

  await logger.apiRequest(
    method:  'POST',
    url:     'https://api.example.com/v1/auth/login',
    headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
    body:    {'username': username, 'password': password, 'otp': otp},
    // password, otp bị tự động che → ***
  );

  final res = await dio.post('/v1/auth/login',
      data: {'username': username, 'password': password});
  sw.stop();

  await logger.apiResponse(
    url:        'https://api.example.com/v1/auth/login',
    statusCode: res.statusCode!,
    body:       res.data,
    duration:   sw.elapsed,
  );
}
```

Log được lưu dạng curl — paste thẳng vào terminal để replay:

```bash
# REQUEST
curl -X POST \
  'https://api.example.com/v1/auth/login' \
  -H 'Content-Type: application/json' \
  -H 'Authorization: ***' \
  -d '{"username":"john_doe","password":"***","otp":"***"}'

# RESPONSE  200  (342ms)
{"access_token":"***","expires_in":3600}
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

### `clearAll`

Xóa toàn bộ log khỏi database.

```dart
// Signature
Future<void> clearAll();
```

```dart
// Demo — khi đăng xuất
Future<void> logout() async {
  await authService.revokeToken();
  logger.info('Logout: $username', category: 'Auth');
  await logger.clearAll();   // xóa log trước khi người dùng tiếp theo đăng nhập
  router.go('/login');
}

// Demo — khi đổi tài khoản
Future<void> switchAccount(String newUserId) async {
  await logger.clearAll();
  await authService.loginAs(newUserId);
}
```

---

### `openViewer`

Mở Log Viewer — **kiểm tra flag `ENABLE_LOG_VIEW`** trước khi mở. An toàn để gọi trên production.

```dart
// Signature
void openViewer(BuildContext context);
```

```dart
// Demo — secret gesture (tap 7× vào logo trong 3 giây)
LogTriggerWidget(
  child: Image.asset('assets/images/logo.png'),
  // tự gọi openViewer() khi trigger
)

// Demo — menu trong debug build
if (kDebugMode)
  ListTile(
    leading: const Icon(Icons.bug_report),
    title: const Text('App Logs'),
    onTap: () => LoggerManager.instance.openViewer(context),
  ),

// Demo — build flag
if (LogConfig.enableLogView)
  ElevatedButton(
    onPressed: () => LoggerManager.instance.openViewer(context),
    child: const Text('Xem log'),
  ),
```

Build flag để bật Viewer:

```bash
flutter run   --dart-define=ENABLE_LOG_VIEW=true
flutter build apk --dart-define=ENABLE_LOG_VIEW=true
```

---

### `pushViewer`

Mở Log Viewer — **không kiểm tra flag**, ứng dụng tự kiểm soát quyền truy cập.

```dart
// Signature
void pushViewer(BuildContext context);
```

```dart
// Demo — role-based access trong Settings screen
ListTile(
  title: const Text('Developer Logs'),
  subtitle: const Text('Chỉ hiển thị với Developer / QA'),
  onTap: () {
    if (currentUser.role == 'DEVELOPER' || currentUser.role == 'QA') {
      LoggerManager.instance.pushViewer(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không có quyền truy cập')),
      );
    }
  },
)

// Demo — admin panel
Future<void> openAdminLogs(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => const AlertDialog(
      title: Text('Xác nhận'),
      content: Text('Bạn sắp xem log hệ thống.'),
    ),
  );
  if (confirmed == true) {
    LoggerManager.instance.pushViewer(context);
  }
}
```

**Tính năng của Log Viewer:**

| Tính năng | Chi tiết |
|:---|:---|
| Tìm kiếm | Realtime in-memory, không query lại DB |
| Filter | Theo level với badge số lượng: `ALL 20 · I 5 · W 2 · E 1 · X 0 · A 12` |
| Pull-to-refresh | Làm mới danh sách |
| Tap | Xem chi tiết — `SelectableText`, bôi đen và copy được |
| Long-press | Copy nhanh toàn bộ entry |
| API detail | Hiển thị dạng curl trong màn hình chi tiết |
| AppBar | Nút Share và Clear |

---

### `shareLog`

Xuất toàn bộ log ra file `.txt` mã hóa AES-256-CBC và mở share sheet.

```dart
// Signature
Future<void> shareLog();
```

```dart
// Demo — nút trong Log Viewer hoặc Settings
ElevatedButton.icon(
  icon: const Icon(Icons.share),
  label: const Text('Gửi log cho dev'),
  onPressed: () async {
    await LoggerManager.instance.shareLog();
    // Share sheet tự hiện lên
    // File: app_logs_20260609_091500.txt
  },
)

// Demo — gửi log tự động khi crash (sau khi khởi động lại)
Future<void> checkAndShareCrashLog(BuildContext context) async {
  if (await CrashDetector.hasPendingCrash()) {
    final share = await showDialog<bool>(...);
    if (share == true) {
      await LoggerManager.instance.shareLog();
    }
  }
}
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

## Recipes

### Auto-log màn hình

```dart
class AppLogObserver extends NavigatorObserver {
  @override
  void didPush(Route r, Route? p) =>
      LoggerManager.instance.info('Open: ${r.settings.name}', category: 'Navigation');

  @override
  void didPop(Route r, Route? p) =>
      LoggerManager.instance.info('Back: ${r.settings.name}', category: 'Navigation');
}

MaterialApp(
  navigatorObservers: [AppLogObserver()],
)
```

---

### Dio Interceptor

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

final dio = Dio()..interceptors.add(AppLogInterceptor());
```

---

### Ẩn trên Production

| Cách | Mô tả | Phù hợp |
|:---|:---|:---|
| **Build flag** | Tree-shake toàn bộ Viewer khỏi binary | Production APK/IPA |
| **Secret gesture** | Tap 7× vào widget bất kỳ trong 3 giây | Dev / QA trên thiết bị thật |
| **Role check** | `pushViewer` + kiểm tra role từ server | Internal tools / admin |

**Build flag (khuyến nghị):**

```bash
# Viewer tồn tại trong binary
flutter run   --dart-define=ENABLE_LOG_VIEW=true
flutter build apk --dart-define=ENABLE_LOG_VIEW=true

# Viewer bị loại hoàn toàn (mặc định)
flutter build apk
flutter build ipa
```

**Secret gesture:**

```dart
// Tap 7× vào logo trong 3 giây → mở Viewer
LogTriggerWidget(
  child: Image.asset('assets/images/logo.png'),
)
```

---

## AI Prompt

Paste prompt sau vào Claude / ChatGPT sau khi đã thêm package vào dự án:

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

━━━ ERROR — lỗi đã xử lý ━━━
Dùng: logger.error(message, data: '...', category: '...')
Áp dụng khi:
  - API trả về HTTP error (4xx/5xx) → error('$status $url', data: body, category: 'API')
  - Parse dữ liệu thất bại → error('Parse: $field', category: 'Parser')
  - Validation thất bại → error('Validate: $field — $reason', category: 'Form')

━━━ EXCEPTION — exception có stacktrace ━━━
Dùng: logger.exception(e, stack, category: '...')
Bắt buộc trong MỌI catch block.
Category = tên class hoặc module đang xử lý.

━━━ API — PHẢI dùng apiRequest + apiResponse ━━━
Dùng Stopwatch để đo duration.
  TRƯỚC request: logger.apiRequest(method, url, headers, body)
  SAU response:  logger.apiResponse(url, statusCode, body, duration)
  KHÔNG cần mask thủ công — package tự mask các field nhạy cảm.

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

| Key | Mặc định | Dart define | Mô tả |
|:---|:---:|:---|:---|
| `ENABLE_LOG` | `true` | `--dart-define=ENABLE_LOG=false` | Bật/tắt toàn bộ module |
| `ENABLE_LOG_VIEW` | `false` | `--dart-define=ENABLE_LOG_VIEW=true` | Bật/tắt Log Viewer |
| `maxLogs` | `1000` | — | Số bản ghi tối đa |
| `retentionDays` | `2` | — | Số ngày lưu log |
