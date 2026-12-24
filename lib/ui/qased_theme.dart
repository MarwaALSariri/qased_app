import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'fx_ui.dart';

/// Global Material 3 theme for Seer.
///
/// Older screens build their own widgets (TextField, ElevatedButton,
/// AppBar, …) rather than using the FX kit; theming those defaults here is
/// what brings them in line with the new look without rewriting each one.
ThemeData seerTheme() {
  const font = 'IBM Plex Sans Arabic';

  final scheme = ColorScheme.fromSeed(
    seedColor: FxColors.primary,
    brightness: Brightness.light,
  ).copyWith(
    primary: FxColors.primary,
    onPrimary: Colors.white,
    secondary: FxColors.accent,
    onSecondary: Colors.white,
    error: FxColors.danger,
    surface: Colors.white,
    onSurface: FxColors.ink,
    outline: FxColors.line,
    outlineVariant: FxColors.line,
  );

  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  final text = GoogleFonts.getTextTheme(font, base.textTheme).apply(
    bodyColor: FxColors.ink,
    displayColor: FxColors.ink,
  );

  final roundedField = OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: FxColors.line),
  );

  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: FxColors.surface,
    dividerTheme: const DividerThemeData(color: FxColors.line, thickness: 1, space: 1),

    appBarTheme: AppBarTheme(
      backgroundColor: FxColors.surface,
      foregroundColor: FxColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: FxColors.ink),
    ),

    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      hintStyle: const TextStyle(color: FxColors.muted, fontSize: 14),
      labelStyle: const TextStyle(color: FxColors.muted),
      floatingLabelStyle: const TextStyle(color: FxColors.primary, fontWeight: FontWeight.w600),
      prefixIconColor: FxColors.muted,
      suffixIconColor: FxColors.muted,
      border: roundedField,
      enabledBorder: roundedField,
      focusedBorder: roundedField.copyWith(
        borderSide: const BorderSide(color: FxColors.primary, width: 1.6),
      ),
      errorBorder: roundedField.copyWith(borderSide: const BorderSide(color: FxColors.danger)),
      focusedErrorBorder: roundedField.copyWith(
        borderSide: const BorderSide(color: FxColors.danger, width: 1.6),
      ),
    ),

    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: FxColors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontFamily: font, fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: FxColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size(64, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontFamily: font, fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: FxColors.ink,
        minimumSize: const Size(64, 50),
        side: const BorderSide(color: FxColors.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontFamily: font, fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: FxColors.primary,
        textStyle: const TextStyle(fontFamily: font, fontWeight: FontWeight.w600),
      ),
    ),

    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: FxColors.line),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: FxColors.ink,
      contentTextStyle: const TextStyle(fontFamily: font, color: Colors.white, fontSize: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: FxColors.tint,
      side: const BorderSide(color: FxColors.line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      labelStyle: const TextStyle(fontFamily: font, color: FxColors.ink),
    ),
    drawerTheme: const DrawerThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: FxColors.muted,
      textColor: FxColors.ink,
      contentPadding: EdgeInsets.symmetric(horizontal: 20),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: FxColors.primary),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: FxColors.primary,
      foregroundColor: Colors.white,
      elevation: 0,
    ),
  );
}
