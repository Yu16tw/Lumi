# LUMI v1.5.0「Living World 活態世界」實作總計畫

2026-12-23，依 `feat/v1.4-management`（`134f27d`）的程式碼撰寫，給 Sonnet 逐項實作。只有規劃：沒有改程式、沒有算圖、沒有跑 Flutter 測試。第 2.1 節的 SQL 已在桌面 SQLite 試跑過建表、限制與退回，尚未在 Android 7～10 的舊版本上試。

- 標「待量」的數字是起始值，要量過才算數。行號會變，請用函式名稱找位置。
- 同時有別的工作在改這個分支（三項安全修正、地形、角色動畫）。動工前先重讀第 1 節列的檔案。

## 0. 結論

| 功能 | 動 SQLite？ | 新資料表 | 依賴 |
|---|---|---|---|
| F0 地基（遷移、設定、備份） | **是，只有這裡** | 一次建好下面 8 張 | v1.4 已合併 |
| F1 天氣與環境音 | 否，只加設定值 | 無 | F0 |
| F2 夥伴作息與好感解鎖 | **是** | `bond_rewards`、`friend_keepsakes` | F0、F1 |
| F3 四季小節慶 | **是** | `festival_log`、`festival_recipes`、`festival_souvenirs` | F0、F1、F2 的小擺飾圖層 |
| F4 觀光分享碼 | **是** | `share_profile`、`visited_islands`、`visit_hearts` | F0（排最後才能帶上擺飾） |
| F5 體感與無障礙 | 否，只加設定值 | 無 | F0 |

- **推薦順序：F0 → F5 → F1 → F2 → F3 → F4。** F5 提前，因為字體放大與震動規則會影響後面每一個新畫面，晚做就要重修一輪。
- **只有 F0 能碰 `db.dart` 和 `kDbVersion`。** F1～F5 發現缺欄位時，停下來回報，不要自己加 v11。
- F1、F5、F4 不需要新美術。F2、F3 需要 22 張小圖（第 9 節），沒有圖時用程式畫的替代圖，功能可以先完成。

## 1. 開工前提

1. v1.4 的 3 項必修（`review_v9_and_backup.md` 的 M1～M3）已修好並驗過，S8 已決定，v9 已凍結並合併。**v9 還可能改動時，不可以開始寫 v10。**
2. v1.4.0 的 APK 已打包，號碼已記進 `version_codes.txt`。v1.5.0 用更大的號碼。
3. 地形 P0 的記憶體計算已完成。目前地面、環景與快取最壞合計約 116 MB，已超過網頁版 96 MB 上限；沒修好前，F2、F3 的新圖不能進網頁版。

既有程式中會被用到的事實：

| 事實 | 位置 | 對計畫的影響 |
|---|---|---|
| 正式版沒有網路權限 | `RELEASE_CHECKLIST.md` | 天氣**不能**抓真實氣象，改為本機推算；訪友只靠複製貼上 |
| 地面錄成圖快取，光色一變就全部重錄 | `GroundPainter.zone` | 天氣**不可**改 `Lighting`，只能在上面疊一層 |
| 音訊已有 `bgm`、`ambience`、`spot` 三個循環槽 | `audio_service.dart` 的 `LoopSlot` | 天氣聲加第四槽 `weather`，不搶 `spot` |
| 已有作息權重 `friendHabits` 與 `nextStroll` | `roaming.dart` | F2 是在它上面加決策層，不是重寫 |
| 故事已在好感 0／10／30／70／150 解鎖 | `friends_lore_v2.json` | 新里程碑錯開這些數字 |
| 相框記在 `progress`，鍵名 `frame_*` | `demo_layouts.dart` 的 `Frame` | 角色相框、節慶相框沿用，不另開表 |
| `letters.kind`、`academy_orders.kind` 是文字，用 `byName` 讀 | `repo.dart` | 可加新種類不必遷移，但舊版讀不了（舊版本來就開不了 v10） |
| 建築固定 100 棟，測試與成就都寫死 | `kBuildingCount` | 小擺飾**不可**加進建築目錄 |
| 移除 `IslandGame` 時會一併清掉圖片快取 | `IslandGame.onRemove` | 訪友要先關掉自己的島，同時間只有一個遊戲 |
| 狀態標籤已經是圖示加文字 | `notice_ui.dart` 的 `StatusChip` | F5 是補缺口，不是從零做 |

## 2. F0 地基：一次乾淨的 v9 → v10

### 2.1 遷移內容

只有 8 個 `CREATE TABLE`：不改舊表、不搬資料、不刪除、不需要 backfill。放在 `lumiMigrations` 最後一項，版本標 `1.5.0`，由現有的 `runMigrations` 在同一個 Transaction 執行。

