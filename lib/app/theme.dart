import 'package:flutter/material.dart';

import 'motion.dart';

abstract final class KadurnoTheme {
  static const green = Color(0xFF183B35);
  static const warm = Color(0xFFF4EDE4);
  static const terracotta = Color(0xFFC58C68);
  static const success = Color(0xFF087F5B);
  static const debt = Color(0xFFE63E48);
  static const blue = Color(0xFF3478F6);
  static const purple = Color(0xFF8043EA);
  static const orange = Color(0xFFF59A16);
  static const radius = 18.0;
  static ThemeData create(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: green,
      brightness: brightness,
      primary: dark ? const Color(0xFFA2D3BD) : green,
      secondary: dark ? const Color(0xFFDBB398) : terracotta,
      error: debt,
      onSurface: dark ? Colors.white : const Color(0xFF25272B),
      surface: dark ? const Color(0xFF17231F) : const Color(0xFFFFFFFF),
    );
    return ThemeData(
      useMaterial3: true,
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values)
            platform: const KadurnoTransitions(),
        },
      ),
      fontFamily: 'Roboto',
      colorScheme: scheme,
      scaffoldBackgroundColor: dark
          ? const Color(0xFF101915)
          : const Color(0xFFFFF8F3),
      appBarTheme: AppBarTheme(
        backgroundColor: dark
            ? const Color(0xFF101915)
            : const Color(0xFFFFF8F3),
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontFamily: 'Roboto',
          color: scheme.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: green.withValues(alpha: .14),
        labelTextStyle: const WidgetStatePropertyAll(
          TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
      iconTheme: const IconThemeData(color: green),
      dialogTheme: DialogThemeData(
        backgroundColor: dark ? scheme.surface : const Color(0xFFFFFCF8),
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        shadowColor: green.withValues(alpha: .25),
        barrierColor: const Color(0x99102521),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        titleTextStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: scheme.onSurface,
        ),
        contentTextStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 15,
          height: 1.5,
          color: scheme.onSurface,
        ),
        actionsPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: dark ? scheme.surface : const Color(0xFFFFFCF8),
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: const Color(0x99102521),
        showDragHandle: true,
        dragHandleColor: green.withValues(alpha: .25),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        clipBehavior: Clip.antiAlias,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: dark ? scheme.surface : const Color(0xFFFFFCF8),
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: green.withValues(alpha: .18),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: green.withValues(alpha: .08)),
        ),
        textStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: scheme.onSurface,
        ),
        menuPadding: const EdgeInsets.symmetric(vertical: 8),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: dark ? scheme.surface : const Color(0xFFFFFCF8),
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: green,
        headerForegroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      expansionTileTheme: ExpansionTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        collapsedShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        iconColor: green,
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
      chipTheme: ChipThemeData(
        selectedColor: green,
        showCheckmark: false,
        labelStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? Colors.white
                : scheme.onSurface,
          ),
        ),
        side: BorderSide.none,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? scheme.surface : const Color(0xFFF8FAF7),
        labelStyle: TextStyle(
          color: dark ? Colors.white70 : const Color(0xFF55746B),
          fontWeight: FontWeight.w500,
        ),
        hintStyle: TextStyle(color: scheme.onSurface.withValues(alpha: .45)),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: .65),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 13,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          side: BorderSide(color: green.withValues(alpha: .3)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(44, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 1.5,
        shadowColor: green.withValues(alpha: .12),
        surfaceTintColor: Colors.transparent,
        color: dark ? scheme.surface : const Color(0xFFFFFCFA),
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .35)),
        ),
      ),
      textTheme: const TextTheme(
        headlineLarge: TextStyle(
          fontSize: 36,
          fontWeight: FontWeight.w700,
          letterSpacing: -1.2,
        ),
        headlineMedium: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -.7,
        ),
        headlineSmall: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
        titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        titleSmall: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        labelMedium: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
        bodySmall: TextStyle(fontSize: 12, height: 1.4),
        titleLarge: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
        bodyLarge: TextStyle(fontSize: 16, height: 1.5),
        bodyMedium: TextStyle(fontSize: 14, height: 1.5),
      ),
    );
  }
}
