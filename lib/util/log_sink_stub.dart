/// 日誌落盤 sink 的 Web stub：無文件系統，日誌只留記憶體緩衝。
///（條件匯入：`app_log.dart` 選 io 版，Web 選這份。）
library;

/// 與 `log_sink_io.dart` 同 API。
abstract class LogSink {
  void write(String line);
  Future<void> flush();
}

/// Web 永遠沒有檔案日誌。
Future<LogSink?> openLogSink(String path, int maxBytes) async => null;