```sql
-- F2 -----------------------------------------------------------
CREATE TABLE bond_rewards(
  creature_id TEXT NOT NULL,
  milestone INTEGER NOT NULL,
  unlocked_at INTEGER NOT NULL,
  seen_at INTEGER,
  PRIMARY KEY(creature_id, milestone));
CREATE TABLE friend_keepsakes(
  item_id TEXT PRIMARY KEY,
  creature_id TEXT NOT NULL,
  obtained_at INTEGER NOT NULL,
  grid_x INTEGER CHECK (grid_x IS NULL OR (grid_x >= 0 AND grid_x < 72)),
  grid_y INTEGER CHECK (grid_y IS NULL OR (grid_y >= 0 AND grid_y < 72)),
  is_flipped INTEGER NOT NULL DEFAULT 0,
  CHECK ((grid_x IS NULL) = (grid_y IS NULL)));
-- F3 -----------------------------------------------------------
CREATE TABLE festival_log(
  season_key TEXT PRIMARY KEY,          -- 例：winter_2026（以開始那年命名）
  festival TEXT NOT NULL,
  joined_at INTEGER NOT NULL,
  orders_done INTEGER NOT NULL DEFAULT 0 CHECK (orders_done >= 0),
  last_order_at INTEGER);
CREATE TABLE festival_recipes(
  recipe_id TEXT PRIMARY KEY,
  learned_at INTEGER NOT NULL);
CREATE TABLE festival_souvenirs(
  item_id TEXT PRIMARY KEY,
  festival TEXT NOT NULL,
  obtained_at INTEGER NOT NULL,
  grid_x INTEGER CHECK (grid_x IS NULL OR (grid_x >= 0 AND grid_x < 72)),
  grid_y INTEGER CHECK (grid_y IS NULL OR (grid_y >= 0 AND grid_y < 72)),
  is_flipped INTEGER NOT NULL DEFAULT 0,
  CHECK ((grid_x IS NULL) = (grid_y IS NULL)));
-- F4 -----------------------------------------------------------
CREATE TABLE share_profile(
  id INTEGER PRIMARY KEY CHECK (id = 1),
  island_uid TEXT NOT NULL,
  island_name TEXT NOT NULL,
  created_at INTEGER NOT NULL);
CREATE TABLE visited_islands(
  island_uid TEXT PRIMARY KEY,
  island_name TEXT NOT NULL,
  code TEXT NOT NULL,
  added_at INTEGER NOT NULL,
  last_visit_at INTEGER);
CREATE TABLE visit_hearts(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  direction TEXT NOT NULL CHECK (direction IN ('out', 'in')),
  heart_id TEXT NOT NULL,
  island_uid TEXT NOT NULL,
  sticker TEXT NOT NULL,
  friend_id TEXT NOT NULL,
  made_at INTEGER NOT NULL,
  UNIQUE(direction, heart_id));
```

**表的歸屬：** 每張表只由自己的功能寫入。F2、F3 的擺飾各有各的表，只共用「怎麼畫」和「這一格能不能放」。

### 2.2 遷移規則
- 禁用 `deleteDatabase`、`DROP`、`ON CONFLICT DO UPDATE`。寫入一律「`INSERT OR IGNORE` 再 `UPDATE`」，值用參數傳。`INSERT OR IGNORE` 連 `CHECK`、`NOT NULL` 不合也會默默略過，所以座標與必填值要先在程式裡檢查。
- 不可使用 `*_48` 與 `idx_placements_cell` 這些名稱（v9 留下的舊表與舊索引）。
- **凍結點：** 第一個 v10 的 APK 或網頁版交給任何人之後，`_v10` 一個字都不能再改。所以 F0 合併前要先確認 F2～F4 的欄位夠用。
- 升到 v10 就不能退回 v1.4。網頁版部署前要再提醒一次。

### 2.3 備份與設定
- `backupTables` 加入全部 8 張表。順序不拘，沒有外鍵。
- 匯入 v9 以前的備份時，8 張表會是空的，這是現有「整份取代」的正常結果；好感獎勵在下次進島時依好感度自動補發。
- `Prefs.version` 3 → 4，一次加完 4 個鍵：`weather_mode`（`auto`）、`ambience_on`（`true`）、`festival_on`（`true`）、`text_size`（`100`）。全部加進 `_exportable`；匯入時檢查型別與允許值，不合就用預設值。
- 節慶預覽是暫時狀態，**不存**。
- 版本號改 `1.5.0`；`DATA_AND_UPDATES.md` 的版本表加一列。

**檔案：** 改 `core/db.dart`、`backup.dart`、`prefs.dart`、`version.dart`、`pubspec.yaml`、`docs/DATA_AND_UPDATES.md`；新增 `test/v10_migration_test.dart`；擴充 `test/upgrade_to_v140_test.dart`、`backup_code_test.dart`。

**測試**
- 從 v3 與 v9 各升到 v10，舊表逐欄、逐列相同，`*_48` 舊表也還在。
- 8 張表逐張在建立時讓它失敗，每次都完整退回 v9，且可重試成功。
- 全新安裝與升級得到的表結構相同。
- 座標只填一半、超出 0–71、重複的愛心，資料庫都拒絕。
- v8、v9 備份可匯入 v10；v10 備份匯出再匯入逐列相同；v11 備份被拒絕。
- 原始碼掃描：`_v10` 沒有 `DROP`、`DELETE`、`ALTER`；整個 `lib` 沒有 `deleteDatabase` 呼叫與 `ON CONFLICT DO UPDATE`。
- 設定 v3 → v4 不改動使用者原本的任何值。

## 3. F5 極致體感與無障礙（第二個做）

### 3.1 震動
- 沿用現有「震動回饋」開關（`haptics`），不加第二個。所有震動只走 `cues.dart`；`island.dart` 裡直接呼叫 `HapticFeedback` 的那一行改掉。

