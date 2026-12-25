import 'package:material_ui/material_ui.dart';

abstract final class AppColors {
  static const bg = Color(0xff0b0b0d);
  static const surface = Color(0xff141418);
  static const text = Color(0xffe6e6ea);
  static const textSoft = Color(0xff8a8a94);
  static const accent = Color(0xff4d8dff);
  static const done = Color(0xff3ddc97);
  static const error = Color(0xffff5d5d);
  static const line = Color(0xff2a2a30);
}

const minTapHeight = 48.0;

final ThemeData appTheme = () {
  const small = TextStyle(fontSize: 15);
  const body = TextStyle(fontSize: 16);
  const title = TextStyle(fontSize: 18, fontWeight: FontWeight.bold);
  const square = RoundedRectangleBorder(
    side: BorderSide(color: AppColors.line),
  );
  const button = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(minTapHeight, minTapHeight)),
    shape: WidgetStatePropertyAll(square),
    animationDuration: Duration.zero,
  );
  return ThemeData(
    brightness: Brightness.dark,
    fontFamily: 'JetBrains Mono',
    scaffoldBackgroundColor: AppColors.bg,
    splashFactory: NoSplash.splashFactory,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.accent,
      onPrimary: AppColors.bg,
      surface: AppColors.surface,
      onSurface: AppColors.text,
      onSurfaceVariant: AppColors.textSoft,
      error: AppColors.error,
      outline: AppColors.line,
    ),
    textTheme: const TextTheme(
      headlineLarge: title,
      headlineMedium: title,
      headlineSmall: title,
      titleLarge: title,
      titleMedium: body,
      titleSmall: small,
      bodyLarge: body,
      bodyMedium: body,
      bodySmall: small,
      labelLarge: body,
      labelMedium: small,
      labelSmall: small,
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: AppColors.surface,
      elevation: 0,
      shape: square,
    ),
    appBarTheme: const AppBarThemeData(scrolledUnderElevation: 0),
    datePickerTheme: const DatePickerThemeData(shape: square),
    timePickerTheme: const TimePickerThemeData(
      shape: square,
      hourMinuteShape: square,
    ),
    inputDecorationTheme: const InputDecorationThemeData(
      // Flutter verkleinert die Beschriftung über dem Feld auf 75 %, bleibt 15.
      floatingLabelStyle: TextStyle(fontSize: 20),
      border: OutlineInputBorder(borderRadius: BorderRadius.zero),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: AppColors.line),
      ),
    ),
    textButtonTheme: const TextButtonThemeData(style: button),
    outlinedButtonTheme: const OutlinedButtonThemeData(style: button),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: _NoTransition()},
    ),
  );
}();

class _NoTransition extends PageTransitionsBuilder {
  const _NoTransition();

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}
