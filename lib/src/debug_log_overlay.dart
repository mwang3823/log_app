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
                onLongPress: () => Clipboard.setData(ClipboardData(text: log)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 1.5),
                  child: Text(
                    log,
                    style: TextStyle(
                      color: isHit ? widget.accentColor : Colors.white60,
                      fontSize: 10,
                      fontFamily: 'monospace',
                    ),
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
