/// The words of the privacy policy and the credits, shown in the app. The
/// policy is the same as docs/PRIVACY_POLICY_DRAFT.md: change both together
/// (legal_test compares the headings).
library;

typedef LegalSection = ({String title, String body});

const kPolicyVersion = '1.5.0';

const kPrivacyPolicy = <LegalSection>[
  (
    title: '一句話說明',
    body: '你寫在 LUMI 裡的東西只存在你自己的裝置（Android 還包括你自己開啟的 Google 備份）。'
        'LUMI 沒有帳號，也沒有收集資料的伺服器，我們看不到、也收不到你的資料。',
  ),
  (
    title: '存了哪些資料',
    body: '・提醒的名稱、時間、分類、備註：準時提醒你\n'
        '・藥物名稱、劑量、服用方式、剩餘數量、完成紀錄：個人紀錄與提醒\n'
        '・星光手札：你的筆記\n'
        '・空島、收藏、好感度、訂單、信件、藍圖、小遊戲紀錄：遊戲進度\n'
        '・島名、隨機的島嶼編號、收藏的朋友島、貼紙與來訪紀念：分享空島用\n'
        '・暱稱、音量、畫質、舒適設定：記住你的偏好\n\n'
        'Android 版存在手機裡；網頁版存在這個瀏覽器裡。藥物與健康相關的內容屬於敏感資料，這些欄位都可以不填，也可以隨時修改或刪除。',
  ),
  (
    title: '我們不做的事',
    body: '・不需要註冊，也不要求電話、信箱或位置\n'
        '・沒有廣告，沒有第三方追蹤或分析工具\n'
        '・Android 正式版沒有要求網路權限\n'
        '・不會販售或分享你的資料',
  ),
  (
    title: '什麼時候資料會離開裝置',
    body: '以下都要你自己開啟或按下才會發生（雲端備份依你手機的設定）。\n\n'
        '・Android 雲端備份與換機轉移：資料庫、設定和自動備份檔會存到你自己的 Google 帳號，由 Google 處理。可在系統設定關閉。\n'
        '・匯出備份可以選擇用密碼保護；沒有設定密碼的檔案和「備份碼」都沒有加密，包含藥物資訊與手札，請自己保管好。\n'
        '・明信片：圖片有空島畫面、LUMI 標誌與網址、日期，觀光拍照時還有對方的島名。不含提醒或手札。\n'
        '・分享碼與觀光連結：只有空島的區域、地形、步道、建築、夥伴站的位置、時段與天氣、隨機的島嶼編號和島名。'
        '不含暱稱、提醒、用藥、手札、紀錄、星光或資源。連結裡 # 後面的分享碼不會送到網站伺服器。\n'
        '・愛心回饋碼：只有島嶼編號、一個隨機編號、貼紙和夥伴。',
  ),
  (
    title: '網頁版另外要知道的事',
    body: '・網頁由 GitHub Pages 提供，GitHub 可能依它的政策記錄連線資訊（例如 IP 位址）。\n'
        '・中文字型會向 Google Fonts（fonts.gstatic.com）下載。\n'
        '・這兩項都不會帶上你寫在 LUMI 裡的內容。清除網站資料會一併清掉你的資料。',
  ),
  (
    title: '用到的手機權限',
    body: '・通知：到時間提醒你\n'
        '・精確鬧鐘：讓提醒準時；不允許也能用，可能晚幾分鐘\n'
        '・開機後啟動：重新開機後恢復提醒\n'
        '・震動：提醒與觸覺回饋\n\n'
        '不需要相機、麥克風、位置、通訊錄或儲存空間權限。「相機模式」拍的是 App 裡的畫面。',
  ),
  (
    title: '通知與桌面小工具',
    body: '・提醒通知會顯示你取的提醒名稱。不想被看到時，可以取比較隱晦的名稱，或在系統設定隱藏鎖定畫面的通知內容。\n'
        '・桌面小工具預設只顯示件數。打開「顯示提醒標題」後，看得到手機桌面的人也看得到下一件提醒的標題（可能包含藥名）。',
  ),
  (
    title: '保存與刪除',
    body: '・資料會保存到你刪除為止。\n'
        '・在 App 裡可以刪除提醒、手札與紀錄；已刪除提醒的歷史紀錄會保留，讓統計維持正確。\n'
        '・全部刪除：在系統設定清除資料或解除安裝（網頁版清除網站資料）。雲端備份與匯出的檔案請另外刪除。',
  ),
  (
    title: '兒童',
    body: 'LUMI 不針對 13 歲以下兒童設計，也不會蒐集任何人的資料。',
  ),
  (
    title: '醫療聲明',
    body: 'LUMI 僅作個人紀錄提醒，不構成醫療建議，也不是醫療器材。用藥請依照醫師或藥師的指示。',
  ),
  (
    title: '變更',
    body: '政策有變更時，會更新版本與生效日期；影響較大的變更會在 App 內說明。',
  ),
];

/// Who made the sounds. All of them are synthesised by this project's scripts;
/// if a licensed file ever ships again, its credit line has to come back here.
const kCredits = <LegalSection>[
  (
    title: '原創音訊',
    body: '配樂、角色動機、環境音、音效、通知聲與十位夥伴的叫聲，全部由本專案的程式合成，沒有取樣或外部素材。\n'
        '保留所有權利（All Rights Reserved，僅供 LUMI 使用）。',
  ),
  (
    title: '開源軟體',
    body: 'LUMI 用 Flutter、Flame 和其他開源套件製作，完整授權條款在下面。',
  ),
];
