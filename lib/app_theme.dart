import 'package:flutter/material.dart';

import 'providers/theme_provider.dart';
import 'utils/constants.dart';

class AppTheme {
  AppTheme._();

  static ThemeData of(AppThemeId id) {
    switch (id) {
      case AppThemeId.light:
        return lightTheme;
      case AppThemeId.amoled:
        return _dark(
          background: AppColors.amoledBg,
          surface: AppColors.amoledSurface,
          card: AppColors.amoledCard,
          border: AppColors.amoledBorder,
        );
      case AppThemeId.purple:
      case AppThemeId.ocean:
      case AppThemeId.forest:
      case AppThemeId.dark:
        return darkTheme;
    }
  }

  static ThemeData get darkTheme => _dark(
    background: AppColors.background,
    surface: AppColors.surface,
    card: AppColors.surfaceCard,
    border: AppColors.surfaceBorder,
  );

  static ThemeData _dark({
    required Color background,
    required Color surface,
    required Color card,
    required Color border,
  }) {
    final scheme = ColorScheme.dark(
      primary: AppColors.primaryStart,
      onPrimary: AppColors.background,
      primaryContainer: AppColors.primaryStart.withValues(alpha: .16),
      onPrimaryContainer: AppColors.primaryEnd,
      secondary: AppColors.accentAlt,
      onSecondary: AppColors.background,
      secondaryContainer: AppColors.accentAlt.withValues(alpha: .14),
      onSecondaryContainer: AppColors.accentAlt,
      error: AppColors.error,
      onError: AppColors.background,
      surface: surface,
      onSurface: AppColors.textPrimary,
      onSurfaceVariant: AppColors.textSecondary,
      outline: border,
      outlineVariant: AppColors.divider,
      shadow: Colors.black,
      scrim: Colors.black,
    );

    return _base(
      brightness: Brightness.dark,
      scheme: scheme,
      background: background,
      surface: surface,
      card: card,
      border: border,
      textPrimary: AppColors.textPrimary,
      textSecondary: AppColors.textSecondary,
    );
  }

  static ThemeData get lightTheme {
    const scheme = ColorScheme.light(
      primary: Color(0xFF6033AF),
      onPrimary: Colors.white,
      primaryContainer: Color(0xFFEDE4FF),
      onPrimaryContainer: Color(0xFF361774),
      secondary: Color(0xFFB76619),
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFFFFE2C4),
      onSecondaryContainer: Color(0xFF713800),
      error: Color(0xFFBA1A1A),
      onError: Colors.white,
      surface: AppColors.lightSurface,
      onSurface: AppColors.lightText,
      onSurfaceVariant: AppColors.lightTextMuted,
      outline: AppColors.lightBorder,
      outlineVariant: Color(0xFFDCE2EC),
      shadow: Colors.black,
      scrim: Colors.black,
    );

    return _base(
      brightness: Brightness.light,
      scheme: scheme,
      background: AppColors.lightBackground,
      surface: AppColors.lightSurfaceLow,
      card: AppColors.lightSurface,
      border: AppColors.lightBorder,
      textPrimary: AppColors.lightText,
      textSecondary: AppColors.lightTextMuted,
    );
  }

  static ThemeData _base({
    required Brightness brightness,
    required ColorScheme scheme,
    required Color background,
    required Color surface,
    required Color card,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final seed = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
    );
    final textTheme = seed.textTheme.apply(
      fontFamily: 'Outfit',
      bodyColor: textPrimary,
      displayColor: textPrimary,
    );

    return seed.copyWith(
      scaffoldBackgroundColor: background,
      canvasColor: background,
      splashColor: AppColors.primaryStart.withValues(alpha: .10),
      highlightColor: AppColors.primaryStart.withValues(alpha: .06),
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 20,
        titleTextStyle: TextStyle(
          fontFamily: 'Outfit',
          color: textPrimary,
          fontSize: 21,
          height: 1.2,
          letterSpacing: -.35,
          fontWeight: FontWeight.w500,
        ),
        iconTheme: IconThemeData(color: textPrimary, size: 22),
        actionsIconTheme: IconThemeData(color: textPrimary, size: 22),
      ),
      cardTheme: CardThemeData(
        color: card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: border.withValues(alpha: .72), width: .8),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: brightness == Brightness.dark
            ? AppColors.divider
            : scheme.outlineVariant,
        thickness: .8,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        labelStyle: TextStyle(color: textSecondary),
        hintStyle: TextStyle(color: textSecondary.withValues(alpha: .78)),
        errorStyle: TextStyle(color: scheme.error),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: _inputBorder(border),
        enabledBorder: _inputBorder(border),
        disabledBorder: _inputBorder(border.withValues(alpha: .45)),
        focusedBorder: _inputBorder(AppColors.primaryStart, width: 1.4),
        errorBorder: _inputBorder(scheme.error),
        focusedErrorBorder: _inputBorder(scheme.error, width: 1.4),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          backgroundColor: AppColors.primaryStart,
          foregroundColor: AppColors.background,
          disabledBackgroundColor: border.withValues(alpha: .45),
          disabledForegroundColor: textSecondary,
          elevation: 0,
          shadowColor: Colors.transparent,
          textStyle: TextStyle(
            fontFamily: 'Outfit',
            fontWeight: FontWeight.w500,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          foregroundColor: scheme.primary,
          side: BorderSide(color: border),
          textStyle: TextStyle(
            fontFamily: 'Outfit',
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: AppColors.primaryStart,
          textStyle: TextStyle(
            fontFamily: 'Outfit',
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: textPrimary,
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.primaryStart,
        foregroundColor: AppColors.background,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: AppColors.primaryStart.withValues(alpha: .14),
        disabledColor: surface.withValues(alpha: .5),
        labelStyle: TextStyle(color: textPrimary, fontSize: 13),
        secondaryLabelStyle: const TextStyle(
          color: AppColors.primaryStart,
          fontSize: 13,
        ),
        side: BorderSide(color: border),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        modalBackgroundColor: card,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: border,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: border),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: card,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: textPrimary),
        actionTextColor: AppColors.primaryEnd,
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: border),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.primaryStart,
        linearTrackColor: AppColors.divider,
        circularTrackColor: AppColors.divider,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: textSecondary,
        textColor: textPrimary,
        minTileHeight: 56,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: card,
        indicatorColor: AppColors.primaryStart.withValues(alpha: .14),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 72,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: 'Outfit',
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? AppColors.primaryStart
                : textSecondary,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected)
                ? AppColors.primaryStart
                : textSecondary,
          ),
        ),
      ),
    );
  }

  static OutlineInputBorder _inputBorder(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(24),
      borderSide: BorderSide(color: color, width: width),
    );
  }
}
