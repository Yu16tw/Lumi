/// 暖木繪本: the look of every page. Cream cards with round corners in a thin
/// light-wood line, like a picture book. The handbook and the cloud atlas keep
/// the old book's inner fine line and brass corners.
library;

import 'package:flutter/material.dart';

import '../data.dart';

class Wood {
  static const walnut = Color(0xFF6B4A36);
  static const walnutDeep = Color(0xFF4A3324);
  static const oak = Color(0xFFB98D66);
  static const paper = Color(0xFFFBF3E1);
  static const paperDeep = Color(0xFFF1E3C6);
  static const brass = Color(0xFFC3A363);
  static const sage = Color(0xFF8C9B6E);
  static const mist = Color(0xFF7D93A8);
  static const rose = Color(0xFFB0705F);
  static const line = Color(0xFFCBB083);

  /// Sizes of cards, of buttons and of small plates, as [StudyBorder.cut]
  /// counts them; the corner drawn is [round] larger.
  static const card = 9.0, button = 7.0, chip = 5.0;
  static const round = 7.0;

  /// The corner of every button, and of fields and tabs.
  static const buttonRadius = button + round;

  /// The room inside a card, between two cards and at the sides of a page.
  static const inset = 16.0, gap = 12.0, margin = 16.0;

  /// The paper of a main card; [paper] is for what lies on it or behind it.
  static const main = Lumi.cream;

  /// Words that warn, dark enough to read on parchment.
  static const danger = Color(0xFF9A4F3F);

  /// Something finished: its wash, its edge and its words.
  static const doneWash = Color(0xFFE8EEDB), doneEdge = Color(0xFFB4C395), doneInk = Color(0xFF55693A);

  /// A button that cannot be pressed yet.
  static const off = Color(0xFFE8DABF), offInk = Color(0xFF7E6A57);

  /// The name at the top of a page, and the line under it.
  static const pageTitle = TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Lumi.ink, height: 1.25, letterSpacing: 1);
  static const pageSub = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Lumi.inkSoft, height: 1.4);
}

/// Two soft layers: a close one where the plate touches the desk and a wide,
/// faint one around it.
List<BoxShadow> studyShadows([double lift = 1]) => [
      if (lift > 0) ...[
        BoxShadow(color: Wood.walnutDeep.withValues(alpha: 0.12), blurRadius: 3 * lift, offset: Offset(0, 1.5 * lift)),
        BoxShadow(color: Wood.walnutDeep.withValues(alpha: 0.11), blurRadius: 16 * lift, offset: Offset(0, 6 * lift)),
      ],
    ];

/// A frame with round corners. With [inner], the book's second fine line and a
/// little brass in each corner.
class StudyBorder extends OutlinedBorder {
  const StudyBorder({this.cut = Wood.card, super.side = const BorderSide(color: Wood.line, width: 1.2), this.inner = false});

  /// The corner radius is this plus [Wood.round], never more than half a side.
  final double cut;

  /// The inner line and the brass: only for the pages of a book.
  final bool inner;

  double radiusIn(Rect r) => (cut + Wood.round).clamp(0.0, r.shortestSide / 2);

  RRect _shape(Rect rect, [double inset = 0]) {
    final radius = radiusIn(rect) - inset;
    return RRect.fromRectAndRadius(rect.deflate(inset), Radius.circular(radius < 0 ? 0 : radius));
  }

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => Path()..addRRect(_shape(rect, side.width));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => Path()..addRRect(_shape(rect));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) return;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = side.width
      ..color = side.color;
    canvas.drawRRect(_shape(rect, side.width / 2), line);
    if (!inner || rect.shortestSide < 34) return;
    final within = _shape(rect, side.width + 2.5);
    final fine = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = Wood.brass.withValues(alpha: 0.75);
    canvas.drawRRect(within, fine);
    // the brass follows the curve of each corner of the inner line
    final brass = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..color = Wood.brass;
    final r = within.tlRadiusX;
    final box = within.outerRect;
    const quarter = 1.5707963267948966;
    for (final (at, from) in [
      (box.topLeft + Offset(r, r), 2 * quarter),
      (box.topRight + Offset(-r, r), 3 * quarter),
      (box.bottomRight + Offset(-r, -r), 0.0),
      (box.bottomLeft + Offset(r, -r), quarter),
    ]) {
      canvas.drawArc(Rect.fromCircle(center: at, radius: r), from, quarter, false, brass);
    }
  }

  @override
  StudyBorder copyWith({BorderSide? side, double? cut, bool? inner}) => StudyBorder(side: side ?? this.side, cut: cut ?? this.cut, inner: inner ?? this.inner);

  @override
  ShapeBorder scale(double t) => StudyBorder(cut: cut * t, side: side.scale(t), inner: inner);

  @override
  bool operator ==(Object other) => other is StudyBorder && other.cut == cut && other.side == side && other.inner == inner;
  @override
  int get hashCode => Object.hash(cut, side, inner);
}