| 手感 | 用在 |
|---|---|
| `selectionClick` | 翻頁、切書籤、抱起夥伴、筆刷換格 |
| `lightImpact` | 擺放、收成、撿拾、貼愛心 |
| `mediumImpact` | 提醒按完成、升級、解鎖大區、里程碑 |
| 不震動 | 錯誤、略過、延後、背景事件、天氣 |

- 兩次震動至少隔 80 毫秒；連續刷地形每秒最多 6 次。「略過」不給任何負面手感。
- iPhone 網頁版：Safari 不支援標準的網頁震動介面，設定頁要顯示「這台裝置的瀏覽器不支援震動」。不加第三方套件繞過。

### 3.2 字體 100％／115％／130％
- 在 `Comfort` 包一層 `TextScaler`：**手機系統字級 × App 倍率**，合計最高 2.0；系統本身已超過 2.0 時照系統，不可縮小。
- Flame 畫布上的字（泡泡、地名、飄字）不吃 `MediaQuery`，要把倍率傳進 `IslandGame`；泡泡寬度與換行一起放大。
- 高度寫死的元件改用 `textRoom` 或最小高度。`TextScaler.noScaling` 只准留在純裝飾徽章。
- 選項用三個實際大小的「字」當樣本，按下立即生效，不用重開。

### 3.3 色弱友善的雙編碼
- 規則：**拿掉顏色後，仍能用形狀或文字分辨。**
- 新增 `widgets/status_mark.dart`，每種狀態有自己的外形：待處理＝空心圓、完成＝實心圓加勾、延後＝沙漏、略過＝右箭頭、未確認＝虛線圓加問號。`StatusChip`、委託所、紀錄頁、主畫面共用。
- 用藥一律多一個膠囊外框加「藥」字，和一般提醒分開。「未確認」不用紅色與驚嘆號。
- 建造預覽目前只用薄荷綠與粉紅區分，**這是現有缺口**：不可擺放時加斜線與叉號。
- 小地圖的夥伴、驚喜、可收成改成圓、菱形、水滴三種形狀。
- 每個標記都有 `Semantics` 文字，例如「用藥，已完成」。

### 3.4 鏡頭轉場
- 現在的 `_camGoal` 是指數趨近，起步太突然。改成有始有終的曲線：`easeInOutCubic`，時間依距離 450～900 毫秒，縮放一起插值。
- 使用者一碰畫面就立刻中斷，從當下位置接手。
- 進入空島：從 0.9 倍推到上次的縮放，600 毫秒。頁面切換維持 `fadeRoute`。
- 「減少動態」開啟時直接到位。

**檔案：** 改 `core/cues.dart`、`widgets/comfort.dart`、`notice_ui.dart`、`minimap.dart`、`ui.dart`、`screens/settings.dart`、`notice.dart`、`records.dart`、`home.dart`、`island.dart`、`island/island_game.dart`；新增 `island/camera_glide.dart`（純計算）、`widgets/status_mark.dart`。

**效能：** 不增加每幀成本；轉場期間不可觸發地面重錄。

**測試**
- `haptics_test`：關閉時一次都不震；同一動作的手感固定；80 毫秒節流；`lib` 內只有 `cues.dart` 直接呼叫 `HapticFeedback`。
- `text_size_test`：3 種倍率 × 系統 1.0／1.3／1.5／2.0，合計正確；全部頁面在 360×760 不溢位。
- `status_mark_test`：5 種狀態轉成灰階後外形兩兩不同；語意文字齊全；用藥標記存在。
- `camera_glide_test`：起點終點準確、不超出島界、中途觸碰即停、減少動態一步到位。

## 4. F1 動態天氣與環境音（第三個做）

### 4.1 規則：新檔 `core/weather.dart`（純函式）
- 輸入：本地時間與 `economy_state` 既有的 `seed`。同一時間重開 App，天氣一定相同，**不必存檔**。
- 不連網、不讀定位、不宣稱是真實天氣。畫面用語是「空島天氣」。

| 天氣 | 條件 | 起始機率 |
|---|---|---|
| 晴天柔光束 | 預設；光束只在 5–19 時 | 其餘時間 |
| 清晨薄霧 | 只在 5–8 時，最後 30 分鐘淡出 | 每天 35％ |
| 細雨 | 每天最多一場，40～90 分鐘；霧和雨不重疊 | 每天 25％（夏 35％、冬 15％） |

- 變化用 20 秒漸進，回傳 0～1 的強度，不突然切換。跨午夜的雨要接得上。
- **天氣不影響任何產量、好感、提醒。** 不寫「下雨了快來」這類催促文字。
- 設定：自動／固定晴天／固定細雨／固定薄霧。使用者固定時段（例如永遠星空）時，霧只在清晨出現的規則照固定的時段判斷。

### 4.2 畫面：新檔 `island/weather_paint.dart`

| 元素 | 畫法 |
|---|---|
| 光束 | 3～5 條斜向漸層四邊形，極慢飄移，加法混色，最高 10％ 透明度 |
| 細雨 | 螢幕座標的短線，一次 `drawRawPoints` 畫完；位置由時間算出，不建立粒子物件 |
| 雨天色調 | 一層霧藍灰半透明矩形，最高 12％；**不改 `Lighting`** |
| 屋頂水光 | 從現有 `SpriteMask` 找每棟建築的上緣，取 6～10 點快取；雨中小水花，雨後 3 分鐘留下慢閃亮點，一次 `drawAtlas` |
| 薄霧 | 重用 `assets/scenery/cloud_a`、`cloud_b`，放大後緩慢橫移 |
| 小葉傘 | 程式畫的一片葉子加葉柄，畫在夥伴頭上，跟著走路與小跳移動；不需新圖 |

