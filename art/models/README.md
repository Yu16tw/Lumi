# 角色模型原始檔（.blend）

每隻新朋友完成正式渲染後，由 `art/pipeline/save_blends.py` 自動存檔：待機姿勢、分好名稱的部件、攝影機與攝影棚燈光。
毛髮保留 30%，檔案才不會過大；完整毛量用 `hair_scale=1.0` 重新產生（`art/pipeline/lumi/creatures/friends10/<id>.py`）。

**`.blend` 不進一般的 git commit**（`art/models/.gitignore`）。檔案是二進位，每改一次就整份再存一次，幾次之後倉庫會變得很大；GitHub 超過 50 MB 會警告，超過 100 MB 直接拒絕。

| 想做的事 | 建議 |
|---|---|
| 只是留底 | 把這個資料夾複製到自己的雲端硬碟 |
| 要跟程式一起版本控管 | 用 Git LFS：`git lfs install`、`git lfs track "art/models/*.blend"`，移除 `art/models/.gitignore`，再提交 `.gitattributes` 和 `.blend`。GitHub 免費 LFS 空間有限，十隻全放之前先看下表的總大小 |
| 檔案不見了 | 不用擔心：`python art/pipeline/save_blends.py <id> --force` 會從程式與原圖資料重新產生 |

| 檔案 | 大小 | 產生時間 | SHA-256（前 16 碼） |
|---|---|---|---|
| `lumia.blend` | 正式渲染完成後產生 | — | — |
| `puffy.blend` | 正式渲染完成後產生 | — | — |
| `fiona.blend` | 正式渲染完成後產生 | — | — |
| `noah.blend` | 正式渲染完成後產生 | — | — |
| `milulu.blend` | 正式渲染完成後產生 | — | — |
| `yulian.blend` | 正式渲染完成後產生 | — | — |
| `nimo.blend` | 正式渲染完成後產生 | — | — |
| `vera.blend` | 正式渲染完成後產生 | — | — |
| `doris.blend` | 正式渲染完成後產生 | — | — |
| `chichiro.blend` | 正式渲染完成後產生 | — | — |

目前總大小：0.0 MB
