/// 暖木書齋: the look of every page. Walnut and light wood frames, parchment
/// paper, small cut corners, a double fine line and a little brass at the
/// corners, like the plates of a well-bound book about old academy buildings.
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

  /// The corner cut of cards, of buttons and of small plates.
  static const card = 9.0, button = 6.0, chip = 5.0;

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

/// A frame with cut corners, a second fine line inside and brass corner ticks.
class StudyBorder extends OutlinedBorder {
  const StudyBorder({this.cut = Wood.card, super.side = const BorderSide(color: Wood.walnut, width: 1.2), this.inner = true});

  final double cut;

  /// The inner line and the ticks; small things do without.
  final bool inner;

  static Path _shape(Rect r, double cut) {
    final c = cut.clamp(0.0, r.shortestSide / 3);
    return Path()
      ..moveTo(r.left + c, r.top)
      ..lineTo(r.right - c, r.top)
      ..lineTo(r.right, r.top + c)
      ..lineTo(r.right, r.bottom - c)
      ..lineTo(r.right - c, r.bottom)
      ..lineTo(r.left + c, r.bottom)
      ..lineTo(r.left, r.bottom - c)
      ..lineTo(r.left, r.top + c)
      ..close();
  }

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => _shape(rect.deflate(side.width), cut);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _shape(rect, cut);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) return;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = side.width
      ..color = side.color;
    canvas.drawPath(_shape(rect.deflate(side.width / 2), cut), line);
    if (!inner || rect.shortestSide < 34) return;
    canvas.drawPath(
        _shape(rect.deflate(side.width + 2.5), cut - 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = Wood.brass.withValues(alpha: 0.75));
    final tick = Paint()..color = Wood.brass;
    for (final (at, dx, dy) in [(rect.topLeft, 1.0, 1.0), (rect.topRight, -1.0, 1.0), (rect.bottomLeft, 1.0, -1.0), (rect.bottomRight, -1.0, -1.0)]) {
      final o = at + Offset(dx * (side.width + 3), dy * (side.width + 3));
      canvas.drawPath(Path()..addPolygon([o, o + Offset(dx * 7, 0), o + Offset(0, dy * 7)], true), tick);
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

/// A sheet of parchment in its frame.
ShapeDecoration studyPaper({Color color = Wood.paper, Color edge = Wood.walnut, double cut = Wood.card, bool inner = true, double lift = 1}) => ShapeDecoration(
      color: color,
      shape: StudyBorder(cut: cut, inner: inner, side: BorderSide(color: edge, width: 1.2)),
      shadows: studyShadows(lift),
    );

/// A small plate inside a card or on a page: thin edge, hardly any shadow.
ShapeDecoration studyTile(Color color, {Color edge = Wood.line, double lift = 0.35}) =>
    studyPaper(color: color, edge: edge, cut: Wood.chip, inner: false, lift: lift);

/// Everything Material draws by itself: buttons, dialogs, sheets, fields, chips.
ThemeData studyTheme() {
  const button = BeveledRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(Wood.button)));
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
      OutlineInputBorder(borderRadius: BorderRadius.circular(Wood.button), borderSide: BorderSide(color: c, width: w));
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
        backgroundColor: Wood.paper, selectedColor: Wood.paperDeep, shape: button, side: BorderSide(color: Wood.line), checkmarkColor: Wood.walnut),
    dialogTheme: DialogThemeData(
        backgroundColor: Wood.paper,
        shape: StudyBorder(cut: 12),
        titleTextStyle: type.titleLarge!.copyWith(fontSize: 20, fontWeight: FontWeight.w900, color: Lumi.ink, height: 1.35),
        contentTextStyle: type.bodyMedium!.copyWith(fontSize: 14, color: Lumi.inkSoft, height: 1.55)),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Wood.paper, modalBackgroundColor: Wood.paper, shape: StudyBorder(cut: 14)),
    popupMenuTheme: const PopupMenuThemeData(color: Wood.paper, shape: StudyBorder(cut: 6, inner: false)),
    snackBarTheme: const SnackBarThemeData(backgroundColor: Wood.walnutDeep, contentTextStyle: TextStyle(color: Wood.paper), shape: button),
    inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: Wood.paper, border: field(Wood.line), enabledBorder: field(Wood.line), focusedBorder: field(Wood.walnut, 1.6)),
    listTileTheme: const ListTileThemeData(iconColor: Wood.walnut),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Wood.walnut),
    sliderTheme: const SliderThemeData(activeTrackColor: Wood.walnut, thumbColor: Wood.walnut, inactiveTrackColor: Wood.paperDeep),
  );
}
