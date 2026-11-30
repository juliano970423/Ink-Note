# 相容性與過渡補丁清單

本文件記錄所有「為了相容舊資料/舊 bug 遺留」而存在的代碼。每一條都標註
**位置（按符號名，行號會漂移）**、**為什麼存在**、**拔除條件**。
定期回頭看這份文件，條件達成的就可以刪。

---

## 1. 舊文件缺欄位的 `fromJson` 預設值＋PageBg 正規化

- **位置**：`lib/models/note.dart` — `Note.fromJson`
  - `Stroke.fromJson`（無 `type` → 手寫筆）
  - `Note.fromJson`（無 `images` → 空列表、無 `folder` → 根目錄、無 `page`
    → `pageId = null` 無限畫布）
  - `PageBg` 正規化（無 `key` → `p{下標}`、無 `src` 且 key 是舊式 `pN`/空
    → 原頁碼 N/下標）
- **為什麼存在**：向前相容——舊格式 json 永遠存在於使用者裝置上，
  沒有版本遷移機制。PageBg 這段是 #2/#3（渲染端 `_bgSrc`/`_bgKey` 與
  向量匯出的 `pN` 映射三處兜底）拔除後的**唯一補齊點**：解析時補一次，
  下次存檔隨 `toJson` 寫回，讀取端從此只認 `src`/`key`。
- **拔除條件**：引入 `Note.version` 一次性升級流程（load 時補寫缺失欄位
  並升版）後，舊版分支可刪。**在那之前這是永久相容層，不要動。**
- **關聯測試**：`test/pdf_bg_test.dart`「頁面管理副標題：舊文件無 src 經
  fromJson 正規化…」「bg keyless 正規化成 p{i} + overflow pages backfilled」。

## 2. PDF 虛擬尾頁物化（`_materializeExtraPages`）

- **位置**：`lib/ui/editor_page.dart` — `_materializeExtraPages()`；
  load 路徑與 `_exportPdf` 均會呼叫
- **為什麼存在**：舊版把「末尾虛擬空白頁」記在 `extraPages`（紙筆記）或
  直接不落盤（PDF），重開時要補回真頁。頁數翻倍 bug（`e39e587`）就是
  額度算錯＋物化放大造成的。
- **拔除條件**：所有舊筆記都開過一次（`extraPages` 已物化落盤）且新版本
  不再寫入 `extraPages`（PDF 路徑）後可簡化。**紙筆記的 `extraPages`
  機制是現役設計，不在刪除範圍。**

## 3. 歷史目錄按 `_$id` 後綴掃描

- **位置**：`lib/storage/note_repository.dart` — `listHistory()` /
  `listHistoryFiles()`（註解「歷史目錄 key 可能來自舊文件名」）
- **為什麼存在**：歷史目錄以**檔名**為 key，而檔名含日期+標題（每次
  save 都可能變），同一筆記的快照散在多個 key 目錄下，只能按 id 掃。
- **拔除條件**：這是檔名設計（#4）的連帶症狀。若未來檔名改為純
  `{id}.json`，歷史 key 穩定後可改為單目錄直取。

## 4. （設計債，非補丁）檔名 = `{日期}_{標題}_{id}.json`

- **位置**：`lib/models/note.dart` — `fileName()`
- **為什麼列在這裡**：它是 #3 的根。P0-1（`_moveSidecars`）已把
  危害兜住，但每次跨日/改標題仍觸發全量改名+搬 sidecar。
- **拔除條件**：大手術——檔名改 `{id}.json` ＋ 一次性遷移（搬檔+改
  history key）。做完後 #3 都可簡化。

---

## 已拔除（記錄，別再加回來）

- **孤兒 sidecar 自癒**（`_adoptOrphan`/`_orphanIndex`/`_scanOrphanIndex`
  與 `loadBackground`/`loadOriginalPdf`/`loadImage`/`loadThumbnail` 四個
  呼叫點）：條件「所有既有筆記開過一遍」已由使用者確認達成，commit 隨本輪
  刪除。P0-1（`_moveSidecars` 搬移）是現役防護，保留。若日誌再出現
  sidecar 失聯，是新 bug，不是要找回這段代碼。
- **`_bgSrc` key 兜底 / `_bgKey` `p{i}` 兜底 / 向量匯出 `pN` 映射**：
  三處熱路徑兜底已刪，補齊動作收進 #1 的 `PageBg` 正規化。

## 永久性兜底（不是過渡，別列進刪除清單）

- `share_common`：分享 MIME 亂填時按副檔名猜——外部 App 行為不可控，永久。
- `pdf_vector`：缺字形逐字用系統字體兜底——字體環境不可控，永久。
- `decodePng` / 各 load 路徑的 `catch → null`：失敗返回空值不炸 UI；
  但**新代碼不要再靜默吞**，至少 `debugPrint` 一句（現役代碼逐步收斂中，
  見 `lib/util/app_log.dart` 診斷管道）。
