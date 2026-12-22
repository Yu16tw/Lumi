# 等待合併：App 換成十隻新朋友

`app_friends10.patch` 是已寫好、已測試的 App 端換角色程式（2026-12-22 在獨立副本以暫用圖測試：analyze 0 錯誤、59/59 測試通過）。
還沒合併，是因為 App 需要十隻的正式渲染圖；現在合併會讓 App 缺圖。

合併步驟（十隻的 `app/assets/creatures/<id>/` 都匯出之後）：

1. `git apply art/pending/app_friends10.patch`
2. `python3 art/pipeline/export_ultra.py --data`：把每隻的取景數值寫回 `app/lib/data.dart`、產生通知頭像與啟動圖示。
3. 從 App 移除舊六隻的素材資料夾與通知頭像，跑 `python3 art/pipeline/sync_assets.py`。
4. `flutter analyze`、`flutter test`。
5. 刪掉這個資料夾。

內容重點：舊六隻的好感度、提醒陪伴、手札貼紙、空島陪伴與位置，由接手的新角色承接（`heirOf` / `adoptFriends`）。舊資料列保留不刪，第一次接手前自動備份資料庫，可重複執行，備份檔還原時也會自動轉換。

## 之後把換角色合併進 `feat/v1.4-management`

已在拋棄式副本試合過（2026-12-22，分支 `9a5f3b0` 加上本資料夾的換角色程式）：靜態分析 0 錯誤，資料庫升級、換角色承接、備份還原的測試全部通過。只有「缺正式角色圖」的兩個畫面測試要等圖進來。

合併時只有三處衝突，都是兩邊保留：

| 檔案 | 解法 |
|---|---|
| `app/lib/core/db.dart` | `adoptFriends`／`needsAdoption` 與 `_v5`／`backfillV5` 都留下 |
| `app/lib/screens/island.dart` | 提示文字用 v1.4 的句子，預設陪伴用 `doris` |
| `art/pipeline/sync_assets.py` | 保留 v1.4 的音檔資料夾段落，角色清單用十隻 |

解完衝突後再 `git apply art/pending/v14_merge_tests.patch`：三個資料庫測試改成接受「提醒陪伴與手札貼紙由新朋友承接」，其餘欄位仍逐欄比對。
