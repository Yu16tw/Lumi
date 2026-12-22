# LUMI 素材規格（Asset Spec）

## 目錄結構

```
art/
  pipeline/                 產生所有素材的程式（Blender 5 Python 模組 + Pillow）
    lumi/                   角色、毛髮、臉部、材質、場景、世界模組
    render_sets.py          角色一致性套組（四視圖／姿勢／表情／動畫）
    render_world.py         浮島世界（主視覺／App 首頁背景）
    render_fx.py            互動特效（愛心、星星、Z）
    export_stills.py        十位新朋友的定版立繪、頭像、圖鑑卡（整套動作圖完成前使用）
    export_ultra.py         整套動作圖匯出成 App WebP
  renders/<角色>/           透明 PNG 原始輸出（交付素材）
    turnaround/             <角色>_{front,three_quarter,side,back}.png
    poses/                  <角色>_{idle,happy,sleep,interact}.png
    expressions/            <角色>_expr_{default,happy,surprised,shy,sad,sleepy,love,curious}.png
    anim/{idle,happy,sleep}/ 逐格 PNG + sheet_<clip>.png（橫向序列圖）+ <clip>.gif（預覽）
    avatar.png              256×256 圓形頭像
    codex_card.png          480×600 圖鑑卡（圓角、含背景）
    frame.json              攝影機框架（比例對齊用）
  renders/world/            keyart_creatures.png（主視覺）、home.png + home.json（App 首頁）
  renders/fx/               heart / sparkle / star / zzz.png
  sheets/                   <角色>_sheet.png 角色設定表、lineup.png 全家福
app/                        Flutter Android App
  assets/creatures/<角色>/   App 用 WebP
  assets/world/, assets/fx/
docs/                       本文件、美術聖經、角色設定、QC
```

## 規格表

| 素材 | 尺寸 | 格式 | 背景 | 說明 |
|---|---|---|---|---|
| 四視圖 正/側/背 | 768² | PNG RGBA | 透明＋接觸陰影 | 正交攝影機，與姿勢、動畫共用同一個框 |
| 四視圖 3/4（主圖） | 1024² | PNG RGBA | 透明＋接觸陰影 | 圖鑑卡、行銷用 |
| 姿勢 ×4 | 768² | PNG RGBA | 透明 | 待機、開心（跳起）、睡覺、互動 |
| 表情 ×8 | 512² | PNG RGBA | 透明，無陰影 | 頭部特寫，正面偏 8° |
| 動畫 ×3 | 320²／格 | PNG 逐格＋序列圖 | 透明 | 待機 12 格 @10fps、開心跳 12 格 @12fps、睡覺 10 格 @6fps，可無縫循環 |
| 頭像 | 256² | PNG | 圓形 | 由招牌表情裁切 |
| 圖鑑縮圖 | 480×600 | PNG | 品牌漸層 | 圓角 40 |
| 設定表 | 2400×1460 | PNG | 品牌漸層 | 四視圖＋表情＋姿勢＋動畫格＋配色 |
| 互動特效 | 256² | PNG RGBA | 透明 | 愛心、四角星光、五角星、Z |
| 世界 主視覺 | 1920×1080 | PNG | 天空 | 含六隻角色 |
| 世界 App 首頁 | 1080×2160 | PNG／WebP | 天空 | 不含角色，角色由 App 以動畫精靈放置（座標見 home.json） |

## 一致性規則

1. **同一隻角色 → 同一個框**。正交尺寸取四個姿勢包圍盒的聯集，存在 `frame.json`。所有圖的地平線都在同一高度：
   ```
   ground_from_top = (center_z + size/2) / size
   ```
   App 用這個值把角色的腳對準世界裡的站點。
2. **同一個攝影棚**：五盞燈、相同色彩轉換（Khronos PBR Neutral）、曝光 0。
3. **同一個方向**：3/4 視角是 yaw −35°；姿勢和動畫是 yaw −25°、俯角 6°。
4. **陰影**：只保留腳下柔和的接觸陰影，方便疊在任何背景上。

## Flutter 使用方式

- 所有圖片都是 2D 素材，Flutter 直接用 `Image.asset` 載入。
- 動畫是逐格 WebP。`SpriteAnimation` widget（`app/lib/widgets/sprite.dart`）會預先快取全部影格，並用 `gaplessPlayback` 播放。
- 序列圖 `sheet_<clip>.png` 也一併提供，給遊戲引擎（Flame、Unity 2D）使用。
- 首頁的角色站點：讀 `assets/world/home.json`，其中 `spawns.<id>` 有以下欄位：

  | 欄位 | 意義 |
  |---|---|
  | `x`、`y` | 正規化的螢幕座標，y 從上往下算 |
  | `unit_h` | 1 個世界單位佔圖片高度的比例 |

  角色顯示尺寸的算法：
  ```
  size = frameSize × unit_h × 圖片顯示高度 × creature_scale
  ```

## 重新產生素材

```bash
# 需要 Blender 5 的 Python 模組（pip install bpy）、numpy、scipy、pillow
cd art/pipeline
python render_sets.py puff            # 一隻角色的完整套組（turn,poses,expr,anim）
python render_sets.py puff --quick    # 低解析度預覽
python render_world.py home           # App 首頁背景
python render_world.py keyart
python render_fx.py
python export_stills.py               # 立繪、頭像與 app/lib/data.dart 的取景數值
```
