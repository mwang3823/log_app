// Example app cho thư viện log_app — implement TOÀN BỘ chức năng kèm công tắc bật/tắt.
//
// Chạy:          flutter run
// Mở viewer ẩn:  flutter run --dart-define=ENABLE_LOG_VIEW=true
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:log_app/log_app.dart';

const _bg = Color(0xFF0D1117);
const _surface = Color(0xFF161B22);
const _border = Color(0xFF30363D);
const _accent = Color(0xFF58A6FF);

// ── Cờ runtime, chia sẻ toàn app ─────────────────────────────────────────────
/// Bật/tắt overlay debug nổi mà không cần rebuild thủ công.
final ValueNotifier<bool> overlayEnabled = ValueNotifier<bool>(true);

void main() {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      await LoggerManager.instance.init();
      runApp(const DemoApp());
    },
    (error, stack) =>
        LoggerManager.instance.exception(error, stack, category: 'ZoneError'),
  );
}

class DemoApp extends StatelessWidget {
  const DemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'log_app demo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: _bg,
        colorScheme: const ColorScheme.dark(primary: _accent, surface: _surface),
        appBarTheme: const AppBarTheme(
          backgroundColor: _surface,
          foregroundColor: Colors.white70,
          elevation: 0,
        ),
        bottomNavigationBarTheme: const BottomNavigationBarThemeData(
          backgroundColor: _surface,
          selectedItemColor: _accent,
          unselectedItemColor: Colors.white30,
        ),
        switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected) ? _accent : Colors.white38),
          trackColor: WidgetStateProperty.resolveWith((s) => s
              .contains(WidgetState.selected)
              ? _accent.withValues(alpha: 0.4)
              : Colors.white10),
        ),
      ),
      navigatorObservers: [_LogNavObserver()],
      // Overlay bật/tắt theo `overlayEnabled` (vẫn tôn trọng kDebugMode mặc định).
      builder: (context, child) => ValueListenableBuilder<bool>(
        valueListenable: overlayEnabled,
        builder: (_, on, _) => DebugLogOverlayHost(
          enabled: on,
          overlay: const DebugLogOverlayView(
            title: 'LOG_APP DEBUG',
            highlightKeywords: ['token', 'noti', 'ERROR', 'EXCEPTION', 'API'],
          ),
          child: child,
        ),
      ),
      home: const _Shell(),
    );
  }
}

class _LogNavObserver extends NavigatorObserver {
  @override
  void didPush(Route r, Route? p) => LoggerManager.instance
      .info('Open: ${r.settings.name ?? r.runtimeType}', category: 'Navigation');
  @override
  void didPop(Route r, Route? p) => LoggerManager.instance
      .info('Back: ${r.settings.name ?? r.runtimeType}', category: 'Navigation');
}

// ── Shell (Bottom Navigation) ────────────────────────────────────────────────

class _Shell extends StatefulWidget {
  const _Shell();

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  // Cờ runtime do example kiểm soát (gate mở viewer).
  bool _allowViewer = true;
  bool _logPanelOpen = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'log_app demo',
          style: TextStyle(
              color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.ios_share, size: 19, color: Colors.white38),
            tooltip: 'Share (encrypted)',
            onPressed: LoggerManager.instance.shareLog,
          ),
          // tap 7× để mở viewer ẩn (cần ENABLE_LOG_VIEW=true)
          LogTriggerWidget(
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Icon(Icons.radar, color: Colors.white24, size: 20),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            flex: _logPanelOpen ? 3 : 1,
            child: _DemoTab(
              allowViewer: _allowViewer,
              onAllowViewerChanged: (v) => setState(() => _allowViewer = v),
            ),
          ),
          // ── Toggle bar: tap để mở/đóng Log Viewer ──────────────
          GestureDetector(
            onTap: () => setState(() => _logPanelOpen = !_logPanelOpen),
            child: Container(
              color: _surface,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  const Icon(Icons.receipt_long_outlined,
                      color: Colors.white30, size: 15),
                  const SizedBox(width: 8),
                  const Text(
                    'LOG VIEWER',
                    style: TextStyle(
                      color: Colors.white38,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    _logPanelOpen
                        ? Icons.keyboard_arrow_down
                        : Icons.keyboard_arrow_up,
                    color: Colors.white30,
                    size: 18,
                  ),
                ],
              ),
            ),
          ),
          Container(height: 1, color: _border),
          if (_logPanelOpen)
            Expanded(
              flex: 2,
              child: LogViewerScreen(
                embedded: true,
                onShare: LoggerManager.instance.shareLog,
                onClear: LoggerManager.instance.clearAll,
              ),
            ),
        ],
      ),
    );
  }
}

