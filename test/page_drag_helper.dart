import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 拖曳頁面管理的第 [index] 列（以 ⠿ 把手起拖）[dy] 像素。
///
/// 面板用 `ReorderableDragStartListener`（按下即拖，不等長按）。
/// 分多小步位移、每步 pump 讓 gap 動畫落定：框架的落點判斷吃當下幾何，
/// 一口氣跳過去會停在非單調的中間態（實測 dy=160 落 2、dy=200 反而落 1）。
Future<void> dragPageRow(WidgetTester tester, int index, double dy) async {
  final grip = find.byIcon(Icons.drag_handle).at(index);
  final g = await tester.startGesture(tester.getCenter(grip));
  await tester.pump(const Duration(milliseconds: 50));
  const steps = 8;
  for (var s = 1; s <= steps; s++) {
    await g.moveBy(Offset(0, dy / steps));
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(milliseconds: 250)); // 讓最後的 gap 動畫落定
  await g.up();
  await tester.pumpAndSettle();
}
