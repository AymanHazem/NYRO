import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/nyro_theme.dart';
import '../../../../core/theme/nyro_tokens.dart';
import '../../../../core/utils/formatters.dart';

Future<void> showSpeedPickerSheet({
  required BuildContext context,
  required double currentSpeed,
  required Future<void> Function(double speed) onChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    builder: (_) =>
        _SpeedPickerSheet(initialSpeed: currentSpeed, onChanged: onChanged),
  );
}

class _SpeedPickerSheet extends StatefulWidget {
  const _SpeedPickerSheet({
    required this.initialSpeed,
    required this.onChanged,
  });

  final double initialSpeed;
  final Future<void> Function(double speed) onChanged;

  @override
  State<_SpeedPickerSheet> createState() => _SpeedPickerSheetState();
}

class _SpeedPickerSheetState extends State<_SpeedPickerSheet> {
  late double _speed;

  @override
  void initState() {
    super.initState();
    _speed = AppConstants.normalizePlaybackSpeed(widget.initialSpeed);
  }

  void _updateSpeed(double value) {
    final snapped = AppConstants.normalizePlaybackSpeed(value);
    setState(() => _speed = snapped);
    widget.onChanged(snapped);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final textTheme = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          NyroSpacing.lg,
          NyroSpacing.xxs,
          NyroSpacing.lg,
          NyroSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Playback speed', style: textTheme.titleLarge),
                ),
                TextButton(
                  onPressed: () =>
                      _updateSpeed(AppConstants.defaultPlaybackSpeed),
                  child: const Text('Reset 1.0x'),
                ),
              ],
            ),
            const SizedBox(height: NyroSpacing.xs),
            Center(
              child: Text(
                formatSpeed(_speed),
                style: textTheme.headlineLarge
                    ?.merge(NyroTheme.displayTabularStyle)
                    .copyWith(color: tokens.accentSoft),
              ),
            ),
            Semantics(
              label: 'Playback speed',
              child: Slider(
                value: _speed.clamp(
                  AppConstants.minPlaybackSpeed,
                  AppConstants.maxPlaybackSpeed,
                ),
                min: AppConstants.minPlaybackSpeed,
                max: AppConstants.maxPlaybackSpeed,
                divisions: AppConstants.speedPresets.length - 1,
                semanticFormatterCallback: formatSpeed,
                onChanged: _updateSpeed,
              ),
            ),
            const SizedBox(height: NyroSpacing.xs),
            Wrap(
              spacing: NyroSpacing.xs,
              runSpacing: NyroSpacing.xs,
              children: [
                for (final preset in AppConstants.speedPresets)
                  ChoiceChip(
                    label: Text(
                      formatSpeed(preset),
                      style: NyroTheme.tabularStyle,
                    ),
                    selected: (_speed - preset).abs() < 0.01,
                    onSelected: (_) => _updateSpeed(preset),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
