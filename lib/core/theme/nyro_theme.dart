import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'nyro_tokens.dart';

abstract final class NyroTheme {
  static const String displayFontFamily = 'Syne';
  static const String bodyFontFamily = 'Manrope';
  static const String arabicFontFamily = 'IBMPlexSansArabic';

  static const List<String> displayFallback = [
    arabicFontFamily,
    bodyFontFamily,
  ];

  static const List<String> bodyFallback = [arabicFontFamily];

  static const SystemUiOverlayStyle systemOverlayStyle = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: NyroColors.background,
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarDividerColor: Colors.transparent,
  );

  static const TextStyle tabularStyle = TextStyle(
    fontFamily: bodyFontFamily,
    fontFamilyFallback: bodyFallback,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle displayTabularStyle = TextStyle(
    fontFamily: displayFontFamily,
    fontFamilyFallback: displayFallback,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// Compact trailing icon button style shared by track rows and queue rows.
  static final ButtonStyle compactIconButtonStyle = IconButton.styleFrom(
    minimumSize: const Size(
      NyroLayout.compactTouchTarget,
      NyroLayout.minTouchTarget,
    ),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    padding: EdgeInsets.zero,
  );

  /// Cached ThemeData instance so widget rebuilds never reconstruct the theme.
  static final ThemeData darkTheme = buildDarkTheme();

  static OutlineInputBorder _inputBorder(Color color, [double width = 1.0]) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(NyroRadius.md),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  static TextStyle? _displayStyle(
    TextStyle? base, {
    required double fontSize,
    required double height,
    required FontWeight fontWeight,
    required double letterSpacing,
  }) {
    return base?.copyWith(
      fontFamily: displayFontFamily,
      fontFamilyFallback: displayFallback,
      fontSize: fontSize,
      height: height,
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
      color: NyroColors.textPrimary,
    );
  }

  static ThemeData buildDarkTheme() {
    const tokens = NyroDesignTokens.dark;

    const colorScheme = ColorScheme.dark(
      brightness: Brightness.dark,
      primary: NyroColors.accent,
      onPrimary: NyroColors.onAccent,
      primaryContainer: NyroColors.accentFill,
      onPrimaryContainer: NyroColors.textPrimary,
      secondary: NyroColors.accentSoft,
      onSecondary: NyroColors.onAccent,
      surface: NyroColors.surface,
      onSurface: NyroColors.textPrimary,
      surfaceContainerLowest: NyroColors.background,
      surfaceContainerLow: NyroColors.surface,
      surfaceContainer: NyroColors.surfaceElevated,
      surfaceContainerHigh: NyroColors.surfaceElevated,
      surfaceContainerHighest: NyroColors.surfacePressed,
      onSurfaceVariant: NyroColors.textSecondary,
      outline: NyroColors.controlBorder,
      outlineVariant: NyroColors.borderSubtle,
      error: NyroColors.error,
      onError: NyroColors.onError,
    );

    final baseTextTheme = ThemeData.dark().textTheme.apply(
      fontFamily: bodyFontFamily,
      fontFamilyFallback: bodyFallback,
      bodyColor: NyroColors.textPrimary,
      displayColor: NyroColors.textPrimary,
    );

    final textTheme = baseTextTheme.copyWith(
      displaySmall: _displayStyle(
        baseTextTheme.displaySmall,
        fontSize: 32,
        height: 1.18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
      ),
      headlineLarge: _displayStyle(
        baseTextTheme.headlineLarge,
        fontSize: 28,
        height: 1.2,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
      ),
      headlineMedium: _displayStyle(
        baseTextTheme.headlineMedium,
        fontSize: 22,
        height: 1.25,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.35,
      ),
      titleLarge: _displayStyle(
        baseTextTheme.titleLarge,
        fontSize: 20,
        height: 1.25,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.25,
      ),
      titleMedium: baseTextTheme.titleMedium?.copyWith(
        fontSize: 16,
        height: 1.32,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        color: NyroColors.textPrimary,
      ),
      titleSmall: baseTextTheme.titleSmall?.copyWith(
        fontSize: 14,
        height: 1.32,
        fontWeight: FontWeight.w600,
        color: NyroColors.textPrimary,
      ),
      bodyLarge: baseTextTheme.bodyLarge?.copyWith(
        fontSize: 15,
        height: 1.38,
        fontWeight: FontWeight.w500,
        color: NyroColors.textPrimary,
      ),
      bodyMedium: baseTextTheme.bodyMedium?.copyWith(
        fontSize: 14,
        height: 1.48,
        fontWeight: FontWeight.w400,
        color: NyroColors.textSecondary,
      ),
      bodySmall: baseTextTheme.bodySmall?.copyWith(
        fontSize: 12,
        height: 1.44,
        fontWeight: FontWeight.w400,
        color: NyroColors.textSecondary,
      ),
      labelLarge: baseTextTheme.labelLarge?.copyWith(
        fontSize: 14,
        height: 1.25,
        fontWeight: FontWeight.w600,
        color: NyroColors.textPrimary,
      ),
      labelMedium: baseTextTheme.labelMedium?.copyWith(
        fontSize: 12,
        height: 1.28,
        fontWeight: FontWeight.w500,
        color: NyroColors.textSecondary,
      ),
      labelSmall: baseTextTheme.labelSmall?.copyWith(
        fontSize: 12,
        height: 1.28,
        fontWeight: FontWeight.w500,
        color: NyroColors.textMuted,
      ),
    );

    final focusBorderSide = WidgetStateProperty.resolveWith<BorderSide?>((
      states,
    ) {
      if (states.contains(WidgetState.focused)) {
        return const BorderSide(color: NyroColors.accentSoft, width: 1.5);
      }
      return null;
    });

    final defaultInputBorder = _inputBorder(NyroColors.controlBorder);

    final outlinedButtonBorderSide =
        WidgetStateProperty.resolveWith<BorderSide>((states) {
          if (states.contains(WidgetState.focused)) {
            return const BorderSide(color: NyroColors.accentSoft, width: 1.5);
          }
          if (states.contains(WidgetState.disabled)) {
            return const BorderSide(color: NyroColors.borderSubtle);
          }
          return const BorderSide(color: NyroColors.controlBorder);
        });

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: bodyFontFamily,
      fontFamilyFallback: bodyFallback,
      colorScheme: colorScheme,
      extensions: const <ThemeExtension<dynamic>>[tokens],
      scaffoldBackgroundColor: NyroColors.background,
      canvasColor: NyroColors.background,
      focusColor: NyroColors.accentTint,
      splashColor: NyroColors.accentTint,
      highlightColor: NyroColors.surfaceHighlight,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: NyroColors.background,
        foregroundColor: NyroColors.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
        systemOverlayStyle: systemOverlayStyle,
      ),
      dividerTheme: const DividerThemeData(
        color: NyroColors.borderSubtle,
        thickness: 1,
        space: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: NyroColors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NyroRadius.lg),
          side: const BorderSide(color: NyroColors.borderSubtle),
        ),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: NyroColors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: NyroColors.surfaceElevated,
        modalBarrierColor: Color(0xBA000000),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(NyroRadius.xl),
          ),
        ),
        showDragHandle: true,
        dragHandleColor: NyroColors.controlBorder,
        dragHandleSize: Size(36, 4),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: NyroColors.surfaceElevated,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: NyroColors.textPrimary,
        ),
        actionTextColor: NyroColors.accentSoft,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NyroRadius.md),
          side: const BorderSide(color: NyroColors.borderStrong),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: NyroColors.surface,
        hintStyle: const TextStyle(color: NyroColors.textMuted),
        labelStyle: const TextStyle(color: NyroColors.textSecondary),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: NyroSpacing.md,
          vertical: NyroSpacing.sm,
        ),
        border: defaultInputBorder,
        enabledBorder: defaultInputBorder,
        focusedBorder: _inputBorder(NyroColors.accent, 1.5),
        errorBorder: _inputBorder(NyroColors.error),
        focusedErrorBorder: _inputBorder(NyroColors.error, 1.5),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: NyroColors.accentFill,
          foregroundColor: NyroColors.textPrimary,
          disabledBackgroundColor: NyroColors.surfaceElevated,
          disabledForegroundColor: NyroColors.textMuted,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NyroRadius.md),
          ),
          textStyle: textTheme.labelLarge,
        ).copyWith(side: focusBorderSide),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: NyroColors.textPrimary,
          disabledForegroundColor: NyroColors.textMuted,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NyroRadius.md),
          ),
          textStyle: textTheme.labelLarge,
        ).copyWith(side: outlinedButtonBorderSide),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: NyroColors.accentSoft,
          disabledForegroundColor: NyroColors.textMuted,
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NyroRadius.md),
          ),
          textStyle: textTheme.labelLarge,
        ).copyWith(side: focusBorderSide),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: NyroColors.textPrimary,
          disabledForegroundColor: NyroColors.textMuted,
        ).copyWith(side: focusBorderSide),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: NyroColors.surface,
        selectedColor: NyroColors.accentTint,
        disabledColor: NyroColors.surface,
        checkmarkColor: NyroColors.accentSoft,
        labelStyle: textTheme.labelMedium?.copyWith(
          color: NyroColors.textSecondary,
        ),
        secondaryLabelStyle: textTheme.labelMedium?.copyWith(
          color: NyroColors.accentSoft,
          fontWeight: FontWeight.w600,
        ),
        side: WidgetStateBorderSide.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return const BorderSide(color: NyroColors.accentSoft, width: 1.5);
          }
          if (states.contains(WidgetState.selected)) {
            return const BorderSide(color: NyroColors.accent, width: 1.4);
          }
          return const BorderSide(color: NyroColors.controlBorder);
        }),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NyroRadius.pill),
        ),
        showCheckmark: true,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: NyroColors.accent,
        inactiveTrackColor: NyroColors.controlBorder,
        thumbColor: NyroColors.textPrimary,
        overlayColor: NyroColors.accentTint,
        trackHeight: 3.5,
        thumbShape: const RoundSliderThumbShape(
          enabledThumbRadius: 6.5,
          elevation: 2,
          pressedElevation: 4,
        ),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: NyroColors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NyroRadius.md),
          side: const BorderSide(color: NyroColors.borderStrong),
        ),
        textStyle: textTheme.bodyMedium?.copyWith(
          color: NyroColors.textPrimary,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return NyroColors.accentFill;
          }
          return Colors.transparent;
        }),
        checkColor: WidgetStateProperty.all(NyroColors.textPrimary),
        side: const BorderSide(color: NyroColors.controlBorder, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: NyroColors.accent,
        linearTrackColor: NyroColors.borderSubtle,
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: NyroColors.accentSoft,
        selectionColor: NyroColors.accentTint,
        selectionHandleColor: NyroColors.accent,
      ),
    );
  }
}