- 繪製順序：地面 → 建築與夥伴 → 屋頂水光 → 色調 → 霧 → 雨 → 泡泡與介面。提醒文字與按鈕永遠不被天氣蓋住。
- 相機模式照樣拍得到天氣，另給一顆「天氣」開關。

### 4.3 效能上限（全部待量）

| 項目 | 旗艦 | 省電 | 遠景（縮放低於 0.55） |
|---|---|---|---|
| 雨絲 | 140 | 40 | 0，只留色調 |
| 光束 | 5 條，會動 | 2 條，靜止 | 2 條，靜止 |
| 霧層 | 2 | 1 | 1 |
| 屋頂水光 | 畫面內 24 棟、共 160 點 | 關 | 關 |
| 葉傘 | 10 | 10 | 不畫 |
| 每幀 CPU 增加 | ≤ 1.5 ms | ≤ 0.5 ms | ≤ 0.5 ms |

- 數量再乘上「粒子密度」。不用 `saveLayer`、`MaskFilter.blur`，也不新增著色器。
- 「減少動態」：沒有雨絲與飄移，只留靜止色調、葉傘和雨聲。
- 超標時依序關：屋頂水光 → 光束動態 → 第二層霧 → 雨絲減半。

### 4.4 環境音
- `LoopSlot` 加 `weather`，音量屬於「環境音」軌。雨聲進來時，一般環境音退到 40％，`spot` 不變。
- 音檔 2 個：`amb_soft_rain`、`amb_dawn_mist`。用程式合成，仿 `compose_bgm.py` 寫 `art/audio/compose_ambience.py`，來源記錄方式相同。音檔**不進 git**；缺檔時安靜略過。網頁版部署目前沒有音檔，聽不到。
- 一鍵開關：空島 HUD「更多」裡加「環境音」按鈕，設定頁同步，寫 `ambience_on`。關閉時保留原音量；只影響環境音，不影響 BGM、音效與提醒通知。

**檔案：** 新增 `core/weather.dart`、`island/weather_paint.dart`、`art/audio/compose_ambience.py`；改 `island_game.dart`（只加呼叫點）、`audio_service.dart`、`screens/island.dart`、`island_camera.dart`、`settings.dart`、`art/audio/audio_manifest.json`。

**測試**
- `weather_test`：同種子同時間結果相同；一年 365 天的機率在設定值 ±5 個百分點內；一天最多一場雨；霧只在清晨；跨午夜與時鐘倒退不出錯。
- `weather_paint_test`：各模式數量不超過上表；減少動態時相隔 1 秒的兩幀相同；換天氣不增加地面重錄次數；連續 600 幀物件數不成長。
- 擴充 `audio_and_settings_test`：四槽混音、開關保留音量、缺檔不報錯、切到背景會暫停。
- 擴充 `performance_test`：60 棟建築加細雨，旗艦與省電各一。

## 5. F2 夥伴作息與好感解鎖（第四個做）

### 5.1 行為樹：新檔 `island/friend_brain.dart`（純函式）
由上往下，第一個成立的就執行：

1. 被抱著、正在互動、跟隨玩家 → 維持現有行為
2. 小劇場或坐在建築上 → 演完、坐完
3. 細雨開始 → 依個性躲雨、撐葉傘或玩水
4. 節慶期間 → 機率 30％ 去節慶聚集點（F3 才接上，先留介面）
5. 依下表去現在的聚集點
6. 都沒有合適地點 → 現有的 `nextStroll`
7. 原地待著、說話、打盹

- 每次決定維持 25～60 秒，不會來回猶豫。輸入相同就得到相同結果，方便測試。
- 聚集點由島上**真的有的**建築類別、主題或地形推出；沒有就往下一項找，不提示玩家「缺少某建築」。
- 每個聚集點最多 4 隻，站在不同格。只走 `grid.path` 找得到的路，不瞬移。
- 駐點只影響經營，不把夥伴鎖在原地。

| 夥伴 | 清晨 | 白天 | 黃昏 | 星空 | 細雨 | 薄霧 |
|---|---|---|---|---|---|---|
| 露米婭 | 廣場準備送信 | 沿步道送信 | 學院 | 燈飾旁 | 撐傘繼續送信 | 慢慢走步道 |
| 帕菲 | 花園 | 花田 | 花園 | 休憩處睡 | 在花旁淋一下再撐傘 | 看露珠 |
| 菲歐娜 | 休憩處 | 花田 | 燈飾 | 燈飾 | 躲進燈光旁屋簷 | 燈飾旁 |
| 諾亞 | 休憩處賴床 | 學院 | 觀星 | 觀星 | 屋簷下看書 | 學院 |
| 米露露 | 奇想建築 | 奇想建築 | 毛球主題 | 雲屋 | 踩水、不撐傘 | 雲朵地形 |
| 尤莉安 | 雲屋 | 花田 | 觀星 | 觀星 | 屋簷下看雨 | 臺地高處 |
| 妮夢 | 雲屋睡 | 休憩處睡 | 水景 | 雲屋睡 | 躲進屋簷繼續睡 | 雲朵地形 |
| 薇拉 | 步道 | 步道 | 步道 | 燈飾與步道 | 撐傘巡步道 | 步道 |
| 桃莉絲 | 休憩處 | 廣場與工坊系列 | 燈飾 | 休憩處 | 屋簷下等雨停 | 靠近另一位夥伴 |
| 奇奇洛 | 水景 | 水景與秘境 | 水景 | 秘境 | 水邊玩、撐傘 | 秘境探險 |

