import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';

import 'settings/app_settings.dart';
import 'storage/note_store.dart';
import 'storage/store_provider.dart';
import 'ui/home_page.dart';
import 'util/app_log.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 日誌先起：後面所有 handler 都要靠它留痕。
  await AppLog.init();
  // 全域錯誤管道：release 版沒有 debugger，未捕獲錯誤以前會直接無聲消失
  //（導入失敗「不顯示成功也不顯示失敗」的其中一環）。
  FlutterError.onError = (details) {
    AppLog.e('flutter', details.exceptionAsString(),
        error: details.exception, stack: details.stack);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLog.e('uncaught', '$error', error: error, stack: stack);
    return true; // 已記錄：不讓進程直接崩（資料在磁碟上，重開即恢復）
  };
  runZonedGuarded(() async {
    // 桌面/移動端走文件存儲，Web 走內存實現（見 store_provider）。
    final NoteStore repo = await createStore();
    final settings = AppSettings();
    await settings.load();
    runApp(InkNotesApp(repo: repo, settings: settings));
  }, (error, stack) {
    AppLog.e('zone', '$error', error: error, stack: stack);
  });
}

class InkNotesApp extends StatelessWidget {
  final NoteStore repo;
  final AppSettings settings;

  const InkNotesApp({super.key, required this.repo, required this.settings});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF3B5BFD);
    return MaterialApp(
      title: 'Ink Notes',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
      ),
      themeMode: ThemeMode.system, // 跟隨系統深色/淺色
      home: HomePage(repo: repo, settings: settings),
    );
  }
}
