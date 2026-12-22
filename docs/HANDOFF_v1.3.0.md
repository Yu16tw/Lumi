# 目前接續點（2026-12-22 13:30 UTC）

- **歷史改寫過**：舊六隻已從兩個分支的所有提交移除（使用者 13:20 指示）。本文件其他段落提到的 `art/archive/creatures_v1`、`legacy6` 都不存在了。新舊提交編號對照在 `/home/user/lumi_raw/private_backup/`，完整備份也在那裡，**不要推送**。
- 倉庫是公開的；GitHub Pages 已啟用，網址 https://yu16tw.github.io/Lumi/ ，部署用 `.github/workflows/deploy-web-pwa.yml`。
- 十位新朋友的立繪版（`export_stills.py`）已在 `feat/v1.4-management`。整套圖完成後跑 `sync_assets.py`，`animatedFriends` 會自動補上。
- 主分支的 App 沒有角色圖，要等 `feat/v1.4-management` 合併才能編譯。

- 程式功能都在 `feat/v1.4-management`（1.4.0+5，資料庫 v7）。換成十位新朋友的程式已在本機副本接好（`wtt`，提交 `trial: ten friends on v1.4`），等圖片到齊就合併。
- 算圖（都在背景，可續跑）：
  1. `/home/user/lumi_raw/redo_two.sh`：旋轉木馬重算，完成後自動更新總覽圖、`summary.json`、`pubspec.yaml`。紀錄 `redo.log`。
  2. 預覽佇列 `scratchpad/queue.txt`：桃莉絲、妮夢、菲歐娜（加提燈）、帕菲的對照圖。跑完執行 `art/pipeline/fit_table.py` 更新 QC 表。
  3. `/home/user/lumi_raw/friends_run.sh pass1 <id…>`：可玩版整套圖（空島 384 px／32 取樣，其餘 512 px／48 取樣），輸出到 `lumi_raw/pass1/`，逐隻匯出並提交。
  4. 全部 pass1 完成、十張對照圖確認後：建立 `/home/user/lumi_raw/friends.go`，執行 `friends_run.sh formal <id…>`（256 取樣，約 37 小時），逐隻替換。
- pass1 十隻都完成後：合併 → `export_ultra.py --data` → 移除舊六隻素材 → 放入音檔（`dist/audio`、`lumi_raw/voices`）→ `sync_assets.py` → 全部測試 → 簽章 APK `dist/LUMI-v1.4.0-release.apk` → 重建網頁版。
- 每張角色圖的 CPU 成本：約 35 秒固定（建毛髮）＋每取樣 1.3 秒。每個程序吃 4.8 GB 記憶體，最多同時兩個。

---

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

## 音效包（62 檔）
- 程式：`art/audio/spec.py`（62 檔規格＋生成提示詞）、`art/audio/build_audio.py`（裁切、循環、響度、.ogg、QC、manifest）。用 bpyenv 的 python 執行：`build_audio.py /home/user/lumi_raw/audio/src dist/audio`。
- 音檔放 `dist/audio/`，**不進 git**：repo 是公開的，VidAssets 授權禁止單獨散布音檔。
- Creative Claw 生成檔放 `/home/user/lumi_raw/audio/src/cc/<檔名>.mp3`，重跑程式即自動處理。
- 進度 59/62，全部 QC 通過。`bgm_dawn`、`bgm_dusk`、`bgm_night` 由使用者自行用免費授權音樂補齊，**不要扣點生成**。
- Creative Claw 用掉 75 點，剩 25 點保留給使用者試聽後指定重抽。**使用者明確禁止付費或加值。**
- `art/audio/prompts.py` 是實際送出的提示詞；`art/audio/recipes.py` 是混音配方。模型無法照順序彈多個音，所以只生成單音，再由配方排旋律；重抽時提示詞也只要求一個動作或單音（上限 450 字元，2.5 秒內 1 點）。
- 試聽頁：`python3 /home/user/lumi_raw/audio/page.py` → `dist/LUMI-audio-preview.html`。
- VidAssets 免費版 5 次下載已用完（2027-01-01 重置）；缺 `sfx_build_select`、`sfx_note_save_pin`，`amb_garden_windchime` 缺風鈴層。
- App 的製作名單需標示：Music/SFX by VidAssets — https://vidassets.io

