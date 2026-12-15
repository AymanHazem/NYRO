import 'package:material_ui/material_ui.dart';

import '../../core/errors/app_failure.dart';
import '../../core/logging/app_logger.dart';
import '../../core/utils/text_direction_utils.dart';

/// Reusable single-field dialog handling bidi direction, validation, and
/// duplicate-submit protection for track rename and playlist create/rename.
class NyroTextInputDialog<T> extends StatefulWidget {
  const NyroTextInputDialog({
    super.key,
    required this.title,
    required this.labelText,
    required this.confirmLabel,
    required this.emptyErrorText,
    required this.genericErrorText,
    required this.onSubmit,
    this.initialValue = '',
    this.hintText,
    this.textCapitalization = TextCapitalization.none,
  });

  final String title;
  final String labelText;
  final String confirmLabel;
  final String emptyErrorText;
  final String genericErrorText;
  final String initialValue;
  final String? hintText;
  final TextCapitalization textCapitalization;
  final Future<T> Function(String trimmedValue) onSubmit;

  @override
  State<NyroTextInputDialog<T>> createState() => _NyroTextInputDialogState<T>();
}

class _NyroTextInputDialogState<T> extends State<NyroTextInputDialog<T>> {
  late final TextEditingController _controller;
  String? _errorText;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _errorText = widget.emptyErrorText);
      return;
    }

    setState(() {
      _errorText = null;
      _submitting = true;
    });

    try {
      final result = await widget.onSubmit(trimmed);
      if (mounted) {
        Navigator.pop(context, result);
      }
    } on ValidationFailure catch (e) {
      if (mounted) {
        setState(() {
          _errorText = e.message;
          _submitting = false;
        });
      }
    } catch (e, st) {
      AppLogger.error('NyroTextInputDialog', 'Submit failed', e, st);
      if (mounted) {
        setState(() {
          _errorText = widget.genericErrorText;
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final fallbackDirection = Directionality.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: ValueListenableBuilder<TextEditingValue>(
        valueListenable: _controller,
        builder: (context, value, _) {
          return TextField(
            controller: _controller,
            autofocus: true,
            textDirection: resolveTextDirection(
              value.text,
              fallback: fallbackDirection,
            ),
            textCapitalization: widget.textCapitalization,
            textInputAction: TextInputAction.done,
            onChanged: (_) {
              if (_errorText != null) {
                setState(() => _errorText = null);
              }
            },
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: widget.labelText,
              hintText: widget.hintText,
              errorText: _errorText,
            ),
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
