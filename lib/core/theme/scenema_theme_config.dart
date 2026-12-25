import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class ThemeColorPreset {
  const ThemeColorPreset({
    required this.id,
    required this.nameEn,
    required this.nameId,
    required this.seedColor,
  });

  final String id;
  final String nameEn;
  final String nameId;
  final Color seedColor;

  String localizedName(String languageCode) =>
      languageCode == 'id' ? nameId : nameEn;
}

class ScenemaThemeConfig {
  const ScenemaThemeConfig._();

  static const Color defaultSeedColor = Color(0xFF5B4FE0);
  static const Color _darkInk = Color(0xFF110F1D);
  static const Color _pureWhite = Color(0xFFFFFFFF);

  static const List<ThemeColorPreset> presets = <ThemeColorPreset>[
    ThemeColorPreset(
      id: 'lumi_lavender',
      nameEn: 'Lumi Lavender',
      nameId: 'Lumi Lavender',
      seedColor: Color(0xFF5B4FE0),
    ),
    ThemeColorPreset(
      id: 'sakura_blossom',
      nameEn: 'Sakura',
      nameId: 'Sakura',
      seedColor: Color(0xFFD94B7C),
    ),
    ThemeColorPreset(
      id: 'matcha_sage',
      nameEn: 'Matcha',
      nameId: 'Matcha',
      seedColor: Color(0xFF2E8B57),
    ),
    ThemeColorPreset(
      id: 'ocean_mist',
      nameEn: 'Ocean',
      nameId: 'Ocean',
      seedColor: Color(0xFF2563EB),
    ),
    ThemeColorPreset(
      id: 'sunset_coral',
      nameEn: 'Sunset Coral',
      nameId: 'Sunset Coral',
      seedColor: Color(0xFFE05A3A),
    ),
    ThemeColorPreset(
      id: 'honey_amber',
      nameEn: 'Honey Amber',
      nameId: 'Honey Amber',
      seedColor: Color(0xFFB8720A),
    ),
    ThemeColorPreset(
      id: 'berry_plum',
      nameEn: 'Berry Plum',
      nameId: 'Berry Plum',
      seedColor: Color(0xFF8E3B96),
    ),
    ThemeColorPreset(
      id: 'slate_ink',
      nameEn: 'Slate Ink',
      nameId: 'Slate Ink',
      seedColor: Color(0xFF475569),
    ),
  ];

  static bool isPreset(Color color) {
    final argb = color.toARGB32();
    return presets.any((preset) => preset.seedColor.toARGB32() == argb);
  }

  static ThemeColorPreset? findPreset(Color color) {
    final argb = color.toARGB32();
    for (final preset in presets) {
      if (preset.seedColor.toARGB32() == argb) {
        return preset;
      }
    }
    return null;
  }

