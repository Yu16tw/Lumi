/// The thank-you postcards. A row of `letters` with kind `thanks` stores the
/// position in this list, so the order is frozen: only append.
///
/// 0-29: wishes, three per friend (friend i has 3i, 3i+1, 3i+2), each tied to
/// the [WishKind] its wish must use. 30-39: the ten shopkeepers' own place.
library;

/// How a wish is granted: a treat, being shown the way, sitting together,
/// playing a game, taking a picture.
enum WishKind { treat, walk, sit, play, photo }

class ThanksCard {
  final String from, title, text;

  /// Null for the shopkeeper cards.
  final WishKind? wish;
  const ThanksCard(this.from, this.title, this.text, [this.wish]);
}

/// Position of the first shopkeeper card.
const kShopThanksStart = 30;

ThanksCard? thanksAt(int? i) => i == null || i < 0 || i >= thanksCards.length ? null : thanksCards[i];

const thanksCards = <ThanksCard>[
  // lumia
  ThanksCard('lumia', '那一口甜', '嗯，很好吃。我把包裝紙摺平了，夾在收信本裡，翻到那頁還聞得到。', WishKind.treat),
  ThanksCard('lumia', '安靜的一會兒', '你坐在旁邊，什麼都不用說。我把那段安靜捧回來了，還溫溫的。', WishKind.sit),
  ThanksCard('lumia', '照片收好了', '照片放在信匣最上層。我看起來有一點緊張，不過沒關係，很喜歡。', WishKind.photo),
  // puffy
  ThanksCard('puffy', '吃完了喔', '嗯……最後一口我想了很久才吃。喔，忘了說，很好吃。像剛曬過的被子。', WishKind.treat),
  ThanksCard('puffy', '那條路', '嗯……路邊那叢葉子聞起來像薄荷糖。下次我帶小水壺去，給它喝一點。', WishKind.walk),
  ThanksCard('puffy', '一起坐著', '喔，坐著坐著就打了一個小呵欠。你沒有笑我。嗯，也可能笑了一下。', WishKind.sit),
  // fiona
  ThanksCard('fiona', '玩得好開心', '呀，剛剛那一下太漂亮了！我回來又點了一盞燈，亮亮的，算是幫你喝采。', WishKind.play),
  ThanksCard('fiona', '亮亮的合照', '耶，照片裡兩個人都在笑！我把它靠在燈旁邊，晚上看起來特別暖。', WishKind.photo),
  ThanksCard('fiona', '走去看看', '喔，原來那邊的光是斜斜的！我記下來了，下次換我帶你去看。嘿嘿。', WishKind.walk),
  // noah
  ThanksCard('noah', '……收下了', '唔。味道還行。……盒子我留著了，裝書籤剛好。不是因為是你給的。大概。', WishKind.treat),
  ThanksCard('noah', '沒睡著', '呵啊……我只是閉著眼睛。你坐在旁邊的時候，那一頁讀得特別順。', WishKind.sit),
  ThanksCard('noah', '那一局', '……還不錯。我在書角畫了一顆小星星，記那一局。別去翻。', WishKind.play),
  // milulu
  ThanksCard('milulu', '好好吃！', '咩嗚！甜甜的！嘴巴旁邊還黏黏的！謝謝！', WishKind.treat),
  ThanksCard('milulu', '再玩再玩！', '咩嗚咩嗚！跳跳跳！鈴鐺都笑出聲音了！', WishKind.play),
  ThanksCard('milulu', '走走走！', '看到了！看到了！回來的路上撿到一片圓圓的葉子，給你！', WishKind.walk),
  // yulian
  ThanksCard('yulian', '聽見了嗎', '噓。你坐下的那一下，風也停了一會兒。我想它也喜歡。', WishKind.sit),
  ThanksCard('yulian', '一張夜色', '照片背面，我畫了一彎很小的月亮。翻過來才看得到。', WishKind.photo),
  ThanksCard('yulian', '那邊的星', '你帶我看的地方，晚上應該很適合等星星。先替你留一個位置。', WishKind.walk),
  // nimo
  ThanksCard('nimo', '甜甜的夢', '呼……剛剛夢到一大盤點心……醒來發現是真的吃過了……真好……', WishKind.treat),
  ThanksCard('nimo', '靠一下下', '枕頭分你一半……剛剛那樣坐著……很適合做夢……呼……', WishKind.sit),
  ThanksCard('nimo', '玩累了', '玩完就睡得好香……夢裡又贏了一次……這次閉著眼睛贏的……', WishKind.play),
  // vera
  ThanksCard('vera', '下回分曉', '從前有個人陪說書人玩了一局。說書人把這段寫進故事裡，至於結局嘛，下回再說。', WishKind.play),
  ThanksCard('vera', '插圖到了', '故事集正缺一張插圖，這張剛好。右下角那抹光，我打算叫它第一章。', WishKind.photo),
  ThanksCard('vera', '翻到新的一頁', '從前從前，有一條看似普通的小路。走過才知道，轉角藏著半個故事。', WishKind.walk),
  // doris
  ThanksCard('doris', '那、那個', '那、那個，很好吃。我把緞帶留下來了，想縫在針線包上……可以嗎。', WishKind.treat),
  ThanksCard('doris', '照片', '我、我看了好幾次。不是很多次。好吧，是很多次。歪掉的領結也很可愛。', WishKind.photo),
  ThanksCard('doris', '剛剛那段', '那個，你坐在旁邊，我一針都沒扎到手。所以，嗯，謝謝。', WishKind.sit),
  // chichiro
  ThanksCard('chichiro', '新地點！', '嘿，剛剛那裡我畫上地圖了！旁邊多標一顆星，代表跟你去過。', WishKind.walk),
  ThanksCard('chichiro', '補給成功', '嘿嘿，吃飽了，腳步輕多了！我分了一小塊放口袋，走到遠處再吃。', WishKind.treat),
  ThanksCard('chichiro', '好玩！', '那局好玩！我回來的路上還在比劃，差點走過頭。走不走，改天再來？', WishKind.play),
  // shopkeepers, in the same order of friends
  ThanksCard('lumia', '郵局的早上', '今天把信照郵戳的顏色排好了。最上面那封沒有署名，我猜是雲寄的。'),
  ThanksCard('puffy', '溫室裡面', '嗯……這裡的葉子會自己轉向窗邊。我學它們轉了一下，好暖喔。'),
  ThanksCard('fiona', '擦亮的那盞', '呀，擦完退一步看，整條路都精神起來了！有一盞偷偷比別人亮，嘿嘿。'),
  ThanksCard('noah', '瓶子旁邊', '……這裡有股薄荷味。很提神。我只睡了一下下。'),
  ThanksCard('milulu', '溜下來了！', '咩嗚！紅橙黃綠！咻！再一次！鈴鐺也要溜！'),
  ThanksCard('yulian', '月亮的形狀', '噓。鏡筒裡的月亮缺了一小角，我照著畫在黑板上。缺角的地方也很好看。'),
  ThanksCard('nimo', '請小聲', '這個繭……軟軟的……牌子我掛好了……上面寫請小聲……呼……'),
  ThanksCard('vera', '留一盞燭', '角落的椅子會吱一聲，像在催下一段。我點好蠟燭了，想聽的時候就來。'),
  ThanksCard('doris', '餐車的布簾', '那、那個，布簾的邊縫好了。風一吹會飄出甜味，我、我有點喜歡這裡。'),
  ThanksCard('chichiro', '水車邊', '嘿，水車轉一圈我數一次，數到一半被水花打斷。地圖濕了一角，剛好像個湖！'),
];
