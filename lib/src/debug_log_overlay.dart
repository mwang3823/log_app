import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'debug_logger.dart';

/// Nút bug nổi, kéo-thả; bấm để bung panel log realtime.
///
/// Phải đặt trong một [Stack]. Để nhúng nhanh dùng [DebugLogOverlayHost].
class DebugLogOverlayView extends StatefulWidget {
  const DebugLogOverlayView({
    super.key,
    this.title = 'DEBUG LOG',
    this.accentColor = const Color(0xFF00FF88),
    this.initialPosition = const Offset(16, 200),
    this.panelHeightFactor = 0.55,
    this.highlightKeywords = const ['noti', 'token', 'FirebaseMessaging'],
  });

  /// Tiêu đề panel.
  final String title;

  /// Màu nhấn (icon, viền, dòng chứa keyword).
  final Color accentColor;

  /// Vị trí ban đầu của nút bug.
  final Offset initialPosition;

  /// Chiều cao panel theo tỉ lệ màn hình (0..1).
  final double panelHeightFactor;

  /// Các từ khóa khiến dòng log được tô màu nhấn.
  final List<String> highlightKeywords;

  @override
  State<DebugLogOverlayView> createState() => _DebugLogOverlayViewState();
}

class _DebugLogOverlayViewState extends State<DebugLogOverlayView> {
  bool _expanded = false;
  late Offset _btnPosition = widget.initialPosition;

  @override
  Widget build(BuildContext context) {
    if (_expanded) return _buildPanel();
    return Positioned(
      left: _btnPosition.dx,
      top: _btnPosition.dy,
      child: GestureDetector(
        onTap: () => setState(() => _expanded = true),
        onPanUpdate: (details) {
          final size = MediaQuery.of(context).size;
          setState(() {
            _btnPosition = Offset(
              (_btnPosition.dx + details.delta.dx).clamp(0.0, size.width - 48),
              (_btnPosition.dy + details.delta.dy).clamp(0.0, size.height - 48),
            );
          });
        },
        child: _fab(),
      ),
    );
  }

  Widget _fab() => Container(
        width: 44,
        height: 44,
        decoration: const BoxDecoration(
          color: Color(0xDD000000),
          shape: BoxShape.circle,
        ),
        child: Icon(Icons.bug_report, color: widget.accentColor, size: 22),
      );

  Widget _buildPanel() {
    final size = MediaQuery.of(context).size;
    final top = MediaQuery.of(context).padding.top + 8;
    return Positioned(
      left: 8,
      top: top,
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: size.width - 16,
          height: size.height * widget.panelHeightFactor,
          decoration: BoxDecoration(
            color: const Color(0xEE0A0A0A),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: widget.accentColor.withValues(alpha: 0.53)),
          ),
          child: Column(
            children: [
              _buildHeader(),
              Divider(color: widget.accentColor.withValues(alpha: 0.27), height: 1),
              Expanded(child: _buildLogList()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(Icons.bug_report, color: widget.accentColor, size: 16),
            const SizedBox(width: 6),
            Text(
              widget.title,
              style: TextStyle(
                color: widget.accentColor,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Spacer(),
            GestureDetector(
              onTap: () => DebugLogger.instance.clear(),
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.delete_outline, color: Color(0xFFFF6600), size: 18),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => setState(() => _expanded = false),
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.close, color: Colors.white54, size: 18),
              ),
            ),
          ],
        ),
      );

  void _copyLine(String text) {
    Clipboard.setData(ClipboardData(text: text));
    // ignore: use_build_context_synchronously
    if (!mounted) return;
    final overlay = Overlay.of(context);
    final entry = OverlayEntry(
      builder: (_) => Positioned(
        bottom: MediaQuery.of(context).padding.bottom + 12,
        left: 24,
        right: 24,
        child: IgnorePointer(
          child: Material(
            color: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xDD1B1B1B),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: widget.accentColor.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.check_circle, color: widget.accentColor, size: 15),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Copied',
                      style: TextStyle(color: widget.accentColor, fontSize: 11),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(entry);
    Future.delayed(const Duration(milliseconds: 900), entry.remove);
  }

  Widget _buildLogList() => StreamBuilder<List<String>>(
        stream: DebugLogger.instance.stream,
        initialData: DebugLogger.instance.logs,
        builder: (_, snapshot) {
          final logs = snapshot.data ?? const [];
          if (logs.isEmpty) {
            return const Center(
              child: Text('No logs',
                  style: TextStyle(color: Colors.white38, fontSize: 11)),
            );
          }
          return ListView.builder(
            reverse: true,
            padding: const EdgeInsets.all(8),
            itemCount: logs.length,
            itemBuilder: (_, i) {
              final log = logs[logs.length - 1 - i];
              final isHit = widget.highlightKeywords.any((k) => log.contains(k));
              return GestureDetector(
                onLongPress: () => _copyLine(log),
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 1),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: isHit
                        ? widget.accentColor.withValues(alpha: 0.07)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          log,
                          style: TextStyle(
                            color: isHit ? widget.accentColor : Colors.white60,
                            fontSize: 10,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => _copyLine(log),
                        child: Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Icon(
                            Icons.copy,
                            size: 12,
                            color: isHit
                                ? widget.accentColor.withValues(alpha: 0.5)
                                : Colors.white24,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      );
}

/// Bọc [child] và vẽ [DebugLogOverlayView] lên trên. Dùng trong `MaterialApp.builder`:
///
/// ```dart
/// MaterialApp(
///   builder: (context, child) => DebugLogOverlayHost(child: child),
/// );
/// ```
class DebugLogOverlayHost extends StatelessWidget {
  const DebugLogOverlayHost({
    super.key,
    required this.child,
    this.enabled,
    this.overlay = const DebugLogOverlayView(),
  });

  /// Cây widget gốc (`child` từ `MaterialApp.builder`).
  final Widget? child;

  /// Bật/tắt overlay. `null` → dùng [kDebugMode].
  final bool? enabled;

  /// Overlay tùy biến (màu, vị trí, keyword...).
  final DebugLogOverlayView overlay;

  @override
  Widget build(BuildContext context) {
    final show = enabled ?? kDebugMode;
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        child ?? const SizedBox.shrink(),
        if (show) overlay,
      ],
    );
  }
}
