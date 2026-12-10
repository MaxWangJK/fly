import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'design_tokens.dart';
import 'fly_color_scheme.dart';

abstract final class FlyTheme {
  static ThemeData light([FlyPaletteId palette = FlyPaletteId.flyDefault]) =>
      _build(Brightness.light, palette);
  static ThemeData dark([FlyPaletteId palette = FlyPaletteId.flyDefault]) =>
      _build(Brightness.dark, palette);

  static ThemeData _build(Brightness brightness, FlyPaletteId palette) {
    final colors = FlyColorScheme.resolve(palette, brightness);
    final surface = colors.surface;
    final canvas = colors.canvas;
    final ink = colors.textPrimary;
    final muted = colors.textSecondary;
    final border = colors.divider;

    final scheme =
        ColorScheme.fromSeed(
          seedColor: colors.accent,
          brightness: brightness,
          surface: surface,
          error: colors.danger,
        ).copyWith(
          primary: colors.accent,
          onPrimary: colors.accent.computeLuminance() > .25
              ? const Color(0xFF19221D)
              : Colors.white,
          primaryContainer:
              palette == FlyPaletteId.flyDefault ||
                  palette == FlyPaletteId.sageMist
              ? colors.selected
              : null,
          onPrimaryContainer:
              palette == FlyPaletteId.flyDefault ||
                  palette == FlyPaletteId.sageMist
              ? colors.primary
              : null,
          secondary: palette == FlyPaletteId.sageMist
              ? brightness == Brightness.dark
                    ? const Color(0xFFB6C5CF)
                    : const Color(0xFF527987)
              : palette == FlyPaletteId.clarity
              ? colors.success
              : null,
          secondaryContainer: palette == FlyPaletteId.sageMist
              ? brightness == Brightness.dark
                    ? const Color(0xFF33454D)
                    : const Color(0xFFE0EAED)
              : null,
          onSecondaryContainer: palette == FlyPaletteId.sageMist
              ? colors.textPrimary
              : null,
          tertiary: palette == FlyPaletteId.sageMist
              ? brightness == Brightness.dark
                    ? const Color(0xFFD0B8CA)
                    : const Color(0xFF866C84)
              : palette == FlyPaletteId.mintCloud
              ? brightness == Brightness.dark
                    ? const Color(0xFFB6A6DE)
                    : const Color(0xFF7766A6)
              : null,
          tertiaryContainer: palette == FlyPaletteId.sageMist
              ? brightness == Brightness.dark
                    ? const Color(0xFF473947)
                    : const Color(0xFFE5D8E2)
              : null,
          onTertiaryContainer: palette == FlyPaletteId.sageMist
              ? colors.textPrimary
              : null,
          surface: colors.surface,
          surfaceContainerLowest: colors.surface,
          surfaceContainerLow: colors.surfaceMuted,
          surfaceContainer: colors.surfaceMuted,
          surfaceContainerHigh: colors.hover,
          surfaceContainerHighest: colors.selected,
          onSurface: colors.textPrimary,
          onSurfaceVariant: colors.textSecondary,
          outline: colors.divider,
          outlineVariant: colors.divider,
        );
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: canvas,
      visualDensity: VisualDensity.compact,
      splashFactory: InkRipple.splashFactory,
      extensions: [colors],
    );

    return base.copyWith(
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colors.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 3,
        focusElevation: 4,
        hoverElevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        foregroundColor: colors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surface,
        indicatorColor: colors.selected,
        elevation: 0,
        height: 72,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.textPrimary,
        contentTextStyle: TextStyle(color: colors.surface, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      listTileTheme: ListTileThemeData(
        selectedColor: colors.primary,
        iconColor: colors.textSecondary,
        textColor: colors.textPrimary,
        titleTextStyle: base.textTheme.bodyMedium?.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: colors.textPrimary,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      ),
      canvasColor: canvas,
      dividerColor: border,
      hoverColor: colors.accent.withValues(alpha: .055),
      focusColor: colors.accent.withValues(alpha: 0.10),
      highlightColor: Colors.transparent,
      textTheme: base.textTheme.copyWith(
        displayLarge: base.textTheme.displayLarge?.copyWith(letterSpacing: 0),
        displayMedium: base.textTheme.displayMedium?.copyWith(letterSpacing: 0),
        displaySmall: base.textTheme.displaySmall?.copyWith(letterSpacing: 0),
        headlineLarge: base.textTheme.headlineLarge?.copyWith(letterSpacing: 0),
        headlineSmall: base.textTheme.headlineSmall?.copyWith(letterSpacing: 0),
        titleSmall: base.textTheme.titleSmall?.copyWith(letterSpacing: 0),
        labelSmall: base.textTheme.labelSmall?.copyWith(letterSpacing: 0),
        headlineMedium: base.textTheme.headlineMedium?.copyWith(
          color: ink,
          fontSize: FlyType.pageTitle,
          height: 1.25,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          color: ink,
          fontSize: 20,
          letterSpacing: 0,
          height: 1.3,
          fontWeight: FontWeight.w600,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          color: ink,
          fontSize: 16,
          letterSpacing: 0,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: base.textTheme.bodyLarge?.copyWith(
          color: ink,
          fontSize: FlyType.task,
          letterSpacing: 0,
        ),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(
          color: ink,
          fontSize: FlyType.body,
          letterSpacing: 0,
          height: 1.45,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        bodySmall: base.textTheme.bodySmall?.copyWith(
          color: muted,
          fontSize: FlyType.meta,
          letterSpacing: 0,
        ),
        labelLarge: base.textTheme.labelLarge?.copyWith(
          color: ink,
          fontSize: FlyType.body,
          letterSpacing: 0,
          fontWeight: FontWeight.w600,
        ),
        labelMedium: base.textTheme.labelMedium?.copyWith(
          color: muted,
          fontSize: FlyType.meta,
          letterSpacing: 0,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: surface,
        hintStyle: TextStyle(color: muted, fontSize: FlyType.body),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(FlyRadius.sm),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(FlyRadius.sm),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(FlyRadius.sm),
          borderSide: BorderSide(color: colors.accent, width: 1.3),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: FlySpacing.sm,
          vertical: 10,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FlyRadius.xs),
        ),
        side: BorderSide(color: muted, width: 1.2),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FlyRadius.md),
          side: BorderSide.none,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colors.accent,
          foregroundColor: scheme.onPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(FlyRadius.sm),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(FlyRadius.sm),
          ),
        ),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      iconTheme: IconThemeData(color: muted, size: FlyMetrics.iconMd),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize:
              defaultTargetPlatform == TargetPlatform.android ||
                  defaultTargetPlatform == TargetPlatform.iOS
              ? const Size(48, 48)
              : const Size(40, 40),
          padding: const EdgeInsets.all(6),
          foregroundColor: muted,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(FlyRadius.sm),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        elevation: FlyElevation.dialog,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        elevation: FlyElevation.popup,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FlyRadius.md),
          side: BorderSide(color: border),
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(5),
        radius: const Radius.circular(3),
        thumbVisibility: const WidgetStatePropertyAll(false),
        interactive: true,
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => muted.withValues(
            alpha: states.contains(WidgetState.hovered) ? 0.55 : 0.24,
          ),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 500),
        decoration: BoxDecoration(
          color: ink,
          borderRadius: BorderRadius.circular(FlyRadius.xs),
        ),
        textStyle: TextStyle(color: surface, fontSize: FlyType.meta),
      ),
    );
  }
}
