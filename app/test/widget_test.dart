import 'package:flutter_test/flutter_test.dart';
import 'package:lumi/data.dart';

void main() {
  test('six creatures with full asset sets', () {
    expect(creatures.length, 6);
    for (final c in creatures) {
      expect(c.expressions.length, 8);
      expect(c.frames(clips.first).length, clips.first.frames);
      expect(c.groundFromTop, inInclusiveRange(0.5, 1.0));
    }
  });
}
