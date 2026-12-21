import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';

class RatingPickerResult {
  const RatingPickerResult(this.value);

  final double? value;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RatingPickerResult && other.value == value;
  }

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'RatingPickerResult($value)';
}

class RatingPickerSheet extends StatefulWidget {
  const RatingPickerSheet({super.key, this.initialRating});

  final double? initialRating;

  static Future<RatingPickerResult?> show(
    BuildContext context, {
    double? initialRating,
  }) {
    return showModalBottomSheet<RatingPickerResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: AppColors.border),
      ),
      builder: (sheetContext) => RatingPickerSheet(initialRating: initialRating),
    );
  }

  @override
  State<RatingPickerSheet> createState() => _RatingPickerSheetState();
}

class _RatingPickerSheetState extends State<RatingPickerSheet> {
  static const double _minRating = 0.5;
  static const double _maxRating = 10.0;
  static const double _step = 0.5;
  static const int _divisions = 19;
  static const double _defaultRating = 7.0;

  late double _selectedRating;

  @override
  void initState() {
    super.initState();
    _selectedRating = _normalizeRating(widget.initialRating ?? _defaultRating);
  }

  static double _normalizeRating(double value) {
    final clamped = value.clamp(_minRating, _maxRating);
    return (clamped * 2).round() / 2;
  }

  void _stepBy(double delta) {
    final next = _normalizeRating(_selectedRating + delta);
    if (next == _selectedRating) {
      return;
    }
    setState(() {
      _selectedRating = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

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
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              l10n.entryFieldRating,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                const Icon(
                  Icons.star_rounded,
                  size: 30,
                  color: AppColors.ratingStar,
                ),
                const SizedBox(width: 8),
                Text(
                  '${_selectedRating.toStringAsFixed(1)} / 10',
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                IconButton.outlined(
                  key: const Key('rating_decrement_button'),
                  tooltip: '−0.5',
                  onPressed: _selectedRating <= _minRating
                      ? null
                      : () => _stepBy(-_step),
                  style: IconButton.styleFrom(
                    side: const BorderSide(color: AppColors.border),
                    foregroundColor: AppColors.textPrimary,
                  ),
                  icon: const Icon(Icons.remove_rounded, size: 20),
                ),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: AppColors.ratingStar,
                      inactiveTrackColor: AppColors.elevatedSurface,
                      thumbColor: AppColors.ratingStar,
                      overlayColor: AppColors.ratingStar.withValues(alpha: 0.16),
                      tickMarkShape: const RoundSliderTickMarkShape(
                        tickMarkRadius: 1.5,
                      ),
                      activeTickMarkColor: AppColors.background.withValues(
                        alpha: 0.4,
                      ),
                      inactiveTickMarkColor: AppColors.border,
                    ),
                    child: Slider(
                      key: const Key('rating_slider'),
                      min: _minRating,
                      max: _maxRating,
                      divisions: _divisions,
                      value: _selectedRating,
                      label: _selectedRating.toStringAsFixed(1),
                      onChanged: (value) {
                        setState(() {
                          _selectedRating = _normalizeRating(value);
                        });
                      },
                    ),
                  ),
                ),
                IconButton.outlined(
                  key: const Key('rating_increment_button'),
                  tooltip: '+0.5',
                  onPressed: _selectedRating >= _maxRating
                      ? null
                      : () => _stepBy(_step),
                  style: IconButton.styleFrom(
                    side: const BorderSide(color: AppColors.border),
                    foregroundColor: AppColors.textPrimary,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 20),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 52),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    '0.5',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Text(
                    '10.0',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.center,
              child: TextButton.icon(
                key: const Key('rating_clear_button'),
                onPressed: () =>
                    Navigator.of(context).pop(const RatingPickerResult(null)),
                icon: const Icon(Icons.star_outline_rounded, size: 18),
                label: Text(l10n.detailNotRated),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    key: const Key('rating_cancel_button'),
                    onPressed: () => Navigator.of(context).pop(null),
                    child: Text(l10n.actionCancel),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    key: const Key('rating_save_button'),
                    onPressed: () => Navigator.of(
                      context,
                    ).pop(RatingPickerResult(_selectedRating)),
                    child: Text(l10n.actionSave),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
