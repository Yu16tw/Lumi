// What a friend does while it minds a building (小店長): its little act, the prop
// painted beside it and what it says. The pictures are the usual idle ones.

import 'dart:math' as math;

import 'package:flutter/painting.dart';

class KeeperAct {
  /// What it is doing, as a handbook would say it.
  final String label;
  final List<String> lines;
  final void Function(Canvas canvas, double t) paint;
  const KeeperAct(this.label, this.lines, this.paint);
}

const _cream = Color(0xFFFFF4E8),
    _lilac = Color(0xFFD9C9F2),
    _pink = Color(0xFFF4D7E5),
    _sky = Color(0xFFD8E7F5),
    _butter = Color(0xFFF8E4A8),
    _mint = Color(0xFFD9EBDD),
    _peach = Color(0xFFF4CDBB),
    _wood = Color(0xFFB98D66),
    _ink = Color(0xFF6B4A36);

Paint _fill(Color c) => Paint()..color = c;
Paint _line(Color c, [double w = 1.4]) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

void _box(Canvas c, Rect r, Color color, [double round = 2]) {
  final rr = RRect.fromRectAndRadius(r, Radius.circular(round));
  c
    ..drawRRect(rr, _fill(color))
    ..drawRRect(rr, _line(_wood, 1));
}

/// A slow swing from -1 to 1; stands at 0 when [t] is 0.
double _sway(double t, [double speed = 1.6]) => math.sin(t * speed);

// Every prop is painted around (0, 0), which lies on the ground beside the
// friend, about 22 units wide and high.

void _letters(Canvas c, double t) {
  for (var i = 0; i < 3; i++) {
    final r = Rect.fromLTWH(-10 + (i == 2 ? _sway(t) * 1.5 : 0), -7.0 - 5 * i, 19, 6);
    _box(c, r, const [_cream, _pink, _sky][i], 1);
    c.drawLine(r.topLeft, r.center, _line(_wood, 0.8));
    c.drawLine(r.topRight, r.center, _line(_wood, 0.8));
  }
}

void _wateringCan(Canvas c, double t) {
  _box(c, const Rect.fromLTWH(-7, -13, 13, 12), _mint, 3);
  c
    ..drawLine(const Offset(5, -5), const Offset(12, -13), _line(_wood, 2.4))
    ..drawArc(const Rect.fromLTWH(-11, -13, 9, 9), math.pi * 0.5, math.pi, false, _line(_wood, 2));
  // waters for a while, then stops to smell
  if (math.sin(t * 0.5) <= 0) return;
  for (var i = 0; i < 3; i++) {
    final k = (t * 1.4 + i / 3) % 1;
    c.drawCircle(Offset(12.5 + i, -12 + 11 * k), 1.2, _fill(const Color(0xFF9CC4E4)));
  }
}

void _polishCloth(Canvas c, double t) {
  _box(c, const Rect.fromLTWH(-6, -18, 11, 14), _butter, 5);
  c.drawLine(const Offset(-0.5, -4), const Offset(-0.5, 0), _line(_wood, 2));
  final at = Offset(_sway(t, 2.2) * 5, -11);
  _box(c, Rect.fromCenter(center: at, width: 8, height: 6), _peach);
  c.drawCircle(const Offset(8, -19), 1.4 + 0.5 * _sway(t), _fill(_cream));
}

void _openBook(Canvas c, double t) {
  for (final s in const [-1.0, 1.0]) {
    final page = Path()
      ..moveTo(0, -3)
      ..quadraticBezierTo(6 * s, -9, 12 * s, -6)
      ..lineTo(12 * s, -14)
      ..quadraticBezierTo(6 * s, -17, 0, -11)
      ..close();
    c
      ..drawPath(page, _fill(_cream))
      ..drawPath(page, _line(_wood, 1))
      ..drawLine(Offset(3 * s, -11), Offset(9 * s, -12), _line(_lilac, 1));
  }
}

void _handBell(Canvas c, double t) {
  c
    ..save()
    ..translate(0, -17)
    ..rotate(_sway(t, 3) * 0.3);
  final bell = Path()
    ..moveTo(-8, 10)
    ..quadraticBezierTo(-5, 8, -5, 3)
    ..arcToPoint(const Offset(5, 3), radius: const Radius.circular(5))
    ..quadraticBezierTo(5, 8, 8, 10)
    ..close();
  c
    ..drawPath(bell, _fill(_butter))
    ..drawPath(bell, _line(_wood, 1.2))
    ..drawCircle(const Offset(0, 12), 2.2, _fill(_wood))
    ..drawLine(const Offset(0, -2), const Offset(0, -6), _line(_wood, 2.4))
    ..restore();
}

void _chalkBoard(Canvas c, double t) {
  c
    ..drawLine(const Offset(-6, -4), const Offset(-9, 0), _line(_wood, 1.8))
    ..drawLine(const Offset(6, -4), const Offset(9, 0), _line(_wood, 1.8));
  _box(c, const Rect.fromLTWH(-11, -21, 22, 17), const Color(0xFF5E6B73));
  c.drawArc(Rect.fromCircle(center: const Offset(-1, -13), radius: 5), 0.7, 3.6 + 0.8 * _sway(t, 0.8), false, _line(_butter, 1.8));
  c.drawCircle(const Offset(6, -16), 1, _fill(_cream));
}

