import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ink_notes/models/note.dart';
import 'package:ink_notes/settings/app_settings.dart';
import 'package:ink_notes/storage/memory_note_store.dart';
import 'package:ink_notes/ui/editor_page.dart';

import 'page_drag_helper.dart';

/// [pages] 頁的紙筆記：第 p 頁有一筆（用於頁面管理面板）。
Note _paper(int pages) => Note(
      id: 'pm01',
      title: 't',
      createdAt: DateTime.utc(2026, 10, 5),
      updatedAt: DateTime.utc(2026, 10, 5),
      pageId: 'A4',
      strokes: [
        for (var p = 0; p < pages; p++)
          Stroke(color: '#000000', size: 4.0, page: p, points: [
            NotePoint(x: 100.0 + p, y: 100, p: 1.0, t: 0),
            NotePoint(x: 120.0 + p, y: 120, p: 1.0, t: 10),
          ]),
      ],
    );

/// 兩頁 PDF 底圖筆記（第 1 頁有一筆）。
Note _pdf2() => Note(
      id: 'pm02',
      title: 'pdf',
      createdAt: DateTime.utc(2026, 10, 5),
      updatedAt: DateTime.utc(2026, 10, 5),
      folder: '',
      backgrounds: const [
        PageBg(w: 100, h: 140, key: 'k0', src: 0),
        PageBg(w: 100, h: 140, key: 'k1', src: 1),
      ],
      strokes: const [
        Stroke(color: '#000000', size: 4.0, page: 0, points: [
          NotePoint(x: 100, y: 100, p: 1, t: 0),
          NotePoint(x: 200, y: 100, p: 1, t: 10),
        ]),
      ],
    );

/// 開編輯器 → 點分頁條 [stripLabel] 打開頁面管理面板。
Future<Note> _open(WidgetTester tester, Note note, String stripLabel) async {
  final store = MemoryNoteStore();
  await store.save(note);
  final loaded = await store.load(note.id);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
        body: EditorPage(repo: store, settings: AppSettings(), note: loaded)),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.text(stripLabel));
  await tester.pumpAndSettle();
  expect(find.text('頁面管理'), findsOneWidget);
  return loaded;
}

/// 面板內的縮圖（不包含編輯器背景裡的其他 Image）。
Finder get _thumbs => find.descendant(
    of: find.byType(ReorderableListView), matching: find.byType(Image));

/// 等到面板內至少 [n] 張縮圖渲染完（渲染是逐張排隊的）。
///
/// 注意：`renderThumbnail` 要 `Picture.toImage`，在 flutter_test 的 FakeAsync
/// 裡會掛起（同 pdf_bg_test 開頭的註解）——必須用 [WidgetTester.runAsync]
/// 讓真實 event loop 轉一圈，之後再 pump 讓 setState 落到樹上。
Future<void> _waitForThumbs(WidgetTester tester, int n) async {
  for (var i = 0; i < 80 && _thumbs.evaluate().length < n; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
    await tester.pump();
  }
}

void main() {
  testWidgets('頁面管理：每列出整頁縮圖（空白頁也出白紙，不是只有佔位）',
      (tester) async {
    await _open(tester, _paper(2), '第 1/2 頁');
    await _waitForThumbs(tester, 2);
    expect(_thumbs, findsNWidgets(2));
    // 佔位（只有頁碼）在縮圖出圖後就該消失
    expect(find.text('1'), findsNothing);
    expect(find.text('2'), findsNothing);
  });

  testWidgets('頁面管理：拖曳把手重排（紙筆記，筆跡頁號跟著搬）', (tester) async {
    final loaded = await _open(tester, _paper(3), '第 1/3 頁');
    expect([for (final s in loaded.strokes) s.page], [0, 1, 2]);
    await dragPageRow(tester, 0, 200); // 第 1 列拖到最後（3 列列表）
    expect([for (final s in loaded.strokes) s.page], [2, 0, 1]);
    // 面板跟著刷新：焦點落在搬移的目的頁
    expect(find.text('第 3 頁（當前）'), findsOneWidget);
  });

  testWidgets('頁面管理：拖曳重排（PDF 底圖 key 跟著搬，筆跡頁號重映射）',
      (tester) async {
    final loaded = await _open(tester, _pdf2(), '第 1/2 頁');
    expect([for (final b in loaded.backgrounds) b.key], ['k0', 'k1']);
    await dragPageRow(tester, 0, 120);
    expect([for (final b in loaded.backgrounds) b.key], ['k1', 'k0']);
    expect(loaded.strokes.single.page, 1);
  });

  testWidgets('頁面管理：100 頁只建可視列（捲動式載入，不一次畫滿）',
      (tester) async {
    await _open(tester, _paper(100), '第 1/100 頁');
    final rows = find.byType(ReorderableDragStartListener); // 每列一個把手
    expect(rows.evaluate().length, greaterThan(0));
    expect(rows.evaluate().length, lessThan(20));
    await _waitForThumbs(tester, 1);
    expect(_thumbs.evaluate().length, lessThan(20));
  });

  testWidgets('頁面管理：⋮移到最前（長距離移動不必拖）', (tester) async {
    final loaded = await _open(tester, _paper(3), '第 1/3 頁');
    // 只在面板內找（編輯器圖層面板也有 ⋮）
    final menus = find.descendant(
        of: find.byType(ReorderableListView),
        matching: find.byIcon(Icons.more_vert));
    await tester.tap(menus.last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('移到最前'));
    await tester.pumpAndSettle();
    expect([for (final s in loaded.strokes) s.page], [1, 2, 0]);
  });

  testWidgets('頁面管理：⋮移動到第 N 頁（輸入頁碼）', (tester) async {
    final loaded = await _open(tester, _paper(4), '第 1/4 頁');
    final menus = find.descendant(
        of: find.byType(ReorderableListView),
        matching: find.byIcon(Icons.more_vert));
    await tester.tap(menus.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('移動到第 N 頁…'));
    await tester.pumpAndSettle();
    // 只認對話框裡的輸入框（避免編輯器其他 TextField 搶到）
    final field = find.descendant(
        of: find.byType(AlertDialog), matching: find.byType(TextField));
    await tester.enterText(field, '4');
    await tester.tap(find.text('移動'));
    await tester.pumpAndSettle();
    // 第 1 頁搬到第 4 頁位：其餘頁各退一格
    expect([for (final s in loaded.strokes) s.page], [3, 0, 1, 2]);
  });

  testWidgets('頁面管理：插入空白頁後列表與縮圖跟上', (tester) async {
    await _open(tester, _paper(2), '第 1/2 頁');
    await tester.tap(find.byIcon(Icons.note_add_outlined).first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('第 2/3 頁'), findsOneWidget);
    await _waitForThumbs(tester, 3);
    expect(_thumbs, findsNWidgets(3));
  });
}
