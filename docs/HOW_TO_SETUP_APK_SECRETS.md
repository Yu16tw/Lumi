# 把簽章金鑰放進 GitHub，讓它幫你打包 APK

只需要做一次，大約 5 分鐘。

> 密碼與 base64 那一長串只貼進 GitHub Secrets。不要貼到聊天、Email 或任何檔案裡。

## 1. 解壓縮

把桌面的 `LUMI-key-backup.zip` 解壓縮。裡面應該有：

- `lumi-release.jks`（金鑰檔）
- `key.properties`（用記事本打開，裡面是密碼）

少了任何一個就先停下來告訴開發者，**不要自己重新產生金鑰**。

## 2. 把金鑰檔轉成文字（base64）

要轉的是 **`lumi-release.jks`**，不是 zip。指令會直接複製到剪貼簿，畫面上不會出現東西。
如果解壓縮後的位置不是「桌面\LUMI-key-backup」，請改成實際路徑。

**Windows**（開「PowerShell」貼上）：

```powershell
$f = Join-Path ([Environment]::GetFolderPath('Desktop')) 'LUMI-key-backup\lumi-release.jks'
[Convert]::ToBase64String([IO.File]::ReadAllBytes($f)) | Set-Clipboard
```

**Mac**（開「終端機」貼上）：

```bash
base64 -i ~/Desktop/LUMI-key-backup/lumi-release.jks | pbcopy
```

## 3. 貼進 GitHub

打開 <https://github.com/Yu16tw/Lumi/settings/secrets/actions>，按 **New repository secret**，一次新增一個，共四個：

| Name（照抄） | Secret 貼什麼 |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | 第 2 步複製的那一長串 |
| `ANDROID_KEYSTORE_PASSWORD` | `key.properties` 裡 `storePassword=` 後面的字 |
| `ANDROID_KEY_PASSWORD` | `keyPassword=` 後面的字 |
| `ANDROID_KEY_ALIAS` | `keyAlias=` 後面的字 |

只貼等號後面的部分，前後不要多空格。如果密碼裡看到兩個反斜線 `\\`，只貼一個。

做完把解壓縮出來的資料夾刪掉（zip 留著），並隨便複製一段文字蓋掉剪貼簿。

## 4. 打包

1. 打開 <https://github.com/Yu16tw/Lumi/actions/workflows/build-android-release.yml>
2. 按 **Run workflow**，Branch 維持預設，「用哪個分支打包」填要打包的版本。
3. 等它變成綠勾勾，點進去，最下面 **Artifacts** 下載 zip，解開就是 APK 和 `apk-info.txt`（大小與指紋）。
4. 把版號加到 `app/release/version_codes.txt`（或請開發者加）。

## 要知道的事

- **這個倉庫是公開的**，任何登入 GitHub 的人都能下載 Artifact。它 3 天後自動消失；下載完想更保險，可以在該次執行頁面直接刪掉。金鑰和密碼不在裡面。
- **聲音不完整**：授權音檔不在倉庫裡，這裡打出來的 APK 只有本專案自己合成的音樂（和天氣聲）。要完整音效仍需在你的電腦打包。
- 每個版號只能打包一次。要再打一次，先把 `app/pubspec.yaml` 的 `+N` 和 `lib/core/version.dart` 一起加大。
- 安裝前先在 App 裡匯出一份備份。新版會升級資料格式，之後不能裝回舊版。
- 失敗時看紅色那一步的訊息；「指紋不符」代表金鑰不是原本那把，請停下來回報。
