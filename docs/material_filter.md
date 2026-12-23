# 依產出素材篩選建築

分類由建築類別推得（`economy/rules.dart` 的 `categoryRole`），不存資料庫。星光是貨幣，不列為素材；產魔法碎片的 20 棟同時會產星光。其餘 50 棟（景觀與趣味）不產素材。

程式：`app/lib/core/material_index.dart`（分類與統計）、`app/lib/widgets/material_filter.dart`（篩選列）、測試 `app/test/material_filter_test.dart`。

## 統計（全部 100 棟，含開拓贈送建築）

| 素材 | 棟數 | 小型 | 中型 | 大型 | 其中開拓贈送 |
|---|---|---|---|---|---|
| 星露 | 10 | 6 | 3 | 1 | 1 |
| 雲絮 | 20 | 7 | 11 | 2 | 3 |
| 魔法碎片 | 20 | 6 | 10 | 4 | 5 |

建築商店不賣開拓贈送建築，所以商店裡的數字會較少。

## 清單

### 星露（10）

魔法玻璃溫室（`magic_greenhouse`）、鬱金香花圃（`tulip_bed`）、玫瑰花拱（`rose_arch`）、香草花槽（`herb_planter`）、向陽花田（`sunflower_patch`）、莓果灌木（`berry_bush`）、雲朵造型樹（`topiary_puff`）、粉櫻樹（`blossom_tree`）、小菜園（`vegetable_garden`）、吊籃花架（`hanging_planter`）

### 雲絮（20）

奶油雲屋（`cream_cloud_house`）、草莓雲朵小屋（`strawberry_cloud_cottage`）、薄荷泡芙屋（`mint_puff_house`）、月光閣樓（`moonbeam_loft`）、茶壺小屋（`teapot_house`）、貝殼雲居（`shell_house`）、雲朵帳篷（`cloud_tent`）、雙子雲別墅（`twin_cloud_villa`）、樹梢雲巢（`treehouse_nest`）、星光宿舍（`starlight_dorm`）、雲朵長椅（`cloud_bench`）、下午茶涼亭（`tea_gazebo`）、吊床雙樹（`hammock_tree`）、野餐墊（`picnic_blanket`）、雲朵鞦韆（`swing_seat`）、閱讀角落（`reading_nook`）、雲霧溫泉（`hot_spring`）、午睡繭（`nap_pod`）、甜點餐車（`cafe_cart`）、營火圈（`hearth_firepit`）

### 魔法碎片（20）

學院鐘樓（`bell_tower`）、圓頂圖書館（`library_rotunda`）、藥水實驗室（`potion_lab`）、雲端教室（`classroom_hall`）、魔法書塔（`spellbook_stack`）、星信郵局（`star_post_office`）、水晶講台（`crystal_lectern`）、卷軸書庫（`scroll_archive`）、音樂涼亭（`music_pavilion`）、學院拱門（`academy_gate`）、星象台（`star_observatory`）、望遠鏡平台（`telescope_deck`）、行星儀（`orrery`）、月晷（`moon_dial`）、彗星風向儀（`comet_vane`）、星座天球（`constellation_globe`）、星砂沙漏（`star_hourglass`）、極光塔（`aurora_tower`）、天象館（`planetarium_dome`）、流星捕手（`meteor_catcher`）

## 接線（`app/lib/screens/island.dart`，尚未套用）

1. import：

```dart
import '../core/material_index.dart';
import '../widgets/material_filter.dart';
```

2. `_IslandScreenState`，`String? _shopCategory;` 下面：

```dart
Res? _material;
```

3. `_shelfPanel` 裡 `SeriesFilter(...)` 下面：

```dart
const SizedBox(height: 6),
MaterialFilter(selected: _material, counts: MaterialIndex(list).counts, onPick: (m) => setState(() => _material = m)),
```

4. 同一函式的 `ShopShelf(...)`，換掉 `visible:`、`all:` 兩行並多加 `material:`：

```dart
visible: byMaterial(list, _material),
all: byMaterial(_shelf == _Shelf.owned ? all : cat.defs.where((d) => !d.isZoneReward), _material),
material: _material == null ? null : resNames[_material],
```

`Res`、`resNames` 該檔已可使用。以上四步曾暫時套用在 3ebeb0d 上，`flutter test` 519 項全過，之後還原。

行為：素材條件與主題、種類、搜尋、最愛、最近同時生效（取交集）；「最近」是先取最近擺放的 12 棟再篩選。鍵盤打開時篩選列跟其他按鈕一起收起，條件仍有效，空白時會顯示是因為素材。篩選列讓建造面板多一列高度，需在手機上看一下是否太擠。