  static String toHexRgb(Color color) {
    final rgb = color.toARGB32() & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  static double _linearizeChannel(double channel) {
    return channel <= 0.03928
        ? channel / 12.92
        : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  }

  static double relativeLuminance(Color color) {
    final r = _linearizeChannel(color.r);
    final g = _linearizeChannel(color.g);
    final b = _linearizeChannel(color.b);
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  }

  static double contrastRatio(Color a, Color b) {
    final lumA = relativeLuminance(a);
    final lumB = relativeLuminance(b);
    final lighter = math.max(lumA, lumB);
    final darker = math.min(lumA, lumB);
    return (lighter + 0.05) / (darker + 0.05);
  }

  static Color ensureContrast(
    Color fg,
    Color bg,
    double minRatio, {
    required bool darken,
  }) {
    var hsl = HSLColor.fromColor(fg);
    var current = fg;
    for (var i = 0; i < 60 && contrastRatio(current, bg) < minRatio; i++) {
      final nextLightness = (hsl.lightness + (darken ? -0.02 : 0.02))
          .clamp(0.02, 0.98);
      if (nextLightness == hsl.lightness) {
        break;
      }
      hsl = hsl.withLightness(nextLightness);
      current = hsl.toColor();
    }
    return current;
  }

  static Color ensureContrastAgainstAll(
    Color fg,
    List<Color> backgrounds,
    double minRatio, {
    required bool darken,
  }) {
    var current = fg;
    for (final bg in backgrounds) {
      current = ensureContrast(current, bg, minRatio, darken: darken);
    }
    return current;
  }

  static Color pickReadableInk(Color background) {
    return contrastRatio(_pureWhite, background) >=
            contrastRatio(_darkInk, background)
        ? _pureWhite
        : _darkInk;
  }
}

@immutable
class ScenemaColors extends ThemeExtension<ScenemaColors> {
  const ScenemaColors({
    required this.background,
    required this.surface,
    required this.elevatedSurface,
    required this.highlightContainer,
    required this.border,
    required this.primary,
    required this.onPrimary,
    required this.textPrimary,
    required this.textSecondary,
    required this.ratingStar,
    required this.ratingPillBg,
    required this.ratingPillFg,
    required this.danger,
    required this.statusWatched,
    required this.statusWatching,
    required this.statusWantToWatch,
    required this.statusUpcoming,
    required this.statusWatchedBg,
    required this.statusWatchedFg,
    required this.statusWatchingBg,
    required this.statusWatchingFg,
    required this.statusWantToWatchBg,
    required this.statusWantToWatchFg,
    required this.statusUpcomingBg,
    required this.statusUpcomingFg,
  });

  final Color background;
  final Color surface;
  final Color elevatedSurface;
  final Color highlightContainer;
  final Color border;
  final Color primary;
  final Color onPrimary;
  final Color textPrimary;
  final Color textSecondary;
  final Color ratingStar;
  final Color ratingPillBg;
  final Color ratingPillFg;
  final Color danger;
  final Color statusWatched;
  final Color statusWatching;
  final Color statusWantToWatch;
  final Color statusUpcoming;
  final Color statusWatchedBg;
  final Color statusWatchedFg;
  final Color statusWatchingBg;
  final Color statusWatchingFg;
  final Color statusWantToWatchBg;
  final Color statusWantToWatchFg;
  final Color statusUpcomingBg;
  final Color statusUpcomingFg;

