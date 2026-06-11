/// Mức độ của một dòng log.
enum LogLevel { info, warning, error, exception, api }

/// Một bản ghi log đã lưu.
class LogEntry {
  final DateTime timestamp;
  final LogLevel level;
  final String category;
  final String message;
  final String? data;
  final String? stackTrace;

  const LogEntry({
    required this.timestamp,
    required this.level,
    this.category = '',
    required this.message,
    this.data,
    this.stackTrace,
  });

  factory LogEntry.fromMap(Map<String, dynamic> map) => LogEntry(
        timestamp:
            DateTime.fromMillisecondsSinceEpoch(map['timestamp'] as int),
        level: LogLevel.values
            .firstWhere((l) => l.name == (map['level'] as String)),
        category: map['category'] as String? ?? '',
        message: map['message'] as String,
        data: map['data'] as String?,
        stackTrace: map['stack_trace'] as String?,
      );

  Map<String, dynamic> toMap() => {
        'timestamp': timestamp.millisecondsSinceEpoch,
        'level': level.name,
        'category': category,
        'message': message,
        'data': data,
        'stack_trace': stackTrace,
      };

  String get levelLabel => level.name.toUpperCase();

  /// Dạng text thuần — dùng khi copy / share.
  String toText() {
    final b = StringBuffer('[$levelLabel] ${timestamp.toIso8601String()}\n');
    if (category.isNotEmpty) b.writeln('Category: $category');
    b.writeln('Message: $message');
    if (data != null) b.writeln('Data: $data');
    if (stackTrace != null) b.writeln('StackTrace:\n$stackTrace');
    b.writeln('---');
    return b.toString();
  }
}
