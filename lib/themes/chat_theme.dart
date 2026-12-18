import 'package:flutter/material.dart';

ThemeData chatTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final palette = ColorScheme.fromSeed(
          seedColor: const Color(0xff6146df), brightness: brightness)
      .copyWith(
          primary: dark ? const Color(0xffc6b9ff) : const Color(0xff583cd5),
          surface: dark ? const Color(0xff191825) : Colors.white,
          primaryContainer:
              dark ? const Color(0xff443479) : const Color(0xffe6dfff),
          surfaceContainerHighest:
              dark ? const Color(0xff312f40) : const Color(0xffeeedf5));
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: palette.outlineVariant));
  return ThemeData(
      useMaterial3: true,
      colorScheme: palette,
      scaffoldBackgroundColor:
          dark ? const Color(0xff12111e) : const Color(0xfff7f7fc),
      appBarTheme: AppBarTheme(
          backgroundColor: palette.surface,
          centerTitle: false,
          scrolledUnderElevation: 0,
          foregroundColor: palette.onSurface),
      navigationBarTheme: NavigationBarThemeData(
          backgroundColor: palette.surface,
          indicatorColor: palette.primaryContainer,
          height: 74,
          elevation: 0),
      listTileTheme: ListTileThemeData(
          shape: shape,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
          iconColor: palette.primary),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
              minimumSize: const Size(64, 50),
              shape: shape,
              textStyle:
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
      inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: palette.surface,
          border: border,
          enabledBorder: border,
          focusedBorder: border.copyWith(
              borderSide: BorderSide(color: palette.primary, width: 2)),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 18)),
      bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: palette.surface, showDragHandle: true));
}