  factory ScenemaColors.light({
    Color seedColor = ScenemaThemeConfig.defaultSeedColor,
  }) {
    final isDefault =
        seedColor.toARGB32() == ScenemaThemeConfig.defaultSeedColor.toARGB32();
    final seedHsl = HSLColor.fromColor(seedColor);
    final hue = seedHsl.hue;
    final tintSat = seedHsl.saturation < 0.08
        ? seedHsl.saturation * 0.5
        : seedHsl.saturation.clamp(0.18, 0.72);

    final Color background;
    final Color surface = const Color(0xFFFFFFFF);
    final Color elevatedSurface;
    final Color highlightContainer;
    final Color border;
    final Color primary;
    final Color onPrimary = const Color(0xFFFFFFFF);
    final Color textPrimary;
    final Color textSecondary;
    final Color ratingStar = const Color(0xFFC48200);
    final Color ratingPillBg = const Color(0xFFFFD166);
    final Color ratingPillFg = const Color(0xFF1E1B3A);
    final Color danger;

    if (isDefault) {
      background = const Color(0xFFECEBFF);
      elevatedSurface = const Color(0xFFF5F4FF);
      highlightContainer = const Color(0xFFCFCBFF);
      border = const Color(0xFFD9D6F2);
      primary = const Color(0xFF5B4FE0);
      textPrimary = const Color(0xFF1E1B3A);
      textSecondary = const Color(0xFF3E3863);
      danger = const Color(0xFFC62839);
    } else {
      background = HSLColor.fromAHSL(
        1,
        hue,
        (tintSat * 0.75).clamp(0.0, 0.85),
        0.96,
      ).toColor();
      elevatedSurface = HSLColor.fromAHSL(
        1,
        hue,
        (tintSat * 0.60).clamp(0.0, 0.75),
        0.94,
      ).toColor();
      highlightContainer = HSLColor.fromAHSL(
        1,
        hue,
        (tintSat * 0.70).clamp(0.0, 0.85),
        0.89,
      ).toColor();
      border = HSLColor.fromAHSL(
        1,
        hue,
        (tintSat * 0.42).clamp(0.0, 0.55),
        0.85,
      ).toColor();

      var basePrimary = seedHsl
          .withLightness(seedHsl.lightness.clamp(0.28, 0.52))
          .toColor();
      primary = ScenemaThemeConfig.ensureContrast(
        basePrimary,
        onPrimary,
        4.6,
        darken: true,
      );

      textPrimary = ScenemaThemeConfig.ensureContrastAgainstAll(
        HSLColor.fromAHSL(
          1,
          hue,
          (tintSat * 0.42).clamp(0.0, 0.38),
          0.16,
        ).toColor(),
        <Color>[background, surface, elevatedSurface, highlightContainer],
        7.0,
        darken: true,
      );
      textSecondary = ScenemaThemeConfig.ensureContrastAgainstAll(
        HSLColor.fromAHSL(
          1,
          hue,
          (tintSat * 0.35).clamp(0.0, 0.30),
          0.33,
        ).toColor(),
        <Color>[background, surface, elevatedSurface, highlightContainer],
        4.6,
        darken: true,
      );
      danger = ScenemaThemeConfig.ensureContrast(
        const Color(0xFFC62839),
        surface,
        4.6,
        darken: true,
      );
    }

    const statusWatchedBg = Color(0xFFDDF5E8);
    const statusWatchedFg = Color(0xFF145C39);
    const statusWatchingBg = Color(0xFFFFEFC7);
    const statusWatchingFg = Color(0xFF6B4800);
    final statusWantToWatchBg = highlightContainer;
    final statusWantToWatchFg = ScenemaThemeConfig.ensureContrast(
      textPrimary,
      statusWantToWatchBg,
      4.6,
      darken: true,
    );
    const statusUpcomingBg = Color(0xFFDDF1FF);
    const statusUpcomingFg = Color(0xFF104F7D);

    return ScenemaColors(
      background: background,
      surface: surface,
      elevatedSurface: elevatedSurface,
      highlightContainer: highlightContainer,
      border: border,
      primary: primary,
      onPrimary: onPrimary,
      textPrimary: textPrimary,
      textSecondary: textSecondary,
      ratingStar: ratingStar,
      ratingPillBg: ratingPillBg,
      ratingPillFg: ratingPillFg,
      danger: danger,
      statusWatched: const Color(0xFF1E8E5A),
      statusWatching: const Color(0xFFC48200),
      statusWantToWatch: primary,
      statusUpcoming: const Color(0xFF1F78B4),
      statusWatchedBg: statusWatchedBg,
      statusWatchedFg: statusWatchedFg,
      statusWatchingBg: statusWatchingBg,
      statusWatchingFg: statusWatchingFg,
      statusWantToWatchBg: statusWantToWatchBg,
      statusWantToWatchFg: statusWantToWatchFg,
      statusUpcomingBg: statusUpcomingBg,
      statusUpcomingFg: statusUpcomingFg,
    );
  }

