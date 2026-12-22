# iPhone 免費遊玩指南

不需要付 Apple 每年 99 美元的開發者費用。三種方式：

| | (1) 網頁版加入主畫面 | (2) 免費 Apple ID 側載 | (3) GitHub 幫忙編譯 |
|---|---|---|---|
| 適合 | **大多數人，先用這個** | 想要準時通知 | 沒有 Mac，又想用 (2) |
| 需要電腦 | 不用 | 要（Mac 或 Windows） | 只用瀏覽器，之後接 (2) |
| 有效期限 | 沒有期限 | **7 天要重新簽一次** | 產出的檔案要再簽 |
| 關閉時會響的提醒 | **不會** | 會 | 會 |
| 沒網路時 | 看過的內容可以用 | 完全可以 | 完全可以 |
| 聲音 | 沒有（見下方說明） | 自己放音檔就有 | 沒有 |
| 花費 | 0 元 | 0 元 | 0 元（在免費額度內） |

> 藥物提醒僅作個人紀錄提醒，不構成醫療建議。**用網頁版的人，重要的藥一定要另外設手機鬧鐘。**

---

## (1) 網頁版：Safari「加入主畫面」

### 先把網站放上網（做一次）

**倉庫目前是私人的，GitHub 免費帳號不能在私人倉庫使用 GitHub Pages**，所以有兩條路：

**A. 不公開原始碼（建議）：Cloudflare Pages 免費方案**

1. GitHub 倉庫 → Actions →「部署網頁版」→ Run workflow，`target` 選 **artifact**。
2. 跑完後，在那次執行的頁面最下面下載 `lumi-web`，解壓縮。
3. 登入 Cloudflare → Workers & Pages → Create → Pages → Upload assets，取一個名字，把解壓縮的**整個資料夾**拖進去，按 Deploy。
4. 得到網址，例如 `https://你的名字.pages.dev`。之後更新就再上傳一次。

（Netlify 的拖曳部署也可以，步驟相同。單檔 25 MB 的限制不會碰到，LUMI 最大的檔案約 7 MB。）

**B. 倉庫改成公開：GitHub Pages**

公開後，任何人都看得到程式碼與角色美術。確定可以再做。

1. Settings → Pages → Source 選 **GitHub Actions**。
2. Actions →「部署網頁版」→ Run workflow，`target` 選 **pages**。
3. 網址是 `https://yu16tw.github.io/Lumi/`。

### 在 iPhone 上

1. 用 **Safari** 打開網址（iOS 16.4 以上）。第一次大約下載一分鐘，建議用 Wi-Fi。
2. 下方的分享按鈕 → **加入主畫面** → 加入。
3. 之後都從主畫面的菲歐娜圖示打開。它會全螢幕，和一般 App 一樣。

**一定要從主畫面的圖示開始玩。** Safari 分頁和主畫面圖示的存檔是分開的，而且 Safari 會清掉 7 天沒打開的網站資料；加到主畫面的網頁 App 有自己的計算方式，一般不受影響，但 Apple 沒有保證。所以：

- **每週到「設定 → 資料與備份 → 匯出備份」**，存到「檔案」。換手機、換網址、不小心移除圖示時，用「匯入備份」就回來了。
- 移除主畫面圖示會連存檔一起刪掉。

### 網頁版的限制

- 關閉時不會響。打開後「今日」頁看得到所有委託，完成紀錄與藥物庫存照常計算。
- 沒有聲音：購買授權的音檔不能放到公開網站上單獨下載，所以網頁版不包含。
- 沒有桌面小工具，沒有震動。
- 拍立得會打開分享選單，選「儲存影像」就會進相簿。
- 空島畫面比 Android 版吃力。卡頓時到「設定 → 畫質與效能」選「省電平衡」。

---

## (2) 免費 Apple ID 側載

用一般的 Apple ID 就能把 App 簽到自己的手機。Apple 對免費帳號的限制：

- 簽一次有效 **7 天**，到期後打不開，但**資料還在**；重新簽就好，不要刪除 App。
- 同時最多約 3 個側載的 App。
- iOS 16 以上第一次要打開：設定 → 隱私權與安全性 → **開發者模式**，然後重新開機。

建議另外申請一個 Apple ID 專門用來側載。

### 有 Mac：Xcode

1. 從 App Store 安裝 Xcode，安裝 [Flutter](https://docs.flutter.dev/get-started/install)。
2. 準備專案：

```bash
cd app
flutter pub get
open ios/Runner.xcworkspace
```

3. Xcode → Settings → Accounts 加入 Apple ID。
4. 左邊選 Runner → Signing & Capabilities → Team 選自己的「Personal Team」。如果顯示名稱已被使用，把 Bundle Identifier 改成自己的，例如 `com.你的名字.lumi`，**之後不要再改**，不然會變成另一個 App。
5. iPhone 接上 Mac，選你的手機，按 ▶。
6. 手機：設定 → 一般 → VPN 與裝置管理 → 信任你的 Apple ID。
7. 每 7 天接上再按一次 ▶。資料會保留。

### 沒有 Mac（Windows）：AltStore 或 Sideloadly

先用下面的 (3) 取得 `LUMI-unsigned.ipa`。

- **[AltStore](https://altstore.io)**：電腦裝 AltServer，手機裝 AltStore，在手機的 AltStore 裡按 ＋ 選 `.ipa`。手機和電腦在同一個 Wi-Fi、AltServer 開著時，它會在到期前自動續簽。
- **[Sideloadly](https://sideloadly.io)**：手機接上電腦，把 `.ipa` 拖進去，輸入 Apple ID，按 Start。每 7 天做一次，或打開它的自動更新。

這兩個工具都需要輸入 Apple ID。只從官方網站下載，並使用專門側載的帳號。

### 側載版的限制

- 提醒會準時響，也有「完成」「稍後提醒」。iOS 規定每個 App 最多排定 64 個通知，提醒非常多時，較遠的會在下次打開 LUMI 時補排。
- 過了 7 天沒續簽，**已排定的通知可能也不會再響**。重要的藥請另外設鬧鐘。
- 沒有桌面小工具，相簿存檔與備份檔選取目前只做了 Android 版。

---

## (3) 讓 GitHub 免費編譯

1. 倉庫 → Actions →「編譯 iPhone 未簽章包」→ Run workflow。
2. 約 15–25 分鐘後，在那次執行的頁面下載 `LUMI-ios-unsigned`，解壓縮得到 `LUMI-unsigned.ipa`。
3. 接著用 (2) 的 AltStore 或 Sideloadly 裝到手機。

**費用：** 私人倉庫的免費額度約等於每月 2,000 分鐘，macOS 以 10 倍計算，也就是一個月大約能編譯 8–13 次。沒有設定付款方式時，額度用完只會停下來，不會收費。可以到 GitHub 的 Settings → Billing 查看剩餘額度。

---

## 目前驗證到哪裡

| 項目 | 狀態 |
|---|---|
| 網頁版建置，在電腦的 Chromium 模擬 iPhone 開啟、遊玩、重新整理後存檔還在 | 見 [QC](QC.md) 的「網頁版」 |
| 真正的 iPhone Safari | **還沒測**，需要實機 |
| iPhone 側載版的編譯 | **還沒跑過**：這個環境沒有 macOS，要按一次 (3) 才知道 |
| 「部署網頁版」在 GitHub 上執行 | **還沒跑過**，語法檢查過 |

iPhone 第一次測試時請確認：打得開、放得下建築、關掉再開進度還在、拍立得存得進相簿、匯出的備份能匯入。
