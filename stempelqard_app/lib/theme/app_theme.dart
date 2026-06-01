import 'package:flutter/material.dart';

const appInk = Color(0xFF2A2410);
const appSurface = Color(0xFFFFF7D6);
const appPaper = Color(0xFFFFFCF2);
const appCoral = Color(0xFFFFB534);
const appMint = Color(0xFF2BAE8A);
const appGold = Color(0xFFD18B00);
const appSky = Color(0xFF3F88C5);

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: appGold,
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
