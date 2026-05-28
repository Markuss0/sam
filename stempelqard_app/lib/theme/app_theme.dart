import 'package:flutter/material.dart';

const appInk = Color(0xFF202124);
const appSurface = Color(0xFFF6F3EF);
const appPaper = Color(0xFFFFFFFF);
const appCoral = Color(0xFFE85D50);
const appMint = Color(0xFF2BAE8A);
const appGold = Color(0xFFC89B3C);
const appSky = Color(0xFF3F88C5);

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: appCoral,
    brightness: Brightness.light,
    surface: appSurface,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: appSurface,
    fontFamily: 'Roboto',
    appBarTheme: const AppBarTheme(
      backgroundColor: appSurface,
      foregroundColor: appInk,
      elevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardTheme(
      color: appPaper,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: appInk,
        fixedSize: const Size.square(44),
      ),
    ),
  );
}
