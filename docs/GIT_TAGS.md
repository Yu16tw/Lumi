# 回退點與建議的 Git Tag

雲端工作環境只能推送分支，推 Tag 會被拒絕（HTTP 403），所以要在自己的電腦或 GitHub 網頁上補打。

| Tag | Commit | 這個點的內容 | 狀態 |
|---|---|---|---|
| `v1.2.0` | `829affb` | 1.2.0（versionCode 3），1.3.0 開工前的完整回退點 | 可以補打 |
| `archive-creatures-v1` | `98f14ff` | 舊六隻移到 `art/archive/creatures_v1/` 的那一刻；再往前一個提交是搬動前 | 可以補打 |
| `v1.3.0-buildings` | `af7bb8b` | 100/100 棟建築的動畫都在。書本拱門與夢幻旋轉木馬的夜光太弱，之後的提交會換成重拍版 | 可以補打 |
| `v1.4.0-ui1` | `9a5f3b0` | v1.4.0 第一版可玩畫面，120/120 測試 | 可以補打 |
| `v1.4.0-ui2` | `1c774f7` | v1.4.0 規劃的功能全部完成（地圖、引導、小遊戲、藍圖、相機、成就牆、小工具） | 可以補打 |
| `v1.4.0-preview` | `PREVIEW_COMMIT` | 1.4.0 預覽包（versionCode 5）：十位新朋友的定版立繪，資料庫 v7 | 可以補打 |
| `v1.3.0` | 十隻換角色後的發布提交 | 正式 APK 1.3.0+4 | 發布時打 |
| `v1.4.0` | v1.4 合併回主分支的提交 | 正式 APK 1.4.0 | 發布時打 |

在自己的電腦補打：

```bash
git fetch origin
git tag -a v1.2.0 829affb -m "LUMI 1.2.0 (versionCode 3)"
git tag -a archive-creatures-v1 98f14ff -m "First six creatures archived"
git tag -a v1.3.0-buildings af7bb8b -m "LUMI 100 of 100 buildings"
git tag -a v1.4.0-ui1 9a5f3b0 -m "LUMI 1.4.0 first playable screens"
git tag -a v1.4.0-ui2 1c774f7 -m "LUMI 1.4.0 all planned features"
git push origin v1.2.0 archive-creatures-v1 v1.3.0-buildings v1.4.0-ui1 v1.4.0-ui2
```

或在 GitHub 網頁：Releases → Draft a new release → Choose a tag → 輸入 Tag 名稱 → Target 選上表的 commit。

回到某個點只看不改：`git switch --detach v1.2.0`。要從那裡繼續做：`git switch -c fix/<名稱> v1.2.0`。**不要用 `reset --hard` 加強制推送回退主分支**，那會丟掉後面的歷史。
