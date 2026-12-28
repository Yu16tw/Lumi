// prints the coast for a look at the shape: dart run tool/coast.dart
import 'package:lumi/core/land.dart';

void main() {
  final w = Stopwatch()..start();
  final c = coastLine;
  // ignore: avoid_print
  print('# ${c.length} points in ${w.elapsedMilliseconds} ms');
  for (final p in c) {
    // ignore: avoid_print
    print('${p.$1.toStringAsFixed(2)} ${p.$2.toStringAsFixed(2)}');
  }
}