- 「躲屋簷」：建築緊鄰一格中，面向玩家且可站的格子，優先雲屋、休憩、學院。10 格內沒有就撐傘。
- **效能：** 同時走動維持最多 6 隻（`kMostWalking`）；下雨時分批出發，間隔 0.4 秒；一幀最多算 1 次尋路；聚集點每次建築或地形變動才重算。省電模式同時走動最多 4 隻。每幀平均增加 ≤ 0.3 ms，單次決策 ≤ 4 ms（待量）。

### 5.2 好感里程碑

| 好感 | 獎勵 | 存在哪裡 |
|---|---|---|
| 20 | 專屬小擺飾 1 件 | `friend_keepsakes` |
| 50 | 角色相框（明信片用） | `progress` 鍵 `frame_friend_<id>`，沿用 `Frame` |
| 100 | 隱藏對話 6 句，混進平常說話 | 文字檔；解鎖看 `bond_rewards` |
| 180 | 信箱長信一封，300～500 字 | `letters`，`kind='bond'`，`letter`＝夥伴序號 |

- 現有五段故事（0／10／30／70／150）不動。玩耍每隻每天最多 3 點，委託另計；只靠玩耍，180 約需 60 天。
- **發獎：** 在進島、好感增加後檢查，單一 Transaction，`INSERT OR IGNORE` 確保只發一次。發了就不收回。
- 老玩家可能一次達成很多項：獎勵全部立即入帳，揭曉卡合併成一張「這段時間的回憶」；長信一天最多寄一封。
- `kind='bond'` 的長信不佔信箱 8 封上限，不給資源，可永久重讀，不可丟棄。
- 未達成時只寫「再熟一點，牠會想給你看一樣東西」，不顯示倒數或落後。

### 5.3 小擺飾圖層（F3 共用）
- 10 件：露米婭的珍珠信盒、帕菲的圓葉盆栽、菲歐娜的鈴蘭小燈、諾亞的午睡書堆、米露露的彈跳雲墊、尤莉安的月牙畫架、妮夢的雲朵枕、薇拉的燭臺茶几、桃莉絲的草莓點心盤、奇奇洛的探險背包。
- 每件只有一個，佔一格的「裝飾位」，**不擋路、不產資源、不影響共鳴**。不進建築目錄、不計入 100 棟成就、不進藍圖。
- 放置條件：已開放、非水面、該格沒有建築與另一件擺飾。
- **不必改建築、藍圖、示範小區的 Transaction：** 載入時若該格被建築或水蓋住，就當作「暫時收著」不畫，資料列保留；讓開後自動再出現。
- 自己的島最多同時 14 件（10 件角色＋4 件節慶），一次 `drawAtlas`。

**檔案：** 新增 `island/friend_brain.dart`、`island/decor_layer.dart`、`core/bonds.dart`（里程碑與 repo）、`core/decor.dart`、`assets/data/friends_bond_v1.json`；改 `island_game.dart`、`roaming.dart`、`economy/surprises.dart`（`MailKind.bond`）、`economy/repo.dart`、`core/island.dart`（好感後檢查）、`core/store.dart`（同前）、`core/demo_layouts.dart`（`Frame`）、`screens/friend_story.dart`、`mailbox.dart`、`island.dart`、`island_camera.dart`、`handbook.dart`。

**測試**
- `friend_brain_test`：10 隻 × 4 時段 × 3 天氣都有決策；空島也不出錯；聚集點不超過 4 隻；不走進水裡與未開放區；跟隨、抱起優先於天氣；模擬 24 小時每隻至少去過 3 種地點。
- `rain_behaviour_test`：雨起分批出發；有屋簷去屋簷、沒有就撐傘；雨停收傘；不會 10 隻擠同一格。
- `bond_rewards_test`：19→20 發一次、重複檢查不重發、中途失敗完整退回、老玩家一次補齊、好感資料缺漏不出錯。
- `decor_test`：被建築蓋住再移開會回來；不擋尋路；不影響產量與藍圖核對；水面與未開放區拒絕。
- `bond_letters_test`：10 封字數、一天一封、不佔 8 封上限、未知序號有替代文字。
- 擴充 `bundled_assets_test`：10 隻的對話、長信、擺飾齊全，舊六隻的 id 不出現。

## 6. F3 零罪惡四季小節慶（第五個做）

### 6.1 日期：新檔 `core/festival.dart`（純函式）

| 節慶 | 起始建議日期（本地時間，含頭尾） | 主題粒子（沿用 `moods.dart`） |
|---|---|---|
| 春花野餐週 | 4/1～4/14 | 花瓣 |
| 夏夜雲泉祭 | 7/10～7/23 | 螢光，只在黃昏與星空 |
| 秋日書香市集 | 10/1～10/14 | 落葉與書頁 |
| 冬日雪燈節 | 12/20～1/2（跨年，`winter_<開始那年>`） | 雪 |

