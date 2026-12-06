import 'package:flutter/material.dart';

enum FlyPaletteId {
  flyDefault,
  sageMist,
  warmSand,
  ocean,
  forest,
  clarity,
  mintCloud,
}

extension FlyPaletteIdX on FlyPaletteId {
  String get label => switch (this) {
    FlyPaletteId.flyDefault => 'Fly 默认',
    FlyPaletteId.sageMist => '青霭雅灰',
    FlyPaletteId.warmSand => '暖沙',
    FlyPaletteId.ocean => '海洋',
    FlyPaletteId.forest => '森林',
    FlyPaletteId.clarity => '清朗商务',
    FlyPaletteId.mintCloud => '薄荷云境',
  };

  static FlyPaletteId parse(String? value) {
    // Graphite has been retired; existing installations use its replacement.
    if (value == 'graphite') return FlyPaletteId.sageMist;
    return FlyPaletteId.values.firstWhere(
      (entry) => entry.name == value,
      orElse: () => FlyPaletteId.flyDefault,
    );
  }
}

@immutable
class FlyColorScheme extends ThemeExtension<FlyColorScheme> {
  const FlyColorScheme({
    required this.primaryRail,
    required this.secondarySidebar,
    required this.canvas,
    required this.surface,
    required this.surfaceMuted,
    required this.selected,
    required this.hover,
    required this.accent,
    required this.divider,
    required this.textPrimary,
    required this.textSecondary,
    required this.danger,
    required this.warning,
    required this.success,
  });

  final Color primaryRail;
  final Color secondarySidebar;
  final Color canvas;
  final Color surface;
  final Color surfaceMuted;
  final Color selected;
  final Color hover;
  final Color accent;
  final Color divider;
  final Color textPrimary;
  final Color textSecondary;
  final Color danger;
  final Color warning;
  final Color success;

  // Semantic aliases keep existing widgets compatible with the same extension.
  Color get jade => const Color(0xFFBFE2D5);
  Color get onJade => const Color(0xFF23685D);
  Color get navigationSurface => canvas.computeLuminance() < .2
      ? const Color(0xFF101C20)
      : const Color(0xFF203631);
  Color get navigationText => const Color(0xFFD5E0D7);
  Color get inkSurface => const Color(0xFF23685D);
  Color get amberSurface => canvas.computeLuminance() < .2
      ? const Color(0xFF493D27)
      : const Color(0xFFF4E4C4);
  Color get onAmber => canvas.computeLuminance() < .2
      ? const Color(0xFFF4E4C4)
      : const Color(0xFF59431E);
  Color get background => canvas;
  Color get surfaceSubtle => surfaceMuted;
  Color get surfaceRaised => canvas.computeLuminance() < .2 ? hover : surface;
  Color get primary => accent;
  Color get primarySoft => selected;
  Color get border => divider;
  Color get textMuted => canvas.computeLuminance() < .2
      ? const Color(0xFF9BA99F)
      : const Color(0xFF67736B);
  Color get information => canvas.computeLuminance() < .2
      ? const Color(0xFF93B5EA)
      : const Color(0xFF4269A0);
  Color get urgent => warning;
  Color get moneyPositive => success;
  Color get moneyNegative => danger;
  Color get moneyOutstanding => warning;
  Color get focusRing => accent;
  Color get hoverSurface => hover;
  Color get selectedSurface => selected;

  static FlyColorScheme of(BuildContext context) =>
      Theme.of(context).extension<FlyColorScheme>()!;

