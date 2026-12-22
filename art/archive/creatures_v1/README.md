# 封存：最早的六隻生物（creatures_v1）

噗芙 Puff、星拉 Stella、露娜 Luna、蘑希 Mushie、芙芙 Fluff、米絲蒂 Misty。因為參考圖可能有侵權疑慮，專案擁有者決定停用，由十隻新朋友取代。**不要刪除**，需要時可以完整還原。

| 內容 | 位置 |
|---|---|
| 渲染、表情、動作、轉面 | `renders/<id>/` |
| 設定表、全家福 | `sheets/` |
| 建模程式 | `art/pipeline/lumi/creatures/legacy6/<id>.py` |
| v1.2.0 的 App 素材 | git 提交 `829affb` 的 `app/assets/creatures/` |
| v2 的 App 素材（v1.3.0 開發中） | 換角色之前留在 `app/assets/creatures/`，換角色時搬到這裡的 `app_assets/` |

原始網路參考圖從來沒有放進倉庫。

還原：把 `app_assets/<id>` 複製回 `app/assets/creatures/`，並還原換角色那一次提交。資料庫裡的角色 id 對照不會被刪除，使用者資料不受影響。