  factory ScenemaColors.dark({
    Color seedColor = ScenemaThemeConfig.defaultSeedColor,
  }) {
    final seedHsl = HSLColor.fromColor(seedColor);
    final hue = seedHsl.hue;
    final isNeutral = seedHsl.saturation < 0.08;
    final tintSat = isNeutral
        ? seedHsl.saturation * 0.5
        : seedHsl.saturation.clamp(0.16, 0.42);

    final background = HSLColor.fromAHSL(
      1,
      hue,
      (tintSat * 0.65).clamp(0.0, 0.30),
      0.06,
    ).toColor();
    final surface = HSLColor.fromAHSL(
      1,
      hue,
      (tintSat * 0.60).clamp(0.0, 0.28),
      0.11,
    ).toColor();
    final elevatedSurface = HSLColor.fromAHSL(
      1,
      hue,
      (tintSat * 0.55).clamp(0.0, 0.26),
      0.15,
    ).toColor();
    final highlightContainer = HSLColor.fromAHSL(
      1,
      hue,
      (tintSat * 0.55).clamp(0.0, 0.28),
      0.19,
    ).toColor();
    final border = HSLColor.fromAHSL(
      1,
      hue,
      (tintSat * 0.50).clamp(0.0, 0.24),
      0.24,
    ).toColor();

    // Tone primary up so it stays legible against dark surfaces and pairs
    // cleanly with dark ink (Material 3 dark accent convention).
    final primarySat = isNeutral
        ? seedHsl.saturation.clamp(0.0, 0.12)
        : seedHsl.saturation.clamp(0.35, 0.80);
    var primary = HSLColor.fromAHSL(1, hue, primarySat, 0.68).toColor();
    const onPrimary = Color(0xFF110F1D);
    primary = ScenemaThemeConfig.ensureContrast(
      primary,
      surface,
      4.6,
      darken: false,
    );
    primary = ScenemaThemeConfig.ensureContrast(
      primary,
      onPrimary,
      4.6,
      darken: false,
    );

    final textPrimary = ScenemaThemeConfig.ensureContrastAgainstAll(
      HSLColor.fromAHSL(
        1,
        hue,
        (tintSat * 0.30).clamp(0.0, 0.14),
        0.96,
      ).toColor(),
      <Color>[background, surface, elevatedSurface, highlightContainer],
      7.0,
      darken: false,
    );
    final textSecondary = ScenemaThemeConfig.ensureContrastAgainstAll(
      HSLColor.fromAHSL(
        1,
        hue,
        (tintSat * 0.35).clamp(0.0, 0.16),
        0.72,
      ).toColor(),
      <Color>[background, surface, elevatedSurface, highlightContainer],
      4.6,
      darken: false,
    );
    final danger = ScenemaThemeConfig.ensureContrast(
      const Color(0xFFFF7B8A),
      surface,
      4.6,
      darken: false,
    );

    const statusWatchedBg = Color(0xFF17382A);
    const statusWatchedFg = Color(0xFF8BE2B5);
    const statusWatchingBg = Color(0xFF3A2E12);
    const statusWatchingFg = Color(0xFFFFD877);
    final statusWantToWatchBg = highlightContainer;
    final statusWantToWatchFg = ScenemaThemeConfig.ensureContrast(
      primary,
      statusWantToWatchBg,
      4.6,
      darken: false,
    );
    const statusUpcomingBg = Color(0xFF152E42);
    const statusUpcomingFg = Color(0xFF8FD0FF);

    return ScenemaColors(
      background: background,
      surface: surface,
      elevatedSurface: elevatedSurface,
      highlightContainer: highlightContainer,
      border: border,
      primary: primary,
      onPrimary: onPrimary,
      textPrimary: textPrimary,
      textSecondary: textSecondary,
      ratingStar: const Color(0xFFFFD166),
      ratingPillBg: const Color(0xFFFFD166),
      ratingPillFg: const Color(0xFF1E1B3A),
      danger: danger,
      statusWatched: const Color(0xFF55D194),
      statusWatching: const Color(0xFFFFD166),
      statusWantToWatch: primary,
      statusUpcoming: const Color(0xFF69BFFF),
      statusWatchedBg: statusWatchedBg,
      statusWatchedFg: statusWatchedFg,
      statusWatchingBg: statusWatchingBg,
      statusWatchingFg: statusWatchingFg,
      statusWantToWatchBg: statusWantToWatchBg,
      statusWantToWatchFg: statusWantToWatchFg,
      statusUpcomingBg: statusUpcomingBg,
      statusUpcomingFg: statusUpcomingFg,
    );
  }

