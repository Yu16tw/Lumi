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

## 進行中（容器內背景執行，不耗額度）
- `/home/user/lumi_raw/run_all.sh`：
  - 先跑星拉、露娜、蘑希、芙芙、米絲蒂的空島移動動畫（`render_moves.py`）。
  - 再跑 `render_buildings.py all`，可續跑，已完成的會略過，預估約 14 小時。
- 日誌：`/home/user/lumi_raw/moves_rest.log`、`/home/user/lumi_raw/batch.log`（結束時寫 `BATCH_EXIT`）。
- `/home/user/lumi_raw/autosave.sh`：每 40 分鐘把「已完整」的建築與生物資料夾 commit 並推送。容器若被回收，重新執行 `render_buildings.py all` 即可從已推送的進度續跑。

## 接續步驟
1. 檢查進度：
   - `grep -c "QC PASS" /home/user/lumi_raw/batch.log`
   - `grep "FAIL" /home/user/lumi_raw/batch.log`
2. 生物 QC：`python3 art/pipeline/qc_moves.py stella luna mushie fluff misty`
3. 批次完成後：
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