- 名稱叫「週」但開放 14 天，讓忙的人也遇得到。日期是常數，之後可調。
- 平日沒有節慶，但四季各有一點輕微氣氛：春夏秋冬的粒子以 1／4 數量偶爾出現，可由同一開關關閉。
- **零懲罰規則：** 不倒數、不顯示錯過、不推播催促、沒有「最後一天」。結束時不收回任何東西。手機調日期也不處罰。
- 介面只寫「今年還會再來」與下次月份，例如「雪燈節每年 12 月底會回來」。

### 6.2 內容

| 節慶 | 限定配方（星露／雲絮／碎片，分鐘，直兌） | 紀念擺飾 |
|---|---|---|
| 春 | 花瓣三明治 3／2／0，20，45；春野野餐籃 4／3／1，40，130 | 野餐小旗 |
| 夏 | 雲泉汽水 4／1／0，20，45；螢光小燈 2／3／2，45，165 | 浮水雲燈 |
| 秋 | 楓糖葉 2／3／0，20，45；書香押花籤 3／4／1，40，130 | 小書攤 |
| 冬 | 雪絨熱可可 2／3／0，20，45；雪燈 3／4／2，45，175 | 雪燈塔 |

- 價格對照現有同等成本的配方，不會比平常划算太多，沒來的人不吃虧。
- **配方：** 節慶期間進島就學會，寫入 `festival_recipes`，**之後全年可做**。沒學到的明年再來。
- `festivalRecipes` 與現有 `recipes` 分成兩個清單，`recipeById` 合併查詢。一般訂單池 `recipesAt` 不變，所以平常訂單不會要求沒學過的東西。
- **訂單：** `OrderKind.festival`。同時最多 2 張，交完至少 4 小時才有下一張。訂單板換新時不刪；節慶結束後，已收到的訂單仍可慢慢交。
- **紀念擺飾：** 同一節慶累計交 3 張就得到，**跨年累計**（加總 `festival_log.orders_done`），今年交 1 張、明年再交 2 張也算。同時得到節慶相框 `frame_festival_<id>`。
- 交單、計數、發獎在同一個 Transaction，接在現有 `deliver` 裡。

### 6.3 佈置與預覽
- 佈置自動出現，不佔格、不可點、不改玩家的擺設：已有的燈飾與步道旁掛三角旗、紙燈、書頁串或雪燈，用程式畫。
- 主畫面與空島右上角的小標牌換成當季花樣；訂單板與工坊加一條當季書籤。
- 設定頁「季節與節慶」：總開關，加四張預覽卡。按下進空島看 60 秒佈置，隨時可離開。**預覽只換外觀，不學配方、不發訂單、不寫資料庫。**

**效能**

| 項目 | 旗艦 | 省電 | 遠景 |
|---|---|---|---|
| 佈置掛點 | 畫面內 30 處 | 12 處，不擺動 | 12 處，靜止 |
| 節慶粒子 | 24 | 8 | 8 |
| 每幀 CPU 增加 | ≤ 0.8 ms | ≤ 0.3 ms | ≤ 0.3 ms |

- 主題小區的粒子、天氣雨絲、節慶粒子合計，旗艦 180、省電 60。超過時先減節慶。下雨時節慶粒子停止。

**檔案：** 新增 `core/festival.dart`（日期、配方、repo）、`island/festival_paint.dart`；改 `economy/rules.dart`、`economy/repo.dart`、`economy/live.dart`、`core/demo_layouts.dart`、`screens/workshop.dart`、`settings.dart`、`island.dart`、`home.dart`、`handbook.dart`、`island_game.dart`、`island/friend_brain.dart`（接上第 4 項）。

**測試**
- `festival_dates_test`：每個節慶開始前一秒、第一秒、最後一秒、結束後一秒；跨年的雪燈節 12/31 與 1/1 是同一屆；閏年；四個節慶不重疊。
- `festival_economy_test`：配方只學一次、結束後仍可製作；沒學過的不會出現在任何訂單；換板不刪節慶訂單；跨年累計 3 張；發獎中途失敗完整退回；總開關關閉不影響已擁有的東西。
- `festival_preview_test`：預覽前後整個資料庫逐列相同。
- `festival_copy_test`：文案不含「倒數、錯過、最後、快、限時」等字。

## 7. F4 無伺服器訪友（第六個做）

### 7.1 分享碼：新檔 `core/tour_code.dart`（純函式）
- 開頭 `LUMITOUR1.`，和備份碼 `LUMI1.` 不同。兩種碼貼錯地方時，要溫柔指路，不可誤匯入。
- 結構：開頭後面是 base64url，內含「原始長度 2 位元組＋檢查碼 4 位元組（sha256 前段）＋壓縮內容」。內容是一段一段的「標籤＋長度＋資料」，**看不懂的標籤直接略過**，之後可擴充。

| 段落 | 編碼 |
|---|---|
| 島嶼 | 隨機島嶼編號 8 位元組、島名、資料版本 |
| 已開放大區 | 26 位元，依 `kLand` 順序 |
| 地面 | 26 區 × 144 格，每格 1 位元組：地形 3、高度 1、步道 4 位元 |
| 建築 | 每棟 4 位元組：建築代號、x、y、翻面與等級 |
| 擺飾 | 每件 4 位元組 |
| 夥伴 | 10 隻位置，每隻 2 位元組 |

