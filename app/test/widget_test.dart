import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/data.dart';

void main() {
  test('ten friends: a full picture set, or a portrait until it is ready', () {
    expect(creatures.length, 10);
    for (final c in creatures) {
      expect(c.expressions.length, 8);
      expect(c.frames(clips.first).length, c.moving ? clips.first.frames : 1);
      expect(c.groundFromTop, inInclusiveRange(0.5, 1.0));
    }
  });
}
