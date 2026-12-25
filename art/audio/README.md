# LUMI 的聲音

**所有聲音都由這個資料夾的腳本合成**（正弦泛音與濾波雜訊，不含任何外部取樣），**保留所有權利（All Rights Reserved，僅供 LUMI 使用）**。**音檔本身不進倉庫**，打包前重新產生：

```bash
pip install 'numpy<2' scipy        # 另需 ffmpeg
python3 art/audio/make_audio.py    # 合成全部並檢查響度、接縫、峰值（約 1.5 分鐘）
python3 art/pipeline/sync_assets.py --audio   # 只在打包機上，pubspec 的改動不要 commit
```

| 腳本 | 內容 |
|---|---|
| `compose_bgm.py` | 《雲上的音樂盒》：清晨、白天、黃昏、星空 4 首，各分 main／bed（清晨、白天另有 pulse）共 10 檔；讀 `docs/music_box_score.md`，-18 LUFS，接點自動檢查 |
| `compose_screens.py` | 各畫面專屬曲 6 首（手札、委託所、工坊、手冊圖鑑、小遊戲、設定年鑑），樂譜在 `docs/music_box_score.md` 第 9 節；`--preview 資料夾` 產出試聽 MP3 |
| `preview_music_box.py` | 產出 6 個試聽 MP3（`--out 資料夾`，只供試聽、不進 git） |
| `compose_motifs.py` | 10 位夥伴的小動機（2–4 秒） |
| `compose_ambience.py` | 風、噴泉、風鈴、夜草原、雲海、細雨、晨霧 7 段（-24 LUFS） |
| `compose_sfx.py` | 37 個互動音效，另有 5 個通知聲（寫到 `res/raw`） |
| `compose_ui_buttons.py` | 6 種按鈕點擊音（木質啵、叮嚕、咚、翻頁風鈴、叮鈴、啪嗒），自帶檢查；`--preview 資料夾` 產出試聽 MP3 |
| `voices.py` | 10 位夥伴各 4 句（摸摸、開心、抱起、睡覺），共 40 句 |
| `audio_manifest.json` | 121 個聲音的清單、來源與授權 |

PR #3 的打包 workflow 合併前，要把「合成音樂」那一步換成上面三行。

`build_audio.py`、`recipes.py`、`spec.py`、`prompts.py` 是舊版授權素材的後製工具，現在的清單不再用到。

## 改用自己的背景音樂

在自己的電腦執行（之後不要再跑 `compose_bgm.py`，它會蓋掉；授權不明的音檔不要放進公開倉庫）：

```bash
python art/pipeline/import_bgm.py dawn=morning.mp3 dusk=sunset.mp3 night=stars.mp3
```

需要 Python 3、`pip install numpy` 和 ffmpeg。它會自動裁掉頭尾靜音、找最像開頭的位置做首尾交疊、調到 -18 LUFS、轉成 44.1 kHz `.ogg`，再讀回來檢查長度、響度、爆音與接縫。

| 想做的事 | 加上 |
|---|---|
| 只取其中一段 | `--start 12 --length 95` |
| 記下來源與授權 | `--source "Pixabay, 曲名 by 作者" --license "Pixabay Content License"` |
| 檢查已放進去的音樂 | `python art/pipeline/import_bgm.py --check` |

放好後執行 `python3 art/pipeline/sync_assets.py`，再重新打包 App。使用前請確認曲子的授權允許放進 App。

## App 裡怎麼播放（`app/lib/core/audio_service.dart`）

- 換畫面時換成那個畫面的曲子，等功率淡化 1.6 秒；同一首不重播（`app/lib/widgets/screen_music.dart`）。
- 換時段時，兩首音樂用等功率交疊 2.4 秒，中間不會變小聲，也不會中斷。
- 鏡頭靠近噴泉、花園／溫室或雲海時，對應的環境音會變大，遠離或把畫面拉遠就變小。
- 同一個音效 80–350 毫秒內不重複觸發，同時最多 5 個，連點不會爆音。