## 建築方向修正
`cafe_cart`、`moon_lamp`、`star_lantern`、`string_light_arch` 的零件原本背對鏡頭（`-SIDE`），已修正並重算。鏡頭方向是 `+SIDE`。

## 十隻新朋友（friends10）— 進行中（2026-12-22 起，取代舊六隻）

**使用者的要求**：做到跟自己的十張圖一模一樣、最高品質、不用管額度；每隻有專屬配件（不共用）、不同待機動作、不同配音。第一版被退回（「很多地方不像」），現在改用「對齊原圖」的做法。

- 名字（id）：露米婭 `lumia`、帕菲 `puffy`、菲歐娜 `fiona`、諾亞 `noah`、米露露 `milulu`、尤莉安 `yulian`、妮夢 `nimo`、薇拉 `vera`、桃莉絲 `doris`、奇奇洛 `chichiro`。`puffy`（新）與 `puff`（舊）是不同角色，不要用前綴比對檔名。
- 玩法與駐點專長：`docs/GAME_DESIGN.md`；v1.4.0 的程式在獨立分支 `feat/v1.4-management`。
- **v1.4.0 進度（`feat/v1.4-management`）**：後端與畫面都已完成並可操作（空島 HUD、建築抽屜、工坊、訂單板、漂浮信箱、朋友故事、音效提示），說明與畫面總覽在該分支的 `docs/V1_4_ECONOMY.md`。
  - 朋友頭像先用 `app/assets/friends_preview/`（低解析預覽），正式 `assets/creatures/<id>/avatar.webp` 進來後自動改用，之後可刪掉預覽資料夾與 `pubspec.yaml` 那一行。
  - 合併順序：先在 `claude/kind-cerf-uk2dg9` 完成十隻換角色（`art/pending/`），再把它 merge 進 `feat/v1.4-management`。
  - v1.4 的畫面測試在 `app/test/management_screens.dart`（由 `ui_smoke_test.dart` 執行）與 `app/test/island_life_test.dart`。

### 對齊原圖的做法（`art/pipeline/fit_ref.py` + `lumi/refit.py`）

1. 參考圖在 `art/references/creatures_v2/<id>_reference.*`。去背遮罩 `fit/<id>_matte.png`（BiRefNet）；小圖另有本機放大 4 倍的 `fit/<id>_x4.webp`（Real-ESRGAN）。
2. `fit/<id>.json` 是手動部分：`pairs` 對位點 [模型 x, y, 原圖 x, y]、`eyes` 眼眶橢圓、`hide` 不能染到毛色的配件、`cut` 要去掉的鄰近角色、`relief` 配件輪廓。
3. `fit_ref.py solve <id>` 算出形狀變形場與補好的毛色圖，存成 `fit/<id>.npz`。建模時 `Refit.apply()` 在待機姿勢套用，所有姿勢、表情、視角都繼承同一套毛色與比例。
4. 兩種模式（`refit.MODE`）：`hero` 用於原圖角度（待機、表情、姿勢、圖卡、頭像、四分之三視圖），配件是從原圖浮起的立體浮雕；`round` 用於走路、正面、側面、背面，用建模的配件，並抹平原圖的單側陽光。
5. 指令：`view` 產生未對齊的模型圖與格線、`auto` 校色並預覽、`turn` 四面檢查、`final` 輸出 `art/renders/_compare_<id>.png`、`blend` 存 `art/models/<id>.blend`。
6. **改了模型的比例或 `SHOT` 之後，`pairs` 的模型座標會失效**，要重跑 `view` 再更新。

### 自動接續（2026-12-22 11:03 UTC 起）

