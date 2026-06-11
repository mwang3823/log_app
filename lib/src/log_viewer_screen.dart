import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'log_entry.dart';
import 'log_storage.dart';

// ── Palette ──────────────────────────────────────────────────────────────────
const _bg = Color(0xFF0D1117);
const _surface = Color(0xFF161B22);
const _border = Color(0xFF30363D);

/// Màn hình xem log đầy đủ: thống kê, tìm kiếm, lọc theo mức, xem chi tiết.
///
/// - Full-screen: mở qua [LoggerManager.openViewer]/[LoggerManager.pushViewer].
/// - Nhúng (`embedded: true`): đặt thẳng vào cây widget (vd 1 tab).
class LogViewerScreen extends StatefulWidget {
  final Future<void> Function()? onShare;
  final Future<void> Function()? onClear;
  final bool embedded;

  const LogViewerScreen({
    this.onShare,
    this.onClear,
    this.embedded = false,
    super.key,
  });

  @override
  State<LogViewerScreen> createState() => _LogViewerScreenState();
}

class _LogViewerScreenState extends State<LogViewerScreen> {
  List<LogEntry> _all = [];
  List<LogEntry> _display = [];
  Map<LogLevel, int> _stats = {};
  bool _loading = true;
  LogLevel? _filter;
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
    _searchCtrl.addListener(_onSearch);
  }

  @override
  void dispose() {
    _searchCtrl.removeListener(_onSearch);
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final all = await LogStorage.instance.queryAll();
    if (!mounted) return;
    _all = all;
    _computeStats();
    _applyFilter();
    setState(() => _loading = false);
  }

  void _computeStats() {
    _stats = {};
    for (final e in _all) {
      _stats[e.level] = (_stats[e.level] ?? 0) + 1;
    }
  }

  void _onSearch() {
    _applyFilter();
    setState(() {});
  }

  void _applyFilter() {
    Iterable<LogEntry> list = _all;
    if (_filter != null) list = list.where((e) => e.level == _filter);
    final q = _searchCtrl.text.trim().toLowerCase();
    if (q.isNotEmpty) {
      list = list.where((e) =>
          e.message.toLowerCase().contains(q) ||
          (e.data?.toLowerCase().contains(q) ?? false) ||
          e.category.toLowerCase().contains(q));
    }
    _display = list.take(500).toList();
  }

  Future<void> _handleClear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _surface,
        title: const Text('Xóa toàn bộ log?', style: TextStyle(color: Colors.white)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Xóa', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (ok == true) {
      await widget.onClear?.call();
      await _load();
    }
  }

  void _showDetail(LogEntry e) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _DetailSheet(entry: e),
      );

  static Color colorOf(LogLevel l) => switch (l) {
        LogLevel.info => const Color(0xFF58A6FF),
        LogLevel.warning => const Color(0xFFD29922),
        LogLevel.error => const Color(0xFFF85149),
        LogLevel.exception => const Color(0xFFBC8CFF),
        LogLevel.api => const Color(0xFF3FB950),
      };

  static String iconOf(LogLevel l) => switch (l) {
        LogLevel.info => 'I',
        LogLevel.warning => 'W',
        LogLevel.error => 'E',
        LogLevel.exception => 'X',
        LogLevel.api => 'A',
      };

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        if (widget.embedded) _buildEmbeddedBar() else _buildStatsRow(),
        _buildSearch(),
        _buildFilters(),
        Expanded(child: _buildList()),
      ],
    );

    if (widget.embedded) {
      return ColoredBox(color: _bg, child: body);
    }

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _surface,
        foregroundColor: Colors.white70,
        title: const Text('Log Viewer', style: TextStyle(color: Colors.white, fontSize: 15)),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _border),
        ),
        actions: [
          if (widget.onShare != null)
            IconButton(
                icon: const Icon(Icons.share_outlined, size: 20),
                tooltip: 'Share (encrypted)',
                onPressed: widget.onShare),
          IconButton(
              icon: const Icon(Icons.delete_outline, size: 20),
              tooltip: 'Clear',
              onPressed: _handleClear),
        ],
      ),
      body: body,
    );
  }

  // ── Stats row (full-screen mode) ─────────────────────────────────────────────
  Widget _buildStatsRow() {
    final total = _stats.values.fold(0, (a, b) => a + b);
    return Container(
      color: _surface,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Text('$total entries',
              style: const TextStyle(color: Colors.white54, fontSize: 12)),
          const SizedBox(width: 12),
          ...LogLevel.values.map((l) {
            final n = _stats[l] ?? 0;
            if (n == 0) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text('${iconOf(l)} $n',
                  style: TextStyle(color: colorOf(l), fontSize: 11, fontWeight: FontWeight.w600)),
            );
          }),
        ],
      ),
    );
  }

  // ── Embedded action bar ──────────────────────────────────────────────────────
  Widget _buildEmbeddedBar() {
    final total = _stats.values.fold(0, (a, b) => a + b);
    return Container(
      color: _surface,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Text('$total logs',
              style: const TextStyle(color: Colors.white38, fontSize: 12)),
          const SizedBox(width: 8),
          ...LogLevel.values.map((l) {
            final n = _stats[l] ?? 0;
            if (n == 0) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Text('${iconOf(l)}$n',
                  style: TextStyle(color: colorOf(l), fontSize: 10, fontWeight: FontWeight.bold)),
            );
          }),
          const Spacer(),
          if (widget.onShare != null)
            _iconBtn(Icons.share_outlined, 'Share', Colors.white54, widget.onShare!),
          if (widget.onClear != null)
            _iconBtn(Icons.delete_outline, 'Clear', Colors.red, _handleClear),
        ],
      ),
    );
  }

  Widget _iconBtn(IconData icon, String tip, Color color, VoidCallback onTap) =>
      Tooltip(
        message: tip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(icon, color: color, size: 18),
          ),
        ),
      );

  // ── Search ───────────────────────────────────────────────────────────────────
  Widget _buildSearch() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: TextField(
          controller: _searchCtrl,
          style: const TextStyle(color: Colors.white, fontSize: 13),
          decoration: InputDecoration(
            hintText: 'Search message, data, category...',
            hintStyle: const TextStyle(color: Colors.white24, fontSize: 13),
            prefixIcon: const Icon(Icons.search, color: Colors.white24, size: 18),
            suffixIcon: _searchCtrl.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close, color: Colors.white24, size: 16),
                    onPressed: _searchCtrl.clear),
            filled: true,
            fillColor: _surface,
            contentPadding: const EdgeInsets.symmetric(vertical: 8),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: _border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: Color(0xFF58A6FF)),
            ),
          ),
        ),
      );

  // ── Filter chips ─────────────────────────────────────────────────────────────
  Widget _buildFilters() => SizedBox(
        height: 40,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          children: [
            _chip(null, 'ALL', _stats.values.fold(0, (a, b) => a + b)),
            ...LogLevel.values.map((l) => _chip(l, l.name.toUpperCase(), _stats[l] ?? 0)),
          ],
        ),
      );

  Widget _chip(LogLevel? level, String label, int count) {
    final selected = _filter == level;
    final color = level == null ? Colors.white60 : colorOf(level);
    final displayLabel = count > 0 ? '$label ($count)' : label;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: FilterChip(
        label: Text(displayLabel,
            style: TextStyle(
                color: selected ? Colors.black87 : color,
                fontSize: 11,
                fontWeight: FontWeight.w600)),
        selected: selected,
        selectedColor: color,
        backgroundColor: _surface,
        side: BorderSide(color: selected ? color : color.withValues(alpha: 0.3)),
        checkmarkColor: Colors.black87,
        visualDensity: VisualDensity.compact,
        onSelected: (_) {
          setState(() => _filter = level);
          _applyFilter();
        },
      ),
    );
  }

  // ── Log list ─────────────────────────────────────────────────────────────────
  Widget _buildList() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: Colors.white24, strokeWidth: 2));
    }
    if (_display.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.receipt_long_outlined, color: Colors.white12, size: 52),
            const SizedBox(height: 10),
            Text(
              _all.isEmpty ? 'Chưa có log nào' : 'Không tìm thấy',
              style: const TextStyle(color: Colors.white24, fontSize: 13),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      color: Colors.white70,
      backgroundColor: _surface,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
        itemCount: _display.length,
        itemBuilder: (_, i) => _tile(_display[i]),
      ),
    );
  }

  Widget _tile(LogEntry e) {
    final color = colorOf(e.level);
    final preview = _dataPreview(e);
    return GestureDetector(
      onTap: () => _showDetail(e),
      onLongPress: () => _copyToClipboard(e.toText(), 'Log entry'),
      child: Container(
        margin: const EdgeInsets.only(top: 6),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(8),
          border: Border(left: BorderSide(color: color, width: 3)),
          boxShadow: [BoxShadow(color: color.withValues(alpha: 0.05), blurRadius: 4)],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── row 1: badge · category · timestamp
              Row(
                children: [
                  _levelBadge(e, color),
                  const SizedBox(width: 6),
                  if (e.category.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: _border),
                      ),
                      child: Text(e.category,
                          style: const TextStyle(color: Colors.white38, fontSize: 9)),
                    ),
                  const Spacer(),
                  Text(_fmtTime(e.timestamp),
                      style: const TextStyle(color: Colors.white24, fontSize: 10)),
                ],
              ),
              const SizedBox(height: 5),
              // ── row 2: message
              Text(
                e.message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Color(0xDEFFFFFF), fontSize: 12, fontFamily: 'monospace'),
              ),
              // ── row 3: data preview
              if (preview != null) ...[
                const SizedBox(height: 3),
                Text(
                  preview,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white30, fontSize: 10, fontFamily: 'monospace'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _levelBadge(LogEntry e, Color color) => Container(
        width: 20,
        height: 20,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Text(iconOf(e.level),
            style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
      );

  String? _dataPreview(LogEntry e) {
    if (e.data == null || e.data!.isEmpty) return null;
    if (e.category == 'API_REQUEST') {
      return e.data!.split('\n').first;
    }
    return e.data!.length > 90 ? '${e.data!.substring(0, 90)}...' : e.data;
  }

  String _fmtTime(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:'
      '${dt.minute.toString().padLeft(2, '0')}:'
      '${dt.second.toString().padLeft(2, '0')}';

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$label copied'),
        duration: const Duration(seconds: 1),
        backgroundColor: _surface));
  }
}

