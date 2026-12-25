import 'package:material_ui/material_ui.dart';

import '../../../core/theme/scenema_theme_config.dart';
import '../../../l10n/app_localizations.dart';

class ColorPickerSheet extends StatefulWidget {
  const ColorPickerSheet({super.key, required this.initialColor});

  final Color initialColor;

  static Future<Color?> show(
    BuildContext context, {
    required Color initialColor,
  }) {
    final colors = context.scenemaColors;
    return showModalBottomSheet<Color>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: colors.border),
      ),
      builder: (_) => ColorPickerSheet(initialColor: initialColor),
    );
  }

  @override
  State<ColorPickerSheet> createState() => _ColorPickerSheetState();
}

class _ColorPickerSheetState extends State<ColorPickerSheet> {
  static const double _minSaturation = 0.05;
  static const double _minLightness = 0.20;
  static const double _maxLightness = 0.80;

  late double _hue;
  late double _saturation;
  late double _lightness;
  Color? _exactColor;

  @override
  void initState() {
    super.initState();
    _applyColor(widget.initialColor);
  }

  void _applyColor(Color color) {
    final hsl = HSLColor.fromColor(color);
    _hue = hsl.hue.clamp(0.0, 360.0);
    _saturation = hsl.saturation.clamp(_minSaturation, 1.0);
    _lightness = hsl.lightness.clamp(_minLightness, _maxLightness);
    _exactColor = Color(color.toARGB32() | 0xFF000000);
  }

  Color get _selectedColor =>
      _exactColor ??
      HSLColor.fromAHSL(1.0, _hue, _saturation, _lightness).toColor();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.scenemaColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final previewColor = _selectedColor;
    final previewPalette = isDark
        ? ScenemaColors.dark(seedColor: previewColor)
        : ScenemaColors.light(seedColor: previewColor);

    final hueTrackColors = List<Color>.generate(
      7,
      (i) => HSLColor.fromAHSL(1.0, i * 60.0, _saturation, _lightness).toColor(),
    );
    final satTrackColors = <Color>[
      HSLColor.fromAHSL(1.0, _hue, _minSaturation, _lightness).toColor(),
      HSLColor.fromAHSL(1.0, _hue, 1.0, _lightness).toColor(),
    ];
    final lightTrackColors = <Color>[
      HSLColor.fromAHSL(1.0, _hue, _saturation, _minLightness).toColor(),
      HSLColor.fromAHSL(1.0, _hue, _saturation, 0.5).toColor(),
      HSLColor.fromAHSL(1.0, _hue, _saturation, _maxLightness).toColor(),
    ];

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: colors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              l10n.settingsThemeCustomPickerTitle,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: previewPalette.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: previewPalette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: previewColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: previewPalette.border),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.settingsThemePreview,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: previewPalette.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        ScenemaThemeConfig.toHexRgb(previewColor),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: previewPalette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: previewPalette.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: previewPalette.border),
                    ),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: <Widget>[
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              l10n.appName,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: previewPalette.textPrimary,
                              ),
                            ),
                            Text(
                              l10n.notesTitle,
                              style: TextStyle(
                                fontSize: 12,
                                color: previewPalette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: previewPalette.primary,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            l10n.actionSave,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: previewPalette.onPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _GradientSlider(
              sliderKey: const Key('color_picker_hue_slider'),
              label: l10n.settingsThemeHue,
              valueLabel: '${_hue.round()}°',
              value: _hue,
              min: 0.0,
              max: 360.0,
              trackColors: hueTrackColors,
              thumbColor: previewColor,
              onChanged: (value) => setState(() {
                _exactColor = null;
                _hue = value;
              }),
            ),
            const SizedBox(height: 12),
            _GradientSlider(
              sliderKey: const Key('color_picker_saturation_slider'),
              label: l10n.settingsThemeSaturation,
              valueLabel: '${(_saturation * 100).round()}%',
              value: _saturation,
              min: _minSaturation,
              max: 1.0,
              trackColors: satTrackColors,
              thumbColor: previewColor,
              onChanged: (value) => setState(() {
                _exactColor = null;
                _saturation = value;
              }),
            ),
            const SizedBox(height: 12),
            _GradientSlider(
              sliderKey: const Key('color_picker_lightness_slider'),
              label: l10n.settingsThemeLightness,
              valueLabel: '${(_lightness * 100).round()}%',
              value: _lightness,
              min: _minLightness,
              max: _maxLightness,
              trackColors: lightTrackColors,
              thumbColor: previewColor,
              onChanged: (value) => setState(() {
                _exactColor = null;
                _lightness = value;
              }),
            ),
            const SizedBox(height: 18),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                TextButton(
                  key: const Key('color_picker_reset_button'),
                  onPressed: () {
                    setState(() {
                      _applyColor(ScenemaThemeConfig.defaultSeedColor);
                    });
                  },
                  child: Text(l10n.settingsThemeReset),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(l10n.actionCancel),
                    ),
                    ElevatedButton(
                      key: const Key('color_picker_save_button'),
                      onPressed: () => Navigator.of(context).pop(_selectedColor),
                      child: Text(l10n.actionSave),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GradientSlider extends StatelessWidget {
  const _GradientSlider({
    required this.sliderKey,
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.trackColors,
    required this.thumbColor,
    required this.onChanged,
  });

  final Key sliderKey;
  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final List<Color> trackColors;
  final Color thumbColor;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
            ),
            Text(
              valueLabel,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 36,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              Container(
                height: 12,
                margin: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: colors.border),
                  gradient: LinearGradient(colors: trackColors),
                ),
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 12,
                  activeTrackColor: Colors.transparent,
                  inactiveTrackColor: Colors.transparent,
                  overlayColor: thumbColor.withValues(alpha: 0.18),
                  thumbColor: thumbColor,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 11,
                  ),
                ),
                child: Slider(
                  key: sliderKey,
                  value: value.clamp(min, max),
                  min: min,
                  max: max,
                  onChanged: onChanged,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
