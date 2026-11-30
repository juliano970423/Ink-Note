import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'log_sink_stub.dart'
    if (dart.library.io) 'log_sink_io.dart';

/// 單條日誌：時間 + 等級 + 標籤 + 訊息（錯誤物件/堆疊可選）。
class AppLogEntry {
  AppLogEntry({
    required this.time,
    required this.level,
    required this.tag,
    required this.message,
    this.error,
    this.stack,
  });

  final DateTime time;
  final String level; // 'I' / 'W' / 'E'
  final String tag;
  final String message;
  final String? error;
  final StackTrace? stack;

  /// 連續同文的合併計數（重複錯誤不洗掉緩衝；見 AppLog._add）。
  int repeat = 1;

  /// 單行摘要（診斷清單用，不含堆疊）。
  String get summary {
    final t = _stamp(time);
    final err = error == null ? '' : ' | $error';
    final rep = repeat > 1 ? ' ×$repeat' : '';
    return '[$t][$level][$tag] $message$err$rep';
  }

  /// 完整記錄（複製/檔案用，錯誤帶堆疊）。
  String format() {
    final buf = StringBuffer(summary);
    if (stack != null) buf.write('\n$stack');
    return buf.toString();
  }

  static String _stamp(DateTime t) {
    final l = t.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${l.year}-${two(l.month)}-${two(l.day)} '
        '${two(l.hour)}:${two(l.minute)}:${two(l.second)}';
  }
}

/// 全域日誌管道（選項 B 的底座）：
/// - 記憶體環形緩衝（最近 [maxEntries] 條）→ 設定頁「診斷」即時可看；
/// - 檔案追加寫 `app.log`（超限輪替 `app.log.1`）→ 事後取證；
/// - 同步 `debugPrint` → 除錯控制台即時可見。
///
/// 靜默 catch 收斂的統一落點：release 版沒有 debugger，
/// 以前這些錯誤全部無聲消失（導入失敗查不到原因就是這條鏈）。
class AppLog {
  AppLog._();

  static const int maxEntries = 300;
  static const int maxFileBytes = 512 * 1024;

  static final List<AppLogEntry> _entries = <AppLogEntry>[];
  static final List<VoidCallback> _listeners = <VoidCallback>[];
  static LogSink? _sink;
  static bool _inited = false;

  /// 檔案日誌路徑（Web/初始化失敗為 null；設定頁顯示用）。
  static String? path;

  /// 設定頁診斷區掛上：有新記錄時即時刷新（微任務後通知，不打斷 build）。
  static void addListener(VoidCallback l) => _listeners.add(l);

  static void removeListener(VoidCallback l) => _listeners.remove(l);

  static void _notify() {
    if (_listeners.isEmpty) return;
    scheduleMicrotask(() {
      for (final l in List<VoidCallback>.of(_listeners)) {
        l();
      }
    });
  }

  /// 啟動時呼叫一次；失敗只降級為記憶體緩衝，不擋啟動。
  static Future<void> init() async {
    if (_inited) return;
    _inited = true;
    if (kIsWeb) return;
    try {
      final dir = await getApplicationSupportDirectory();
      path = p.join(dir.path, 'app.log');
      _sink = await openLogSink(path!, maxFileBytes);
      if (_sink == null) path = null;
    } catch (e) {
      debugPrint('AppLog: init failed: $e');
      path = null;
    }
  }

  static void i(String tag, String message) => _add('I', tag, message);

  static void w(String tag, String message, {Object? error}) =>
      _add('W', tag, message, error: error);

  static void e(String tag, String message,
          {Object? error, StackTrace? stack}) =>
      _add('E', tag, message, error: error, stack: stack);

  static void _add(String level, String tag, String message,
      {Object? error, StackTrace? stack}) {
    final errStr = error?.toString();
    // 30 秒內連續同文 → 合併計數：熱路徑重複失敗不把 300 條緩衝洗掉
    final last = _entries.isNotEmpty ? _entries.last : null;
    if (last != null &&
        last.level == level &&
        last.tag == tag &&
        last.message == message &&
        last.error == errStr &&
        DateTime.now().difference(last.time).inSeconds < 30) {
      last.repeat++;
      _notify();
      return;
    }
    final entry = AppLogEntry(
      time: DateTime.now(),
      level: level,
      tag: tag,
      message: message,
      error: errStr,
      stack: stack,
    );
    _entries.add(entry);
    if (_entries.length > maxEntries) _entries.removeAt(0);
    debugPrint(entry.summary);
    final sink = _sink;
    if (sink != null) {
      sink.write('${entry.format()}\n');
      if (level == 'E') unawaited(sink.flush()); // 錯誤要盡快落盤
    }
    _notify();
  }

  /// 最新在前（診斷清單用）。
  static List<AppLogEntry> recent({int limit = 50}) {
    final all = List<AppLogEntry>.unmodifiable(_entries);
    final out = all.reversed.take(limit).toList();
    return out;
  }

  /// 全部記錄（複製用，舊在前）。
  static String text() =>
      [for (final e in _entries) e.format()].join('\n');

  static void clear() {
    _entries.clear();
    _notify();
  }
}
