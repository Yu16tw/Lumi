# Phase 2 工具使用方式

指令都在倉庫根目錄執行。藍圖：`docs/plan_hd_visual_polish_v2.md`（分支 `claude/project-thread-w6daok`）。

## 檢查工具本身（不開 Blender）
```bash
python3 art/pipeline/test_phase2.py      # 需 Pillow、numpy、scipy，約 1 分鐘
```

## 雲邊（E1，已套用）
```bash
python3 art/pipeline/fix_cloud_rim.py --check    # 只量
python3 art/pipeline/fix_cloud_rim.py            # 修 cloud_a / cloud_b；修過的不重寫
```
`render_scenery.py` 的 `finish()` 還是舊順序，S3 重算雲之後要再跑一次這支。

## 夢幻畫風品檢（D0-5）
依據：`docs/plan_art_unification_dreamy.md` 第 0 節。建築與角色是兩套門檻，取代舊的 v2 寫實門檻。
```bash
python3 art/pipeline/qc_look.py                                   # 100 棟建築
python3 art/pipeline/qc_look.py cream_cloud_house --dir 新資料夾 --old 舊資料夾
python3 art/pipeline/qc_look.py --characters                      # 十隻正面偏側圖
python3 art/pipeline/qc_look.py --image 新圖.png --character lumia --eyes table
```
全部在範圍內回傳 0，否則 1。角色現有舊圖一定回傳 1，它們是比較尺。
`--eyes table` 只能用在正面偏側、同一畫布的圖；其他角度用 `--eyes "x,y,rx,ry;..."` 或 `none`。
基準數字見 `docs/qc_look_baseline.md`。

## 建築重算（S2 之後）
1. M1～M3 材質改好後，在 `art/pipeline/lumi/buildings.py` 加 `LOOK_VERSION = 2`。沒加會拒絕正式算圖。
2. 試作：`python3 art/pipeline/render_buildings.py cream_cloud_house --look`（半尺寸一格，不動 app）。
3. 正式：
```bash
python3 art/pipeline/render_buildings.py cream_cloud_house,shell_house --look-version 2 --dry-run
python3 art/pipeline/render_buildings.py cream_cloud_house,shell_house --look-version 2
```
- 暫存在 `<raw>/<id>/v2/`；整棟 QC 過才換掉 `app/assets`，沒過會留下 `art/renders/buildings/<id>/qc_failed.json`。
- 中斷後重跑會接著算；材質程式或目錄設定一改，暫存整個重來。
- 靜止區塊沿用第 0 格（`--no-reuse` 可關）。
- `qc_look` 預設只印數字；確定門檻後加 `--strict-look` 讓它也擋。
- 有建築沒換成時，結束碼是 1。

## 角色正式版（S5）
```bash
art/pipeline/friends_run.sh formal --dry-run --size 1152 doris fiona lumia
art/pipeline/friends_run.sh formal --size 1152 --batch large doris fiona lumia   # 角色頁大圖 16 張
art/pipeline/friends_run.sh formal --size 1152 --batch walk  doris fiona lumia   # 走路與互動 80 張
art/pipeline/friends_run.sh formal --size 1152 --batch loops doris fiona lumia   # 待機、開心、睡覺 48 張
```
- 每批算完就匯出、提交、推送到目前分支（`--branch` 只是再確認一次；`--no-push` 只提交）。
- `--spp 128` 換取樣數。原始圖在 `formal_s<取樣>_r<尺寸>/`。
- 三批要用相同的 `--spp`、`--size`，設定圖（sheet）才湊得齊。
- 大圖之後要重匯出時記得帶 `--large 1152`，不帶會縮回 768。
- 提交訊息尾註可用 `LUMI_COMMIT_TRAILER` 帶入。
- 開跑前先做完 M5（閉眼修正）。
