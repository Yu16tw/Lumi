# 提醒與手札：100 項零罪惡感升級總清單

2026-12-25 撰寫。**這份只有規劃，沒有改程式、測試、素材、資料庫或 PROGRESS.md。**

- 基準：`feat/v1.5-living-world`（`13e0ee0`，資料庫 v11）加上提醒底層修正 W1（`claude/project-thread-xx64ex`，`6a13824`）。
- 「W1～W9」指 [plan_ios_style_notes_reminders.md](plan_ios_style_notes_reminders.md) 的工作單；「Cozy A～Z3」指 [plan_cozy_loop_and_ui_v2.md](plan_cozy_loop_and_ui_v2.md) 的工作單。本文件的工作單用「波次＋字母」，例如 2A。
- 標「待量」的數字是起始值，要量過才算數。

## 0. 結論

1. **100 項：P0 35 項、P1 43 項、P2 22 項。** 編號 001～100，沒有跳號。
2. **這 100 項都接在 W1～W9 之後，不重做那 9 張單。** 滑動、智慧清單、待整理、小步驟、旗標、工具列、單句轉委託都已排定，第 1 節列出界線。
3. **只有 6 項要改資料庫，集中升一次 v11 → v12**（005、006、028、035、051、091）。只新增 3 張表與 1 個欄位，全部交給工作單 1A。
4. **分 5 波：30 張可平行的工作單（每波 4～7 張），加上每波 1 張收尾單。** 同一波裡，每個檔案只有一張單能改，已用程式比對過。
5. **第 1 波等 W1 併入就能開**：幾乎都是新檔，不碰 W3～W9 要改的檔案。第 2 波要等 W9 驗收完。

P0：001、002、003、007、008、010、013、015、020、021、022、023、024、029、030、031、036、040、047、051、056、063、065、066、068、071、078、079、081、086、092、093、096、098、100。

## 1. 已經有的，這裡不重做

| 主題 | 已完成或已排定 | 本清單只補 |
|---|---|---|
| 快速新增 | W2 時間籤條（完成）；W4 輸入列，讀得懂「明天早上九點」「每週一」「每月 5 日」 | 口語數字、多時段、間隔、結束日、多行拆單（001～014、020） |
| 延後與復原 | W1 底層（完成）；W3 延後選單、復原條 | 提前預告、追提醒、安靜時段（021～023） |
| 錯過的委託 | W3「待整理」 | 休息日、小力氣清單、一次一件（024、029、030） |
| 重複規則 | 單次、每天、每週、指定星期、每月、每 N 天、結束日 | 第幾個週幾、月底、每年、農曆、做完再算（005、006、028） |
| 手札外觀與保存 | 標籤、待辦方框、四款模板、草稿、7 天暫存、信紙、書籤、信封、匯出（完成） | 自訂模板、版本、整理標籤（051、053、058） |
| 編輯器 | W7 工具列、待辦／標題／清單、換行規則、復原重做 | 行內樣式、閱讀模式、摺疊、斜線選單（036～055） |
| 清單與分區 | W3 六張智慧清單；W6 手札分區與左滑 | 自訂清單、全域搜尋、雙向連結（056～075） |
| 委託與手札互通 | W8 單句轉委託、留進今日手札 | 有空再說、其實我還做了（025、081） |
| 夥伴與小島 | 1,000 句通知輪播、完成光圈、夥伴動機曲、小工具一款（完成）；Cozy 的市集、小窩、小願望 | 語氣選擇、收尾卡、更多小工具（076～090） |
| 隱私與無障礙 | 加密備份、字級三段、色弱標記、減少動態、夜間護眼（完成） | 逐篇加密、鎖屏遮蔽、健檢、語意標籤（091～100） |

兩份舊規劃的決定照舊有效：委託一定有時間，沒有時間的放手札；Cozy 小願望不看提醒的完成狀況。

## 2. 參考了什麼

這個環境打不開各家官網，以下多半來自搜尋到的官方頁摘要，沒有實際操作過這些 App。只借做法，名稱、畫面、文案都用 LUMI 自己的。