- 建築、地形、步道、擺飾的代號要有**凍結的對照表**，只能往後加，不可重排。不可直接用目錄或 enum 的順序。
- **長度估算**（用隨機島模擬，非真實存檔）：15 棟約 390 字、60 棟約 1,260 字、200 棟約 2,380 字；接近全亂數的極端情況約 9,000～10,500 字。

### 7.2 隱私與安全
- 碼裡**只有**上表內容。絕不放：暱稱、提醒、用藥、手札、紀錄、星光與資源數量、時間、裝置資訊。測試要用白名單檢查。
- 產生前列出「會分享什麼」。島名由使用者另外輸入，預設「雲海空島」，最多 12 字，不自動帶入暱稱。
- 島嶼編號第一次分享時隨機產生，存 `share_profile`；提供「換一個新編號」。
- 匯入一律當作不可信：
  - 文字上限 12,000 字；宣告長度超過 32 KB 就拒絕；解壓後再核對一次長度。
  - 建築最多 1,000 棟；超界、重疊、不認識的建築略過並告知數量。
  - 島名去除控制字元、換行與文字方向字元，只當純文字顯示。
- 檢查碼只防複製不完整，**不能防竄改**，文案不可寫「安全驗證」。

### 7.3 唯讀觀光：新檔 `screens/visit.dart`
- 在記憶體組出 `IslandSnapshot`，交給 `IslandGame`，三個回呼（存鏡頭、存夥伴位置、互動）都是空動作。
- **觀光頁不持有資料庫物件**，只從外部收到「存愛心」一個函式，所以不可能蓋到自己的存檔。
- 用 `pushReplacement` 進出，讓自己的島先釋放。同時間只有一個 `IslandGame`，記憶體維持現有上限。
- 可以：拖曳、縮放、小地圖、切換時段、點夥伴看反應、拍照。不可以：建造、收成、撿拾、餵食、駐點、寫鏡頭。好感與資源都不變。
- 畫面固定有「正在拜訪：<島名>」與「回到我的島」。90 秒自動導覽可隨時中斷；減少動態時改成手動。
- 對方版本較新時：看得懂的照畫，並說明「有 N 樣東西要更新後才看得到」。

### 7.4 愛心貼紙
- 5 種貼紙：愛心、花、星星、葉子、雲。每座島每天留一張，存 `visit_hearts`（`out`），重訪時看得到自己貼的。
- 沒有伺服器，島主不會自動知道。所以貼完可複製一段**回饋碼** `LUMIHEART1.`（約 45 字：島嶼編號、隨機愛心編號、貼紙、夥伴、檢查碼），傳給對方。
- 島主貼上後，編號符合自己的島才收下，存成 `in`；同一張不重複計算。顯示在「來訪紀念簿」。
- **不給星光、好感或獎勵**：碼可以自己造，也避免變成人情壓力。沒有排名與數量比較。
- 拜訪過的島最多存 12 座，滿了由使用者選擇要換掉哪一座，不自動刪。紀念簿保留全部，畫面分頁顯示。
- 備份會變長：分享碼已壓過，12 座最壞約多 12 萬字。現有「太長請改用檔案」提示會出現，屬預期。

**檔案：** 新增 `core/tour_code.dart`、`core/visits.dart`（repo）、`screens/visit.dart`、`screens/visit_book.dart`、`widgets/visit_dialogs.dart`；改 `screens/island.dart`（入口在「更多」）、`settings.dart`（貼錯碼的指路）、`core/backup_code.dart`（只加辨識）、`island_game.dart`（`visiting` 旗標）。

**效能：** 產生與解析各 ≤ 150 ms（待量，中階手機）。觀光畫面沿用旗艦與省電上限，省電時夥伴不走動。

**測試**
- `tour_code_test`：空島、一般島、開滿 26 區的島往返逐格相同；換行與空白可容忍；改一個字就拒絕；截斷、空字串、超長、假長度、壓縮炸彈都拒絕且不當掉；未知標籤與建築略過；對照表凍結（寫死快照）；Android 與網頁結果相同。
- `tour_privacy_test`：在暱稱、提醒、手札、藥名放入特殊字串，解開的碼裡找不到；欄位符合白名單。
- `visit_readonly_test`：拜訪、點擊、縮放、拍照、離開前後，除了 `visited_islands` 與 `visit_hearts`，整個資料庫逐列相同；沒貼愛心且不收藏時完全相同。
- `visit_hearts_test`：非自己的島拒收、重複不計、同日同島一張、不給資源。
- `visit_memory_test`：進出 10 次，同時間只有一個遊戲、快取不成長。

## 8. 共用規範

### UI：暖木書齋
- 只用 `study.dart`、`ui.dart`、`notice_ui.dart` 的現有元件：`studyPaper`、`StudyBorder`、`SoftCard`、`SectionTitle`、`PillTabs`、`SoftChoice`。不新增第二套按鈕或圓角膠囊。
- 外框胡桃木、底色羊皮紙、角飾黃銅。插畫色限七色粉彩與其混色，不用螢光色。
- 觸控範圍至少 44 dp，島上物件至少 52 dp。內文對比至少 4.5:1。
- 每個新畫面都要過：360×760、字體 130％、高對比、減少動態、安全區。
- 文案繁體中文，語氣溫柔，不催促、不責怪。`noah` 固定寫「諾亞」。
- 手冊加第六章「四季、天氣與訪友」，數值直接讀規則常數，不另寫一份數字。

### 效能總量（全部功能同時開，待量）

