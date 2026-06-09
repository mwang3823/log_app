import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:app_logger/app_logger.dart';

const _bg      = Color(0xFF0D1117);
const _surface = Color(0xFF161B22);
const _border  = Color(0xFF30363D);

// ── Entry point ──────────────────────────────────────────────────────────────

void main() {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      await LoggerManager.instance.init();
      runApp(const DemoApp());
    },
    (error, stack) => LoggerManager.instance.exception(error, stack, category: 'ZoneError'),
  );
}

// ── App ───────────────────────────────────────────────────────────────────────

class DemoApp extends StatelessWidget {
  const DemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Logger Demo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: _bg,
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF58A6FF),
          surface: _surface,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: _surface,
          foregroundColor: Colors.white70,
          elevation: 0,
        ),
        bottomNavigationBarTheme: const BottomNavigationBarThemeData(
          backgroundColor: _surface,
          selectedItemColor: Color(0xFF58A6FF),
          unselectedItemColor: Colors.white30,
        ),
      ),
      navigatorObservers: [_LogNavObserver()],
      home: const _Shell(),
    );
  }
}

class _LogNavObserver extends NavigatorObserver {
  @override
  void didPush(Route r, Route? p) =>
      LoggerManager.instance.info('Open: ${r.settings.name ?? r.runtimeType}', category: 'Navigation');
  @override
  void didPop(Route r, Route? p) =>
      LoggerManager.instance.info('Back: ${r.settings.name ?? r.runtimeType}', category: 'Navigation');
}

// ── Shell (Bottom Navigation) ────────────────────────────────────────────────

class _Shell extends StatefulWidget {
  const _Shell();

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _tab == 0 ? 'Logger Demo' : 'Logs',
          style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
        ),
        actions: [
          // tap 7× để mở viewer qua secret gesture (ENABLE_LOG_VIEW=true)
          LogTriggerWidget(
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Icon(Icons.radar, color: Colors.white24, size: 20),
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: _tab,
        children: [
          _DemoTab(onOpenViewer: _openViewer),
          LogViewerScreen(
            embedded: true,
            onShare: LoggerManager.instance.shareLog,
            onClear: LoggerManager.instance.clearAll,
          ),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _tab,
        onTap: (i) => setState(() => _tab = i),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.terminal), label: 'Demo'),
          BottomNavigationBarItem(icon: Icon(Icons.receipt_long_outlined), label: 'Logs'),
        ],
      ),
    );
  }

  // pushViewer — mở full-screen viewer, không kiểm tra flag
  void _openViewer() => LoggerManager.instance.pushViewer(context);
}

// ── Demo Tab ──────────────────────────────────────────────────────────────────

class _DemoTab extends StatefulWidget {
  final VoidCallback onOpenViewer;
  const _DemoTab({required this.onOpenViewer});

  @override
  State<_DemoTab> createState() => _DemoTabState();
}

