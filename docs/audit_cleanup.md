# 死碼、舊資源與舊色值體檢（2026-12-23）

基準：`feat/v1.5-living-world`。方法是靜態比對（檔名、識別字、色值），沒有上實機。

## 已清掉（沒有任何引用，也沒有其他分支在用）

| 項目 | 說明 |
|---|---|
| `app/assets/fx/star.webp` | 程式只載入 heart、sparkle、zzz。原始圖仍可由算圖腳本產生 |
| `app/README.md` | Flutter 新專案的預設樣板文字，換成指向根目錄 README |
| 停用按鈕的淡紫 `#CFC3E0`、升級框的淡紫 `#F3ECFC`（`island_panels.dart`） | 換成暖木色票 |
| 信封圖示 `#C9BDD8`、步道價格警示 `#D9708F`、藍圖提示條 `#F59AB5` | 換成暖木色票 |

## 第二輪清掉（介面精修時一併處理）

| 項目 | 說明 |
|---|---|
| 停用色 `#CFC3E0`、`#F1EDF6`、`#DCCFC6`、`#BDB2CC`，警示粉紅 `#F59AB5`、`#D9708F`（`workshop.dart`、`res_ui.dart`） | 換成 `Wood.off`／`offInk`／`rose`／`danger` |
| 錯誤字色 `#C0607E`（`editor.dart`、`backup_dialogs.dart`） | 換成 `Wood.danger` |
| 成就卡漸層 `#F1E2FB`、空星 `#D5CADF`、上鎖灰紫 `#B3A7C2` | 換成暖木色票 |
| `assets/friends_preview/`（228 KB） | 十位都有 `avatar.webp`，連同備援程式與 pubspec 那行移除 |
| 沒人用的常數 `periodNames`、`rhythmNames`、`kRimMost`、`appSchemaVersion` | 移除 |

## 沒動，建議之後處理

| 項目 | 位置 | 沒動的原因 | 風險 |
|---|---|---|---|
| 粉紅警示 `#F59AB5`、`#D9708F` | `screens/island.dart`、`island/island_game.dart` | 本次禁改 | 低，換成 `Wood.rose`／`Wood.danger` 即可 |
| 沒人用的常數 `dayPhaseNames` | `island/day_phase.dart` | 本次禁改 | 低 |
| 對照總覽圖寫「諾亞星」 | `art/renders/friends10/_overview.png` | 要改算圖腳本再輸出（本次禁改；App 內已是「諾亞」） | 低 |
| `docs/GAME_DESIGN.md` 版本路線圖仍寫「v1.3.0（進行中）」 | 第 3、229 行 | 設計文件，由你決定要不要改寫 | 低 |

## 刻意保留（看起來像殘留，其實不能刪）

- 舊六隻的 id（`heirOf`、`core/db.dart` 的遷移、分享碼的建築 id 表）：承接好感度與舊資料用。
- 角色代表色、建築主題色、天氣與地面的粉紫色：是美術本身，不是舊介面色。
- `path_*`、`face_*`、`stairs_*` 貼圖：檔名在程式裡是組合出來的。
