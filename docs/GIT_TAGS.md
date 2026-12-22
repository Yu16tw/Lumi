# 回退點與建議的 Git Tag

雲端工作環境只能推送分支，推 Tag 會被拒絕（HTTP 403），所以要在自己的電腦或 GitHub 網頁上補打。

> **2026-12-22 改寫過歷史**：舊六隻從所有提交移除，所以每個提交的編號都變了，下表是新編號。1.2.0 之前的提交因此缺角色圖，只能看程式碼、不能直接編譯；要完整的 1.2.0，用擁有者自己保存的 `LUMI-v1.2.0-source.bundle`（`git clone -b v1.2.0 LUMI-v1.2.0-source.bundle lumi-1.2.0`，其中 1.2.0 的原編號是 829affb）。

| Tag | Commit | 這個點的內容 | 狀態 |
|---|---|---|---|
| `v1.2.0` | `5409e49` | 1.2.0（versionCode 3），1.3.0 開工前的完整回退點 | 可以補打 |
| `v1.3.0-buildings` | `add910f` | 100/100 棟建築的動畫都在。書本拱門與夢幻旋轉木馬的夜光太弱，之後的提交會換成重拍版 | 可以補打 |
| `v1.4.0-ui1` | `b7416bf` | v1.4.0 第一版可玩畫面，120/120 測試 | 可以補打 |
| `v1.4.0-ui2` | `42646ae` | v1.4.0 規劃的功能全部完成（地圖、引導、小遊戲、藍圖、相機、成就牆、小工具） | 可以補打 |
| `v1.4.0-preview` | `71cfc5d` | 1.4.0 預覽包（versionCode 5）：十位新朋友的定版立繪，資料庫 v7 | 可以補打 |
| `v1.3.0` | 十隻換角色後的發布提交 | 正式 APK 1.3.0+4 | 發布時打 |
| `v1.4.0` | v1.4 合併回主分支的提交 | 正式 APK 1.4.0 | 發布時打 |

在自己的電腦補打：

```bash
git fetch origin
git tag -a v1.2.0 5409e49 -m "LUMI 1.2.0 (versionCode 3)"
git tag -a v1.3.0-buildings add910f -m "LUMI 100 of 100 buildings"
git tag -a v1.4.0-ui1 b7416bf -m "LUMI 1.4.0 first playable screens"
git tag -a v1.4.0-ui2 42646ae -m "LUMI 1.4.0 all planned features"
git tag -a v1.4.0-preview 71cfc5d -m "LUMI 1.4.0 preview (versionCode 5)"
git push origin v1.2.0 v1.3.0-buildings v1.4.0-ui1 v1.4.0-ui2 v1.4.0-preview
```

或在 GitHub 網頁：Releases → Draft a new release → Choose a tag → 輸入 Tag 名稱 → Target 選上表的 commit。

回到某個點只看不改：`git switch --detach v1.2.0`。要從那裡繼續做：`git switch -c fix/<名稱> v1.2.0`。**不要用 `reset --hard` 加強制推送回退主分支**，那會丟掉後面的歷史。
