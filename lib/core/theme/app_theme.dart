import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'flow_ui.dart';

class AppTheme {
  static ThemeData get lightTheme => build(GoogleFonts.outfitTextTheme());
  static ThemeData build([TextTheme? type]) {
    final shape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(15));
    OutlineInputBorder outline(Color c) => OutlineInputBorder(
        borderSide: BorderSide(color: c),
        borderRadius: BorderRadius.circular(15));
    return ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
            seedColor: teal,
            primary: teal,
            secondary: teal,
            surface: Colors.white,
            error: rose,
            primaryContainer: soft,
            secondaryContainer: soft),
        textTheme: type?.apply(bodyColor: ink, displayColor: ink),
        scaffoldBackgroundColor: AppColors.background,
        appBarTheme: const AppBarTheme(
            backgroundColor: AppColors.background,
            foregroundColor: ink,
            centerTitle: false,
            elevation: 0,
            scrolledUnderElevation: 0),
        elevatedButtonTheme: ElevatedButtonThemeData(
            style: ElevatedButton.styleFrom(
                backgroundColor: teal,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 52),
                shape: shape,
                elevation: 0,
                textStyle:
                    type?.titleMedium?.copyWith(fontWeight: FontWeight.w600))),
        outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
                shape: shape,
                minimumSize: const Size(0, 52),
                side: const BorderSide(color: line))),
        cardTheme: CardThemeData(
            color: Colors.white,
            elevation: 0,
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: line))),
        bottomSheetTheme: const BottomSheetThemeData(
            backgroundColor: Colors.white, showDragHandle: true),
        dialogTheme: const DialogThemeData(
            backgroundColor: Colors.white,
            insetPadding: EdgeInsets.symmetric(vertical: 24, horizontal: 20)),
        dividerTheme:
            const DividerThemeData(color: line, thickness: 1, space: 1),
        snackBarTheme: SnackBarThemeData(
            backgroundColor: AppColors.deep,
            behavior: SnackBarBehavior.floating,
            shape: shape),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
            backgroundColor: teal, foregroundColor: Colors.white, elevation: 2),
        inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: Colors.white,
            border: outline(line),
            enabledBorder: outline(line),
            focusedBorder: outline(teal),
            prefixIconColor: teal,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 17)));
  }
}