  static FlyColorScheme resolve(FlyPaletteId id, Brightness brightness) {
    if (brightness == Brightness.dark && id == FlyPaletteId.flyDefault) {
      return const FlyColorScheme(
        primaryRail: Color(0xFF101C20),
        secondarySidebar: Color(0xFF202C33),
        canvas: Color(0xFF151E22),
        surface: Color(0xFF202C33),
        surfaceMuted: Color(0xFF29373D),
        selected: Color(0xFF2E4846),
        hover: Color(0xFF29373D),
        accent: Color(0xFFBFE2D5),
        divider: Color(0xFF3A4B52),
        textPrimary: Color(0xFFEFF4F5),
        textSecondary: Color(0xFFAFBEC5),
        danger: Color(0xFFE49A86),
        warning: Color(0xFFDCC18A),
        success: Color(0xFFBFE2D5),
      );
    }
    if (brightness == Brightness.dark) {
      if (id == FlyPaletteId.sageMist) {
        return const FlyColorScheme(
          primaryRail: Color(0xFF202823),
          secondarySidebar: Color(0xFF293330),
          canvas: Color(0xFF1A211F),
          surface: Color(0xFF252D2A),
          surfaceMuted: Color(0xFF2B363B),
          selected: Color(0xFF394737),
          hover: Color(0xFF343D38),
          accent: Color(0xFFBAC8B0),
          divider: Color(0xFF424E46),
          textPrimary: Color(0xFFECF0E9),
          textSecondary: Color(0xFFB0BCB6),
          danger: Color(0xFFDBABB0),
          warning: Color(0xFFD7BF9B),
          success: Color(0xFFA4C1B6),
        );
      }
      final accent = switch (id) {
        FlyPaletteId.flyDefault => const Color(0xFF8CAD73),
        FlyPaletteId.sageMist => const Color(0xFFBAC8B0),
        FlyPaletteId.warmSand => const Color(0xFFC59B65),
        FlyPaletteId.ocean => const Color(0xFF68A5B7),
        FlyPaletteId.forest => const Color(0xFF70A486),
        FlyPaletteId.clarity => const Color(0xFFB3A4EC),
        FlyPaletteId.mintCloud => const Color(0xFF83D8BE),
      };
      return FlyColorScheme(
        primaryRail: const Color(0xFF18191B),
        secondarySidebar: Color.alphaBlend(
          accent.withValues(alpha: .055),
          const Color(0xFF1C1D20),
        ),
        canvas: Color.alphaBlend(
          accent.withValues(alpha: .025),
          const Color(0xFF17181A),
        ),
        surface: const Color(0xFF202124),
        surfaceMuted: const Color(0xFF242528),
        selected: Color.alphaBlend(
          accent.withValues(alpha: .17),
          const Color(0xFF292B2F),
        ),
        hover: const Color(0xFF282A2E),
        accent: accent,
        divider: const Color(0xFF34363B),
        textPrimary: const Color(0xFFF1F2F4),
        textSecondary: const Color(0xFFA5A8AE),
        danger: const Color(0xFFD4777B),
        warning: const Color(0xFFE09B61),
        success: const Color(0xFF79A975),
      );
    }
    return switch (id) {
      FlyPaletteId.flyDefault => const FlyColorScheme(
        primaryRail: Color(0xFF203631),
        secondarySidebar: Color(0xFFF0F4F5),
        canvas: Color(0xFFF4F6F8),
        surface: Color(0xFFFFFFFF),
        surfaceMuted: Color(0xFFF0F4F5),
        selected: Color(0xFFDFEEE9),
        hover: Color(0xFFF0F4F5),
        accent: Color(0xFF23685D),
        divider: Color(0xFFE1E7EB),
        textPrimary: Color(0xFF202C36),
        textSecondary: Color(0xFF5F6F78),
        danger: Color(0xFFB15348),
        warning: Color(0xFF9C651F),
        success: Color(0xFF23685D),
      ),
      FlyPaletteId.sageMist => const FlyColorScheme(
        primaryRail: Color(0xFF97A791),
        secondarySidebar: Color(0xFFE7EBE4),
        canvas: Color(0xFFF2F1EB),
        surface: Color(0xFFFDFCF8),
        surfaceMuted: Color(0xFFE8EEF0),
        selected: Color(0xFFD7E1CF),
        hover: Color(0xFFF0ECE8),
        accent: Color(0xFF526951),
        divider: Color(0xFFD4DCD3),
        textPrimary: Color(0xFF27342F),
        textSecondary: Color(0xFF405448),
        danger: Color(0xFFA95F62),
        warning: Color(0xFF93683E),
        success: Color(0xFF4F776B),
      ),
      FlyPaletteId.warmSand => const FlyColorScheme(
        primaryRail: Color(0xFFDFC9AF),
        secondarySidebar: Color(0xFFF2E3D1),
        canvas: Color(0xFFF5EADD),
        surface: Color(0xFFFFFCF7),
        surfaceMuted: Color(0xFFF7EFE5),
        selected: Color(0xFFF1DFC5),
        hover: Color(0xFFFAF2E8),
        accent: Color(0xFFA77642),
        divider: Color(0xFFE6D6C4),
        textPrimary: Color(0xFF251D17),
        textSecondary: Color(0xFF7C7065),
        danger: Color(0xFFC06D66),
        warning: Color(0xFFC88A45),
        success: Color(0xFF748E61),
      ),
      FlyPaletteId.ocean => const FlyColorScheme(
        primaryRail: Color(0xFFC7DDE1),
        secondarySidebar: Color(0xFFE0EEF0),
        canvas: Color(0xFFEAF3F4),
        surface: Color(0xFFFBFEFE),
        surfaceMuted: Color(0xFFEDF5F6),
        selected: Color(0xFFD5E9ED),
        hover: Color(0xFFEAF4F6),
        accent: Color(0xFF397F91),
        divider: Color(0xFFD3E3E6),
        textPrimary: Color(0xFF162326),
        textSecondary: Color(0xFF67797D),
        danger: Color(0xFFC1696F),
        warning: Color(0xFFD08A4C),
        success: Color(0xFF5D917E),
      ),
      FlyPaletteId.forest => const FlyColorScheme(
        primaryRail: Color(0xFFC9D8CB),
        secondarySidebar: Color(0xFFE1EBE2),
        canvas: Color(0xFFEAF1EA),
        surface: Color(0xFFFCFEFB),
        surfaceMuted: Color(0xFFEEF4ED),
        selected: Color(0xFFD8E8D8),
        hover: Color(0xFFEDF4EC),
        accent: Color(0xFF4E7D60),
        divider: Color(0xFFD5E0D4),
        textPrimary: Color(0xFF18231B),
        textSecondary: Color(0xFF68766B),
        danger: Color(0xFFBB6B6B),
        warning: Color(0xFFCA8B4B),
        success: Color(0xFF568568),
      ),
      FlyPaletteId.clarity => const FlyColorScheme(
        primaryRail: Color(0xFFF8FAFC),
        secondarySidebar: Color(0xFFEDF1F7),
        canvas: Color(0xFFF5F7FB),
        surface: Color(0xFFFFFFFF),
        surfaceMuted: Color(0xFFF1F4F9),
        selected: Color(0xFFECE9F7),
        hover: Color(0xFFF0F2F8),
        accent: Color(0xFF493B82),
        divider: Color(0xFFE1E6EE),
        textPrimary: Color(0xFF25243B),
        textSecondary: Color(0xFF647083),
        danger: Color(0xFFB45B6C),
        warning: Color(0xFFAA7033),
        success: Color(0xFF087E74),
      ),
      FlyPaletteId.mintCloud => const FlyColorScheme(
        primaryRail: Color(0xFFF8FAFB),
        secondarySidebar: Color(0xFFEDF1F3),
        canvas: Color(0xFFF3F5F6),
        surface: Color(0xFFFFFFFF),
        surfaceMuted: Color(0xFFEEF2F3),
        selected: Color(0xFFDDF5EC),
        hover: Color(0xFFECF8F4),
        accent: Color(0xFF237B66),
        divider: Color(0xFFDDE4E7),
        textPrimary: Color(0xFF172529),
        textSecondary: Color(0xFF61747A),
        danger: Color(0xFFB76470),
        warning: Color(0xFFAA7444),
        success: Color(0xFF25836B),
      ),
    };
  }

  @override
  FlyColorScheme copyWith() => this;

  @override
  FlyColorScheme lerp(covariant FlyColorScheme? other, double t) {
    if (other == null) return this;
    Color blend(Color a, Color b) => Color.lerp(a, b, t)!;
    return FlyColorScheme(
      primaryRail: blend(primaryRail, other.primaryRail),
      secondarySidebar: blend(secondarySidebar, other.secondarySidebar),
      canvas: blend(canvas, other.canvas),
      surface: blend(surface, other.surface),
      surfaceMuted: blend(surfaceMuted, other.surfaceMuted),
      selected: blend(selected, other.selected),
      hover: blend(hover, other.hover),
      accent: blend(accent, other.accent),
      divider: blend(divider, other.divider),
      textPrimary: blend(textPrimary, other.textPrimary),
      textSecondary: blend(textSecondary, other.textSecondary),
      danger: blend(danger, other.danger),
      warning: blend(warning, other.warning),
      success: blend(success, other.success),
    );
  }
}

extension FlyThemeColors on BuildContext {
  FlyColorScheme get flyColors => FlyColorScheme.of(this);
}