| 來源 | 借來的做法 | 對應編號 | 不採用 |
|---|---|---|---|
| Apple 提醒事項 | [單點新增](https://www.macrumors.com/how-to/create-new-reminder-single-tap-ios/)、[清單存成模板與採買分類](https://support.apple.com/en-asia/119953)、自訂智慧清單 | 011、017、060、086 | [鬧鐘式全螢幕提醒](https://www.macrumors.com/how-to/set-alarm-style-iphone-reminders-in-ios-26-2/)，見第 9 節 |
| Things 3 | [開始日與期限分開、今晚、有空再說](https://culturedcode.com/things/support/articles/2803579/)、[口語排程](https://culturedcode.com/things/support/articles/9780167/) | 025、027、030 | 期限倒數天數 |
| TickTick | [辨識日期後自動設提醒，刪掉辨識就取消](https://help.ticktick.com/articles/7055782422935240704)、番茄鐘 | 007、031～033 | [每分鐘響到處理為止](https://tidbits.com/2025/08/14/ticktick-provides-a-focused-daily-task-list-and-more/)、習慣連續天數 |
| Due | [12 格自訂時間、自動再提醒](https://apps.apple.com/gb/app/id390017969) | 013、014、022 | 無限次追提醒 |
| Bear | [巢狀標籤、隱藏 Markdown 記號、目錄、反向連結](https://apps.apple.com/us/app/bear-markdown-notes/id1091189122?mt=12&uo=2)、[搜尋語法](https://bear.app/faq/how-to-search-notes-in-bear/) | 036、037、042、057、064、069 | 訂閱 |
| Craft | [斜線選單](https://support.craft.do/en/write-and-edit/formatting/slash-menu)、[摺疊清單](https://support.craft.do/en/write-and-edit/blocks-and-pages/toggles.md) | 041、043、045 | 一段一個元件的編輯器（W7 已決定用單一文字框） |
| Obsidian | [反向連結與未連結提及](https://obsidian.md/help/plugins/backlinks)、[改名時更新連結](https://obsidian.md/changelog/2020-04-27-desktop-v0.4.0)、[每日筆記](https://obsidian.md/help/plugins/daily-notes) | 052、068～073 | 外掛系統 |
| Standard Notes | [版本紀錄、單篇保護](https://standardnotes.com/features)、[加密與純文字兩種匯出](https://standardnotes.com/help/14) | 051、091、095、097 | 帳號與雲端 |
| ADHD 友善工具 | [看得見的時間、每件事的計時、轉場提醒](https://www.getinflow.io/post/best-alternatives-tiimo-adhd)；「如果…就…」式的計畫[有研究支持](https://www.socmot.uni-konstanz.de/publications/implementation-intentions-and-goal-achievement-meta-analysis-effects-and-processes)（不是專門針對 ADHD） | 021、029～031、034、081 | 付費陪伴課程、AI 拆解 |

LUMI 不是醫療產品，介面與商店文案都不寫「治療」「改善 ADHD」。

### 每一項都要守的紅線

1. 沒有連續天數、簽到、落後、排名；不顯示「過了幾天」；不用紅色與驚嘆號。
2. 沒有廣告、付費牆、強制登入。全部功能離線可用，手札與委託不上傳。
3. **手札、委託、標籤、專注紀錄都不寫入 `#tour=` 拜訪碼。** `core/tour_code.dart` 不改；`notes_upgrade_test` 已有的檢查要擴到 v12 的新表與新鍵。
4. 專注、收尾卡、「其實我還做了」都不另外給星光，也不扣任何東西，避免變成新的每日任務。
5. 用藥例外：不進休息日、不建議挪時間、不從快速新增直接建立、不說「補吃」。
6. 新文案照 [writing_style_guide.md](writing_style_guide.md)，新檔加入 `cozy_words_test.dart` 的掃描名單（由各波收尾單統一加）。

## 3. 資料庫 v12（只有 1A 能動）

```sql
ALTER TABLE reminders ADD COLUMN rule TEXT;   -- 005、006、028；NULL 代表沿用現有規則
CREATE TABLE note_revisions(                  -- 051
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  note_id INTEGER NOT NULL REFERENCES notes(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  content TEXT NOT NULL,
  saved_at INTEGER NOT NULL);
CREATE INDEX idx_revisions_note ON note_revisions(note_id, saved_at);
CREATE TABLE focus_sessions(                  -- 035
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  started_at INTEGER NOT NULL,
  ended_at INTEGER NOT NULL,
  planned_minutes INTEGER,
  reminder_uid TEXT,
  label TEXT NOT NULL DEFAULT '');
CREATE TABLE note_vault(                      -- 091
  note_id INTEGER PRIMARY KEY REFERENCES notes(id) ON DELETE CASCADE,
  sealed TEXT NOT NULL,
  locked_at INTEGER NOT NULL);
```

- 不改舊表內容、不搬資料、不需要補值。沿用單一 Transaction，不用 UPSERT，不刪任何東西。v11 與更早的遷移一個字都不動。
- `rule` 是 JSON，例如 `{"k":"nth","n":3,"w":3}`（第三個週三）、`{"k":"after","d":90}`（做完後 90 天）。**不增加 `Repeat` 的列舉值**：舊程式遇到不認得的值會當成「每天」，會多響。
- 3 張表都要加進 `backupTables`，順序在 `notes` 之後。版本紀錄會讓備份變大：備份檔全帶；「備份碼」若因此超過現有的 9,000 字提醒，畫面建議改用檔案，不偷偷省略。
- 091 即使暫時不做，表也先建好，避免之後再升一次。
- v12 的資料庫裝不回舊版。實際的 `versionCode` 以打包當時的 `version_codes.txt` 為準。

其餘 94 項不動資料庫。新設定放 SharedPreferences，一律用 `uid`、隨備份帶走、匯入時清掉舊的。**鍵名由 1B 一次定完**：

| 鍵 | 內容 | 給誰用 |
|---|---|---|
| `reminder_extras`（現有，加欄位） | 預告分鐘、追提醒次數、時間範圍、輕鬆標記、標籤 | 021、022、027、029、056 |
| `quiet_hours`、`rest_day` | 安靜時段、今天休息 | 023、024 |
| `quick_times`、`quick_draft` | 自訂籤條、寫到一半的快速新增 | 013、020 |
| `smart_lists` | 自訂清單與排序 | 060～062 |
| `note_templates` | 自訂模板 | 053 |
| `notif_tone`、`lock_private`、`cover_recents` | 通知語氣、鎖屏遮蔽、多工遮蔽 | 076、092、093 |
| `day_cards` | 早晚卡與往日此時的開關 | 074、079、080 |
| `search_recent`（**不進備份**） | 最近找過、最近打開 | 067 |

## 4. 100 項清單

怎麼讀：

- 檔案路徑省略 `app/lib/`；`android/…/kotlin/` 是 `app/android/app/src/main/kotlin/com/lumi/academy/lumi/`，`android/…/res/` 是 `app/android/app/src/main/res/`，`web/` 是 `app/web/`。測試檔另計。
- W3～W8 會新增的檔案（例如 `quick_parse.dart`、`note_text.dart`）以那份規劃的名稱為準，施工前再看一次最新版。
- 工作單寫「1C→2A」代表先做零件、再接上畫面，做完最後一張才算完成。需要 v12 的項目都從 1A 開始。
- P0：少了它，「忘了也沒關係」就不成立，或資料與隱私有風險。P1：常用、明顯更順。P2：錦上添花，可以不做。

### A. 極速捕獲與自然語言（001～020）

| 編號 | 名稱 | 一句話價值 | 優先度 | 預計修改檔案 | 改 DB | 工作單 |
|---|---|---|---|---|---|---|
| 001 | 口語時間補齊 | 「兩點半」「三點四十五」「8pm」和全形數字都聽得懂，不必改成制式寫法。 | P0 | `core/parse/numerals.dart`、`core/quick_parse.dart` | 否 | 1C→2A |
| 002 | 一句話多個時間 | 「每天 8 點、12 點、20 點喝水」一次設好三個時間。 | P0 | `core/parse/phrases.dart`、`core/quick_parse.dart` | 否 | 1C→2A |
| 003 | 星期與間隔口語 | 「平日」「週末」「每週一三五」「每隔兩天」直接對應現有的重複規則。 | P0 | `core/parse/phrases.dart`、`core/quick_parse.dart` | 否 | 1C→2A |
| 004 | 讀懂結束日 | 「到 1/15 為止」「吃七天」會自己填好結束日，療程結束就安靜。 | P1 | `core/parse/phrases.dart`、`core/quick_parse.dart` | 否 | 1C→2A |
| 005 | 進階重複規則 | 「每月第三個週三」「每月最後一天」「每年」不用再自己算日子。 | P1 | `core/recurrence.dart`、`widgets/repeat_rule_picker.dart`、`screens/editor.dart`、`core/scheduler.dart` | **要**：`reminders.rule` | 1A→2B |
| 006 | 農曆日期 | 初一、十五、農曆生日每年自動換算，全程離線。 | P2 | `core/lunar.dart`、`core/recurrence.dart`、`core/quick_parse.dart`、`widgets/repeat_rule_picker.dart` | **要**：`reminders.rule` | 1A→5A |
| 007 | 讀到什麼都看得見 | 日期、時間、重複、標籤各是一顆小籤，猜錯的那顆點一下就放掉，其他照留。 | P0 | `core/quick_parse.dart`、`widgets/quick_add_bar.dart` | 否 | 2A |
| 008 | 行內標籤與旗標 | 「#家裡 買燈泡 !」一行寫完，不用打開表單。 | P0 | `core/parse/phrases.dart`、`core/quick_parse.dart`、`widgets/quick_add_bar.dart` | 否 | 1C→2A |
| 009 | @夥伴來送信 | 打「@帕菲」就由帕菲送這封提醒，順手又有一點心意。 | P2 | `core/parse/phrases.dart`、`core/quick_parse.dart` | 否 | 1C→2A |
| 010 | 貼一串，拆成多封 | 貼上多行文字，先預覽再一次建立，可整批復原。 | P0 | `core/parse/multi.dart`、`widgets/paste_split_sheet.dart`、`widgets/quick_add_bar.dart` | 否 | 1C→2A |
| 011 | 採買清單變小步驟 | 「買牛奶、蛋、麵包」會問要不要拆成三個小步驟，不會自作主張。 | P1 | `core/parse/multi.dart`、`widgets/quick_add_bar.dart` | 否 | 1C→2A |
| 012 | 記得你上次怎麼設 | 再打「倒垃圾」時，先放好上次用的時間與分類。只查自己手機裡的紀錄。 | P1 | `core/capture_memory.dart`、`widgets/quick_add_bar.dart` | 否 | 2A |
| 013 | 自訂時間籤條 | 長按就能把「晚上 20:00」改成自己的作息，最多 8 顆。 | P0 | `core/quick_time.dart`、`widgets/quick_time_chips.dart` | 否 | 2B |
| 014 | 時間微調鍵 | ＋10 分、＋1 小時、＋1 天，不用反覆開選擇器。 | P1 | `core/quick_time.dart`、`widgets/quick_time_chips.dart` | 否 | 2B |
| 015 | 從其他 App 分享進來 | 看到訊息按「分享」給 LUMI，再選要收成委託或手札。 | P0 | `android/…/kotlin/MainActivity.kt`、`android/…/AndroidManifest.xml`、`core/entry_points.dart`、`widgets/entry_sheet.dart`、`main.dart` | 否 | 2E |
| 016 | 選字就能交給 LUMI | 在任何 App 選取文字，選單裡就有「交給 LUMI」。 | P1 | `android/…/kotlin/MainActivity.kt`、`android/…/AndroidManifest.xml`、`core/entry_points.dart` | 否 | 2E |
| 017 | 長按圖示的捷徑 | 長按 App 圖示，直接新委託、新手札或開始專注。網頁版同步補上。 | P1 | `android/…/res/xml/shortcuts.xml`、`android/…/AndroidManifest.xml`、`web/manifest.json`、`core/entry_points.dart` | 否 | 2E |
| 018 | 快速設定方塊 | 下拉通知列點一格，立刻寫下腦中的事。 | P2 | `android/…/kotlin/QuickAddTile.kt`、`android/…/AndroidManifest.xml`、`main.dart` | 否 | 4C |
| 019 | 用說的 | 按麥克風用系統語音輸入。畫面先說明：聲音可能交給手機的語音服務處理。 | P2 | `android/…/kotlin/MainActivity.kt`、`core/host_io.dart`、`core/host_web.dart`、`widgets/quick_add_bar.dart` | 否 | 5D |
| 020 | 寫一半也不會丟 | 快速新增打到一半被電話打斷，回來時文字與時間都還在。 | P0 | `widgets/quick_add_bar.dart`、`core/prefs.dart` | 否 | 1B→2A |

解析共通規則：純本機、拿不準就不猜、注音組字中不解析、永遠能一點就還原成原文。

### B. 溫柔排程與專注（021～035）

| 編號 | 名稱 | 一句話價值 | 優先度 | 預計修改檔案 | 改 DB | 工作單 |
|---|---|---|---|---|---|---|
| 021 | 提前預告 | 出門前 1 小時、前一天晚上先輕輕說一聲，正點仍會提醒。 | P0 | `core/alert_plan.dart`、`core/reminder_extras.dart`、`widgets/alert_options_card.dart`、`screens/editor.dart` | 否 | 1B→2B |
| 022 | 溫柔追提醒 | 沒回應時最多再說兩次就停。預設關閉，逐項開啟，處理後立刻安靜。 | P0 | `core/alert_plan.dart`、`core/scheduler.dart`、`widgets/alert_options_card.dart` | 否 | 1B→2B |
| 023 | 安靜時段 | 預告與追提醒在睡覺時間不響；你自己指定的時間照常響。 | P0 | `core/alert_plan.dart`、`core/prefs.dart`、`widgets/notice_settings.dart`、`screens/settings.dart` | 否 | 1B→2F |
| 024 | 今天放個假 | 一鍵讓今天的一般委託休息，不留缺口、不算進完成率。用藥提醒照常。 | P0 | `core/alert_plan.dart`、`core/store.dart`、`screens/notice.dart`、`core/agenda.dart` | 否 | 1B→2C |
| 025 | 有空再說 | 不想排時間的委託，移到手札「有空再說」那頁，清單變輕，事情沒丟。 | P1 | `core/note_bridge.dart`、`screens/notice.dart` | 否 | 4B |
| 026 | 今天大概多少 | 替委託填個大概時間，份量偏多時溫柔提議挪一件，不擋你。 | P2 | `core/day_load.dart`、`screens/notice.dart`、`screens/editor.dart` | 否 | 5A |
| 027 | 一段時間都可以 | 「下午找時間」是一整段，段內何時做都算剛好。 | P1 | `core/reminder_extras.dart`、`widgets/alert_options_card.dart`、`screens/editor.dart` | 否 | 1B→2B |
| 028 | 做完再算下一次 | 換濾心、剪頭髮從「做完那天」起算，晚幾天不會越積越多。 | P1 | `core/recurrence.dart`、`core/store.dart`、`widgets/repeat_rule_picker.dart` | **要**：`reminders.rule` | 1A→2B |
| 029 | 小力氣清單 | 沒電的日子只看標成「輕鬆」的小事，做一件也很好。 | P0 | `core/reminder_extras.dart`、`widgets/alert_options_card.dart`、`core/agenda.dart`、`widgets/smart_list_bar.dart` | 否 | 1B→2B→2C |
| 030 | 一次只看一件 | 畫面只留一件事和陪你的夥伴，其他先收起來，隨時可以換一件。 | P0 | `widgets/one_thing_card.dart`、`screens/notice.dart` | 否 | 2C |
| 031 | 看得見的專注圓盤 | 時間是一塊慢慢變小的顏色，不用讀數字也有感覺。提早結束也照樣收好。 | P0 | `core/focus.dart`、`screens/focus.dart`、`widgets/focus_disc.dart`、`core/scheduler.dart`、`screens/notice.dart` | 否 | 1B→1F→2C |
| 032 | 自己的節奏 | 25／5、50／10、自訂或只往上數。休息可以延長，不催你回來。 | P1 | `core/focus.dart`、`screens/focus.dart`、`screens/notice.dart` | 否 | 1F→2C |
| 033 | 專注環境音 | 雨聲、晨霧、微風用現有自製音檔，專注時單獨調整，結束就還原。 | P1 | `core/audio_service.dart`、`screens/focus.dart`、`screens/notice.dart` | 否 | 1F→2C |
| 034 | 從出門時間倒推 | 「9 點出門」往回排好洗澡、吃飯、收包包各自的開始時間。 | P2 | `core/back_plan.dart`、`screens/editor.dart` | 否 | 5A |
| 035 | 專注的小紀錄 | 只記「陪了你多久、在做什麼」，沒有目標、平均或比較，可單筆刪除。 | P1 | `core/focus.dart`、`screens/focus.dart`、`screens/records.dart` | **要**：`focus_sessions` | 1A→3F |

### C. 手札編輯與區塊（036～055）

| 編號 | 名稱 | 一句話價值 | 優先度 | 預計修改檔案 | 改 DB | 工作單 |
|---|---|---|---|---|---|---|
| 036 | 粗體、斜體、刪除、螢光筆 | 選字按一下就有重點，存成一般 Markdown，搬到別處也讀得懂。 | P0 | `core/note_markup.dart`、`widgets/note_text.dart`、`widgets/note_toolbar.dart` | 否 | 1D→2D |
| 037 | 記號自動淡掉 | 游標離開那一行，`**` 就淡成幾乎看不見；回到那行再出現。 | P1 | `widgets/note_text.dart` | 否 | 3C |
| 038 | 引用與分隔線 | 一段話、一條線，長手札就有了呼吸。 | P1 | `core/note_markup.dart`、`widgets/note_text.dart`、`widgets/note_toolbar.dart` | 否 | 1D→2D |
| 039 | 編號與兩層縮排 | 步驟自動接號，插入或刪除後重新排好。 | P1 | `core/note_markup.dart`、`widgets/note_text.dart`、`widgets/note_toolbar.dart` | 否 | 1D→2D |
| 040 | 閱讀模式 | 打開舊手札先好好讀，不會誤觸改到字；方框仍可直接勾。 | P0 | `core/note_markup.dart`、`screens/note_reader.dart`、`screens/note_editor.dart` | 否 | 1D→2D |
| 041 | 段落摺疊 | 閱讀時點標題收起一段，長筆記不再滑很久。 | P1 | `screens/note_reader.dart`、`core/note_markup.dart` | 否 | 4F |
| 042 | 目錄跳轉 | 有三個以上標題時出現小目錄，一點就到。 | P1 | `screens/note_reader.dart` | 否 | 4F |
| 043 | 斜線選單 | 行首打「/」就能插入待辦、標題、日期、模板，手不用離開鍵盤。 | P1 | `widgets/slash_menu.dart`、`screens/note_editor.dart` | 否 | 3C |
| 044 | 整行搬動 | 上移、下移、複製、刪除一整行，不用長按選字。 | P1 | `core/note_markup.dart`、`widgets/note_toolbar.dart` | 否 | 1D→2D |
| 045 | 拖曳換順序 | 閱讀模式裡按住清單就能換位置，也保留按鈕作法。 | P2 | `screens/note_reader.dart`、`core/note_markup.dart` | 否 | 4F |
| 046 | 勾好的往下放 | 做完的項目可以沉到清單底部。預設關閉，隨時能還原。 | P1 | `core/note_markup.dart`、`widgets/note_options.dart` | 否 | 1D→2D |
| 047 | 貼上自動整理 | 從網頁或其他筆記貼來的 `- [ ]`、`•`、多餘空行會變成 LUMI 的格式，可一鍵改回原文。 | P0 | `core/note_paste.dart`、`screens/note_editor.dart` | 否 | 1D→2D |
| 048 | 網址與電話可以點 | 閱讀時點一下就開啟，開之前看得到完整網址。 | P1 | `screens/note_reader.dart`、`core/host_io.dart`、`core/host_web.dart`、`android/…/kotlin/MainActivity.kt` | 否 | 2D→2E |
| 049 | 專心寫 | 只留目前這段清楚，工具列收起來，適合睡前慢慢寫。 | P2 | `screens/note_editor.dart`、`widgets/note_text.dart` | 否 | 4F |
| 050 | 想看才看的字數 | 字數與閱讀時間收在選單裡，不放在畫面上，也不設目標。 | P2 | `screens/note_editor.dart` | 否 | 4F |
| 051 | 版本時光 | 每篇留最近 10 個版本，改壞了可以拿回昨天那一版。 | P0 | `core/note_history.dart`、`screens/note_history.dart`、`core/notes.dart`、`screens/notes.dart` | **要**：`note_revisions` | 1A→3E |
| 052 | 選一段，變新手札 | 長文裡的一段抽成獨立手札，原處留下連結。 | P1 | `screens/note_editor.dart`、`core/note_links.dart` | 否 | 3C |
| 053 | 自己的模板 | 把常用的一篇存成模板，和現有四款放在一起。 | P1 | `core/note_templates.dart`、`widgets/note_options.dart` | 否 | 3E |
| 054 | 小表格 | Markdown 表格在閱讀模式排得整整齊齊，太寬時橫向捲動。 | P2 | `core/note_markup.dart`、`screens/note_reader.dart` | 否 | 4F |
| 055 | 蓋上此刻 | 一鍵插入現在的日期時間，記症狀、記小孩作息都方便。 | P2 | `widgets/note_toolbar.dart` | 否 | 4F |

手札仍存成純文字。所有樣式都是加記號，不改存檔格式，舊手札不轉換。

### D. 標籤、清單、連結與搜尋（056～075）

| 編號 | 名稱 | 一句話價值 | 優先度 | 預計修改檔案 | 改 DB | 工作單 |
|---|---|---|---|---|---|---|
| 056 | 委託也能貼標籤 | 委託與手札用同一組標籤，「家裡」的事一次看齊。 | P0 | `core/tags.dart`、`widgets/tag_picker.dart`、`core/reminder_extras.dart`、`screens/editor.dart` | 否 | 3A |
| 057 | 兩層標籤 | 「家裡/廚房」自動收在「家裡」底下，最多兩層，不會越理越亂。 | P2 | `core/tags.dart`、`widgets/tag_picker.dart` | 否 | 3A |
| 058 | 整理標籤 | 改名、合併、換顏色一次套用到所有內容，可以復原。 | P1 | `core/tags.dart`、`core/note_book.dart`、`screens/tag_manager.dart` | 否 | 3A |
| 059 | 標籤小建議 | 依你以前的用法建議一顆標籤，不點就不會加。 | P2 | `core/tags.dart`、`widgets/tag_picker.dart` | 否 | 5C |
| 060 | 存成自己的清單 | 常用的篩選存成一張清單，例如「家裡＋這週」。 | P1 | `core/smart_filter.dart`、`widgets/filter_editor.dart`、`screens/notice.dart` | 否 | 1E→3D |
| 061 | 看得懂的條件卡 | 用「全部符合／任一符合／不含」拼條件，下方立刻預覽結果。 | P1 | `core/smart_filter.dart`、`widgets/filter_editor.dart` | 否 | 1E→3D |
| 062 | 清單自己排 | 常用的放前面，不用的藏起來，可換圖示與粉彩底色。 | P2 | `widgets/smart_list_bar.dart`、`widgets/filter_editor.dart` | 否 | 3D |
| 063 | 一個搜尋找全部 | 委託、手札、封存一次找完，結果分區顯示。信封裡的不會出現。 | P0 | `core/search_index.dart`、`screens/search.dart`、`screens/home.dart` | 否 | 1E→3B |
| 064 | 搜尋小語法 | `#家裡`、`有:待辦`、`在:上週`、`-關鍵字` 可以混用，也有按鈕可點。 | P1 | `core/search_index.dart`、`screens/search.dart` | 否 | 1E→3B |
| 065 | 寫法不同也找得到 | 「台／臺」、全形半形、大小寫都當成一樣。 | P0 | `core/text_fold.dart`、`core/search_index.dart` | 否 | 1E→3B |
| 066 | 直接跳到那一行 | 結果標出命中的字，點進去就停在那裡。 | P0 | `widgets/search_hit.dart`、`screens/search.dart` | 否 | 3B |
| 067 | 最近找過、最近打開 | 常看的幾篇不用重打。只存在這支手機，可一鍵清空，信封不列入。 | P1 | `screens/search.dart`、`core/prefs.dart` | 否 | 1B→3B |
| 068 | 用 [[ ]] 連手札 | 打 `[[` 就出現標題清單，把想法串起來。 | P0 | `core/note_links.dart`、`widgets/link_picker.dart`、`screens/note_editor.dart`、`screens/note_reader.dart` | 否 | 1E→3C |
| 069 | 誰提到了這篇 | 手札底部列出連過來的手札與前後文。 | P1 | `core/note_links.dart`、`widgets/backlinks.dart`、`screens/note_reader.dart` | 否 | 1E→3C |
| 070 | 還沒連起來的提及 | 找出寫到標題但沒連結的地方，逐一確認才連，不自動改字。 | P2 | `core/note_links.dart`、`widgets/backlinks.dart` | 否 | 5C |
| 071 | 改標題，連結跟著走 | 改名後其他手札裡的連結一起更新，全部成功才算數。 | P0 | `core/note_links.dart`、`screens/note_editor.dart` | 否 | 1E→3C |
| 072 | 連到委託與夥伴 | `[[` 也能選委託或夥伴，一點就打開。 | P2 | `core/note_links.dart`、`widgets/link_picker.dart` | 否 | 5C |
| 073 | 月曆回看 | 哪天寫過就有一顆小星星；沒寫的日子只是空白，不標記、不計數。 | P1 | `screens/notes_calendar.dart`、`screens/notes.dart` | 否 | 4E |
| 074 | 往日此時 | 偶爾翻出去年今天的一頁。可以關閉，也可以「這篇別再出現」。 | P2 | `core/day_cards.dart`、`widgets/day_cards.dart`、`screens/home.dart` | 否 | 4A |
| 075 | 連結小星圖 | 把相連的手札畫成一個小星座，純欣賞也能點進去。 | P2 | `screens/link_sky.dart`、`core/note_links.dart` | 否 | 5C |

### E. 夥伴與浮島（076～090）

| 編號 | 名稱 | 一句話價值 | 優先度 | 預計修改檔案 | 改 DB | 工作單 |
|---|---|---|---|---|---|---|
| 076 | 通知語氣三段 | 「只說事情／溫柔一句／熱鬧一點」自己選，累的時候可以安靜。 | P1 | `core/notif_copy.dart`、`widgets/notice_settings.dart`、`core/services.dart` | 否 | 2F |
| 077 | 看見起步的難 | 完成標了旗標或很多步驟的委託時，夥伴說一句懂你的話，不提拖了多久。 | P1 | `core/cheer.dart`、`widgets/occurrence_tile.dart` | 否 | 4D |
| 078 | 自製鈴聲接上通知 | 已做好的 5 種通知聲真的能選，每種委託聽聲音就分得出來。 | P0 | `core/services.dart`、`core/models.dart`、`android/…/res/raw/`、`screens/settings.dart` | 否 | 2F |
| 079 | 晚安收尾卡 | 晚上打開時，夥伴陪你看今天收下了什麼；沒做的只問要不要挪到明天。 | P0 | `core/day_cards.dart`、`widgets/day_cards.dart`、`screens/home.dart` | 否 | 4A |
| 080 | 早安小預告 | 早上第一次打開，看見今天的前三件事和天空的樣子，可以關閉。 | P1 | `core/day_cards.dart`、`widgets/day_cards.dart`、`screens/home.dart` | 否 | 4A |
| 081 | 其實我還做了 | 清單外完成的事也能記一筆，收進今日手札，讓一天被看見。 | P0 | `core/note_bridge.dart`、`widgets/did_it_sheet.dart`、`screens/notice.dart` | 否 | 4B |
| 082 | 陪你坐著的夥伴 | 專注時夥伴在旁邊做自己的事，窗外跟著真實時段與島上天氣變化。 | P2 | `screens/focus.dart`、`widgets/focus_disc.dart` | 否 | 1F→3F |
| 083 | 一起收過的信 | 夥伴故事頁多一行「一起收過 32 封信」，只會增加。 | P1 | `core/cheer.dart`、`screens/friend_story.dart` | 否 | 4D |
| 084 | 放進雲裡 | 把煩惱寫下來，看它折成紙船飄走。完全不儲存，開始前會先說清楚。 | P1 | `screens/cloud_letter.dart`、`screens/notes.dart` | 否 | 4E |
| 085 | 手札便條小工具 | 選一篇手札貼在桌面。預設關閉，信封裡的選不到。 | P1 | `android/…/kotlin/LumiNoteWidget.kt`、`core/home_widget.dart`、`android/…/AndroidManifest.xml`、`android/…/res/layout/`、`android/…/res/xml/` | 否 | 4C |
| 086 | 一格新增小工具 | 桌面一顆小星星，點一下就能打字。 | P0 | `android/…/kotlin/LumiAddWidget.kt`、`main.dart`、`android/…/AndroidManifest.xml`、`android/…/res/layout/`、`android/…/res/xml/` | 否 | 4C |
| 087 | 今天三件小工具 | 可調大小的今日清單，底色跟著時段。標題沿用現有開關，預設不顯示。 | P1 | `android/…/kotlin/LumiWidget.kt`、`core/home_widget.dart`、`android/…/res/layout/` | 否 | 4C |
| 088 | 專注小工具 | 桌面上看得到專注還有多久，由系統計時，不常駐耗電。 | P2 | `android/…/kotlin/LumiFocusWidget.kt`、`core/home_widget.dart`、`android/…/AndroidManifest.xml`、`android/…/res/layout/`、`android/…/res/xml/` | 否 | 4C |
| 089 | 夥伴印章 | 完成的委託蓋上負責夥伴的小印章，回頭看像集滿郵戳的信封。 | P2 | `widgets/friend_stamp.dart`、`widgets/occurrence_tile.dart` | 否 | 4D |
| 090 | 讓 iPhone 也能響 | 網頁版不會響，改把委託匯出成行事曆檔。先實測匯入與鬧鐘，不可靠就不上架。 | P1 | `core/ics.dart`、`widgets/carry_dialogs.dart`、`screens/settings.dart` | 否 | 1G→4G |

### F. 隱私、備份、無障礙與省電（091～100）

| 編號 | 名稱 | 一句話價值 | 優先度 | 預計修改檔案 | 改 DB | 工作單 |
|---|---|---|---|---|---|---|
| 091 | 真正上鎖的信封 | 用密碼加密單篇手札，和現在的「遮住」分開。忘記密碼無法救回，會說清楚。 | P1 | `core/note_vault.dart`、`core/note_book.dart`、`screens/notes.dart`、`screens/note_editor.dart`、`core/search_index.dart`、`core/note_history.dart` | **要**：`note_vault` | 1A→5B |
| 092 | 多工畫面遮起來 | 可選：切換 App 時不顯示手札與委託內容。Android 12 以下會連截圖一起擋。預設關閉。 | P0 | `android/…/kotlin/MainActivity.kt`、`core/entry_points.dart`、`core/host_io.dart` | 否 | 2E |
| 093 | 鎖定畫面不說內容 | 鎖屏只寫「有一封委託」。用藥預設遮住，其他由你決定。 | P0 | `core/services.dart`、`widgets/notice_settings.dart` | 否 | 2F |
| 094 | 從別的 App 搬進來 | 讀 Markdown、純文字與 CSV，先預覽再匯入，可整批復原。 | P1 | `core/import_text.dart`、`widgets/carry_dialogs.dart`、`screens/settings.dart` | 否 | 1G→4G |
| 095 | 看得懂的完整匯出 | 委託、紀錄、手札打包成一般文字與表格，不裝 LUMI 也能讀。 | P1 | `core/export_all.dart`、`widgets/carry_dialogs.dart`、`screens/settings.dart` | 否 | 1G→4G |
| 096 | 備份健檢 | 按一下就試著打開最近的備份，確認真的還原得回來，完全不動現有資料。 | P0 | `core/backup_check.dart`、`screens/settings.dart` | 否 | 1G→2F |
| 097 | 自動備份放你選的地方 | 每天多存一份到你指定的資料夾，手機壞了也找得到。不選就維持現狀。 | P2 | `core/backup.dart`、`core/host_io.dart`、`android/…/kotlin/MainActivity.kt`、`screens/settings.dart` | 否 | 5D |
| 098 | 用聽的也能完成 | 螢幕閱讀器能走完新增、完成、寫手札、搜尋；所有拖曳與滑動都有替代按鈕。 | P0 | 各畫面（只補語意標籤與焦點順序） | 否 | 5Z |
| 099 | 讀得舒服的紙 | 手札的行距、字距、紙張深淺可調，和全 App 字級分開。 | P1 | `screens/note_reader.dart`、`widgets/note_text.dart` | 否 | 4F |
| 100 | 東西很多也很輕 | 只重排有變的通知，2,000 篇手札照樣順；背景不留計時器。 | P0 | `core/scheduler.dart`、`core/store.dart`、`core/search_index.dart` | 否 | 1B→1E→5Z |

## 5. 五波衝刺表

**規則：同一波的工作單可以同時開，因為每個檔案只有一張單能改。** 要改表上沒有的檔案時，停下來回報，不要順手改。

每波最後有一張**收尾單**（1Z～4Z，第 5 波是 5Z），單獨執行：合併各分支、登記新畫面的配樂（`widgets/screen_music.dart`）、更新手冊與 `PROGRESS.md`、補禁用詞名單、跑一次全套測試。平行單都不碰這些檔案，只跑自己相關的測試。

| 波 | 主題 | 可同時開 | 開工條件 | 這一波完成的編號 |
|---|---|---|---|---|
| 1 | 地基與零件 | 7 張 | W1 併入整合分支後就能開。可和 W3～W9、Cozy D～H 並行 | 無，都是零件 |
| 2 | 新增、提醒、編輯接上畫面 | 6 張 | W9 驗收完、第 1 波收尾完 | 001、002、003、004、005、007、008、009、010、011、012、013、014、015、016、017、020、021、022、023、024、027、028、029、030、031、032、033、036、038、039、040、044、046、047、048、076、078、092、093、096 |
| 3 | 找得到、連得起來 | 6 張 | 第 2 波收尾完；Cozy D 已合併 | 035、037、043、051、052、053、056、057、058、060、061、062、063、064、065、066、067、068、069、071、082 |
| 4 | 陪伴、小工具、帶得走 | 7 張 | 第 3 波收尾完；4D 另等 Cozy Z3 | 018、025、041、042、045、049、050、054、055、073、074、077、079、080、081、083、084、085、086、087、088、089、090、094、095、099 |
| 5 | 進階與總驗收 | 4 張，再單獨跑 5Z | 第 4 波收尾完；5B 等你同意 | 006、019、026、034、059、070、072、075、091、097、098、100 |

額度有限時，一次開 3～4 張就好。建議先開的順序：第 1 波 1A、1B、1C、1D；第 2 波 2A、2B、2D、2C；第 3 波 3B、3C、3E；第 4 波 4A、4B、4C。

### 第 1 波：地基與零件

幾乎沒有新畫面，專注頁做好了但還沒有入口。

| 工作單 | 內容 | 相關編號 | 這一波只有它能改的檔案（**粗體**＝新檔） | 要等 |
|---|---|---|---|---|
| 1A | 資料庫 v12 與重複規則 | 005、006、028、035、051、091 | `core/db.dart`、`core/backup.dart`、`core/models.dart`、**`core/recurrence.dart`** | 無。**合併前由 Opus 複查** |
| 1B | 通知核心與設定鍵 | 020、021、022、023、024、027、029、031、067、100 | `core/scheduler.dart`、`core/store.dart`、`core/prefs.dart`、`core/reminder_extras.dart`、**`core/alert_plan.dart`** | 無 |
| 1C | 中文語句零件 | 001、002、003、004、008、009、010、011 | **`core/parse/numerals.dart`**、**`core/parse/phrases.dart`**、**`core/parse/multi.dart`** | 無 |
| 1D | 手札文字核心 | 036、038、039、040、044、046、047 | **`core/note_markup.dart`**、**`core/note_paste.dart`** | 無 |
| 1E | 搜尋、連結、篩選核心 | 060、061、063、064、065、068、069、071、100 | **`core/text_fold.dart`**、**`core/search_index.dart`**、**`core/note_links.dart`**、**`core/smart_filter.dart`** | 無 |
| 1F | 專注計時頁 | 031、032、033、082 | **`core/focus.dart`**、**`screens/focus.dart`**、**`widgets/focus_disc.dart`**、`core/audio_service.dart` | 無 |
| 1G | 帶得走的檔案 | 090、094、095、096 | **`core/ics.dart`**、**`core/export_all.dart`**、**`core/import_text.dart`**、**`core/backup_check.dart`** | 無 |

### 第 2 波：接上畫面

| 工作單 | 內容 | 相關編號 | 這一波只有它能改的檔案（**粗體**＝新檔） | 要等 |
|---|---|---|---|---|
| 2A | 快速新增升級 | 001、002、003、004、007、008、009、010、011、012、020 | `core/quick_parse.dart`、`widgets/quick_add_bar.dart`、**`core/capture_memory.dart`**、**`widgets/paste_split_sheet.dart`** | 1B、1C |
| 2B | 委託表單升級 | 005、013、014、021、022、027、028、029 | `screens/editor.dart`、**`widgets/alert_options_card.dart`**、**`widgets/repeat_rule_picker.dart`**、`core/quick_time.dart`、`widgets/quick_time_chips.dart`、`core/scheduler.dart`、`core/store.dart` | 1A、1B |
| 2C | 委託頁升級 | 024、029、030、031、032、033 | `screens/notice.dart`、`core/agenda.dart`、`widgets/smart_list_bar.dart`、**`widgets/one_thing_card.dart`** | 1B、1F |
| 2D | 手札編輯與閱讀 | 036、038、039、040、044、046、047、048 | `widgets/note_text.dart`、`screens/note_editor.dart`、`widgets/note_toolbar.dart`、`widgets/note_options.dart`、**`screens/note_reader.dart`** | 1D |
| 2E | 手機入口 | 015、016、017、048、092 | `android/…/kotlin/MainActivity.kt`、`android/…/AndroidManifest.xml`、**`android/…/res/xml/shortcuts.xml`**、`web/manifest.json`、**`core/entry_points.dart`**、**`widgets/entry_sheet.dart`**、`main.dart`、`core/host_io.dart`、`core/host_web.dart` | 無 |
| 2F | 通知與設定 | 023、076、078、093、096 | `screens/settings.dart`、**`widgets/notice_settings.dart`**、`core/services.dart`、`core/notif_copy.dart`、`core/models.dart`、`android/…/res/raw/` | 1A、1B、1G |

2C、2B 都用到「輕鬆」標記，2C、2B、2F 都用到預告規則：讀寫方法由 1B 先定好，第 2 波只呼叫、不改。2D 開網址時呼叫 2E 的 `hostOpenUrl(String)`，函式簽名先約定好，合併順序是 2E 先、2D 後。

### 第 3 波：找得到、連得起來

| 工作單 | 內容 | 相關編號 | 這一波只有它能改的檔案（**粗體**＝新檔） | 要等 |
|---|---|---|---|---|
| 3A | 標籤 | 056、057、058 | **`core/tags.dart`**、`core/note_book.dart`、**`widgets/tag_picker.dart`**、**`screens/tag_manager.dart`**、`screens/editor.dart`、`core/reminder_extras.dart` | 2B |
| 3B | 全域搜尋 | 063、064、065、066、067 | `core/search_index.dart`、**`screens/search.dart`**、**`widgets/search_hit.dart`**、`screens/home.dart` | 1E |
| 3C | 雙向連結 | 037、043、052、068、069、071 | `core/note_links.dart`、`widgets/note_text.dart`、`screens/note_editor.dart`、`screens/note_reader.dart`、**`widgets/link_picker.dart`**、**`widgets/backlinks.dart`**、**`widgets/slash_menu.dart`** | 1E、2D |
| 3D | 自訂清單 | 060、061、062 | `screens/notice.dart`、`widgets/smart_list_bar.dart`、`core/smart_filter.dart`、**`widgets/filter_editor.dart`** | 1E、2C |
| 3E | 手札版本與模板 | 051、053 | **`core/note_history.dart`**、**`screens/note_history.dart`**、**`core/note_templates.dart`**、`core/notes.dart`、`screens/notes.dart`、`widgets/note_options.dart` | 1A、2D |
| 3F | 專注紀錄 | 035、082 | `core/focus.dart`、`screens/focus.dart`、`widgets/focus_disc.dart`、`screens/records.dart` | 1A、1F |

3D 用標籤篩選時，只讀 1B 定好的 `reminder_extras` 與現有的手札標籤，不必等 3A。

### 第 4 波：陪伴、小工具、帶得走

| 工作單 | 內容 | 相關編號 | 這一波只有它能改的檔案（**粗體**＝新檔） | 要等 |
|---|---|---|---|---|
| 4A | 早晚小卡 | 074、079、080 | `screens/home.dart`、**`core/day_cards.dart`**、**`widgets/day_cards.dart`** | 3B |
| 4B | 做到了與有空再說 | 025、081 | `screens/notice.dart`、`core/note_bridge.dart`、**`widgets/did_it_sheet.dart`** | 3D |
| 4C | 桌面小工具 | 018、085、086、087、088 | `core/home_widget.dart`、`main.dart`、`android/…/kotlin/LumiWidget.kt`、**`android/…/kotlin/LumiNoteWidget.kt`**、**`android/…/kotlin/LumiAddWidget.kt`**、**`android/…/kotlin/LumiFocusWidget.kt`**、**`android/…/kotlin/QuickAddTile.kt`**、`android/…/AndroidManifest.xml`、`android/…/res/layout/`、`android/…/res/xml/` | 2E、1F |
| 4D | 夥伴回饋 | 077、083、089 | **`core/cheer.dart`**、**`widgets/friend_stamp.dart`**、`widgets/occurrence_tile.dart`、`screens/friend_story.dart` | 2C；Cozy Z3 已合併 |
| 4E | 手札回看 | 073、084 | `screens/notes.dart`、**`screens/notes_calendar.dart`**、**`screens/cloud_letter.dart`** | 3E |
| 4F | 編輯深化 | 041、042、045、049、050、054、055、099 | `widgets/note_text.dart`、`screens/note_editor.dart`、`screens/note_reader.dart`、`widgets/note_toolbar.dart`、`core/note_markup.dart` | 3C |
| 4G | 匯出與匯入 | 090、094、095 | `screens/settings.dart`、`core/ics.dart`、`core/export_all.dart`、`core/import_text.dart`、**`widgets/carry_dialogs.dart`** | 1G、2F |

### 第 5 波：進階與總驗收

| 工作單 | 內容 | 相關編號 | 這一波只有它能改的檔案（**粗體**＝新檔） | 要等 |
|---|---|---|---|---|
| 5A | 進階時間 | 006、026、034 | `core/recurrence.dart`、**`core/lunar.dart`**、`core/quick_parse.dart`、`widgets/repeat_rule_picker.dart`、`screens/editor.dart`、**`core/day_load.dart`**、**`core/back_plan.dart`**、`screens/notice.dart` | 2A、2B、4B |
| 5B | 真正上鎖的信封 | 091 | **`core/note_vault.dart`**、`core/note_book.dart`、`screens/notes.dart`、`screens/note_editor.dart`、`core/search_index.dart`、`core/note_history.dart` | 1A、3E、4E、4F。**合併前由 Opus 複查** |
| 5C | 連結與標籤延伸 | 059、070、072、075 | `core/note_links.dart`、`widgets/backlinks.dart`、`widgets/link_picker.dart`、**`screens/link_sky.dart`**、`core/tags.dart`、`widgets/tag_picker.dart` | 3A、3C |
| 5D | 語音與備份資料夾 | 019、097 | `android/…/kotlin/MainActivity.kt`、`core/host_io.dart`、`core/host_web.dart`、`core/backup.dart`、`screens/settings.dart`、`widgets/quick_add_bar.dart` | 2A、4G |
| 5Z | 無障礙與效能總驗收 | 098、100 | 各畫面（A～D全部合併後才開，單獨一條） | 5A～5D |

## 6. 工作單重點

每張單：從最新整合分支切出、一張一個分支、`dart analyze lib test` 0 errors、360×640 與字級 130% 不溢出、「減少動態」可用。平行單由 Sonnet 做；1A 與 5B 合併前由 Opus 複查。

**第 1 波**

- **1A 資料庫 v12 與重複規則**：第 3 節的 3 張表與 1 個欄位、備份清單；`Reminder.rule` 與純函式 `occursByRule`。不做畫面。驗收：`v12_migration_test.dart`：v3、v11 升 v12 逐欄比對，每一步注入失敗都退回 v11；v11 備份可匯入。
- **1B 通知核心與設定鍵**：預告、追提醒、安靜時段、休息日的排程；重排只送出有變的通知；本計畫用到的設定鍵一次加齊。驗收：`alert_plan_test.dart`：編號不重疊、總數不超過 450、完成後追提醒消失、休息日不排非用藥通知。
- **1C 中文語句零件**：數字、多時段、星期組合、結束日、分行的純函式。先不接 `quick_parse.dart`，避免和 W4 相撞。驗收：`parse_phrases_test.dart`：每種句型至少 3 例，另有 20 句不可誤判的日常句子。
- **1D 手札文字核心**：把純文字拆成區塊與行內樣式、行操作、貼上轉換，全是純函式。驗收：`note_markup_test.dart`：拆解後接回去必須逐字相同；舊手札文字零改動。
- **1E 搜尋、連結、篩選核心**：記憶體索引、字形統一、`[[ ]]` 解析、清單條件。驗收：`search_index_test.dart`：2,000 篇查詢在測試機 50 毫秒內（待量）；信封與暫存區不會出現。
- **1F 專注計時頁**：計時狀態、圓盤、陪伴小景、環境音。先做成獨立頁，入口由 2C 接。驗收：`focus_test.dart`：背景 30 分鐘回來時間正確；時鐘往回調不出錯；暫停與提早結束。
- **1G 帶得走的檔案**：行事曆檔、可讀匯出、文字匯入、備份健檢的純資料處理，不做畫面。驗收：`carry_test.dart`：匯出再匯入內容相同；壞檔不丟例外；健檢不寫入正式資料庫。

**第 2 波**

- **2A 快速新增升級**：把 1C 接上輸入列。驗收：W4 的測試全部保留；一次拆 20 行只寫入一次；組字中不解析。
- **2B 委託表單升級**：新的提醒選項、進階重複、自訂時間籤條；有 `rule` 的提醒一律用單次鬧鐘排。驗收：完成後再排的復原會還原日期；沒用新選項的提醒，排出的通知與改版前相同。
- **2C 委託頁升級**：休息日、小力氣清單、一次一件、專注入口。驗收：休息日不寫入任何略過紀錄；一次一件不顯示總數。
- **2D 手札編輯與閱讀**：把 1D 接上編輯頁，新增閱讀模式。驗收：W7 的測試全部保留；**手機注音實打過才算完成**。
- **2E 手機入口**：分享、選字、捷徑、開網址、多工畫面遮蔽。驗收：冷啟動與熱啟動各一次；空白、超長、含控制字元的分享文字都不出錯。
- **2F 通知與設定**：新通知頻道與鈴聲、通知語氣、鎖屏遮蔽、安靜時段、備份健檢入口。驗收：舊頻道照常可用；每種設定組合都對應到存在的頻道。

**第 3 波**

- **3A 標籤**：委託與手札共用標籤，整理頁由標籤選單進入。驗收：改名與合併可復原；舊備份的標籤不變。
- **3B 全域搜尋**：一個搜尋頁找委託與手札，首頁放入口。驗收：信封內容不會從結果、片段、最近搜尋漏出。
- **3C 雙向連結**：`[[ ]]`、反向連結、斜線選單、選取抽成新手札。驗收：改名在單一 Transaction 內改完所有連結；同名手札會請使用者選。
- **3D 自訂清單**：條件卡、儲存、排序。驗收：條件所指的標籤被刪掉時，清單照常打開。
- **3E 手札版本與模板**：儲存時留版本；自訂模板。版本紀錄從列表的長按選單進入。驗收：每篇最多 10 版；還原前先把現況存成一版。
- **3F 專注紀錄**：寫入紀錄與溫和回看，陪伴小景加上時段與天氣。驗收：沒有平均、排名、目標線；沒用過時整塊不出現。

**第 4 波**

- **4A 早晚小卡**：早安、晚安、往日此時三張卡，一次只出現一張。驗收：關掉後不再出現；信封與心情「難過」的手札不會被翻出來。
- **4B 做到了與有空再說**：委託與手札之間的兩個新出口。驗收：有草稿時不遺失文字；移動後可整筆復原。
- **4C 桌面小工具**：四種小工具與快速設定方塊。驗收：內容預設不含標題與手札文字；App 更新後舊小工具仍在原位。
- **4D 夥伴回饋**：完成時的一句話、印章、夥伴陪伴紀錄。驗收：台詞通過禁用詞掃描；好感與星光數值不變。
- **4E 手札回看**：月曆回看與放進雲裡。驗收：放進雲裡的文字不寫入資料庫、草稿、備份或紀錄檔。
- **4F 編輯深化**：摺疊、目錄、拖曳、專心寫、閱讀排版。驗收：拖曳後文字與順序正確；字級 130% 不溢出。
- **4G 匯出與匯入**：把 1G 接上設定頁。行事曆匯出先在 iPhone 實測再決定要不要上架。驗收：匯出前顯示隱私說明；匯入先預覽、可整批復原。

**第 5 波**

- **5A 進階時間**：農曆、今日份量、倒推準備。驗收：農曆換算抽 60 個日期對照中央氣象署或同等資料；閏月有明確規則。
- **5B 真正上鎖的信封**：見第 10 節，**你同意後才開工**。驗收：鎖上後，正文、草稿、版本、搜尋索引都找不到明文；密碼錯誤不改資料。
- **5C 連結與標籤延伸**：未連結提及、連到委託與夥伴、連結小星圖、標籤建議。驗收：300 篇的星圖靜止時不重畫；全部功能不開星圖也用得到。
- **5D 語音與備份資料夾**：系統語音輸入、把自動備份另存到你選的資料夾。驗收：資料夾權限被收回時，改回 App 內備份並溫和說明。
- **5Z 無障礙與效能總驗收**：全 App 螢幕閱讀器、焦點順序、大量資料實測，只修找到的問題。驗收：見第 8 節。

## 7. 施工前要知道的事

讀現有程式找到的，不先處理會出錯。

| 主題 | 現況 | 做法 |
|---|---|---|
| 通知編號 | 每個提醒有 1,000 個編號，單次用 200～259，延後用 995～999 | 預告用 300～359，追提醒用 400～459 |
| 通知總數 | `ReminderScheduler` 全部最多 450 個 | 預告與追提醒只排 7 天內（待量）；超過時先捨棄它們，**正點提醒永遠優先** |
| 專注結束的通知 | 兩個同步程式都會取消不認得的編號：提醒管 20 億以下，空島管 20 億以上 | 1B 在提醒區段最上方保留一小段給專注，`sync` 略過它 |
| 專注計時 | Android 14 起，常駐服務要宣告類型；「其他用途」[送審時要說明](https://developer.android.com/develop/background-work/services/fgs/service-types) | 不用常駐服務。記住結束時間，排一個單次通知就好 |
| 休息日 | 每天重複的通知由系統自己響，App 沒打開也會響 | 沿用「提早完成」的做法：那天改排單次通知。只能在 App 裡開啟當下生效 |
| 追提醒 | 滑掉通知時 App 不會知道 | 最多再響 2 次就停；點「完成」才會提早取消 |
| 換通知聲音 | Android 的通知頻道建立後不能改聲音 | 每種聲音開新頻道，舊頻道保留給舊提醒 |
| 中文搜尋 | 可搜中文片段的 trigram 索引[從 SQLite 3.34 才有](https://github.com/simonw/sqlite-fts5-trigram)，而 [Android 13 內建的是 3.32](https://developer.android.com/reference/android/database/sqlite/package-summary) | 不用資料庫索引，改在記憶體裡找 |
| iPhone 行事曆檔 | 使用者回報[不同 iOS 版本結果不一](https://discussions.apple.com/thread/255910569)，鬧鐘是否保留沒查到 | 090 先用實機試一個檔案，不行就不上架，也不宣稱會響 |
| 上鎖的手札 | 草稿、版本、搜尋索引、舊的自動備份都可能留有明文 | 前三者上鎖時一起清掉；舊備份無法代為清除，畫面要說明 |

### 和 Cozy v2 搶同一個檔案的地方

| 檔案 | Cozy 的工作單 | 本清單 | 規則 |
|---|---|---|---|
| `core/note_book.dart` | D（登記信紙） | 3A、5B | D 先合併 |
| `screens/friend_story.dart` | Z2、Z3 | 4D | Z3 先合併 |
| `screens/handbook.dart`、`docs/PROGRESS.md` | Z1～Z3 | 各波收尾單 | 兩邊的收尾單不同時跑 |
| `screens/island.dart`、`island/` | C、E、Z1～Z3 | 不碰 | 本清單沒有任何單改空島畫面 |

## 8. 總驗收（5Z）

- 從 1.2.0（v3）一路升到 v12 逐欄比對；v11 備份匯入 v12；中途失敗完整退回。
- 用 TalkBack 走完：新增一封、完成、延後、寫手札、勾方框、搜尋、開版本紀錄。觸控目標至少 48 dp。
- 1,000 封委託、2,000 篇手札：開頁、搜尋、儲存的時間先量再定標準。改一封委託時，只有那封的通知被重排。
- 實機：Android 7～10 一支、Android 14 以上一支、iPhone 網頁版一支。項目含注音輸入、分享進來、追提醒在 App 關閉時會響、休息日不響、鎖屏遮蔽、四種小工具。
- 拜訪碼解開後，找不到任何手札、委託、標籤、專注紀錄。

## 9. 想過、但沒放進來的

| 功能 | 原因 |
|---|---|
| 手札貼照片、錄音 | 備份目前是單一文字檔，放不下媒體；做一半會讓人以為已備份。要做得先改備份格式 |
| 全螢幕鬧鐘 | Android 14 起，Google Play [只留給通話與鬧鐘類 App](https://source.android.com/docs/core/permissions/fsi-limits)，而且壓迫感太重 |
| 到了某地提醒 | 需要背景定位權限，和「隱私留在手機」不合 |
| AI 摘要或拆解 | 要連網或放很大的模型；011、034 用固定規則先滿足大部分需求 |
| 多人共用、雲端同步 | 需要帳號與伺服器 |
| 指紋解鎖 | 要新套件並改 `MainActivity` 的類型。091 先用密碼，之後再評估 |
| 沒有時間的委託 | 沿用既有決定，放手札（025） |

## 10. 需要你決定的事

不決定也能先做前 4 波（5B 除外）。施工時以「預設」為準。

| 問題 | 預設 | 另一個選擇 |
|---|---|---|
| 091 忘記密碼就救不回來，要做嗎？ | 先不做，等你同意 | 做；開啟前要再輸入一次密碼並確認說明 |
| 追提醒（022）要不要預設開啟？ | 關閉，逐項開 | 用藥預設開 1 次 |
| 休息日（024）的委託怎麼記？ | 不留紀錄、不算進完成率 | 記成「休息」，紀錄頁看得到 |
| 早晚小卡（079、080）預設？ | 晚安開、早安關 | 兩張都關，由使用者自己開 |

## 11. 還沒驗證的

- 沒有執行 Flutter，也沒有實機。第 7 節是讀程式的結論；第 3 節的 SQL 只在桌面 SQLite 試過建表與退回。
- W3～W9 尚未施工，它們的新檔名與介面可能會變。每波開工前先核對一次檔案表。
- 工作量沒有估時間，因為沒有可靠依據。5Z 與所有實機項目需要你或測試者操作手機。
