# LUMI · 雲上的魔法學院

療癒系奇幻 Android App。這個 repo 包含：
- 六隻毛茸茸角色的完整美術套組
- 浮空島魔法學院的世界美術
- 產生所有素材的 3D 管線（Blender 5 + Python）
- 一個 Flutter Android 展示 App

![全家福](art/archive/creatures_v1/sheets/lineup.png)

![主視覺](art/renders/world/keyart_creatures.png)

## 角色

| | 角色 | 一句話 |
|---|---|---|
| ![](art/archive/creatures_v1/renders/puff/avatar.png) | **Puff 噗芙** | 學院的迎賓毛球，粉紅長毛、張嘴大笑 |
| ![](art/archive/creatures_v1/renders/stella/avatar.png) | **Stella 星拉** | 鐘塔上的數星星助教，藍色捲毛、粉彩翅膀 |
| ![](art/archive/creatures_v1/renders/luna/avatar.png) | **Luna 露娜** | 害羞的月光絨球，紫色天鵝絨、超紅腮紅 |
| ![](art/archive/creatures_v1/renders/mushie/avatar.png) | **Mushie 蘑希** | 花園的蘑菇守護者，白色長毛、大尾巴 |
| ![](art/archive/creatures_v1/renders/fluff/avatar.png) | **Fluff 芙芙** | 把雲縫成兜帽的小裁縫，熊耳兜帽、毛球流蘇 |
| ![](art/archive/creatures_v1/renders/misty/avatar.png) | **Misty 米絲蒂** | 收集晨露的霧之精靈，紫藍漸層、捧著發光水滴 |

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
- [資料與更新 DATA_AND_UPDATES](docs/DATA_AND_UPDATES.md)：資料保存、Migration、通知、備份、簽章與驗收

## App（`app/`）

Flutter 3.50。資料使用 SQLite（sqflite）和 SharedPreferences 保存，通知使用 flutter_local_notifications 搭配 timezone。

- **首頁（空島）**
  - 六隻毛球住在浮空島上，點一下會開心跳起來，長按可以看介紹。
  - 提示泡泡會顯示今天還有幾封星光信。
- **星光委託所 Starry Notice**：通用生活提醒，例如藥物、喝水、飲食、運動、睡眠、保養、學習、工作、重要事項，也可以建立自訂分類。
  - **今日**：依時間排序的漂浮信紙，可以快速完成、稍後提醒或略過。陪伴角色會溫柔地回應，從不責備。
  - **全部委託**：依分類篩選，可以編輯、暫停或刪除。
  - **紀錄**：今日完成與未完成、最近 7 天與每月的完成率圖表，以及可依名稱、藥名、分類搜尋的歷史紀錄。
  - **寫一封新委託**：只要填名稱和時間就能建立。進階設定包括：
    - 單次、每天、每週、指定星期、每月某日、自訂間隔
    - 一天多個時間、開始日與結束日（或永久重複）
    - 通知方式與音效、延後的分鐘數
    - 陪伴角色、小圖示、描述與備註
    - 藥物資訊（藥名、劑量、單位、服用方式、剩餘數量）
- **系統通知**
  - App 在背景或已關閉時都會通知，有「完成」和「稍後提醒」按鈕。
  - 重新開機或更新 App 後，排程會自動恢復。
- **設定與收藏**
  - 星光、毛球友好度、成就。成就只會增加，沒有連續簽到壓力。
  - 暱稱與預設值、通知與精確鬧鐘權限、匯出與匯入備份。
- **毛球圖鑑／角色頁**：轉身、8 種表情、4 種姿勢、3 段動畫，以及故事和配色。

資料保存、資料庫 Migration、通知排程、備份與更新規範請見 [DATA_AND_UPDATES.md](docs/DATA_AND_UPDATES.md)。

建置指令（release 需要正式簽章金鑰，請見同一份文件第 5 節）：
```bash
cd app
flutter test
flutter build apk --release      # 輸出 build/app/outputs/flutter-apk/app-release.apk
```

## 美術管線（`art/pipeline/`）

所有角色和世界都是用程式產生的 3D 模型：
- 形體：metaball 黏土
- 毛髮：hair curves，分成底毛、成簇毛和飛毛三層
- 臉部：投影上去的眼睛、嘴巴、腮紅
- 渲染：Cycles

素材重新產生的方式見 [ASSET_SPEC.md](docs/ASSET_SPEC.md#重新產生素材)。