  @override
  ScenemaColors copyWith({
    Color? background,
    Color? surface,
    Color? elevatedSurface,
    Color? highlightContainer,
    Color? border,
    Color? primary,
    Color? onPrimary,
    Color? textPrimary,
    Color? textSecondary,
    Color? ratingStar,
    Color? ratingPillBg,
    Color? ratingPillFg,
    Color? danger,
    Color? statusWatched,
    Color? statusWatching,
    Color? statusWantToWatch,
    Color? statusUpcoming,
    Color? statusWatchedBg,
    Color? statusWatchedFg,
    Color? statusWatchingBg,
    Color? statusWatchingFg,
    Color? statusWantToWatchBg,
    Color? statusWantToWatchFg,
    Color? statusUpcomingBg,
    Color? statusUpcomingFg,
  }) {
    return ScenemaColors(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      elevatedSurface: elevatedSurface ?? this.elevatedSurface,
      highlightContainer: highlightContainer ?? this.highlightContainer,
      border: border ?? this.border,
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      ratingStar: ratingStar ?? this.ratingStar,
      ratingPillBg: ratingPillBg ?? this.ratingPillBg,
      ratingPillFg: ratingPillFg ?? this.ratingPillFg,
      danger: danger ?? this.danger,
      statusWatched: statusWatched ?? this.statusWatched,
      statusWatching: statusWatching ?? this.statusWatching,
      statusWantToWatch: statusWantToWatch ?? this.statusWantToWatch,
      statusUpcoming: statusUpcoming ?? this.statusUpcoming,
      statusWatchedBg: statusWatchedBg ?? this.statusWatchedBg,
      statusWatchedFg: statusWatchedFg ?? this.statusWatchedFg,
      statusWatchingBg: statusWatchingBg ?? this.statusWatchingBg,
      statusWatchingFg: statusWatchingFg ?? this.statusWatchingFg,
      statusWantToWatchBg: statusWantToWatchBg ?? this.statusWantToWatchBg,
      statusWantToWatchFg: statusWantToWatchFg ?? this.statusWantToWatchFg,
      statusUpcomingBg: statusUpcomingBg ?? this.statusUpcomingBg,
      statusUpcomingFg: statusUpcomingFg ?? this.statusUpcomingFg,
    );
  }

  @override
  ScenemaColors lerp(ThemeExtension<ScenemaColors>? other, double t) {
    if (other is! ScenemaColors) {
      return this;
    }
    return ScenemaColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      elevatedSurface: Color.lerp(elevatedSurface, other.elevatedSurface, t)!,
      highlightContainer:
          Color.lerp(highlightContainer, other.highlightContainer, t)!,
      border: Color.lerp(border, other.border, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      ratingStar: Color.lerp(ratingStar, other.ratingStar, t)!,
      ratingPillBg: Color.lerp(ratingPillBg, other.ratingPillBg, t)!,
      ratingPillFg: Color.lerp(ratingPillFg, other.ratingPillFg, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      statusWatched: Color.lerp(statusWatched, other.statusWatched, t)!,
      statusWatching: Color.lerp(statusWatching, other.statusWatching, t)!,
      statusWantToWatch:
          Color.lerp(statusWantToWatch, other.statusWantToWatch, t)!,
      statusUpcoming: Color.lerp(statusUpcoming, other.statusUpcoming, t)!,
      statusWatchedBg: Color.lerp(statusWatchedBg, other.statusWatchedBg, t)!,
      statusWatchedFg: Color.lerp(statusWatchedFg, other.statusWatchedFg, t)!,
      statusWatchingBg:
          Color.lerp(statusWatchingBg, other.statusWatchingBg, t)!,
      statusWatchingFg:
          Color.lerp(statusWatchingFg, other.statusWatchingFg, t)!,
      statusWantToWatchBg:
          Color.lerp(statusWantToWatchBg, other.statusWantToWatchBg, t)!,
      statusWantToWatchFg:
          Color.lerp(statusWantToWatchFg, other.statusWantToWatchFg, t)!,
      statusUpcomingBg:
          Color.lerp(statusUpcomingBg, other.statusUpcomingBg, t)!,
      statusUpcomingFg:
          Color.lerp(statusUpcomingFg, other.statusUpcomingFg, t)!,
    );
  }
}

extension ScenemaColorsContext on BuildContext {
  ScenemaColors get scenemaColors =>
      Theme.of(this).extension<ScenemaColors>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? ScenemaColors.dark()
          : ScenemaColors.light());
}
