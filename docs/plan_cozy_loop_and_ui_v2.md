# LUMI 療癒玩法與介面 v2 規劃

2026-12-25，依 `feat/v1.5-living-world`（`34476b4`）撰寫。只有規劃：沒有改程式、素材、資料庫或 Blender 腳本，也沒有跑 Flutter 測試。第 3 節的 SQL 已在桌面 SQLite 試過建表、限制與退回，尚未在 Android 7～10 的舊版本上試。

- 標「待量」的是起始值，量過或你看過才算數。行號會變，請用函式名稱找位置。
- 開工前先等「降溫」「新版手札」「通知文案」三個分支併入，再重讀第 6.1 節列的檔案。
- 提醒與手札畫面由 `docs/plan_ios_style_notes_reminders.md`（另一條討論串）負責，本文件不碰。

## 0. 結論

1. **多數地基已經有了。** 頭頂泡泡、零地面掉落、駐點加成、小擺飾、兩款小遊戲、極簡 HUD 都在。這次主要是重新排版加接線，不重寫引擎。
2. **資料庫只升一次：v10 → v11，只新增 6 張表**，集中在一張工作單（X0）。v10 已隨簽章的 1.5.0+6 打包，一個字都不能改。
3. **分三批交付，每批都能單獨發版。** 平行的工作單不會改到同一個檔案，`island.dart` 只有收尾的接線單能碰。

| 批次 | 玩家看到什麼 | 工作單 |
|---|---|---|
| 第一批 | 圓角繪本介面、夥伴卡片牆、清楚的建築彈窗、點一下就收、小店長 | X0、U1 → A、B、C → Z1 |
| 第二批 | 小市集與封面卡、迷你小窩、小願望、釣星星 | D、E、F、G → Z2 |
| 第三批 | 小頭飾與穿搭櫃 | H1 → H2 → Z3 |

## 1. 參考什麼，不拿什麼

**資料限制**：我沒有實際玩過這兩款，也沒看到介面截圖。《貓咪和湯》來自玩家評測與攻略；《泡泡餐廳營業中》在 2026-12-16 才上線，只找到新聞稿與商店介紹，**找不到卡片介面的細節**。卡片牆是依你的描述與 LUMI 現有素材設計的，不是照抄。

| 作品 | 查得到的特色 | LUMI 的做法 | 不採用 |
|---|---|---|---|
| 《貓咪和湯》 | 手繪動物在設施旁做自己的小動作；點頭像進房間，可擺家具；帽子與衣服；釣魚 | 小店長、迷你小窩、小頭飾、釣星星 | 看廣告加速或開箱、穿搭給數值、收竿太早或太晚會失敗 |
| 《泡泡餐廳營業中》 | 玩家當店長、招募個性各異的店員、時裝、主題傢俱、圖鑑 | 收藏卡片牆、把夥伴派到特定建築、常駐市集 | 每日與累計簽到、限定角色、星級養成 |