// ── Control panel tab ─────────────────────────────────────────────────────────

class _DemoTab extends StatefulWidget {
  final bool allowViewer;
  final ValueChanged<bool> onAllowViewerChanged;
  const _DemoTab({required this.allowViewer, required this.onAllowViewerChanged});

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
    setState(() {
      _busy = true;
      _lastAction = label;
    });
    try {
      await fn();
    } finally {
      await _refresh();
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(msg),
        duration: const Duration(seconds: 1),
        backgroundColor: _surface,
      ));

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        _statusCard(),
        const SizedBox(height: 12),
        _flagsCard(),
        const SizedBox(height: 4),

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
          _item('Throw RangeError (có stacktrace)', Icons.bug_report_outlined,
              _actException),
          _item('SocketException (network)', Icons.wifi_off_outlined, _actNetwork),
        ]),

        _section('API — dạng curl', const Color(0xFF3FB950), [
          _item('POST /login (password & token masked)', Icons.http, _actApiLogin),
          _item('GET /products + response 200', Icons.cloud_done_outlined,
              _actApiProducts),
          _item('POST /payment (CCCD + bank masked)', Icons.payment_outlined,
              _actApiPayment),
        ]),

        _section('Overlay nổi', const Color(0xFF00FF88), [
          _item('dlog() — đẩy 1 dòng (chứa "token")', Icons.terminal,
              () => _pushDlog()),
          _item('Xóa log overlay', Icons.delete_outline,
              () => _clearOverlay()),
        ]),

        _section('Share & mã hóa (AES-256-CBC)', const Color(0xFFE3B341), [
          _item('Xem nội dung đã mã hóa + giải mã', Icons.lock_outline,
              _showEncryptedPreview),
          _item('Share log (mã hóa AES)', Icons.ios_share,
              () => _run('share', _log.shareLog)),
        ]),

        _section('Actions', Colors.white30, [
          _item('Tạo 10 log nhanh', Icons.bolt, _actBatch),
          _item('Xóa toàn bộ log', Icons.delete_sweep_outlined,
              () => _run('clear', _log.clearAll)),
          _item('Mở Log Viewer (pushViewer)', Icons.open_in_new, _openViewer),
        ]),

        const SizedBox(height: 10),
        const Center(
          child: Text(
            'Nút bug 🐞 góc màn hình = overlay realtime (kéo-thả, bấm để mở).\n'
            'Tap 7× icon radar trên AppBar → openViewer (cần ENABLE_LOG_VIEW=true).',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white12, fontSize: 10),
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
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$_count log đang lưu',
                      style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  Row(children: [
                    _flagChip('ENABLE_LOG', LogConfig.enabled),
                    const SizedBox(width: 6),
                    _flagChip('ENABLE_LOG_VIEW', LogConfig.enableLogView),
                  ]),
                  if (_lastAction != null)
                    Text('Last: $_lastAction',
                        style: const TextStyle(color: Colors.white30, fontSize: 10)),
                ],
              ),
            ),
            if (_busy)
              const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white24))
            else
              GestureDetector(
                onTap: _refresh,
                child: const Icon(Icons.refresh, color: Colors.white24, size: 18),
              ),
          ],
        ),
      );

  Widget _flagChip(String label, bool on) => Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          color: (on ? const Color(0xFF3FB950) : Colors.white24)
              .withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
              color: (on ? const Color(0xFF3FB950) : Colors.white24)
                  .withValues(alpha: 0.5)),
        ),
        child: Text('$label=${on ? 'on' : 'off'}',
            style: TextStyle(
                color: on ? const Color(0xFF3FB950) : Colors.white38,
                fontSize: 9,
                fontWeight: FontWeight.w600)),
      );

  // ── Flags card (công tắc runtime) ─────────────────────────────────────────────
  Widget _flagsCard() => Container(
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _border),
        ),
        margin: const EdgeInsets.only(bottom: 12),
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(14, 10, 14, 2),
              child: Row(children: [
                Icon(Icons.tune, color: Colors.white38, size: 15),
                SizedBox(width: 8),
                Text('CỜ RUNTIME',
                    style: TextStyle(
                        color: Colors.white38,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6)),
              ]),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: overlayEnabled,
              builder: (_, on, _) => _switch(
                'Overlay debug nổi',
                'Hiện nút bug 🐞 + panel log realtime',
                Icons.bug_report_outlined,
                on,
                (v) => overlayEnabled.value = v,
              ),
            ),
            _div(),
            _switch(
              'Mirror log ra console',
              'Đồng thời in mỗi entry bằng debugPrint',
              Icons.desktop_windows_outlined,
              DebugLogger.instance.mirrorToConsole,
              (v) => setState(() => DebugLogger.instance.mirrorToConsole = v),
            ),
            _div(),
            _switch(
              'Che dữ liệu nhạy cảm',
              'Mask password/token/cccd… trong log API',
              Icons.shield_outlined,
              _log.maskSensitive,
              (v) => setState(() => _log.maskSensitive = v),
            ),
            _div(),
            _switch(
              'Cho phép mở Viewer',
              'Gate nút "Mở Log Viewer" bên dưới',
              Icons.lock_open_outlined,
              widget.allowViewer,
              widget.onAllowViewerChanged,
            ),
          ],
        ),
      );

  Widget _switch(String title, String subtitle, IconData icon, bool value,
          ValueChanged<bool> onChanged) =>
      SwitchListTile(
        value: value,
        onChanged: onChanged,
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
        secondary: Icon(icon, color: Colors.white38, size: 19),
        title: Text(title,
            style: const TextStyle(color: Colors.white70, fontSize: 13)),
        subtitle: Text(subtitle,
            style: const TextStyle(color: Colors.white24, fontSize: 10)),
      );

  Widget _div() => Divider(height: 1, color: _border, indent: 14, endIndent: 14);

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
                  if (i.isOdd) {
                    return Divider(height: 1, color: _border, indent: 44);
                  }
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
                      style:
                          const TextStyle(color: Colors.white60, fontSize: 13))),
              const Icon(Icons.chevron_right, color: Colors.white12, size: 15),
            ],
          ),
        ),
      );

  // ── Overlay actions ──────────────────────────────────────────────────────────
  void _pushDlog() {
    dlog('Push token to server: platform=ios id=${Random().nextInt(9999)}');
    _toast('Đã đẩy 1 dòng vào overlay');
  }

  void _clearOverlay() {
    DebugLogger.instance.clear();
    _toast('Đã xóa log overlay');
  }

  void _openViewer() {
    if (!widget.allowViewer) {
      _toast('Đã tắt cờ "Cho phép mở Viewer"');
      return;
    }
    LoggerManager.instance.pushViewer(context);
  }

  // ── Share & mã hóa ─────────────────────────────────────────────────────────
  Future<void> _showEncryptedPreview() async {
    final export = await _log.buildEncryptedExport();
    if (!mounted) return;
    if (export == null) {
      _toast('Chưa có log để mã hóa');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EncryptedSheet(
        encrypted: export,
        decrypt: () => _log.decryptExport(export),
      ),
    );
  }

  // ── INFO actions ─────────────────────────────────────────────────────────────
  Future<void> _actLogin() => _run('info:login',
      () => _log.info('Login success: demo_user', category: 'Auth'));

  Future<void> _actOpenScreen() => _run('info:screen',
      () => _log.info('Open: ProfileScreen', category: 'Navigation'));

  Future<void> _actRefresh() => _run('info:refresh',
      () => _log.info('Refresh products page=1 size=20', category: 'Data'));

  Future<void> _actSubmit() => _run(
      'info:submit',
      () => _log.info('Submit: RegisterForm',
          data: 'fields=5 valid=true', category: 'UI'));

  // ── WARNING actions ──────────────────────────────────────────────────────────
  Future<void> _actSlowApi() => _run('warning:slow', () async {
        final ms = 500 + Random().nextInt(600);
        await _log.warning('Response chậm: ${ms}ms',
            category: 'Performance',
            data: 'url=/api/v1/dashboard threshold=500ms actual=${ms}ms');
      });

  Future<void> _actCacheMiss() => _run('warning:cache',
      () => _log.warning('Cache miss: user_profile_42', category: 'Cache'));

  Future<void> _actTokenExpiring() => _run(
      'warning:token',
      () => _log.warning('Access token hết hạn sau 4 phút',
          category: 'Auth',
          data:
              'expires_at=${DateTime.now().add(const Duration(minutes: 4)).toIso8601String()}'));

  // ── ERROR actions ────────────────────────────────────────────────────────────
  Future<void> _actApiError() => _run(
      'error:422',
      () => _log.error('422 /api/v1/register',
          category: 'API',
          data: '{"field":"email","reason":"already_taken"}'));

  Future<void> _actParseError() => _run(
      'error:parse',
      () => _log.error('Parse failed: field=birthday value="not-a-date"',
          category: 'Parser'));

  Future<void> _actValidation() => _run('error:validation',
      () => _log.error('Validate: phone format invalid', category: 'Form'));

  // ── EXCEPTION actions ────────────────────────────────────────────────────────
  Future<void> _actException() => _run('exception:range', () async {
        try {
          // ignore: unused_local_variable
          final x = <int>[][999];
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
        await _log.warning('Stock thấp: product_id=5 remaining=3',
            category: 'Inventory');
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

// ── Bottom sheet: ciphertext + giải mã kiểm chứng ────────────────────────────

class _EncryptedSheet extends StatefulWidget {
  final String encrypted;
  final String Function() decrypt;
  const _EncryptedSheet({required this.encrypted, required this.decrypt});

  @override
  State<_EncryptedSheet> createState() => _EncryptedSheetState();
}

class _EncryptedSheetState extends State<_EncryptedSheet> {
  String? _plain;

  void _toggle() {
    setState(() => _plain = _plain == null ? widget.decrypt() : null);
  }

  void _copy(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$label copied'),
        duration: const Duration(seconds: 1),
        backgroundColor: _surface));
  }

  @override
  Widget build(BuildContext context) {
    final showingPlain = _plain != null;
    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, ctrl) => Container(
        decoration: const BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
        ),
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.symmetric(vertical: 10),
              width: 32,
              height: 4,
              decoration: BoxDecoration(
                  color: Colors.white24, borderRadius: BorderRadius.circular(2)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Icon(showingPlain ? Icons.lock_open : Icons.lock,
                      color: const Color(0xFFE3B341), size: 18),
                  const SizedBox(width: 8),
                  Text(
                    showingPlain ? 'PLAINTEXT (đã giải mã)' : 'CIPHERTEXT (AES-256-CBC)',
                    style: const TextStyle(
                        color: Color(0xFFE3B341),
                        fontWeight: FontWeight.bold,
                        fontSize: 13),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.copy, size: 16, color: Colors.white38),
                    tooltip: 'Copy',
                    onPressed: () => _copy(_plain ?? widget.encrypted,
                        showingPlain ? 'Plaintext' : 'Ciphertext'),
                  ),
                ],
              ),
            ),
            Container(height: 1, color: _border),
            Expanded(
              child: SingleChildScrollView(
                controller: ctrl,
                padding: const EdgeInsets.all(16),
                child: SelectableText(
                  _plain ?? widget.encrypted,
                  style: TextStyle(
                      color: showingPlain
                          ? const Color(0xFF3FB950)
                          : const Color(0xDEFFFFFF),
                      fontSize: 11,
                      fontFamily: 'monospace',
                      height: 1.5),
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                        backgroundColor:
                            const Color(0xFFE3B341).withValues(alpha: 0.18),
                        foregroundColor: const Color(0xFFE3B341)),
                    icon: Icon(showingPlain ? Icons.lock : Icons.lock_open),
                    label: Text(showingPlain
                        ? 'Mã hóa lại'
                        : 'Giải mã để kiểm chứng round-trip'),
                    onPressed: _toggle,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
