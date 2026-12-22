# LUMI 的聲音

**音檔本身不進倉庫**（`app/.gitignore` 的 `/assets/audio/`）。倉庫只有清單、製作腳本和授權紀錄。沒有音檔時 App 會保持安靜，不會報錯。

| 檔案 | 用途 |
|---|---|
| `audio_manifest.json` | 62 個聲音的清單；`ready` 代表已經有成品 |
| `build_audio.py`、`recipes.py`、`spec.py`、`prompts.py` | 音效後製 |
| `voices.py`、`friends10_voices.html` | 十位朋友的配音與試聽頁 |
| `bgm_credits.json` | 自己匯入的背景音樂：來源與授權（匯入時自動產生） |

## 放進自己的背景音樂

清晨、黃昏、星空三首還沒有音樂，缺的時段會先用白天那首。準備好免費的純音樂（例如 Pixabay、Suno）後，在自己的電腦執行：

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

- 換時段時，兩首音樂用等功率交疊 2.4 秒，中間不會變小聲，也不會中斷。
- 鏡頭靠近噴泉、花園／溫室或雲海時，對應的環境音會變大，遠離或把畫面拉遠就變小。
- 同一個音效 80–350 毫秒內不重複觸發，同時最多 5 個，連點不會爆音。
