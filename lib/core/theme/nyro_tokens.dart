import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

/// Semantic visual tokens for NYRO (dark-only, near-black + restrained violet).
/// All foreground/surface combinations meet WCAG AA (>= 4.5:1 for normal text).
abstract final class NyroColors {
  static const Color background = Color(0xFF08090D);
  static const Color surface = Color(0xFF11121A);
  static const Color surfaceElevated = Color(0xFF191A25);
  static const Color surfacePressed = Color(0xFF232434);

  /// Subtle translucent fills and borders reserved for elevated chrome.
  static const Color surfaceGlass = Color(0xEB151621); // ~92% obsidian glass
  static const Color surfaceHighlight = Color(0x14FFFFFF); // ~8% white
  static const Color borderFaint = Color(0x0DFFFFFF); // ~5% white (dividers)
  static const Color borderSubtle = Color(0x18FFFFFF); // ~9% white
  static const Color borderStrong = Color(0x2BFFFFFF); // ~17% white
  /// WCAG 1.4.11 AA (>= 3:1) boundary color for interactive controls & tracks.
  static const Color controlBorder = Color(
    0xFF6C6A7D,
  ); // 3.79:1 canvas, 3.29:1 elevated

  /// Text hierarchy (all >= 5.4:1 on elevated surfaces).
  static const Color textPrimary = Color(0xFFF5F3FA);
  static const Color textSecondary = Color(0xFFA5A2B1);
  static const Color textMuted = Color(0xFF928EA1);

  /// Restrained electric violet / amethyst accents.
  static const Color accent = Color(0xFFA78BFA);
  static const Color accentFill = Color(0xFF6E40E4); // 5.43:1 with textPrimary
  static const Color accentStrong = Color(0xFF8B5CF6);
  static const Color accentSoft = Color(0xFFC4B5FD);
  static const Color accentTint = Color(0x24A78BFA);
  static const Color accentRowTint = Color(0x16A78BFA);
  static const Color accentBorder = Color(0x52A78BFA);
  static const Color onAccent = Color(0xFF0E0A1C);

  /// Fallback artwork gradient stops.
  static const Color artworkFallbackActiveStart = Color(0xFF241D3B);
  static const Color artworkFallbackActiveEnd = Color(0xFF131320);
  static const Color artworkFallbackIdleStart = Color(0xFF1A1B27);
  static const Color artworkFallbackIdleEnd = Color(0xFF101119);

  /// Semantic feedback colors.
  static const Color success = Color(0xFF65C99A);
  static const Color successTint = Color(0x1F65C99A);
  static const Color error = Color(0xFFF07886);
  static const Color errorTint = Color(0x24F07886);
  static const Color onError = Color(0xFF1F080C);
}

abstract final class NyroSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
}

abstract final class NyroRadius {
  static const double xs = 6;
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 18;
  static const double xl = 24;
  static const double pill = 999;
}

abstract final class NyroLayout {
  /// Fixed row extent for track lists — enables O(1) scroll offset math.
  static const double trackRowHeight = 68;
  static const double trackArtworkSize = 48;
  static const double minTouchTarget = 48;
  static const double compactTouchTarget = 44;
  static const double navBarHeight = 62;
  static const double listBottomClearance = 132;
  static const double trackListCacheExtent = 600;

  /// Returns [trackRowHeight] at standard text scales and scales proportionally
  /// at large accessibility text scales (e.g. 200%) to preserve O(1) list
  /// geometry without clipping or overflowing track metadata.
  static double scaledTrackRowHeight(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    if (scaler.scale(1.0) <= 1.15) return trackRowHeight;
    final titleH = scaler.scale(15.0) * 1.38;
    final subtitleH = scaler.scale(12.0) * 1.28;
    final needed = 20.0 + titleH + 3.0 + subtitleH + 4.0;
    return needed > trackRowHeight ? needed.ceilToDouble() : trackRowHeight;
  }
}

abstract final class NyroDurations {
  static const Duration instant = Duration(milliseconds: 100);
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration normal = Duration(milliseconds: 240);
  static const Duration emphasis = Duration(milliseconds: 340);
  static const Duration launchIntro = Duration(milliseconds: 950);
}

abstract final class NyroMotion {
  static const Curve snappy = Cubic(0.2, 0.9, 0.25, 1.0);
  static const Curve decelerate = Cubic(0.16, 1.0, 0.3, 1.0);
  static const Curve smoothOut = Cubic(0.23, 1.0, 0.32, 1.0);
  static const Curve smoothInOut = Cubic(0.65, 0.0, 0.35, 1.0);
  static const Curve exit = Cubic(0.4, 0.0, 1.0, 1.0);
}