`/home/user/lumi_raw/keep.sh`（不在 git 內，紀錄在 `keep.log`，建立 `keep.stop` 可停止）會自己：
1. 建築批次被時間限制停止時重新接上，直到 `BATCH_EXIT 0`。
2. 100/100 之後補算「巨書拱門」（符文原本被書頁擋住，夜間沒亮），再產生建築總覽圖並提交。
3. 重啟角色預覽佇列，並提交 `art/renders/_compare_<id>.png`。

正式角色渲染仍要人確認十張對照圖後，手動 `touch /home/user/lumi_raw/friends.go` 才開始。`render_ultra.py` 已改成每個姿勢只建一次模型。

| 項目 | 狀態 |
|---|---|
| 正式 256 取樣渲染 | 等 100 棟建築完成、且十張對照圖都確認後，建立 `/home/user/lumi_raw/friends.go` 才會自動開始 |
| 配音 40 檔 | 合成完成，等使用者試聽（`art/audio/friends10_voices.html`） |
| App 換角色 | 程式已寫好並測過，等正式圖（`art/pending/`） |

- 全毛量一隻約需 4–5.5 GB 記憶體，**一次只能跑一隻**。
- 渲染環境鎖在 `art/pipeline/requirements-lock.txt`。**不要升級 numpy 到 2.x**，Blender 模組會壞，建築批次也用同一個環境。
- App 圖示目前還是舊的噗芙，合併時由 `export_ultra.py --data` 換成菲歐娜。
- v1.3.0 正式 APK 等新角色換上後再打包。

## 角色 look v2（極致升級）— 已暫停（使用者指示，2026-12-22）

- **暫停**：不要繼續製作、渲染、匯出，也不要放進 App；不要再把新的角色內容推上公開倉庫。等使用者決定後才可恢復。
- v1.3.0 正式 APK 也先不要產出，因為裡面含六隻角色；先問使用者角色怎麼處理。
- 最新進度存在 git 外的壓縮檔（已傳給使用者）。建築渲染不受影響，照常進行。
- 2026-12-22 更新：倉庫已由使用者改成私人。使用者會**自己 prompt 新的六張參考圖**，收到圖之前不做角色；新圖到了先做一隻示範，點頭後才做其他五隻。舊六張參考圖不再使用。
- 共用工具（`ultra.py`、`render_ultra.py`）保留最新版，供新角色沿用。
- 以下為暫停前的紀錄。

- 使用者決定：造型**以最早給的六張參考圖為準、做到一模一樣**；規格中參考圖沒有的東西（露娜月亮飾品／星尾、蘑希蘑菇帽、星拉香草金）不加。參考圖只留在 git 外，絕不提交。
- 關卡：示範角色 = 露娜，比對圖 `art/renders/_compare_before_after.png`。**使用者點頭後**才做其他五隻與正式渲染；正式渲染要等 100 棟建築完成並推送後。
- 程式：`art/pipeline/lumi/ultra.py`（雙層眼球、絨布皮膚、尖毛束、飛絮、邊緣光、毛尖延遲）、`lumi/creatures/luna.py`（v2）、`render_ultra.py`（可續跑，512px／256 取樣，原始檔在 git 外 `$LUMI_RAW/creatures/<id>/`，鏡頭鎖在 `frame_v2.json`，首次正式渲染時產生）、`look.py`（快速試看）、`compare_look.py`（比對圖）。
- App 內目前仍是舊版角色資產；露娜舊資產請勿用新的 `luna.py` 搭配舊 `render_sets.py` 重出。
- 露娜與參考圖尚存的差異：五官再往上約 3%、額前毛束要更像星芒、下巴垂直長絨更明顯、身形再窄一點。
- 待辦：其餘五隻依參考圖重建、`export_ultra.py`（去黑邊、WebP、avatar 256、card 768、設定表 ≥2560×1440）、App 讀 `emit_XX`、`.blend` 輸出、QC.md。
