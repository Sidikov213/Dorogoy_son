import 'package:material_ui/material_ui.dart';

/// Палитра «Дорогого сна»: ночь, бумага чека, уголёк штрафа, латунь.
abstract final class C {
  static const night = Color(0xFF0D0C10);
  static const nightRaised = Color(0xFF17161C);
  static const nightHigh = Color(0xFF201E26);
  static const nightLine = Color(0xFF2C2A33);
  static const moon = Color(0xFFF3EDE2);
  static const mist = Color(0xFF8D8895);
  static const mistDeep = Color(0xFF5A5662);

  static const paper = Color(0xFFEFE6D6);
  static const paperDeep = Color(0xFFE2D6C1);
  static const ink = Color(0xFF191613);
  static const inkSoft = Color(0xFF6F665B);

  static const ember = Color(0xFFFF5A2C);
  static const emberDeep = Color(0xFFD8431B);
  static const brass = Color(0xFFE9C88C);
  static const brassDeep = Color(0xFFC9A36A);
}

/// Шрифты: Cormorant — время и заголовки, Manrope — интерфейс, JetBrains Mono — деньги и чеки.
abstract final class T {
  static TextStyle display(double size, {Color color = C.moon, bool italic = true}) => TextStyle(
    fontFamily: 'Cormorant',
    fontSize: size,
    fontWeight: FontWeight.w600,
    fontStyle: italic ? FontStyle.italic : FontStyle.normal,
    height: 0.92,
    letterSpacing: -size * 0.025,
    color: color,
  );

  static TextStyle serif(
    double size, {
    Color color = C.moon,
    bool italic = false,
    FontWeight weight = FontWeight.w500,
  }) => TextStyle(
    fontFamily: 'Cormorant',
    fontSize: size,
    fontWeight: weight,
    fontStyle: italic ? FontStyle.italic : FontStyle.normal,
    height: 1.05,
    letterSpacing: -size * 0.01,
    color: color,
  );

  static TextStyle ui(double size, {Color color = C.moon, FontWeight weight = FontWeight.w500, double height = 1.4}) =>
      TextStyle(fontFamily: 'Manrope', fontSize: size, fontWeight: weight, height: height, color: color);

  static TextStyle kicker({Color color = C.mist}) => TextStyle(
    fontFamily: 'Manrope',
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 2.2,
    height: 1.2,
    color: color,
  );

  static TextStyle mono(double size, {Color color = C.ink, FontWeight weight = FontWeight.w400}) => TextStyle(
    fontFamily: 'JetBrainsMono',
    fontSize: size,
    fontWeight: weight,
    height: 1.35,
    color: color,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: C.paper,
    onPrimary: C.ink,
    secondary: C.ember,
    onSecondary: C.ink,
    surface: C.nightRaised,
    onSurface: C.moon,
    error: C.ember,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: C.night,
    canvasColor: C.night,
    fontFamily: 'Manrope',
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: C.ember,
      selectionColor: Color(0x55FF5A2C),
      selectionHandleColor: C.ember,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: C.paper,
      contentTextStyle: T.ui(14, color: C.ink, weight: FontWeight.w600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: C.nightRaised,
      modalBackgroundColor: C.nightRaised,
      showDragHandle: false,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: C.nightRaised,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
    ),
  );
}