| 項目 | 旗艦 | 省電 |
|---|---|---|
| 比 v1.4 多的每幀 CPU | ≤ 3.0 ms | ≤ 1.2 ms |
| 建置機最重情境平均 | < 16 ms | < 12 ms |
| 新增圖片（解碼後） | ≤ 4 MB | ≤ 1 MB（半尺寸） |
| 網頁版圖片總量 | ≤ 96 MB | ≤ 96 MB |
| 中階 Android 近景 p95 | ≤ 20 ms | ≤ 16.7 ms |

- F0 先跑一次 `performance_test` 記下 v1.4 基準，每個 PR 附上前後數字。雲端是軟體繪圖，手機數字要實機量。

### 測試執行
- 每個功能先跑自己的測試檔，合併前跑一次 `dart analyze lib test` 與完整 `flutter test`。失敗時只重跑失敗的檔案。

## 9. 美術與音訊清單

| 項目 | 數量 | 規格 | 時機 |
|---|---|---|---|
| 角色擺飾 | 10 | 256×256，WebP，含透明 | F2 之後 |
| 節慶紀念擺飾 | 4 | 同上 | F3 之後 |
| 節慶成品 | 8 | 256×256，用 `render_items.py` | F3 之後 |
| 環境音 | 2 | 程式合成，-18 LUFS，可循環 | F1 |

- 22 張圖**等 10 隻角色動畫算完再排**，一次只跑一件高記憶體任務。`numpy` 不升 2.x。
- 14 件擺飾全載入約 3.7 MB（省電約 0.9 MB）；8 張成品約 2.1 MB，只在工坊頁載入，離開就釋放，不與空島同時計算。
- 跑 `sync_assets.py` 前，先跑 `compose_bgm.py` 與 `compose_ambience.py`，否則音檔會被標成不可用。

## 10. 分支、PR 與合併檢查點

整合分支 `feat/v1.5-living-world`，從「v1.4 已合併後」的主分支開出。每個功能分支從整合分支的最新版開出，合併回整合分支；**不直接合併主分支**。

| 順序 | 分支 | 可以合併的條件 | 誰檢查 |
|---|---|---|---|
| 1 | `feat/v1.5-f0-foundation` | v3、v9 → v10 測試與逐表失敗退回全過；備份往返；欄位已對照 F2～F4 | **Opus 必審**，你確認 |
| 2 | `feat/v1.5-f5-comfort` | 全頁 130％ 字體不溢位；灰階截圖可分辨狀態 | 你看截圖 |
| 3 | `feat/v1.5-f1-weather` | 效能數字在上限內；四時段 × 三天氣截圖；環境音試聽 | 你看截圖與試聽 |
| 4 | `feat/v1.5-f2-friends` | 24 小時模擬；獎勵不重發；`db.dart` 沒有差異 | 你讀 10 封長信 |
| 5 | `feat/v1.5-f3-seasons` | 跨年測試；預覽不寫資料；經濟一週模擬與平常相差 ≤ 10％ | 你確認日期與文案 |
| 6 | `feat/v1.5-f4-visit` | 隱私白名單；唯讀比對；惡意碼測試 | **Opus 必審** |
| 7 | `release/v1.5.0` | 下面的發布檢查 | **你決定發布** |

**每個 PR 固定檢查：** 分析 0 錯誤、完整測試通過、效能前後數字、沒有金鑰或音檔、`git diff` 對 `db.dart` 為空（F0 除外）、`docs/PROGRESS.md` 已更新。

**衝突熱區：** `island_game.dart`、`screens/island.dart`、`settings.dart`、`economy/repo.dart` 會被多個功能改到，所以依序合併、不平行開發。新邏輯放新檔，這四個檔只加呼叫點。唯一可以提早平行做的是 F4 的 `tour_code.dart` 與它的測試。

**發布檢查（F4 之後）**
1. 從 1.2.0（v3）、1.4.0（v9）覆蓋安裝到 1.5.0，提醒、用藥、手札、好感、島嶼都在。
2. 簽章憑證與 `CLAUDE.md` 記載相同；找不到金鑰就停止。
3. 實機：連續下雨 10 分鐘的溫度與流暢度、震動手感、Android 與 iPhone 網頁互傳分享碼。
4. 把手機日期調到四個節慶各看一次。

## 11. 主要風險

| 風險 | 應對 |
|---|---|
| v9 還沒定案就開始寫 v10 | 第 1 節是硬性前提 |
| F2～F4 做到一半發現少欄位 | F0 合併前先寫各 repo 的讀寫草稿對照；凍結前可以改，凍結後只能 v11 |
| 雨天整個畫面多疊幾層，舊手機變慢 | 依 4.3 的順序關閉；省電模式從第一天就測 |
| 行為樹讓夥伴擠在一起或太忙 | 4 隻上限、25～60 秒維持、同時最多 6 隻走動 |
| 分享碼太長，聊天軟體截斷 | 檢查碼會擋下；提供存成文字檔再分享 |
| 節慶變成壓力 | 文案測試、跨年累計、配方永久保留 |

## 12. 實作前需要你決定的 3 件事

都有預設值，不回覆就照預設做。

1. **節慶日期**：預設第 6.1 節的四段，各 14 天。
2. **長信門檻**：預設好感 180（約兩個月）。想更快可改 120。
3. **愛心回饋碼**：預設要做。不做的話，貼紙只留在自己手機，島主看不到。
