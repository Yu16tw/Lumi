# LUMI · 雲上的魔法學院

療癒系奇幻 Android App。這個 repo 包含：
- 六隻毛茸茸角色的完整美術套組
- 浮空島魔法學院的世界美術
- 產生所有素材的 3D 管線（Blender 5 + Python）
- 一個 Flutter Android 展示 App

![全家福](art/sheets/lineup.png)

![主視覺](art/renders/world/keyart_creatures.png)

## 角色

| | 角色 | 一句話 |
|---|---|---|
| ![](art/renders/puff/avatar.png) | **Puff 噗芙** | 學院的迎賓毛球，粉紅長毛、張嘴大笑 |
| ![](art/renders/stella/avatar.png) | **Stella 星拉** | 鐘塔上的數星星助教，藍色捲毛、粉彩翅膀 |
| ![](art/renders/luna/avatar.png) | **Luna 露娜** | 害羞的月光絨球，紫色天鵝絨、超紅腮紅 |
| ![](art/renders/mushie/avatar.png) | **Mushie 蘑希** | 花園的蘑菇守護者，白色長毛、大尾巴 |
| ![](art/renders/fluff/avatar.png) | **Fluff 芙芙** | 把雲縫成兜帽的小裁縫，熊耳兜帽、毛球流蘇 |
| ![](art/renders/misty/avatar.png) | **Misty 米絲蒂** | 收集晨露的霧之精靈，紫藍漸層、捧著發光水滴 |

每隻角色都有以下素材：
- 四視圖：正面、3/4、側面、背面
- 8 種表情
- 4 種姿勢：待機、開心、睡覺、互動
- 3 段循環動畫：待機、開心跳、睡覺
- 頭像、圖鑑卡、角色設定表

設定表放在 `art/sheets/`。

## 文件

- [美術聖經 ART_BIBLE](docs/ART_BIBLE.md)：世界觀、風格、毛髮與臉部規則、配色、燈光、禁止事項
- [角色設定 CREATURES](docs/CREATURES.md)：六隻角色的造型、配色 HEX、個性
- [素材規格 ASSET_SPEC](docs/ASSET_SPEC.md)：檔名、尺寸、格式、一致性規則、Flutter 用法
- [品質檢查 QC](docs/QC.md)：逐隻角色的 QC 結果

## App（`app/`）

Flutter 3.50，純 Dart，不依賴第三方套件。

- **首頁**：
  - 浮空島背景上站著六隻會呼吸的角色。
  - 點一下角色，牠會開心跳起來，並冒出愛心和星星。
  - 長按角色可以看介紹。
- **毛球圖鑑**：六張圖鑑卡。
- **角色頁**：
  - 轉一圈：可以左右滑動轉身。
  - 表情：8 種表情。
  - 姿勢：4 種姿勢。
  - 動畫：待機、開心跳、睡覺（睡覺時會飄出 Z）。
  - 另外有故事、個性、喜好和配色。

建置指令：
```bash
cd app
flutter pub get
flutter build apk --release      # 輸出 build/app/outputs/flutter-apk/app-release.apk
```

## 美術管線（`art/pipeline/`）

所有角色和世界都是用程式產生的 3D 模型：
- 形體：metaball 黏土
- 毛髮：hair curves，分成底毛、成簇毛和飛毛三層
- 臉部：投影上去的眼睛、嘴巴、腮紅
- 渲染：Cycles

素材重新產生的方式見 [ASSET_SPEC.md](docs/ASSET_SPEC.md#重新產生素材)。
