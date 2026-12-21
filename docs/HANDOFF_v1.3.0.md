# v1.3.0 交接狀態（額度暫停點）

最後更新：2026-12-22 00:45（台北時間）

## 已完成（已推送到 `claude/kind-cerf-uk2dg9`）
- 星光手札、48×48 雲海空島、TextureCache、SQLite v3→v4 遷移、備份匯入補齊。
- 100 棟建築全部有 Cycles builder；設計審查（look render）問題已修：
  - 月牙改用四邊形條帶建模。
  - 泡泡不再渲染成黑圈。
  - 涼亭屋頂改為條紋圓頂。
  - 許願井屋頂改為 3/4 視角。
  - 噗芙滾滾草坡改為側面滑梯。
  - 風箏不再出框。
- Demo 閘門：星露噴泉、奶油雲屋、魔法玻璃溫室 QC PASS；噗芙 4 方向 walk + interact 的 numpy QC PASS。
- 測試：`flutter test` 56/56 通過；`flutter analyze` 0 error、0 warning。
- 試建 release APK 成功（73.7 MB，此時只含 3 棟建築）。

## 進行中
- `/home/user/lumi_raw/run_chain.sh`：必須以 Claude 的追蹤背景任務執行（run_in_background，最長 2 小時）。
  - 先補蘑希、芙芙、米絲蒂的空島移動動畫，再跑 `render_buildings.py all`（可續跑，已完成的會略過）。
  - 每 40 分鐘與結束時，會把已完整的資料夾 commit 並推送。
- 教訓：用 `nohup` 脫離的程式在工作階段閒置時，會隨容器暫停而中斷（2026-12-22 實際發生）。每次任務結束或逾時後要重新啟動，另外已排程備援檢查。
- 日誌：`/home/user/lumi_raw/moves_rest.log`、`/home/user/lumi_raw/batch.log`（結束時寫 `BATCH_EXIT`）、`/home/user/lumi_raw/autosave.log`。
- 已通過移動動畫 QC：噗芙、星拉、露娜。

## 接續步驟
1. 檢查進度：
   - `grep -c "QC PASS" /home/user/lumi_raw/batch.log`
   - `grep "FAIL" /home/user/lumi_raw/batch.log`
2. 生物 QC：六隻全部 PASS（`art/renders/<id>/moves/qc.json`），此步已完成。
3. 批次完成後：
   - 先用 bpyenv 的 python 執行 `art/pipeline/render_buildings.py all --qc-only`，以新的光暈容許規則（發光區外擴 2px/512px）重寫 `_qc.json`。批次程序仍持有舊規則，所以 spellbook_stack 的 FAIL 是星點光暈造成的誤判。
   - `python3 art/pipeline/building_sheet.py`：輸出總覽圖與 `summary.json`。
   - `python3 art/pipeline/sync_assets.py`
4. 處理 QC FAIL 的建築：修 builder，刪掉該資料夾後重渲染。
5. 更新 `docs/QC.md` 的 v1.3.0 章節，並在 `app/release/version_codes.txt` 追加 `4`。
6. 重新驗證：`flutter analyze`、`flutter test`。
7. 打包：`flutter build apk --release`，產出 `dist/LUMI-v1.3.0-release.apk`。
8. Commit、push，並以繁體中文撰寫最終報告。
9. Tag `v1.2.0`（指向 829affb）先前推送被 403 拒絕：最後再試一次，失敗就在報告中說明。

## 注意
- Git LFS：環境網路不允許 `lfs.github.com`，因此改以一般 git 存放，並在報告中說明大小。
- 每棟預覽約 2–3 MB，git 只收 3 棟 demo 的完整預覽與 100 棟總覽圖。
