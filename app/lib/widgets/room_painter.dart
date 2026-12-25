/// The little room, drawn with code until it has a picture of its own. All
/// positions are in [kRoomSize]; the screen scales the whole room to fit.
library;

import 'package:flutter/material.dart';

import '../island/day_phase.dart';
import 'study.dart';

const kRoomSize = Size(360, 446);

/// The bottom middle of what stands on each of the ten places, in the order of
/// `kRoomSpots`.
const kRoomSpotAt = <Offset>[
  Offset(52, 364), Offset(180, 376), Offset(308, 364), // floor, back row
  Offset(72, 430), Offset(180, 434), Offset(288, 430), // floor, front row
  Offset(52, 106), Offset(308, 106), // shelves
  Offset(314, 230), // desk
  Offset(214, 162), // window sill
];

/// Where the friend's feet are.
const kRoomFriendAt = Offset(180, 312);

const _walls = <String, Color>{
  'lumia': Color(0xFFF8E9D2),
  'puffy': Color(0xFFD8E7F5),
  'fiona': Color(0xFFF4CDBB),
  'noah': Color(0xFFCFDAEF),
  'milulu': Color(0xFFD9C9F2),
  'yulian': Color(0xFFE6D8F0),
  'nimo': Color(0xFFD9EBDD),
  'vera': Color(0xFFE2DCEB),
  'doris': Color(0xFFF4D7E5),
  'chichiro': Color(0xFFE4EBCF),
};

Color roomWall(String friend) => _walls[friend] ?? const Color(0xFFFFF4E8);

/// Top and bottom of the sky in the window.
List<Color> windowSky(DayPhase phase) => switch (phase) {
      DayPhase.dawn => const [Color(0xFFD9C9F2), Color(0xFFF4CDBB)],
      DayPhase.day => const [Color(0xFFB9D6F2), Color(0xFFEAF4FB)],
      DayPhase.dusk => const [Color(0xFFC3A6E6), Color(0xFFF8C79A)],
      DayPhase.night => const [Color(0xFF3F4675), Color(0xFF6E6A9C)],
    };

class RoomPainter extends CustomPainter {
  final String friend;
  final DayPhase phase;
  const RoomPainter(this.friend, this.phase);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / kRoomSize.width);
    Paint fill(Color c) => Paint()..color = c;
    final wall = roomWall(friend);
    final cream = fill(const Color(0xFFFFF4E8)), wood = fill(const Color(0xFFB98D66)), dark = fill(const Color(0xFF8A6242));
    void box(Rect r, Paint p, [double radius = 6]) => canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)), p);

    // wall and floor
    canvas.drawRect(const Rect.fromLTWH(0, 0, 360, 270), fill(wall));
    canvas.drawRect(const Rect.fromLTWH(0, 270, 360, 176), fill(const Color(0xFFE6CFA8)));
    final seam = Paint()
      ..color = const Color(0x33806040)
      ..strokeWidth = 1.2;
    for (var y = 312.0; y < 446; y += 42) {
      canvas.drawLine(Offset(0, y), Offset(360, y), seam);
    }
    box(const Rect.fromLTWH(0, 264, 360, 10), wood, 0);

    // the window shows the island's hour
    const glass = Rect.fromLTWH(112, 40, 136, 112);
    box(glass.inflate(7), wood, 16);
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(glass, const Radius.circular(11)));
    canvas.drawRect(glass, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: windowSky(phase)).createShader(glass));
    if (phase == DayPhase.night) {
      for (final (x, y) in const [(128.0, 58.0), (150.0, 84.0), (176.0, 52.0), (234.0, 92.0), (206.0, 70.0)]) {
        canvas.drawCircle(Offset(x, y), 1.8, cream);
      }
      canvas.drawCircle(const Offset(228, 62), 10, fill(const Color(0xFFF8E4A8)));
    } else {
      final sun = phase == DayPhase.day ? const Offset(226, 64) : const Offset(140, 118);
      canvas.drawCircle(sun, 12, fill(const Color(0xFFF8E4A8)));
    }
    final cloud = fill(Colors.white.withValues(alpha: phase == DayPhase.night ? 0.25 : 0.85));
    for (final (x, y, r) in const [(132.0, 154.0, 24.0), (168.0, 160.0, 30.0), (214.0, 156.0, 26.0), (244.0, 162.0, 22.0)]) {
      canvas.drawCircle(Offset(x, y), r, cloud);
    }
    canvas.restore();
    canvas.drawRect(const Rect.fromLTWH(179, 40, 4, 112), wood);
    box(const Rect.fromLTWH(98, 158, 164, 10), dark, 4); // sill

    // two shelves
    for (final x in const [16.0, 272.0]) {
      box(Rect.fromLTWH(x, 104, 72, 8), wood, 3);
      box(Rect.fromLTWH(x + 8, 112, 6, 12), dark, 2);
      box(Rect.fromLTWH(x + 58, 112, 6, 12), dark, 2);
    }

    // desk
    box(const Rect.fromLTWH(282, 228, 68, 9), wood, 3);
    box(const Rect.fromLTWH(288, 237, 7, 48), dark, 2);
    box(const Rect.fromLTWH(337, 237, 7, 48), dark, 2);

    // bed
    box(const Rect.fromLTWH(10, 196, 16, 92), wood, 7);
    box(const Rect.fromLTWH(18, 246, 100, 36), wood, 8);
    box(const Rect.fromLTWH(22, 232, 94, 28), cream, 10);
    box(const Rect.fromLTWH(56, 232, 62, 34), fill(Color.lerp(wall, Wood.walnut, 0.22)!), 10);
    box(const Rect.fromLTWH(27, 224, 30, 18), cream, 9);

    // rug
    canvas.drawOval(Rect.fromCenter(center: kRoomFriendAt, width: 176, height: 54), fill(Color.lerp(wall, Wood.walnut, 0.14)!));
    canvas.drawOval(Rect.fromCenter(center: kRoomFriendAt, width: 144, height: 40), fill(const Color(0xFFFFF4E8)));
  }

  @override
  bool shouldRepaint(RoomPainter old) => old.friend != friend || old.phase != phase;
}