void _quietSign(Canvas c, double t) {
  c.drawLine(const Offset(0, 0), const Offset(0, -8), _line(_wood, 2.4));
  _box(c, const Rect.fromLTWH(-12, -20, 24, 12), _cream, 3);
  _hush.paint(c, Offset(-_hush.width / 2, -14 - _hush.height / 2));
}

/// Laid out once; the words never change.
final _hush = TextPainter(
  text: const TextSpan(text: '請小聲', style: TextStyle(color: _ink, fontSize: 6.5, fontWeight: FontWeight.w700)),
  textDirection: TextDirection.ltr,
)..layout();

void _candle(Canvas c, double t) {
  _box(c, const Rect.fromLTWH(-8, -4, 16, 4), _wood);
  _box(c, const Rect.fromLTWH(-3.5, -15, 7, 11), _cream);
  final h = 7 + 0.8 * _sway(t, 5);
  c
    ..drawCircle(const Offset(0, -19), 8, _fill(_butter.withValues(alpha: 0.35)))
    ..drawOval(Rect.fromLTWH(-2.5, -15 - h, 5, h), _fill(const Color(0xFFF6B96B)));
}

void _sewingBasket(Canvas c, double t) {
  c.drawArc(const Rect.fromLTWH(-8, -18, 16, 18), math.pi, math.pi, false, _line(_wood, 1.6));
  c
    ..drawCircle(const Offset(-4, -10), 4, _fill(_pink))
    ..drawCircle(const Offset(4, -10), 3.6, _fill(_lilac));
  _box(c, const Rect.fromLTWH(-10, -9, 20, 9), _peach, 3);
  final needle = Offset(10, -14 + 2 * _sway(t, 2.4));
  c.drawLine(needle, needle + const Offset(5, -6), _line(_ink, 1));
}

void _littleMap(Canvas c, double t) {
  _box(c, const Rect.fromLTWH(-12, -12, 22, 12), _cream);
  c
    ..drawPath(
        Path()
          ..moveTo(-9, -3)
          ..quadraticBezierTo(-4, -10, 1, -5)
          ..quadraticBezierTo(4, -3, 7, -8),
        _line(_mint, 1.6))
    ..drawLine(const Offset(5, -7), const Offset(5, -21), _line(_wood, 1.4));
  final tip = 13 + 1.5 * _sway(t, 2);
  c.drawPath(
      Path()
        ..moveTo(5, -21)
        ..lineTo(tip, -18)
        ..lineTo(5, -15)
        ..close(),
      _fill(const Color(0xFFE79A9A)));
}

const keeperActs = <String, KeeperAct>{
  'lumia': KeeperAct('把信一封封排整齊', ['這封放左邊，那封放右邊', '信角對齊了，看著好舒服', '今天的信聞起來像紙和陽光'], _letters),
  'puffy': KeeperAct('澆水，澆到一半停下來聞', ['嗯……這片葉子香香的', '澆一點點就好', '喔，聞著聞著忘記澆了'], _wateringCan),
  'fiona': KeeperAct('把燈擦亮，退一步看', ['呀，亮起來了！', '這邊再擦一下下', '退一步看，真好看'], _polishCloth),
  'noah': KeeperAct('翻書翻到打瞌睡', ['……這頁剛剛看過了嗎', '書頁的聲音很好睡', '我沒睡，在想事情'], _openBook),
  'milulu': KeeperAct('搖鈴招呼大家', ['叮鈴！來玩呀！', '咩嗚！歡迎歡迎！', '鈴鐺也在笑'], _handBell),
  'yulian': KeeperAct('在小黑板畫月亮', ['今天的月亮彎一點', '噓，快畫好了', '旁邊點一顆小星'], _chalkBoard),
  'nimo': KeeperAct('趴在櫃檯睡，牌子寫「請小聲」', ['請小聲……呼……', '我在顧店……閉著眼睛顧……', '櫃檯軟軟的……'], _quietSign),
  'vera': KeeperAct('點蠟燭，等人來聽故事', ['蠟燭點好了，故事慢慢說', '想聽的時候就坐下吧', '從前從前，有一間小店'], _candle),
  'doris': KeeperAct('縫好布簾的一角', ['那、那個，快縫好了', '這個角要對齊……', '線的顏色剛剛好'], _sewingBasket),
  'chichiro': KeeperAct('在地圖上插一面小旗', ['嘿，這裡插一面旗！', '地圖又多一個好地方', '顧完這邊，再記一筆'], _littleMap),
};

/// The prop of [creature] at [at], in world units. [t] 0 keeps it still.
void paintKeeperProp(Canvas canvas, String creature, Offset at, double t) {
  final act = keeperActs[creature];
  if (act == null) return;
  canvas
    ..save()
    ..translate(at.dx, at.dy);
  act.paint(canvas, t);
  canvas.restore();
}
