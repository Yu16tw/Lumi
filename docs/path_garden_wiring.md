# 花草小路：擺放演算法接線說明（D1-2 前置）

`app/lib/island/path_garden_layout.dart` 只算「擺什麼、擺哪裡、多大」，不畫圖，目前沒有任何畫面用到它。
等 D0 試作通過、有了零件圖，再照下面接上。

## 介面

```dart
pathGardenCell(ground, x, y, far: far)   // 一格的 List<PathPart>，已排好繪製順序
pathGardenLines(ground, x, y)            // 中線（除錯或擺門口踏石時用）
```

`PathPart`：`kind`、`variant`（第幾張圖）、`u`/`v`（格座標，直接給 `gridToWorld`）、`scale`、`heading`（格座標裡的走向，弧度）、`sink`（0 到 0.5，埋進草裡的程度）。

## 要算的零件圖

| kind | 張數 | 名目半徑（格） |
|---|---|---|
| big / medium / small | 6 / 10 / 8 | 0.125 / 0.085 / 0.05 |
| hub（岔路口大圓石） | 2 | 0.17 |
| plank（木板） | 6 | 0.11 |
| moss / flower / tuft | 8 / 6 / 4 | 0.09 / 0.045 / 0.045 |
| topping（雪、葉、瓣） | 6 | 0.045 |
| post（水上木樁） | 4 | 0.05 |

- 石頭圖分四族（`PathStoneLook`）：圓石、雲枕磚、木板、糖果石。
- 格上半徑 r 的圓，在畫面上寬約 `r * 90` 世界像素（`2r * kTileW / √2`），高是寬的一半。
- `drawAtlas` 不能鏡射，變化靠多張圖。木板要依 `heading`（取 π 的餘數）挑不同角度的圖，不要在畫面上旋轉等角圖。

## 接到 `ground_paint.dart`

1. `_path(...)` 現在有兩個呼叫處：`_record` 的低地迴圈、`highCell`。
2. 低地：收集整區所有路格的零件，按 `kind.layer`、再按 `depth` 排序，一次 `drawAtlas`。跨格一起排序，前後遮擋才對。
3. 臺地：`highCell` 裡座標已經 `translate(0, -kRise)`，照原座標畫即可。
4. `far` 直接傳現有的 `far` 旗標。遠景只回大石、木板、岔路大石，位置和近景相同。
5. `sink`：往下移一點並淡出下緣，或改用半埋版的圖。
6. 打光沿用 `toned(l, _matOf(p))`；`glows` 的兩種路再用發光圖集疊一次（`BlendMode.plus`）。
7. 新圖放進資料夾後跑 `python3 art/pipeline/sync_assets.py`，並跑 `performance_test`。

## 行為與限制

- 連接規則和現在的 `pathMask` 相同：只接同一種道路，不同種類相鄰時各自收尾。
- 每格上限 30 件。直線格實際約 14（玻璃橋、棧道）到 25 件（鵝卵石），改 `kPathGardenStyles` 那張表即可調整。
- 整座島若鋪滿路，零件會到十幾萬件，接線後要用大面積道路實測效能。
- 「穿過花園缺口接到門口踏石」還沒做，需要等建築花園（D2）的缺口位置。
- 改 `kPathGardenSeed` 會讓每座島的石頭重新排列。