// ── Detail bottom sheet ───────────────────────────────────────────────────────

class _DetailSheet extends StatelessWidget {
  final LogEntry entry;
  const _DetailSheet({required this.entry});

  Color get _color => _LogViewerScreenState.colorOf(entry.level);
  String get _icon => _LogViewerScreenState.iconOf(entry.level);

  void _copy(BuildContext ctx, String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
        content: Text('$label copied'),
        duration: const Duration(seconds: 1),
        backgroundColor: _surface));
  }

  String _prettyJson(String raw) {
    try {
      return const JsonEncoder.withIndent('  ').convert(jsonDecode(raw));
    } catch (_) {
      return raw;
    }
  }

  @override
  Widget build(BuildContext context) => DraggableScrollableSheet(
        initialChildSize: 0.62,
        minChildSize: 0.35,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, ctrl) => Container(
          decoration: const BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
          ),
          child: Column(
            children: [
              // handle
              Container(
                margin: const EdgeInsets.symmetric(vertical: 10),
                width: 32,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.white24, borderRadius: BorderRadius.circular(2)),
              ),
              // header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _color.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: _color.withValues(alpha: 0.4)),
                      ),
                      child: Text(_icon,
                          style: TextStyle(
                              color: _color, fontSize: 13, fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      entry.levelLabel,
                      style: TextStyle(color: _color, fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        entry.timestamp.toIso8601String(),
                        style: const TextStyle(color: Colors.white38, fontSize: 10),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.copy, size: 14),
                      label: const Text('Copy all', style: TextStyle(fontSize: 12)),
                      style: TextButton.styleFrom(foregroundColor: Colors.white38),
                      onPressed: () => _copy(context, entry.toText(), 'Full log'),
                    ),
                  ],
                ),
              ),
              Container(height: 1, color: _border),
              // body
              Expanded(
                child: ListView(
                  controller: ctrl,
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (entry.category.isNotEmpty)
                      _field(context, 'Category', entry.category, canCopy: false),
                    _field(context, 'Message', entry.message),
                    if (entry.data != null)
                      (() {
                        String label = 'Data';
                        Color? labelColor;
                        String value = entry.data!;

                        if (entry.category == 'API_REQUEST') {
                          label = 'Request (cURL)';
                          labelColor = const Color(0xFF3FB950);
                        } else if (entry.category == 'API_RESPONSE') {
                          label = 'Response (JSON)';
                          labelColor = const Color(0xFF58A6FF);
                          value = _prettyJson(entry.data!);
                        } else {
                          value = _prettyJson(entry.data!);
                        }

                        return _field(context, label, value, labelColor: labelColor);
                      })(),
                    if (entry.stackTrace != null)
                      _field(context, 'StackTrace', entry.stackTrace!,
                          labelColor: const Color(0xFFF85149)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  Widget _field(
    BuildContext ctx,
    String label,
    String value, {
    bool canCopy = true,
    Color? labelColor,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  label.toUpperCase(),
                  style: TextStyle(
                      color: labelColor ?? Colors.white38,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8),
                ),
                const Spacer(),
                if (canCopy)
                  GestureDetector(
                    onTap: () => _copy(ctx, value, label),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(Icons.copy, size: 13, color: Colors.white24),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 5),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _bg,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: _border),
              ),
              child: SelectableText(
                value,
                style: const TextStyle(
                    color: Color(0xDEFFFFFF),
                    fontSize: 12,
                    fontFamily: 'monospace',
                    height: 1.6),
              ),
            ),
          ],
        ),
      );
}