來源：
[貓咪和湯評測](https://m-s-y.com/en/app/review/cats-and-soup/)、
[釣魚與房間攻略](https://www.levelwinner.com/cats-soup-guide-tips-tricks-strategies/)、
[泡泡餐廳上線新聞](https://n.yam.com/Article/20261224311910)、
[Ludens 報導](https://www.ludens.com.tw/bubble-restaurant-launch-taiwan-december-16-2026/)（讀的是搜尋摘要，不是全文）。

只借玩法概念；名稱、畫面、文案與素材全部原創。

### 每張工作單都要守的紅線

1. 沒有體力、廣告、抽卡、簽到、倒數、逾期損失。等待中的東西會一直等。
2. **小願望、市集、釣星星都不能以吃藥、喝水或完成委託當條件**，也不顯示現實提醒的完成率。
3. 地面零掉落。新的收穫只出現在頭頂泡泡、星光籃或信箱。
4. 不公布也不使用「稀有度」。會送東西的地方一律「照順序給、不重複」，不擲骰子決定拿不拿得到。
5. 夥伴的心情只有正向或平靜的說法，不影響產量，也不會因為沒上線而變差。
6. 文案照 [writing_style_guide.md](writing_style_guide.md)；「諾亞」固定；早期六隻不出現。
7. 顏色只用七色粉彩加現有的暖木色；內文對比至少 4.5:1。

## 2. 現況盤點

| 項目 | 已經有 | 缺口 |
|---|---|---|
| 卡片外觀 | `widgets/study.dart` 統一紙張、陰影、按鈕，12 個檔案共用 | 目前是**切角**加雙線框，偏古書，不是圓角繪本 |
| 夥伴列表 | `screens/friend_story.dart` 的 `FriendStoryList`，在圖鑑第二頁 | 直列清單，看不出誰在做什麼 |
| 建築彈窗 | `screens/island_panels.dart` 的 `BuildingDrawer` | 產量、升級、共鳴、駐點、小遊戲並列，主要動作不突出 |
| 頭頂泡泡 | `keepBubbles` 點一下全領；`_drawReady` 在建築上方畫圓圈 | 建築泡泡點了只會開彈窗，還要再按「收成」 |
| 駐點 | `stations` 表只記「有沒有上工」，加成給整個類別 | 不知道夥伴在哪一棟，人也不會走過去 |
| 小擺飾 | `core/decor.dart`：夥伴 10 件、節慶 4 件、雪絨 6 件 | 只能擺島上 |
| 小遊戲 | 接流星、晨露澆水，紀錄在 `minigame_records` | 兩款都有約 50 秒的時間條 |
| 星光去處 | [economy_sim_report.md](economy_sim_report.md)：每天玩 3 次約 7 天就買完 | 買完後沒有目標 |
| 夥伴圖 | 7 隻有整套動作；帕菲、妮夢、桃莉絲仍是單張立繪 | 三隻的新動作圖在 `claude/project-thread-pe8rzq`，未併入 |

## 3. 資料庫 v11（只有 X0 能動）

```sql
CREATE TABLE shop_keepers(            -- 小店長：誰顧哪一棟
  creature_id TEXT PRIMARY KEY,
  placement_id INTEGER NOT NULL UNIQUE,
  building_def_id TEXT NOT NULL,
  since INTEGER NOT NULL);
CREATE TABLE cozy_trinkets(           -- 市集與釣星星的擺飾，欄位形狀同 friend_keepsakes
  item_id TEXT PRIMARY KEY,
  theme TEXT NOT NULL,
  obtained_at INTEGER NOT NULL,
  grid_x INTEGER CHECK (grid_x IS NULL OR (grid_x >= 0 AND grid_x < 72)),
  grid_y INTEGER CHECK (grid_y IS NULL OR (grid_y >= 0 AND grid_y < 72)),
  is_flipped INTEGER NOT NULL DEFAULT 0,
  CHECK ((grid_x IS NULL) = (grid_y IS NULL)));
CREATE TABLE cozy_unlocks(            -- kind：paper、sheet、headwear、bottle
  item_id TEXT PRIMARY KEY,
  kind TEXT NOT NULL,
  obtained_at INTEGER NOT NULL);
CREATE TABLE room_items(              -- 哪件擺飾在誰的小窩、哪個位置
  item_id TEXT PRIMARY KEY,
  room_id TEXT NOT NULL,
  spot INTEGER NOT NULL CHECK (spot >= 0),
  is_flipped INTEGER NOT NULL DEFAULT 0,
  UNIQUE(room_id, spot));
CREATE TABLE friend_outfits(
  creature_id TEXT PRIMARY KEY,
  item_id TEXT NOT NULL,
  updated_at INTEGER NOT NULL);
CREATE TABLE visitor_wishes(          -- granted_at 為 NULL 代表還在等，永遠不會過期
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  creature_id TEXT NOT NULL,
  wish_id TEXT NOT NULL,
  arrived_at INTEGER NOT NULL,
  granted_at INTEGER);
```

- 只有 `CREATE TABLE`：不改舊表、不搬資料、不需要 backfill。沿用 `runMigrations` 的單一 Transaction。
- 不用 UPSERT。改寫用 `INSERT OR IGNORE` 加 `UPDATE`，或在同一個 Transaction 先刪後加。
- 6 張表都要加進 `backupTables`，否則換手機會掉。
- **不另外記的東西**：釣到的星星總數放 `economy_state` 的 `stars_caught`；感謝明信片放現有 `letters`，新種類 `thanks`；釣星星局數放 `minigame_records`。
- v11 的資料庫裝不回 1.5.0（現有的拒絕降級機制會擋）。下一個 APK 的 `versionCode` 至少是 7。

## 4. 五項介面升級

### 4.1 繪本奶油暖木圓角卡片

改 `StudyBorder` 的形狀就能帶動全 App，不必逐頁重畫。

| 項目 | 現在 | v2 |
|---|---|---|
| 形狀 | 切角 | 圓角。半徑＝現有 `cut` + 7：卡片 16、小牌 12、彈窗約 21；按鈕固定 14 |
| 框線 | 胡桃木外框、內細線、四角黃銅 | 1.2 淺木線。內細線與黃銅角只留在學院手冊與雲海圖鑑 |
| 底色 | `Wood.paper` | 主卡 `#FFF4E8`，次層才用 `Wood.paper` |
| 留白 | 各頁不同 | 卡片內 16、卡片間 12、頁邊 16；一張卡最多一個實心按鈕 |
| 文字 | 說明偏多 | 首屏最多兩行說明，其餘收進「看更多」 |

空島 HUD 不加任何新按鈕。新功能的入口都在「更多」抽屜、夥伴卡或建築彈窗。

### 4.2 粉彩收藏卡片牆

新畫面 `screens/friend_wall.dart`，取代圖鑑的「朋友故事」清單。

```text
┌────┬───────────────────────┐
│全部│ ┌─────────┐ ┌─────────┐│
│駐守│ │ 立繪    │ │ 立繪    ││   卡片底色用夥伴的淺色
│散步│ │ 露米婭  │ │ 帕菲    ││   右下角一個小狀態牌
│休息│ │ 顧郵局中│ │ 散步中  ││   好感只顯示愛心與數字
└────┴─┴─────────┴─┴─────────┴┘
```

- 左側直式分頁寬 64，右側兩欄。寬度小於 340 或字級 130% 時改一欄。
- 每位夥伴只屬於一類，由純函式算出，不存資料庫：
  - **駐守**：有顧店的建築，或 `stations` 有紀錄。
  - **休息**：沒駐守，而且 `friendRoutines` 在目前時段標了 `naps`。
  - **散步**：其餘。
- 空的分頁寫「大家都出門走走了」，不寫 0。
- 點卡片進 `FriendStoryScreen`，之後從那裡進小窩與穿搭櫃。
- 十張全部一開始就看得到，沒有剪影、未解鎖或星級。
- 立繪用現有 `card.webp`，以 `cacheWidth` 縮小解碼。

### 4.3 建築彈窗

```text
┌──────────────────────────────┐
│ [圖] 藥水實驗室  Lv.3      × │
│ (諾亞) 諾亞在顧店・正專心    │
│ 每 54 分鐘　碎片 1.5　星光 3 │
│ ▓▓▓▓▓▓▓░░░                   │
│ [        收下 3 碎片       ] │
│            看更多 ⌄          │
└──────────────────────────────┘
```

（圖中數字只示意版面，實作一律讀 `rateFor`。）

- 首屏只有四件事：誰在值班、產出、心情、一顆大按鈕。升級、共鳴、換人、移動、收回放在「看更多」。
- 大按鈕依序選第一個成立的：
  1. 有東西可收 →「收下…」
  2. 沒人顧店 →「請一位夥伴來顧店」
  3. 這類建築有小遊戲 →「去玩一下」
  4. 其餘 →「跟○○打招呼」
- 按鈕永遠可以按，不出現灰色狀態。碎片夠升級時，「看更多」旁亮一顆小星。
- 建造模式直接顯示「移動」與「收回收藏」，不用展開。
- 心情有五種：開心、專心、悠哉、想睡、好奇。由時段、活躍時間與是否喜歡這棟建築算出，只影響文字與表情圖。

### 4.4 頭頂溫柔小泡泡

- 夥伴泡泡維持點一下全領。**建築泡泡改成點一下直接收**，點建築本體才開彈窗。
- 兩種泡泡用同一個畫法：奶油白圓、細木邊、資源圖示。點下去泡泡輕輕化開，冒出現有的 `Sign.note` 音符與「+3 星露」。
- 有小店長時，泡泡移到店長頭上，音符也由牠冒出。
- 點擊範圍直徑至少 48 dp；重疊時取最近的。順序：夥伴泡泡、建築泡泡、夥伴、擺飾、建築。
- 一位夥伴最多一顆泡泡：有保管的東西先顯示，小願望排後面。
- 「減少動態」開啟時不飄、不彈，只淡出。

### 4.5 橫式插畫封面卡

- 位置在「更多」抽屜最上方（`MoreSheet.header` 已有位置，學院等級卡移到下面）。最多三張，手動左右滑，**不自動輪播**。
- 內容：季節、小市集、夥伴小窩。季節用現有 `seasonOf` 與 `festivalAt`。
- 第一版用現有圖片組成：天空漸層、雲、`hot_air_balloon` 或 `cafe_cart`、一隻夥伴。不新增大圖。

| 不寫 | 改寫 |
|---|---|
| 冬日限定，剩 3 天！ | 雪落得很慢。雪燈節每年都會回來。 |
| 本週特賣，錯過不再 | 船今天停在岸邊。想看看就上來，下次也在。 |
| 還有 6 件未收集 | 架上又多擺了一盞小燈。 |

## 5. 六大新玩法

### 5.1 夥伴「小店長」

- **任何夥伴都能顧任何一棟**，一人一棟、一棟一人。沒有最佳解。
- **不新增加成**：建築剛好是牠的專長類別時，同一個 Transaction 也寫入 `stations`，沿用現有加成；其他建築只有陪伴。經濟平衡不變。
- 露米婭與桃莉絲的專長是訂單和工坊，沒有對應建築，所以能一邊保留專長、一邊顧一棟。
- 店長約七成時間待在建築旁，其餘照常散步；下雨、摸摸、跟隨與小劇場優先。
- 建築被收回，或換藍圖後消失：讀取時找不到就視為散步中，不報錯、不扣東西。
- 專屬動作用現有的互動、待機圖，加上程式畫的小道具，不算新圖。

| 夥伴 | 顧店動作 | 小道具 | 彩蛋建築 |
|---|---|---|---|
| 露米婭 | 把信一封封排整齊 | 一疊信 | 星信郵局 |
| 帕菲 | 澆水，澆到一半停下來聞 | 小水壺 | 魔法玻璃溫室 |
| 菲歐娜 | 把燈擦亮，退一步看 | 擦燈布 | 水晶燈柱 |
| 諾亞 | 翻書翻到打瞌睡 | 攤開的書 | 藥水實驗室 |
| 米露露 | 搖鈴招呼大家 | 小鈴鐺 | 彩虹溜滑梯 |
| 尤莉安 | 在小黑板畫月亮 | 粉筆板 | 星象台 |
| 妮夢 | 趴在櫃檯睡，牌子寫「請小聲」 | 小木牌 | 午睡繭 |
| 薇拉 | 點蠟燭，等人來聽故事 | 燭台 | 閱讀角落 |
| 桃莉絲 | 縫好布簾的一角 | 針線籃 | 甜點餐車 |
| 奇奇洛 | 在地圖上插一面小旗 | 小地圖 | 水車小屋 |

彩蛋：第一次顧自己的彩蛋建築，會演一段小動作並寄來一張明信片，十位各一張，之後不重複。畫面不提示條件，手冊只寫「有些夥伴特別喜歡某個地方」。

### 5.2 迷你小窩

- 解讀：**做一間共用格局的房間，十位夥伴各有自己的擺設與牆色**，從故事頁進入，一開始就開放。
- 房間內建床、地毯、窗與層架，所以沒有擺飾也不空。
- 固定 10 個位置：地板 6、層架 2、桌面 1、窗台 1。點位置選擺飾，不做自由拖曳，避免重疊與誤觸。
- 能擺現有 20 件與新的 12 件擺飾。**一件擺飾同時只在一個地方**：擺進小窩會從島上收起，擺回島上會離開小窩，兩邊在同一個 Transaction 改。
- 夥伴播待機圖，點一下說一句悄悄話。窗外顏色跟著空島時段。
- 是一般 Flutter 畫面，不開第二個 Flame 遊戲。

### 5.3 雲海飛船「常駐小市集」

- **全部 42 件一直在架上，價格固定。** 「輪替」只換每週櫥窗介紹的 6 件，不影響能不能換，也不顯示換櫥窗的時間。
- 兩種付法任選：全額星光，或指定的工坊成品（約合星光價的八成）。訂單要的成品先保留。
- 換過的顯示「收藏了」，每件一份，不會重複買。

| 類別 | 件數 | 星光（待量） | 內容 |
|---|---|---|---|
| 擺飾 | 12 | 280／480／780 各 4 件 | 小飛船模型、雲朵音樂鐘、貝殼小燈、星砂瓶、茶壺盆栽、羊毛氈小鯨、月亮抱枕、紙風車、迷你書塔、蜂蜜罐燈、鈴蘭風鈴架、望遠鏡小擺件 |
| 信紙 | 4 | 240 | 櫻瓣、午茶格紋、雲海藍、舊信封 |
| 樂譜 | 14 | 夥伴小曲 180、四時段曲 420 | 在小窩點播。現有音樂照常自動播放，不會因此鎖住 |
| 頭飾 | 12 | 260／420／680 各 4 件 | 見 5.6，第三批才上架 |

- 全部換齊約 16,040 星光。依經濟模擬的平均收入粗估，每天 3 次約 3 天、每天 1 次約 7 天。**它給買完建築的人新目標，但不能解決星光太快花完**；要拉長節奏需另外調整產量。
- 新信紙要先登記進新版手札的 `notePapers`，否則存過的信紙會變回原色。現有四款永遠免費，挑選畫面歸手札那份規劃；這裡只提供已擁有清單。
- 樂譜只賣這個版本真的有聲音檔的；檔案不在就不上架。

### 5.4 溫柔小願望

- 訪客就是十位夥伴，今天以客人身分來坐坐。不新增角色，也不會誤用早期六隻。
- 最多兩位在等，**沒有期限、不顯示等待時間**。上一個來訪或完成滿 4 小時後，下次開空島才可能有新的一位（待量）。
- 共 30 個願望，每位 3 個，只挑現在做得到的：

| 種類 | 例子 | 完成方式 |
|---|---|---|
| 點心 | 「嗯……想吃一口雲朵糖。」 | 自己選一件多的成品送出 |
| 帶路 | 「走不走？去看看水邊。」 | 按「帶牠去」，鏡頭飛過去 |
| 陪伴 | 「噓……坐一下就好。」 | 按「陪牠坐一下」 |
| 玩耍 | 「去玩！去玩！」 | 玩一局任一小遊戲 |
| 合照 | 「那、那個，可以拍一張嗎？」 | 打開明信片相機拍一張 |

- 每張願望都有「換一個」與「先放著」，不扣任何東西，夥伴也不會失望。
- 完成後：一張感謝明信片，好感 +2（待量）。明信片當場打開並收進信箱，寫入時就標為已讀，不佔信箱的 8 封未讀上限。

### 5.5 雲海釣星星

- 流程：垂下釣線 → 2～6 秒後星星亮起 → **亮起後一直等，什麼時候點都釣得到**。沒有時間條、沒有太早太晚、沒有失敗畫面。
- 十顆星一籃。隨時離開都會照目前顆數結算，跟現有小遊戲一致。
- 「星砂」只是畫面說法，實際得到**星光**，不新增第五種資源。
- 收穫都照固定順序：
  - 星光：沿用小遊戲「每天前 3 局較多」的規則。前 3 籃 8 + 顆數，之後 3 + 顆數 ÷ 4。
  - 漂流瓶：每滿一籃得到下一則，共 24 則，不重複，集完可重讀。
  - 擺飾：累計 20、60、120、200 顆時，送一件還沒有的市集擺飾；全有了改送 30 星光。
- 不能沿用 `MinigameScreen` 外框，因為它以倒數結束一局；可沿用其中的星芒與結算卡樣式。

### 5.6 小頭飾與穿搭櫃

- 12 件都做成**小型夾式**，不超過頭寬三分之一：緞帶結、小皇冠夾、草莓夾、雲朵夾、星星夾、鈴蘭夾、蝴蝶夾、貝殼夾、雪花夾、葉片夾、茶杯夾、月光花夾。
- 原因：多數夥伴頭上已有帽子、花或角。全頂帽會蓋掉原設計，還要處理耳朵前後遮擋。
- 做法是在現有圖片上疊一張頭飾，位置由錨點表決定：4 張轉身、4 個姿勢、8 種表情、16 格待機，每隻 32 組，共 320 組。背面看不到的標為隱藏。
- 錨點由 Blender 重建骨架、投影頭部位置算出，**不算圖**，不動 144 格動作。
- 顯示範圍：立繪頁的轉身、表情、姿勢與待機，以及卡片牆、小窩。**第一版不會出現在空島走動、開心跳與睡覺動畫**，穿搭櫃直接寫明。
- 純外觀，沒有數值。隨時能脫下，原本的帽子與花永遠保留。

## 6. 工作單

### 6.1 順序與檔案歸屬

```text
X0 ┐
U1 ┴→ A、B、C 平行 → Z1（第一批可發版）
        └→ D、E、F、G 平行 → Z2（第二批可發版）
                H1 → H2 → Z3（第三批）
```

H1 只讀骨架，可以提早做。每張單用自己的分支，從最新的整合分支切出。以下檔案**同一批只有一張單能改**：

| 檔案（`app/lib/`） | 唯一負責 |
|---|---|
| `core/db.dart`、`core/backup.dart`、`core/economy/surprises.dart` | X0 |
| `widgets/study.dart`、`widgets/ui.dart`、`widgets/notice_ui.dart` | U1 |
| `screens/codex.dart` | A |
| `screens/friend_story.dart` | A（第一批）；之後只有 Z2、Z3 |
| `screens/island_panels.dart` | B |
| `island/island_game.dart`、`island/friend_brain.dart` | C |
| `core/decor.dart`、`island/decor_layer.dart` | E |
| `screens/mailbox.dart` | X0 只補分支；第二批歸 F |
| `core/economy/rules.dart` | G |
| `widgets/sprite.dart`、`screens/detail.dart` | H2 |
| `screens/island.dart`、`screens/handbook.dart` | Z1、Z2、Z3 |

平行單新增的建構參數與回呼**一律可省略、有預設值**，讓 `island.dart` 在接線前仍能編譯。發現缺欄位時停下來回報，不要自己加 v12。

**每張單共同驗收**：`dart analyze lib test` 0 errors；自己的新測試與受影響的舊測試通過；360×640、字級 130% 不溢出；「減少動態」可用；新文案不含第 6.4 節的禁用詞。整套 `flutter test` 由 Z1、Z2、Z3 各跑一次。

### 6.2 第一批

#### X0　資料庫 v11 與共用清單　【動 DB：是，唯一】
- **改**：`core/db.dart`、`core/backup.dart`、`core/economy/surprises.dart`（`MailKind` 最後加 `thanks`）、`screens/mailbox.dart`（只補 `switch` 分支）、`docs/DATA_AND_UPDATES.md`。
- **新增**：
  - `core/cozy/items.dart`：42 件的 id、名稱、種類、價格、替代成品。id 定案後不改。
  - `core/cozy/thanks.dart`：明信片清單，0～29 是願望，30～39 是小店長彩蛋。順序凍結。
  - `test/v11_migration_test.dart`，仿 `v10_migration_test.dart`。
- **連帶改**：`test/upgrade_to_v140_test.dart`、`test/v10_migration_test.dart` 中寫死版本的地方。
- **風險**：高。遷移錯誤會影響玩家資料；合併前要另一位（Opus）複查。
- **驗收**：
  - v3 → v11、v10 → v11 逐欄比對，舊表一列不差。
  - 在 6 張表的每一張注入失敗，都完整退回 v10。
  - v10 的備份能匯入；v11 的備份匯出再匯入，6 張表內容相同。
  - `git diff` 顯示 `_v1` 到 `_v10` 沒有任何改動，全庫沒有 `deleteDatabase` 或 `ON CONFLICT … DO UPDATE`。

#### U1　圓角繪本外觀　【動 DB：否】
- **改**：`widgets/study.dart`（`StudyBorder`、`studyTheme`、間距常數）、`widgets/ui.dart` 與 `widgets/notice_ui.dart` 裡的 `BeveledRectangleBorder`。
- **測試**：`test/contrast_test.dart` 補新底色；新增 `test/round_cards_test.dart`。
- **風險**：中。12 個檔案一起變樣，小按鈕可能裁到字。先交首頁、委託、手冊、空島四頁前後對照圖，你點頭後再合併。
- **驗收**：
  - 沒有殘留切角；手冊與圖鑑保留內細線。
  - 除上述三檔外，不為了套圓角去改其他畫面。各畫面寫死的小圓角由負責該檔的單順手處理。

#### A　夥伴卡片牆　【動 DB：否，讀 `shop_keepers`、`stations`】
- **新增**：`screens/friend_wall.dart`、`core/friend_duty.dart`（狀態與心情純函式）、`test/friend_wall_test.dart`。
- **改**：`screens/codex.dart`（第二頁換成卡片牆）、`screens/friend_story.dart`（移除舊清單，其餘不動）、`test/management_screens.dart`（用到 `friend-list` 的地方）。
- **依賴**：X0、U1。`friendRoutines` 只讀不改。
- **風險**：低。注意十張卡同時解碼的記憶體。
- **驗收**：
  - 24 小時 × 十位，每位每小時恰好屬於一類。
  - 四個分頁切換正確，空分頁有溫柔文案。
  - 十張卡解碼後合計不超過 6 MB（待量）。

#### B　建築彈窗與小店長資料　【動 DB：否，讀寫 `shop_keepers`、`stations`、`letters`】
- **新增**：`core/economy/keepers.dart`（指派、休息、讀取、彩蛋明信片）、`widgets/keeper_picker.dart`、`test/keepers_test.dart`、`test/building_drawer_test.dart`。
- **改**：`screens/island_panels.dart` 的 `BuildingDrawer`。保留現有 Key：`harvest-one`、`upgrade`、`move-placement`、`store-placement`、`building-play`。
- **依賴**：X0、U1、A 的 `friend_duty.dart`。先約定函式簽名，就能平行。
- **風險**：中。
  - 指派會改變產量，所以寫入前要先照舊加成收成，沿用 `setWorking` 的做法。
  - 首次遊玩的收成引導會用到這個彈窗。
- **驗收**：
  - 四種大按鈕各有測試；任何狀態下都有且只有一顆，而且能按。
  - 一人一棟、一棟一人；換人是單一 Transaction，中途失敗完整退回。
  - 建築收回、切換藍圖後不報錯，夥伴顯示散步中。
  - 指派前後，非專長建築的 `rateOf` 數字完全相同。
  - `first_loop_test.dart` 通過。

#### C　泡泡直接收與店長動作　【動 DB：否】
- **新增**：`island/keeper_acts.dart`（十種動作、道具畫法、台詞）、`test/keeper_acts_test.dart`、`test/bubble_tap_test.dart`。
- **改**：`island/island_game.dart`（`_drawReady`、`_drawKeepBubbles`、新的 `readyAt(Offset)`、`keepers` 屬性）、`island/friend_brain.dart`（店長優先去處）。
- **依賴**：X0；**一定要在降溫分支併入後開工**，它也大改 `island_game.dart`。
- **風險**：高。點擊順序錯會誤收或點不到夥伴；持續動畫可能抵消降溫成果。
- **驗收**：
  - 點擊測試涵蓋重疊、縮到最遠、拉到最近三種倍率。
  - 拍照、建造、拜訪別人的島時沒有泡泡。
  - 靜置 3 秒後仍降到 30 幀，店長動作不會讓它維持全速。
  - 地面沒有新增任何可撿物，`clean_island_test.dart` 通過。
  - 帕菲、妮夢、桃莉絲沒有整套動作圖時也能顯示。

#### Z1　第一批接線　【動 DB：否】
- **改**：`screens/island.dart`（泡泡點擊、店長回呼、「更多」加一項「夥伴」）、`screens/handbook.dart`、`docs/GAME_DESIGN.md`、`docs/PROGRESS.md`。
- **風險**：中，`island.dart` 約兩千行。只接線，不重構。
- **驗收**：整套測試通過；空島常駐按鈕數量與現在相同；實機確認單手點泡泡、開彈窗與捲動。

### 6.3 第二、三批

#### D　小市集與封面卡　【動 DB：否，寫 `cozy_trinkets`、`cozy_unlocks`】
- **新增**：`core/cozy/market.dart`、`screens/market.dart`、`widgets/cover_card.dart`、`core/cozy/covers.dart`、`test/market_test.dart`、`test/covers_test.dart`。
- **連帶改**：手札分支的 `core/note_book.dart`（登記 4 款信紙）與 `widgets/note_paper.dart`（花紋）。動工前先確認手札那份工作沒有同時在改。
- **風險**：中。扣款與入庫不同步會吞星光。
- **驗收**：
  - 任選一年中的任何一天，42 件（頭飾上架前 30 件）都查得到、換得到、價格相同。
  - 扣款與入庫同一個 Transaction；連點兩下只扣一次。
  - 餘額不足時只說明怎麼慢慢攢，不出現紅字。
  - 重跑 `economy_sim_test.dart`，把新的星光去處寫進報告。

#### E　迷你小窩　【動 DB：否，寫 `room_items`】
- **新增**：`core/cozy/rooms.dart`、`screens/friend_room.dart`、`widgets/room_painter.dart`、`test/rooms_test.dart`。
- **改**：
  - `core/decor.dart`：`DecorSource` 加 `trinket`；`DecorRepo.place` 同時清掉小窩位置。
  - `island/decor_layer.dart`：12 件新擺飾的程式畫法。
- **風險**：中。從空島打開時，島的圖還在記憶體，網頁版上限是 96 MB。
- **驗收**：
  - 同一件擺飾不會同時出現在兩處；中途失敗時留在原處。
  - 現有 20 件擺飾的島上位置在更新前後相同。
  - 待機圖以 `cacheWidth` 縮小；在網頁版量「空島＋小窩」合計不超過 96 MB，超過就先停下回報。

#### F　溫柔小願望　【動 DB：否，寫 `visitor_wishes`、`letters`、`goods`、`creature_bonds`】
- **新增**：`core/cozy/wishes.dart`、`assets/data/wishes_v1.json`（30 則）、`widgets/wish_sheet.dart`、`widgets/thanks_card.dart`、`test/wishes_test.dart`。
- **改**：`screens/mailbox.dart`（收藏頁加「感謝明信片」）。
- **風險**：中。最容易不小心變成每日任務。
- **驗收**：
  - 時鐘往後 1 年，等待中的願望仍在，內容沒有變。時鐘往回調也不出錯。
  - 只會抽到現在做得到的願望；「換一個」不扣任何數值。
  - 程式沒有讀 `reminders`、`reminder_logs`、`med_intakes`。
  - 送點心、好感與明信片在同一個 Transaction。

#### G　雲海釣星星　【動 DB：否，寫 `minigame_records`、`economy_state`、`cozy_unlocks`、`cozy_trinkets`】
- **新增**：`core/star_fishing.dart`（純規則）、`core/cozy/fishing_repo.dart`、`screens/star_fishing.dart`、`assets/data/bottles_v1.json`（24 則）、`test/star_fishing_test.dart`。
- **改**：`core/economy/rules.dart`（`Minigame` 加 `starfishing`，補 `minigameNames` 與 `rewardFor`）。
- **風險**：低到中。
- **驗收**：
  - 星星亮起後等 10 分鐘再點仍釣得到。
  - 24 籃恰好得到 24 則不同的漂流瓶；第 25 籃不出錯。
  - 中途離開、切到背景都照顆數結算一次，不重複發。
  - 切到背景時動畫停止。

#### Z2　第二批接線　【動 DB：否】
- **改**：`screens/island.dart`（封面卡、市集、釣星星、願望泡泡）、`screens/friend_story.dart`（小窩入口）、`screens/handbook.dart`、`docs/GAME_DESIGN.md`、`docs/PROGRESS.md`。
- **驗收**：整套測試通過；「更多」抽屜在 360×640 可捲到底；沒有任何新紅點因為「沒去玩」而出現。

#### H1　頭飾錨點與圖片　【動 DB：否；Blender，一次只跑這一件】
- **新增**：`art/pipeline/head_anchors.py`、`app/assets/data/head_anchors_v1.json`、12 張頭飾圖（用現有 `render_items.py` 的做法，放 `app/assets/items/`）。
- **做法**：重用 `render_ultra.py` 的建模、鏡頭與 `Actor.pose`，把算圖換成 `world_to_camera_view` 投影頭部骨架。
- **環境**：`numpy` 必須低於 2。雲端預設是 2.x，請先用 `art/pipeline/requirements-lock.txt` 建獨立環境。
- **風險**：高，做法還沒試過。先只做露米婭與諾亞，疊圖給你看；偏移明顯就改人工校正。圖片時間先量一張再估，超過估計 1.5 倍就停下回報。
- **驗收**：320 組齊全；十隻各抽 6 張疊圖，頭飾貼著頭、不蓋住眼睛與原配件；新畫風合併後再抽查一次。

#### H2　穿搭櫃　【動 DB：否，寫 `friend_outfits`】
- **新增**：`core/cozy/outfits.dart`、`screens/wardrobe.dart`、`widgets/dressed_friend.dart`、`test/outfits_test.dart`。
- **改**：`widgets/sprite.dart`（把目前格數交給疊圖）、`screens/detail.dart`。
- **風險**：中。待機每格都要換位置，不能讓整頁重建。
- **驗收**：
  - 待機 16 格頭飾跟著頭，不抖動；背面自動隱藏。
  - 沒戴頭飾時，畫面與現在逐像素相同。
  - 錨點檔缺少或壞掉時，只是不顯示頭飾。

#### Z3　第三批接線　【動 DB：否】
- **改**：`screens/friend_story.dart`（穿搭櫃入口）、`screens/friend_wall.dart`、`screens/friend_room.dart`、`core/cozy/items.dart`（頭飾上架）、`screens/handbook.dart`、`docs/PROGRESS.md`。
- **驗收**：整套測試通過；頭飾在四個地方位置一致。

### 6.4 零罪惡文案檢查

X0 新增 `test/cozy_words_test.dart`，掃描 `core/cozy/`、本計畫的新畫面與兩個 JSON。出現以下字詞就失敗：

`限定`、`倒數`、`最後機會`、`錯過`、`僅剩`、`剩下`、`絕版`、`趕快`、`快點`、`連續`、`簽到`、`體力`、`逾期`、`過期`、`失敗`、`稀有`、`機率`、`廣告`、`抽獎`、`未完成`

## 7. 美術需求

第一版全部有替代畫法，**不必等算圖就能完成功能**。

| 項目 | 第一版 | 之後正式圖 |
|---|---|---|
| 市集擺飾 12 件 | 程式畫，同 `decor_layer.dart` | 12 張，軟陶風 |
| 小窩 | 程式畫的房間與十種牆色 | 1 張底圖 |
| 飛船 | 借用 `hot_air_balloon` | 1 張 |
| 店長道具 10 件 | 程式畫 | 視效果再決定 |
| 頭飾 12 件 | **必須算圖**，程式畫會與毛絨質感不合 | 同左 |

正式圖照 [ART_BIBLE.md](ART_BIBLE.md)「同一個禮盒」的標準，排在糖霜地面與花園接線之後，避免兩件 Blender 工作同時跑。

## 8. 主要風險

| 風險 | 對策 |
|---|---|
| 多條分支同時改 `island.dart`、`island_game.dart` | 第 6.1 節的唯一負責表；接線單排最後 |
| 新功能讓手機又變熱 | 不自動輪播、不新增常駐動畫；C 驗收降幀，發版前重測耗電 |
| 功能太多，畫面又變擠 | HUD 零新增；「更多」由 Z2 分成「照顧小島／玩一下／收藏／設定」四段 |
| 願望與市集變成新的待辦 | 不顯示數量、期限、完成率，不送通知 |
| 十位夥伴約 60 句新台詞風格不一 | 照文筆準則寫，集中一份交你讀過再合併 |
| 網頁版記憶體超標 | E 先量再合併 |

## 9. 我先替你選的，想改再說

| 題目 | 目前預設 | 另一個做法 |
|---|---|---|
| 小店長要不要給加成 | 不新增，只沿用專長加成 | 每棟 +5%，但會加快本來就偏快的經濟 |
| 小窩幾間 | 同一格局，十位各自佈置 | 全島共用一間，工作量略少 |
| 訪客是誰 | 十位夥伴 | 新的小雲朵旅人，需要新角色圖 |
| 切角改圓角 | 全 App 一起改，手冊保留古書細線 | 只改空島相關畫面，新舊會並存 |

## 10. 不動的東西

`applicationId`、簽章金鑰、v1～v10 遷移、建築目錄 100 棟、建築與委託價格、產量公式、提醒與通知排程、觀光分享碼格式（新擺飾與小窩不會出現在分享碼裡）、夥伴的 144 格動作圖。
