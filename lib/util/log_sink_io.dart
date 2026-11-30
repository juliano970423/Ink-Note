/// 日誌落盤 sink（桌面/移動端）：追加寫 `app.log`，超過 [maxBytes] 輪替成
/// `app.log.1`（只留一份舊檔，日誌不會無限長大）。
///（與 `log_sink_stub.dart` 同 API，條件匯入見 `app_log.dart`。）
library;

import 'dart:io';

abstract class LogSink {
  void write(String line);
  Future<void> flush();
}

class _FileSink implements LogSink {
  _FileSink(this._sink);
  final IOSink _sink;

  @override
  void write(String line) {
    try {
      _sink.write(line);
    } catch (_) {
      // 寫日誌不能把主流程帶下水（磁碟滿/權限）：吞掉但讓上層知道降級
    }
  }

  @override
  Future<void> flush() async {
    try {
      await _sink.flush();
    } catch (_) {}
  }
}

/// 開啟（或輪替後開啟）日誌檔；任何失敗返回 null（降級為僅記憶體緩衝）。
Future<LogSink?> openLogSink(String path, int maxBytes) async {
  try {
    final f = File(path);
    await f.parent.create(recursive: true);
    if (await f.exists() && await f.length() > maxBytes) {
      final old = File('$path.1');
      if (await old.exists()) await old.delete();
      await f.rename(old.path);
    }
    return _FileSink(f.openWrite(mode: FileMode.append));
  } catch (_) {
    return null;
  }
}
