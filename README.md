<div align="center">

# LUMI · 雲上的魔法學院

**一座浮在雲海上的小島，十隻毛茸茸的朋友，和一個溫柔提醒你的地方。**

療癒系奇幻 Android App ・ Flutter + Flame ・ 資料只存在你的手機

![白天的一百棟建築](art/renders/buildings/overview_day.png)

</div>

## 現在就能玩

| 手機 | 怎麼開始 |
|---|---|
| **iPhone** | 用 Safari 打開 **https://yu16tw.github.io/Lumi/** → 分享 → 加入主畫面。免費、不會過期，說明在 [iPhone 指南](docs/IOS_FREE_PLAY_GUIDE.md) |
| **Android** | 安裝簽章過的 APK，直接蓋在舊版上，資料會保留 |

網頁版關閉時**不會響提醒**，也沒有聲音。重要的藥請另外設手機鬧鐘。

## 這是什麼

LUMI 把兩件事放在一起：

- **星光委託所**：吃藥、喝水、運動、休息的提醒。準時、重開機後會自動恢復，做到了就收到星光。
- **雲海空島**：用星光蓋一座 48×48 的小島，和毛球們一起生活。

整個 App 有四件事絕對不做：**沒有連續簽到、沒有逾期扣分、沒有體力條、沒有廣告或抽卡。** 忘記了也沒關係，東西只會越來越多，不會變少。

## 十位朋友

露米婭、帕菲、菲歐娜、諾亞、米露露、尤莉安、妮夢、薇拉、桃莉絲、奇奇洛。全部由專案擁有者原創設計，再用 Blender 逐根毛做成 3D。造型、配件與個性見 [角色設定](docs/CREATURES.md)。

![十位朋友](art/renders/friends10/_overview.png)

## 可以玩什麼

![v1.4 的空島經營畫面](docs/v1_4_screens.webp)

| | |
|---|---|
| **一百棟建築** | 每棟都是 Cycles 算圖的 12–16 格循環動畫，68 棟晚上會發光 |
| **慢慢經營** | 建築會長出星光、星露、雲絮、星晶碎片；擺在步道、燈飾、水景旁邊產量更好 |
| **工坊與訂單** | 十種手作成品，直接換星光，或交給訂單拿更多；沒有期限 |
| **毛球掉落** | 每隻毛球每 5–8 分鐘會在腳邊掉一點星光或素材 |
| **毛球駐點** | 每隻朋友擅長不同的工作，也有自己的五段故事 |
| **漂浮信箱** | 信件和小禮會等你，最多積著，不會消失 |
| **空島藍圖** | 存三種擺設，一鍵切換；數量與等級保證不變，還能換回來 |
| **一分鐘小遊戲** | 「接流星・連星座」和「晨露澆水趣」，沒有失敗，想玩幾次都可以 |
| **明信片相機** | 藏起所有按鈕，請一隻毛球來揮手，拍一張拍立得 |
| **小地圖與成就牆** | 點地圖就飛過去；一路收集到的都在牆上 |
| **星光手札** | 記下心情，可以變成提醒 |
| **桌面小工具** | 今天還有幾份委託，和一句悄悄話 |

![小遊戲、藍圖與成就牆](docs/v1_4_extras.webp)

**舒適設定：** 減少動態、高對比柔和模式、震動開關、個別音量。所有頁面都在 360×760 dp、字體 1.5 倍下測試過。

> **藥物提醒僅作個人紀錄提醒，不構成醫療建議。** 用藥請依照醫師或藥師的指示。

## 目前進度

| 版本 | 分支 | 狀態 |
|---|---|---|
| 1.2.0 | 回退點 `829affb` | 已發布 |
| 1.3.0 | `claude/kind-cerf-uk2dg9` | 建築 100/100；十位新朋友的整套動作圖正在算 |
| 1.4.0 | `feat/v1.4-management` | 功能完成，預覽版可以玩：十位新朋友先用定版立繪，在島上會跳著走；轉身、表情與走路動畫算好後換上 |

最早的六隻角色已停用，封存在 `art/archive/creatures_v1/`，不會放進正式版。

## 開發

需要 Flutter 3.50 以上與 Android SDK。

```bash
cd app
flutter pub get
```

```bash
dart analyze lib test
```

```bash
flutter test
```

```bash
flutter run
```

正式 APK 需要簽章金鑰（`android/keystore/lumi-release.jks` 與 `android/key.properties`）。**這兩個檔案不在 git 裡，請自己保管好，遺失之後就不能再發出可以覆蓋安裝的更新。** 完整步驟與 15 分鐘實機壓測見 [發布清單](docs/RELEASE_CHECKLIST.md)。

### 資料夾

```
app/                     Flutter App
  lib/core/              資料庫、提醒、備份、經濟規則、音訊（不含畫面，可單獨測試）
  lib/island/            Flame 空島引擎：地圖、尋路、貼圖快取、雲海著色器
  lib/screens/           每一頁
  lib/widgets/           共用元件
  android/               小工具、相簿存檔、備份檔選取（Kotlin）
  test/                  單元測試、遷移測試、每一頁的畫面測試
art/
  pipeline/              用程式產生所有素材（Blender 5 + Python）
  references/            角色原圖與對位資料
  renders/               算圖成果與對照圖
  audio/                 聲音清單與製作腳本；音檔不進 git
  archive/               停用的素材
docs/                    文件
```

### 幾個不能破壞的約定

1. **使用者的資料不能不見。** 資料庫只新增表和欄位，舊的遷移不改；升級在單一交易內完成，失敗就整個退回並進入唯讀安全模式，升級前自動備份。
2. SQL 一律用參數，不拼字串。
3. 提醒是第一優先。遊戲功能不能影響通知、開機恢復與藥物庫存。
4. 100 棟建築不能全部預先載入；貼圖快取有上限，會回收。
5. 文字永遠溫柔：不說漏掉、逾期、連續幾天。測試會檢查。
6. 金鑰、密碼、音檔都不進 git。

## 文件

| 文件 | 內容 |
|---|---|
| [GAME_DESIGN](docs/GAME_DESIGN.md) | 遊戲設計總覽 |
| [V1_4_ECONOMY](docs/V1_4_ECONOMY.md) | 1.4 的經濟規則與畫面 |
| [CREATURES](docs/CREATURES.md) | 角色設定 |
| [ART_BIBLE](docs/ART_BIBLE.md)・[ASSET_SPEC](docs/ASSET_SPEC.md)・[QC](docs/QC.md) | 美術規則、素材規格、品質檢查結果 |
| [DATA_AND_UPDATES](docs/DATA_AND_UPDATES.md) | 資料保存、遷移、通知、備份、簽章 |
| [IOS_FREE_PLAY_GUIDE](docs/IOS_FREE_PLAY_GUIDE.md) | iPhone 免費遊玩：網頁版、側載、GitHub 編譯 |
| [PRIVACY_POLICY_DRAFT](docs/PRIVACY_POLICY_DRAFT.md) | 隱私權政策草稿 |
| [RELEASE_CHECKLIST](docs/RELEASE_CHECKLIST.md)・[GIT_TAGS](docs/GIT_TAGS.md) | 發布清單、回退點 |
| [art/audio](art/audio/README.md)・[art/models](art/models/README.md) | 聲音的製作與匯入、角色原始檔 |

## 授權

私人專案，角色與美術的權利屬於專案擁有者。音檔依各自來源的授權使用，不隨原始碼散布。