/// Flutter ThemeExtension carrying all NYRO design tokens cleanly through ThemeData.
@immutable
class NyroDesignTokens extends ThemeExtension<NyroDesignTokens> {
  const NyroDesignTokens({
    required this.canvas,
    required this.deck,
    required this.deckElevated,
    required this.deckPressed,
    required this.deckGlass,
    required this.surfaceHighlight,
    required this.hairlineFaint,
    required this.hairline,
    required this.hairlineStrong,
    required this.controlBorder,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.inkMuted,
    required this.accent,
    required this.accentFill,
    required this.accentStrong,
    required this.accentSoft,
    required this.accentTint,
    required this.accentRowTint,
    required this.accentBorder,
    required this.onAccent,
    required this.success,
    required this.successTint,
    required this.error,
    required this.errorTint,
    required this.onError,
    required this.radiusSm,
    required this.radiusMd,
    required this.radiusLg,
    required this.radiusXl,
    required this.dockShadow,
    required this.artworkShadow,
  });

  final Color canvas;
  final Color deck;
  final Color deckElevated;
  final Color deckPressed;
  final Color deckGlass;
  final Color surfaceHighlight;
  final Color hairlineFaint;
  final Color hairline;
  final Color hairlineStrong;
  final Color controlBorder;
  final Color inkPrimary;
  final Color inkSecondary;
  final Color inkMuted;
  final Color accent;
  final Color accentFill;
  final Color accentStrong;
  final Color accentSoft;
  final Color accentTint;
  final Color accentRowTint;
  final Color accentBorder;
  final Color onAccent;
  final Color success;
  final Color successTint;
  final Color error;
  final Color errorTint;
  final Color onError;
  final double radiusSm;
  final double radiusMd;
  final double radiusLg;
  final double radiusXl;
  final List<BoxShadow> dockShadow;
  final List<BoxShadow> artworkShadow;

  static const NyroDesignTokens dark = NyroDesignTokens(
    canvas: NyroColors.background,
    deck: NyroColors.surface,
    deckElevated: NyroColors.surfaceElevated,
    deckPressed: NyroColors.surfacePressed,
    deckGlass: NyroColors.surfaceGlass,
    surfaceHighlight: NyroColors.surfaceHighlight,
    hairlineFaint: NyroColors.borderFaint,
    hairline: NyroColors.borderSubtle,
    hairlineStrong: NyroColors.borderStrong,
    controlBorder: NyroColors.controlBorder,
    inkPrimary: NyroColors.textPrimary,
    inkSecondary: NyroColors.textSecondary,
    inkMuted: NyroColors.textMuted,
    accent: NyroColors.accent,
    accentFill: NyroColors.accentFill,
    accentStrong: NyroColors.accentStrong,
    accentSoft: NyroColors.accentSoft,
    accentTint: NyroColors.accentTint,
    accentRowTint: NyroColors.accentRowTint,
    accentBorder: NyroColors.accentBorder,
    onAccent: NyroColors.onAccent,
    success: NyroColors.success,
    successTint: NyroColors.successTint,
    error: NyroColors.error,
    errorTint: NyroColors.errorTint,
    onError: NyroColors.onError,
    radiusSm: NyroRadius.sm,
    radiusMd: NyroRadius.md,
    radiusLg: NyroRadius.lg,
    radiusXl: NyroRadius.xl,
    dockShadow: [
      BoxShadow(
        color: Color(0x8A000000),
        blurRadius: 24,
        offset: Offset(0, 10),
      ),
    ],
    artworkShadow: [
      BoxShadow(
        color: Color(0xAD000000),
        blurRadius: 36,
        offset: Offset(0, 18),
      ),
    ],
  );

