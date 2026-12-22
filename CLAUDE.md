# LUMI 開發守則

LUMI 是 Flutter + Flame 的療癒系 App：生活提醒（星光委託所）加上經營小島。與使用者溝通一律用繁體中文。

## 絕對不能違反

1. **套件名永遠是 `com.lumi.academy.lumi`。**
2. **`versionCode` 嚴格遞增。** 每個交給任何人的 APK 都要把號碼記進 `app/release/version_codes.txt`，下一版必須更大。
3. **只用同一把簽章金鑰** `app/android/keystore/lumi-release.jks`（密碼在 `app/android/key.properties`）。
   - 憑證 SHA-256：`548e36dfc99781b00b9c4deae45dcdc308b2001d45b6c0636aee938515d3e004`，打包後用 `apksigner verify --print-certs` 核對。
   - **找不到就立刻停下來告訴使用者。絕不重新產生金鑰**，那會讓所有舊玩家無法更新。
   - 兩個檔案都不進 git，密碼不寫進任何文件、紀錄或對話。
4. **玩家的資料不能掉。**
   - 不使用 `deleteDatabase`，不要求解除安裝。
   - 已發布的 Migration 一個字都不改；只新增下一個版本，在單一 Transaction 裡新增表或欄位，失敗要能完整退回。
   - 每次升級都要有測試：從 1.2.0（資料庫 v3）一路升到最新版，逐欄比對。
   - SQL 一律參數化。
   - `applicationId`、版本與升級流程的細節在 [docs/DATA_AND_UPDATES.md](docs/DATA_AND_UPDATES.md)。
5. **授權音檔不進 git，也不放進網頁版。** 只在本機打包 APK 時放進 `app/assets/audio/`。
6. **最早的六隻角色不能再出現**：圖、模型、名字都不行。只保留舊 id 用來承接好感度。
7. 遊戲裡沒有連續簽到、逾期扣分、體力條、廣告、抽卡。

## 每次改完

```bash
cd app && dart analyze lib test   # 0 errors
flutter test                      # 全部通過
```

- 圖片記憶體有上限（網頁版 96 MB）。建築動畫一律經過 `lib/island/loops.dart` 規劃，不要自己另外預載。
- `FragmentShader` 要從 `ShaderPool` 拿，不要每一格新建，網頁版不會釋放。
- 新增素材資料夾後跑 `python3 art/pipeline/sync_assets.py`。
- 發布前照 [docs/RELEASE_CHECKLIST.md](docs/RELEASE_CHECKLIST.md) 做。