/// A cream card in its frame.
ShapeDecoration studyPaper({Color color = Wood.main, Color edge = Wood.line, double cut = Wood.card, bool inner = false, double lift = 1}) => ShapeDecoration(
      color: color,
      shape: StudyBorder(cut: cut, inner: inner, side: BorderSide(color: edge, width: 1.2)),
      shadows: studyShadows(lift),
    );

/// A small plate inside a card or on a page: thin edge, hardly any shadow.
ShapeDecoration studyTile(Color color, {Color edge = Wood.line, double lift = 0.35}) =>
    studyPaper(color: color, edge: edge, cut: Wood.chip, lift: lift);

/// Everything Material draws by itself: buttons, dialogs, sheets, fields, chips.
ThemeData studyTheme() {
  const button = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(Wood.buttonRadius)));
  const plate = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(Wood.chip + Wood.round)));
  const thin = BorderSide(color: Wood.walnut, width: 1);
  // from the theme's own lettering, so buttons and dialogs keep its typeface
  final type = ThemeData.light().textTheme;
  final label = type.labelLarge!.copyWith(fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: 0.4);
  WidgetStateProperty<BorderSide> edge() =>
      WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? const BorderSide(color: Wood.line) : thin);
  final scheme = ColorScheme.fromSeed(seedColor: Wood.walnut, surface: Wood.paper).copyWith(
    primary: Wood.walnut,
    onPrimary: Wood.paper,
    primaryContainer: Wood.paperDeep,
    onPrimaryContainer: Lumi.ink,
    secondary: Wood.sage,
    secondaryContainer: Wood.paperDeep,
    onSecondaryContainer: Lumi.ink,
    onSurface: Lumi.ink,
    onSurfaceVariant: Lumi.inkSoft,
    outline: Wood.oak,
    outlineVariant: Wood.line,
    surfaceTint: Colors.transparent,
    surfaceContainerLowest: Wood.paper,
    surfaceContainerLow: Wood.paper,
    surfaceContainer: Wood.paper,
    surfaceContainerHigh: Wood.paper,
    surfaceContainerHighest: Wood.paperDeep,
  );
  OutlineInputBorder field(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(Wood.buttonRadius), borderSide: BorderSide(color: c, width: w));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Lumi.cream,
    textTheme: ThemeData.light().textTheme.apply(bodyColor: Lumi.ink, displayColor: Lumi.ink),
    dividerTheme: const DividerThemeData(color: Wood.line, thickness: 1),
    // one voice for every button: the same lettering, a plate that casts a
    // little shade and settles when pressed
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(shape: button, textStyle: label, disabledBackgroundColor: Wood.off, disabledForegroundColor: Wood.offInk).copyWith(
            elevation: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) || s.contains(WidgetState.pressed) ? 0.0 : 1.5),
            shadowColor: const WidgetStatePropertyAll(Wood.walnutDeep))),
    elevatedButtonTheme: ElevatedButtonThemeData(style: ElevatedButton.styleFrom(shape: button, side: thin, textStyle: label)),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(shape: button, textStyle: label, foregroundColor: Wood.walnutDeep, disabledForegroundColor: Wood.offInk)
            .copyWith(side: edge())),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: button, textStyle: label, foregroundColor: Wood.walnut)),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(shape: button)),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(backgroundColor: Wood.walnut, foregroundColor: Wood.paper, shape: button),
    chipTheme: const ChipThemeData(
        backgroundColor: Wood.paper, selectedColor: Wood.paperDeep, shape: plate, side: BorderSide(color: Wood.line), checkmarkColor: Wood.walnut),
    dialogTheme: DialogThemeData(
        backgroundColor: Wood.main,
        shape: StudyBorder(cut: 12),
        titleTextStyle: type.titleLarge!.copyWith(fontSize: 20, fontWeight: FontWeight.w900, color: Lumi.ink, height: 1.35),
        contentTextStyle: type.bodyMedium!.copyWith(fontSize: 14, color: Lumi.inkSoft, height: 1.55)),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Wood.main, modalBackgroundColor: Wood.main, shape: StudyBorder(cut: 14)),
    popupMenuTheme: const PopupMenuThemeData(color: Wood.main, shape: StudyBorder(cut: 6)),
    snackBarTheme: const SnackBarThemeData(backgroundColor: Wood.walnutDeep, contentTextStyle: TextStyle(color: Wood.paper), shape: button),
    inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: Wood.paper, border: field(Wood.line), enabledBorder: field(Wood.line), focusedBorder: field(Wood.walnut, 1.6)),
    listTileTheme: const ListTileThemeData(iconColor: Wood.walnut),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Wood.walnut),
    sliderTheme: const SliderThemeData(activeTrackColor: Wood.walnut, thumbColor: Wood.walnut, inactiveTrackColor: Wood.paperDeep),
  );
}