  @override
  NyroDesignTokens copyWith({
    Color? canvas,
    Color? deck,
    Color? deckElevated,
    Color? deckPressed,
    Color? deckGlass,
    Color? surfaceHighlight,
    Color? hairlineFaint,
    Color? hairline,
    Color? hairlineStrong,
    Color? controlBorder,
    Color? inkPrimary,
    Color? inkSecondary,
    Color? inkMuted,
    Color? accent,
    Color? accentFill,
    Color? accentStrong,
    Color? accentSoft,
    Color? accentTint,
    Color? accentRowTint,
    Color? accentBorder,
    Color? onAccent,
    Color? success,
    Color? successTint,
    Color? error,
    Color? errorTint,
    Color? onError,
    double? radiusSm,
    double? radiusMd,
    double? radiusLg,
    double? radiusXl,
    List<BoxShadow>? dockShadow,
    List<BoxShadow>? artworkShadow,
  }) {
    return NyroDesignTokens(
      canvas: canvas ?? this.canvas,
      deck: deck ?? this.deck,
      deckElevated: deckElevated ?? this.deckElevated,
      deckPressed: deckPressed ?? this.deckPressed,
      deckGlass: deckGlass ?? this.deckGlass,
      surfaceHighlight: surfaceHighlight ?? this.surfaceHighlight,
      hairlineFaint: hairlineFaint ?? this.hairlineFaint,
      hairline: hairline ?? this.hairline,
      hairlineStrong: hairlineStrong ?? this.hairlineStrong,
      controlBorder: controlBorder ?? this.controlBorder,
      inkPrimary: inkPrimary ?? this.inkPrimary,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      inkMuted: inkMuted ?? this.inkMuted,
      accent: accent ?? this.accent,
      accentFill: accentFill ?? this.accentFill,
      accentStrong: accentStrong ?? this.accentStrong,
      accentSoft: accentSoft ?? this.accentSoft,
      accentTint: accentTint ?? this.accentTint,
      accentRowTint: accentRowTint ?? this.accentRowTint,
      accentBorder: accentBorder ?? this.accentBorder,
      onAccent: onAccent ?? this.onAccent,
      success: success ?? this.success,
      successTint: successTint ?? this.successTint,
      error: error ?? this.error,
      errorTint: errorTint ?? this.errorTint,
      onError: onError ?? this.onError,
      radiusSm: radiusSm ?? this.radiusSm,
      radiusMd: radiusMd ?? this.radiusMd,
      radiusLg: radiusLg ?? this.radiusLg,
      radiusXl: radiusXl ?? this.radiusXl,
      dockShadow: dockShadow ?? this.dockShadow,
      artworkShadow: artworkShadow ?? this.artworkShadow,
    );
  }

  @override
  NyroDesignTokens lerp(covariant NyroDesignTokens? other, double t) {
    if (other == null || identical(this, other)) return this;
    return NyroDesignTokens(
      canvas: Color.lerp(canvas, other.canvas, t) ?? canvas,
      deck: Color.lerp(deck, other.deck, t) ?? deck,
      deckElevated:
          Color.lerp(deckElevated, other.deckElevated, t) ?? deckElevated,
      deckPressed: Color.lerp(deckPressed, other.deckPressed, t) ?? deckPressed,
      deckGlass: Color.lerp(deckGlass, other.deckGlass, t) ?? deckGlass,
      surfaceHighlight:
          Color.lerp(surfaceHighlight, other.surfaceHighlight, t) ??
          surfaceHighlight,
      hairlineFaint:
          Color.lerp(hairlineFaint, other.hairlineFaint, t) ?? hairlineFaint,
      hairline: Color.lerp(hairline, other.hairline, t) ?? hairline,
      hairlineStrong:
          Color.lerp(hairlineStrong, other.hairlineStrong, t) ?? hairlineStrong,
      controlBorder:
          Color.lerp(controlBorder, other.controlBorder, t) ?? controlBorder,
      inkPrimary: Color.lerp(inkPrimary, other.inkPrimary, t) ?? inkPrimary,
      inkSecondary:
          Color.lerp(inkSecondary, other.inkSecondary, t) ?? inkSecondary,
      inkMuted: Color.lerp(inkMuted, other.inkMuted, t) ?? inkMuted,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      accentFill: Color.lerp(accentFill, other.accentFill, t) ?? accentFill,
      accentStrong:
          Color.lerp(accentStrong, other.accentStrong, t) ?? accentStrong,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t) ?? accentSoft,
      accentTint: Color.lerp(accentTint, other.accentTint, t) ?? accentTint,
      accentRowTint:
          Color.lerp(accentRowTint, other.accentRowTint, t) ?? accentRowTint,
      accentBorder:
          Color.lerp(accentBorder, other.accentBorder, t) ?? accentBorder,
      onAccent: Color.lerp(onAccent, other.onAccent, t) ?? onAccent,
      success: Color.lerp(success, other.success, t) ?? success,
      successTint: Color.lerp(successTint, other.successTint, t) ?? successTint,
      error: Color.lerp(error, other.error, t) ?? error,
      errorTint: Color.lerp(errorTint, other.errorTint, t) ?? errorTint,
      onError: Color.lerp(onError, other.onError, t) ?? onError,
      radiusSm: lerpDouble(radiusSm, other.radiusSm, t) ?? radiusSm,
      radiusMd: lerpDouble(radiusMd, other.radiusMd, t) ?? radiusMd,
      radiusLg: lerpDouble(radiusLg, other.radiusLg, t) ?? radiusLg,
      radiusXl: lerpDouble(radiusXl, other.radiusXl, t) ?? radiusXl,
      dockShadow:
          BoxShadow.lerpList(dockShadow, other.dockShadow, t) ?? dockShadow,
      artworkShadow:
          BoxShadow.lerpList(artworkShadow, other.artworkShadow, t) ??
          artworkShadow,
    );
  }
}

extension NyroThemeContext on BuildContext {
  NyroDesignTokens get nyro =>
      Theme.of(this).extension<NyroDesignTokens>() ?? NyroDesignTokens.dark;
}
