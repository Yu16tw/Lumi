# 發布清單

每次要給正式 APK 時照順序做。雲端環境沒有實體手機，標「實機」的項目只能在手機上確認。

## 1. 打包前

- [ ] `app/pubspec.yaml` 的 `version` 已調高，`+` 後面的數字（versionCode）一定要比上一版大。上一個正式版是 1.2.0+3。
- [ ] `dart analyze lib test` 沒有 error。
- [ ] `flutter test` 全部通過。
- [ ] `python3 art/pipeline/sync_assets.py` 跑過，100 棟建築與角色的素材都在 `pubspec.yaml` 裡。
- [ ] `git status` 沒有 `lumi-release.jks`、`key.properties` 或任何音檔。
- [ ] 舊六隻沒有出現在 App 裡（圖示、桌面小工具、通知圖都要看）。
- [ ] 每個音檔的授權都能放進 App。

## 2. 打包

`android/keystore/lumi-release.jks` 與 `android/key.properties` 要先放好，沒有的話 release 會直接停下來。

```bash
cd app
flutter build apk --release
```

確認簽章和上一版相同，SHA-256 一樣才能覆蓋安裝：

```bash
apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk
```

確認正式版沒有網路權限（與隱私權政策一致）：

```bash
aapt2 dump permissions build/app/outputs/flutter-apk/app-release.apk
```

- [ ] 記下檔案大小、SHA-256、版本號，寫進 `docs/HANDOFF_*.md`。
- [ ] 打上版本 Tag，見 [GIT_TAGS.md](GIT_TAGS.md)。

## 3. 15 分鐘實機壓測（實機）

準備：一支裝著**上一個正式版**的手機，裡面有真實資料（至少一個每日提醒、一個有庫存的藥物、一篇手札）。先匯出一份備份。

### 0–3 分：覆蓋安裝，舊資料都在
- [ ] 直接裝新版，不先解除安裝。系統沒有跳出簽章衝突。
- [ ] 開啟後沒有進入「唯讀安全模式」。設定 → 關於 顯示的資料庫版本等於此版本支援的版本。
- [ ] 提醒、完成紀錄、藥物庫存、手札、星光、已解鎖區域、已擺放的建築都和更新前一樣。

### 3–6 分：通知準時、藥物扣庫存
- [ ] 建立一個 2 分鐘後的藥物提醒，庫存填 10，劑量 1。關閉螢幕等待。
- [ ] 通知在那一分鐘內出現。在通知上按「完成」，庫存變成 9，只扣一次。
- [ ] 開啟省電模式，再建立一個 2 分鐘後的提醒並關閉螢幕。記下晚了幾秒：____。
- [ ] 第一次打開藥物提醒時，出現「僅作個人紀錄提醒，不構成醫療建議」，按過之後不再出現。
- [ ] 手機重新開機，不打開 App，下一個提醒仍然會響。

### 6–10 分：48×48 空島的流暢度與記憶體
先開始記錄：

```bash
adb shell dumpsys gfxinfo com.lumi.academy.lumi reset
```

- [ ] 縮到最小看整座島，來回拖曳 30 秒；放到最大再拖曳 30 秒；點小地圖的四個角落飛過去。

```bash
adb shell dumpsys gfxinfo com.lumi.academy.lumi | grep -E "Total frames|Janky|90th|99th"
```

- [ ] 90th percentile 在 16 ms 以內（60 Hz 手機）。實際值：____。
- [ ] 連續拖曳 1 分鐘後看記憶體，再拖曳 1 分鐘再看一次。第二次沒有明顯比第一次高，代表貼圖快取有在回收：

```bash
adb shell dumpsys meminfo com.lumi.academy.lumi | grep -E "TOTAL PSS|Graphics"
```

- [ ] 第一次：____ MB，第二次：____ MB。

### 10–12 分：夜景
- [ ] 右上角切到「星空」：建築的窗戶與燈有柔光，雲海在流動，沒有黑塊、閃爍或白邊。
- [ ] 夢幻旋轉木馬的燈泡、書本拱門的符文在夜裡看得到。
- [ ] 切換「晨曦／白天／黃昏／星空」不會卡住。

### 12–15 分：1.4 新功能
- [ ] 新手引導四步走得完，中途按「略過」會立刻消失。設定裡可以重播。
- [ ] 兩個小遊戲各玩一局，手感順、獎勵有入帳。
- [ ] 存兩張不同的藍圖，來回切換三次，收藏數量沒有變。
- [ ] 相機模式：選角色、換濾鏡、拍照、存到相簿（在「圖片／LUMI」）、分享到另一個 App。
- [ ] 桌面長按 → 小工具 → LUMI。數量正確；完成一個委託後幾秒內更新；「委託」「寫手札」會開到正確的頁面。
- [ ] 手機日期跨過午夜後，小工具顯示新的一天（不用開 App）。
- [ ] 系統字型調到最大，逛一遍空島、工坊、設定，沒有文字被切掉。
- [ ] 開啟「減少動態」「高對比柔和模式」，立刻生效；關閉「震動回饋」後不再震動。

## 4. 發出去之後

- [ ] 保留上一版 APK。出問題時不能降版安裝（Android 不允許較小的 versionCode），要用更大的版本號重新發布修正版。
- [ ] 資料庫升級失敗的人會看到唯讀安全模式，資料沒有被刪，升級前的備份在 `files/db_backups/`。請對方先不要解除安裝。

## 5. 上架 Google Play 時另外要做

- [ ] [隱私權政策草稿](PRIVACY_POLICY_DRAFT.md) 補完並放到公開網址。
- [ ] 改用 `flutter build appbundle --release`。素材超過 Play 的基本模組大小上限時，要把建築圖改成 Play Asset Delivery。
- [ ] 填寫資料安全性、健康類應用程式、內容分級、精確鬧鐘用途。
- [ ] 截圖、主視覺與商店說明，不宣稱有醫療效果。
