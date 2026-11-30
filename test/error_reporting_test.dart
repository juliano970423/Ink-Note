import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ink_notes/import/pdf_import.dart';
import 'package:ink_notes/models/note.dart';
import 'package:ink_notes/settings/app_settings.dart';
import 'package:ink_notes/storage/memory_note_store.dart';
import 'package:ink_notes/ui/editor_page.dart';
import 'package:ink_notes/ui/ink_canvas.dart';
import 'package:ink_notes/ui/settings_page.dart';
import 'package:ink_notes/util/app_log.dart';

/// 型別名含 'Password' 的假錯誤（describePdfError 按型別名分類，不 import pdf_cos）。
class PasswordErr implements Exception {}

/// 型別名含 'Parse' 的假錯誤。
class ParseErr implements Exception {}

Note _note() => Note(
      id: 'e5f6',
      title: 't',
      createdAt: DateTime.utc(2026, 10, 5),
      updatedAt: DateTime.utc(2026, 10, 5),
      pageId: 'A4',
      strokes: [
        const Stroke(color: '#000000', size: 4.0, points: [
          NotePoint(x: 100, y: 100, p: 1.0, t: 0),
          NotePoint(x: 120, y: 120, p: 1.0, t: 10),
        ]),
      ],
    );

/// save 一律失敗的 store（初始那筆用 [arm] 前存進去）。
class FailingStore extends MemoryNoteStore {
  bool armed = false;

  @override
  Future<void> save(Note note) async {
    if (armed) throw const FileSystemException('磁碟已滿', '/notes/x.json');
    await super.save(note);
  }
}

void main() {
  group('describePdfError：失敗要說人話', () {
    test('無頁面/損壞/加密/未知 分類', () {
      expect(describePdfError(StateError('no pages')),
          contains('沒有可顯示的頁面'));
      expect(describePdfError(const FormatException('bad')),
          contains('不是有效的 PDF'));
      expect(describePdfError(PasswordErr()), contains('密碼'));
      expect(describePdfError(ParseErr()), contains('不是有效的 PDF'));
      expect(describePdfError(Exception('boom')), contains('失敗原因'));
      // 內部異常不能原樣甩到 SnackBar，但要留得住線索
      expect(describePdfError(Exception('boom')), contains('boom'));
    });
  });

  group('AppLog：環形緩衝 + 合併 + 匯出', () {
    setUp(AppLog.clear);

    test('記錄進 recent（新在前），level/tag/message 都在', () {
      AppLog.w('import', '讀檔失敗', error: 'x');
      AppLog.e('save', '存檔失敗');
      final r = AppLog.recent();
      expect(r.length, 2);
      expect(r.first.tag, 'save');
      expect(r.first.level, 'E');
      expect(r.last.message, '讀檔失敗');
      expect(r.last.summary, contains('import'));
    });

    test('30 秒內連續同文合併計數（熱路徑錯誤不洗緩衝）', () {
      AppLog.w('bg', '底圖載入失敗 p0');
      AppLog.w('bg', '底圖載入失敗 p0');
      AppLog.w('bg', '底圖載入失敗 p0');
      final r = AppLog.recent();
      expect(r.length, 1);
      expect(r.first.repeat, 3);
      expect(r.first.summary, contains('×3'));
      // 不同訊息照常分開
      AppLog.w('bg', '底圖載入失敗 p1');
      expect(AppLog.recent().length, 2);
    });

    test('環形上限：超過 maxEntries 淘汰最舊', () {
      for (var i = 0; i < AppLog.maxEntries + 20; i++) {
        AppLog.w('t', 'm$i');
      }
      final r = AppLog.recent(limit: AppLog.maxEntries + 20);
      expect(r.length, AppLog.maxEntries);
      expect(r.first.message, 'm${AppLog.maxEntries + 19}');
      expect(r.last.message, 'm20');
    });

    test('text() 全量匯出、clear() 清空', () {
      AppLog.e('save', '存檔失敗', error: 'disk');
      expect(AppLog.text(), contains('存檔失敗'));
      AppLog.clear();
      expect(AppLog.recent(), isEmpty);
      expect(AppLog.text(), isEmpty);
    });
  });

  testWidgets('設定頁診斷：顯示記錄、可清空', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    AppLog.clear();
    await tester.pumpWidget(MaterialApp(home: SettingsPage(settings: AppSettings())));
    await tester.pumpAndSettle();
    expect(find.text('診斷'), findsOneWidget);
    expect(find.text('目前沒有記錄'), findsOneWidget);

    AppLog.e('import', '匯入 PDF 失敗（讀檔）');
    await tester.pump(); // 微任務：listener setState
    await tester.pump(); // 真正重建
    expect(find.textContaining('匯入 PDF 失敗'), findsOneWidget);

    await tester.tap(find.text('清空'));
    await tester.pump();
    await tester.pump();
    expect(find.text('目前沒有記錄'), findsOneWidget);
  });

  testWidgets('自動存檔失敗必須出聲（SnackBar，不再無聲丟保存）', (tester) async {
    final store = FailingStore();
    await store.save(_note()); // armed=false：先把初始筆記存進去
    final loaded = await store.load('e5f6');
    store.armed = true; // 之後的存檔全失敗（磁碟滿的情境）
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
          body: EditorPage(
              repo: store, settings: AppSettings(), note: loaded)),
    ));
    await tester.pumpAndSettle();

    // 畫一筆 → 觸發 2 秒自動存檔
    final ink = tester.widget<InkCanvas>(find.byType(InkCanvas));
    final topLeft = tester.getTopLeft(find.byType(InkCanvas));
    final rect = ink.pageRects.first;
    final start = topLeft + Offset(rect.center.dx, rect.center.dy);
    final g = await tester.startGesture(start);
    await g.moveTo(start + const Offset(40, 40));
    await g.up();
    await tester.pump();
    expect(find.textContaining('存檔失敗'), findsNothing);

    await tester.pump(const Duration(seconds: 3)); // Timer(2s) 觸發 _doSave
    await tester.pump();
    expect(find.textContaining('存檔失敗'), findsOneWidget);
    // 失敗不算存過：不該出現「已保存」類提示
    expect(find.textContaining('已保存'), findsNothing);
  });
}