class _DemoTabState extends State<_DemoTab> {
  final _log = LoggerManager.instance;
  int _count = 0;
  bool _busy = false;
  String? _lastAction;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final n = await LogStorage.instance.count();
    if (mounted) setState(() => _count = n);
  }

  Future<void> _run(String label, Future<void> Function() fn) async {
    if (_busy) return;
    setState(() { _busy = true; _lastAction = label; });
    try { await fn(); } finally {
      await _refresh();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        _statusCard(),
        const SizedBox(height: 12),

        _section('INFO — hành động người dùng', const Color(0xFF58A6FF), [
          _item('Login thành công', Icons.login, _actLogin),
          _item('Mở màn hình Profile', Icons.person_outline, _actOpenScreen),
          _item('Refresh dữ liệu', Icons.refresh, _actRefresh),
          _item('Submit form đăng ký', Icons.send_outlined, _actSubmit),
        ]),

        _section('WARNING — bất thường', const Color(0xFFD29922), [
          _item('Response chậm > 500ms', Icons.timer_outlined, _actSlowApi),
          _item('Cache miss', Icons.layers_clear_outlined, _actCacheMiss),
          _item('Token sắp hết hạn', Icons.key_off_outlined, _actTokenExpiring),
        ]),

        _section('ERROR — lỗi xử lý được', const Color(0xFFF85149), [
          _item('API trả về 422', Icons.cloud_off_outlined, _actApiError),
          _item('Parse JSON lỗi', Icons.code_off, _actParseError),
          _item('Validation thất bại', Icons.error_outline, _actValidation),
        ]),

        _section('EXCEPTION', const Color(0xFFBC8CFF), [
          _item('Throw RangeError (có stacktrace)', Icons.bug_report_outlined, _actException),
          _item('SocketException (network)', Icons.wifi_off_outlined, _actNetwork),
        ]),

        _section('API — dạng curl', const Color(0xFF3FB950), [
          _item('POST /login (password & token masked)', Icons.http, _actApiLogin),
          _item('GET /products + response 200', Icons.cloud_done_outlined, _actApiProducts),
          _item('POST /payment (CCCD + bank masked)', Icons.payment_outlined, _actApiPayment),
        ]),

        _section('Actions', Colors.white30, [
          _item('Tạo 10 log nhanh', Icons.bolt, _actBatch),
          _item('Xóa toàn bộ log', Icons.delete_sweep_outlined, () => _run('clear', _log.clearAll)),
          _item('Share log (mã hóa AES)', Icons.share_outlined, () => _run('share', _log.shareLog)),
          _item('Mở Log Viewer (pushViewer)', Icons.open_in_new, () => widget.onOpenViewer()),
        ]),

        const SizedBox(height: 8),
        Center(
          child: Text(
            'Tap 7× vào icon radar trên AppBar → openViewer (cần ENABLE_LOG_VIEW=true)\n'
            'pushViewer không cần flag — ứng dụng tự kiểm soát quyền truy cập',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white12, fontSize: 10),
          ),
        ),
      ],
    );
  }

  // ── Status card ──────────────────────────────────────────────────────────────
  Widget _statusCard() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _border),
        ),
        child: Row(
          children: [
            const Icon(Icons.storage_outlined, color: Colors.white24, size: 18),
            const SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$_count log đang lưu',
                  style: const TextStyle(color: Colors.white70, fontSize: 13)),
              if (_lastAction != null)
                Text('Last: $_lastAction',
                    style: const TextStyle(color: Colors.white30, fontSize: 10)),
            ]),
            const Spacer(),
            if (_busy)
              const SizedBox(
                  width: 16, height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white24))
            else
              GestureDetector(
                onTap: _refresh,
                child: const Icon(Icons.refresh, color: Colors.white24, size: 18),
              ),
          ],
        ),
      );

  // ── Section + item ───────────────────────────────────────────────────────────
  Widget _section(String title, Color accent, List<Widget> items) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 6, left: 2),
              child: Text(
                title,
                style: TextStyle(
                    color: accent.withValues(alpha: 0.8),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _border),
              ),
              child: Column(
                children: List.generate(items.length * 2 - 1, (i) {
                  if (i.isOdd) return Divider(height: 1, color: _border, indent: 44);
                  return items[i ~/ 2];
                }),
              ),
            ),
          ],
        ),
      );

  Widget _item(String label, IconData icon, VoidCallback onTap) => InkWell(
        onTap: _busy ? null : onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(icon, color: Colors.white24, size: 17),
              const SizedBox(width: 12),
              Expanded(
                  child: Text(label,
                      style: const TextStyle(color: Colors.white60, fontSize: 13))),
              const Icon(Icons.chevron_right, color: Colors.white12, size: 15),
            ],
          ),
        ),
      );

  // ── INFO actions ─────────────────────────────────────────────────────────────
  Future<void> _actLogin() => _run('info:login', () =>
      _log.info('Login success: demo_user', category: 'Auth'));

  Future<void> _actOpenScreen() => _run('info:screen', () =>
      _log.info('Open: ProfileScreen', category: 'Navigation'));

  Future<void> _actRefresh() => _run('info:refresh', () =>
      _log.info('Refresh products page=1 size=20', category: 'Data'));

  Future<void> _actSubmit() => _run('info:submit', () =>
      _log.info('Submit: RegisterForm', data: 'fields=5 valid=true', category: 'UI'));

  // ── WARNING actions ──────────────────────────────────────────────────────────
  Future<void> _actSlowApi() => _run('warning:slow', () async {
        final ms = 500 + Random().nextInt(600);
        await _log.warning('Response chậm: ${ms}ms', category: 'Performance',
            data: 'url=/api/v1/dashboard threshold=500ms actual=${ms}ms');
      });

  Future<void> _actCacheMiss() => _run('warning:cache', () =>
      _log.warning('Cache miss: user_profile_42', category: 'Cache'));

  Future<void> _actTokenExpiring() => _run('warning:token', () =>
      _log.warning('Access token hết hạn sau 4 phút', category: 'Auth',
          data: 'expires_at=${DateTime.now().add(const Duration(minutes: 4)).toIso8601String()}'));

  // ── ERROR actions ────────────────────────────────────────────────────────────
  Future<void> _actApiError() => _run('error:422', () =>
      _log.error('422 /api/v1/register', category: 'API',
          data: '{"field":"email","reason":"already_taken"}'));

  Future<void> _actParseError() => _run('error:parse', () =>
      _log.error('Parse failed: field=birthday value="not-a-date"', category: 'Parser'));

  Future<void> _actValidation() => _run('error:validation', () =>
      _log.error('Validate: phone format invalid', category: 'Form'));

  // ── EXCEPTION actions ────────────────────────────────────────────────────────
  Future<void> _actException() => _run('exception:range', () async {
        try {
          final _ = <int>[][999];
        } catch (e, s) {
          await _log.exception(e, s, category: 'Demo');
        }
      });

  Future<void> _actNetwork() => _run('exception:socket', () async {
        try {
          throw const SocketException('Connection refused: api.example.com:443');
        } catch (e, s) {
          await _log.exception(e, s, category: 'Network');
        }
      });

  // ── API (curl) actions ───────────────────────────────────────────────────────
  Future<void> _actApiLogin() => _run('api:login', () async {
        final sw = Stopwatch()..start();
        await _log.apiRequest(
          method: 'POST',
          url: 'https://api.example.com/v1/auth/login',
          headers: {'Content-Type': 'application/json'},
          body: {'username': 'demo', 'password': 'secret123', 'otp': '654321'},
        );
        await Future.delayed(const Duration(milliseconds: 280));
        sw.stop();
        await _log.apiResponse(
          url: 'https://api.example.com/v1/auth/login',
          statusCode: 200,
          body: {
            'access_token': 'eyJhbGciOiJIUzI1NiJ9.payload.sig',
            'refresh_token': 'rt_xK9mN2pQ',
            'user': {'id': 42, 'name': 'Demo User'},
          },
          duration: sw.elapsed,
        );
      });

  Future<void> _actApiProducts() => _run('api:products', () async {
        final sw = Stopwatch()..start();
        await _log.apiRequest(
          method: 'GET',
          url: 'https://api.example.com/v1/products?page=1',
          headers: {'Authorization': 'Bearer user_token_here'},
        );
        await Future.delayed(const Duration(milliseconds: 180));
        sw.stop();
        await _log.apiResponse(
          url: 'https://api.example.com/v1/products',
          statusCode: 200,
          body: {'total': 128, 'items': []},
          duration: sw.elapsed,
        );
      });

  Future<void> _actApiPayment() => _run('api:payment', () async {
        final sw = Stopwatch()..start();
        await _log.apiRequest(
          method: 'POST',
          url: 'https://api.example.com/v1/payment',
          headers: {
            'Authorization': 'Bearer pay_token_secret',
            'Content-Type': 'application/json',
          },
          body: {
            'amount': 500000,
            'account_number': '0123456789',
            'cccd': '079123456789',
            'cvv': '123',
            'card_number': '4111111111111111',
          },
        );
        await Future.delayed(const Duration(milliseconds: 420));
        sw.stop();
        await _log.apiResponse(
          url: 'https://api.example.com/v1/payment',
          statusCode: 200,
          body: {'transaction_id': 'TXN_20260609', 'status': 'success'},
          duration: sw.elapsed,
        );
      });

  // ── Batch ────────────────────────────────────────────────────────────────────
  Future<void> _actBatch() => _run('batch', () async {
        await _log.info('App foreground', category: 'Lifecycle');
        await _log.info('User tapped: ProductCard id=5', category: 'UI');
        await _log.info('Add to cart: product_id=5 qty=2', category: 'Cart');
        await _log.warning('Stock thấp: product_id=5 remaining=3', category: 'Inventory');
        await _log.apiRequest(
            method: 'POST',
            url: 'https://api.example.com/v1/cart',
            body: {'product_id': 5, 'qty': 2});
        await _log.apiResponse(
            url: 'https://api.example.com/v1/cart',
            statusCode: 201,
            duration: const Duration(milliseconds: 155));
        await _log.info('Cart updated', category: 'Cart');
        await _log.warning('Coupon không hợp lệ: SAVE10', category: 'Promotion');
        await _log.error('Voucher hết hạn: NEWUSER', category: 'Promotion');
        await _log.info('Checkout initiated', category: 'Cart');
      });
}

// dart:io mock để demo SocketException không cần import dart:io thực
class SocketException implements Exception {
  final String message;
  const SocketException(this.message);
  @override
  String toString() => 'SocketException: $message';
}
