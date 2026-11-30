import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../settings/app_settings.dart';
import '../util/app_log.dart';

/// 設置頁：手感調參（maxSpeed/emaWeight/thinning/streamline）+ palmRejection。
class SettingsPage extends StatefulWidget {
  final AppSettings settings;

  const SettingsPage({super.key, required this.settings});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  @override
  void initState() {
    super.initState();
    AppLog.addListener(_onLogChanged);
  }

  @override
  void dispose() {
    AppLog.removeListener(_onLogChanged);
    super.dispose();
  }

  /// 新日誌進來即時刷新診斷區（AppLog 在微任務裡通知，不會打斷 build）。
  void _onLogChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.settings.deviceProfile;
    final logs = AppLog.recent(limit: 30);
    return Scaffold(
      appBar: AppBar(title: const Text('設置')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('手感調參（perDeviceProfile）',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  const Text(
                    '各設備採樣率 60~240Hz 不等，手感參數需按設備微調。'
                    '改完回編輯器即時生效（已畫好的筆也會重算輪廓）。',
                    style: TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  Text('maxSpeed: ${p.maxSpeed.toStringAsFixed(0)} px/s'),
                  Slider(
                    min: 400,
                    max: 5000,
                    value: p.maxSpeed.clamp(400, 5000),
                    onChanged: (v) => setState(() => p.maxSpeed = v),
                    onChangeEnd: (_) => widget.settings.save(),
                  ),
                  Text('emaWeight: ${p.emaWeight.toStringAsFixed(2)}'),
                  Slider(
                    min: 0.0,
                    max: 0.95,
                    value: p.emaWeight.clamp(0.0, 0.95),
                    onChanged: (v) => setState(() => p.emaWeight = v),
                    onChangeEnd: (_) => widget.settings.save(),
                  ),
                  Text('thinning: ${p.thinning.toStringAsFixed(2)}（壓感對粗細的影響）'),
                  Slider(
                    min: -0.9,
                    max: 0.95,
                    value: p.thinning.clamp(-0.9, 0.95),
                    onChanged: (v) => setState(() => p.thinning = v),
                    onChangeEnd: (_) => widget.settings.save(),
                  ),
                  Text('streamline: ${p.streamline.toStringAsFixed(2)}（線條平滑）'),
                  Slider(
                    min: 0.0,
                    max: 1.0,
                    value: p.streamline.clamp(0.0, 1.0),
                    onChanged: (v) => setState(() => p.streamline = v),
                    onChangeEnd: (_) => widget.settings.save(),
                  ),
                  FilledButton(
                    onPressed: () async {
                      await widget.settings.save();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('已保存設備參數')),
                        );
                      }
                    },
                    child: const Text('保存設備參數'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: SwitchListTile(
              title: const Text('手掌誤觸拒絕 (palmRejection)'),
              subtitle: const Text(
                  '開啟後觸控筆書寫/圈選，一根手指改為滑動畫布（Apple Pencil / S Pen 用戶需要）'),
              value: widget.settings.palmRejection,
              onChanged: (v) async {
                setState(() => widget.settings.palmRejection = v);
                await widget.settings.save();
              },
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: SwitchListTile(
              title: const Text('手指拖動選取物件'),
              subtitle: const Text(
                  '開啟後，防誤觸下手指落在已選物件上可直接拖動；落在空白處仍滑動畫布（關閉則手指一律滑動）'),
              value: widget.settings.touchMoveSelection,
              onChanged: (v) async {
                setState(() => widget.settings.touchMoveSelection = v);
                await widget.settings.save();
              },
            ),
          ),
          const SizedBox(height: 12),
          // 診斷：靜默錯誤收斂的出口——出事時自己看得到原因，不用重現
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('診斷', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    '最近的錯誤/警告（記憶體保留 ${AppLog.maxEntries} 條）'
                    '${AppLog.path == null ? '' : '\n檔案日誌：${AppLog.path}（超限自動輪替）'}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  if (logs.isEmpty)
                    const Text('目前沒有記錄',
                        style: TextStyle(fontSize: 12))
                  else
                    Container(
                      width: double.infinity,
                      constraints: const BoxConstraints(maxHeight: 240),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final e in logs)
                              Text(
                                e.summary,
                                style: const TextStyle(
                                    fontSize: 11,
                                    fontFamily: 'monospace',
                                    height: 1.45),
                              ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: logs.isEmpty
                            ? null
                            : () async {
                                await Clipboard.setData(
                                    ClipboardData(text: AppLog.text()));
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                        content: Text('已複製診斷日誌')),
                                  );
                                }
                              },
                        icon: const Icon(Icons.copy, size: 16),
                        label: const Text('複製全部'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: logs.isEmpty
                            ? null
                            : () {
                                AppLog.clear();
                                setState(() {});
                              },
                        icon: const Icon(Icons.delete_outline, size: 16),
                        label: const Text('清空'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                '同步預留：本地 notes/ 為唯一真相來源。未來接入 OneDrive（Microsoft Graph，'
                'client ID 在設定頁填寫）；衝突保留兩份手動裁決，雲端刪除進 .trash/。',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
