import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/backoffice/backoffice.dart';
import '../../repositories/backoffice/backoffice_repository.dart';
import '../../services/app_update/update_protected_dialog.dart';

/// Dialog admin: rettifica numero registro già assegnato.
///
/// Usa esclusivamente [BackofficeRepository.rectifyPracticeRegistryNumber].
/// Disclaimer: modifica gestionale, non registro ufficiale esterno.
Future<PracticeRegistryRectification?> showRectifyPracticeRegistryNumberDialog({
  required BuildContext context,
  required BackofficeRepository repository,
  required PracticeDossierId practiceDossierId,
  required int currentRegistryYear,
  required int currentRegistryNumber,
  required String? currentRegistryCode,
  String? studentFullName,
}) {
  return showUpdateProtectedDialog<PracticeRegistryRectification>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      return _RectifyPracticeRegistryDialog(
        repository: repository,
        practiceDossierId: practiceDossierId,
        currentRegistryYear: currentRegistryYear,
        currentRegistryNumber: currentRegistryNumber,
        currentRegistryCode: currentRegistryCode,
        studentFullName: studentFullName,
      );
    },
  );
}

class _RectifyPracticeRegistryDialog extends StatefulWidget {
  const _RectifyPracticeRegistryDialog({
    required this.repository,
    required this.practiceDossierId,
    required this.currentRegistryYear,
    required this.currentRegistryNumber,
    required this.currentRegistryCode,
    this.studentFullName,
  });

  final BackofficeRepository repository;
  final PracticeDossierId practiceDossierId;
  final int currentRegistryYear;
  final int currentRegistryNumber;
  final String? currentRegistryCode;
  final String? studentFullName;

  @override
  State<_RectifyPracticeRegistryDialog> createState() =>
      _RectifyPracticeRegistryDialogState();
}

class _RectifyPracticeRegistryDialogState
    extends State<_RectifyPracticeRegistryDialog> {
  final _numberCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();
  bool _submitting = false;
  bool _previewConfirmed = false;
  String? _localError;
  late int _selectedYear;

  @override
  void initState() {
    super.initState();
    _selectedYear = widget.currentRegistryYear;
  }

  @override
  void dispose() {
    _numberCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  int? get _parsedNumber => int.tryParse(_numberCtrl.text.trim());

  String? get _previewCode {
    final n = _parsedNumber;
    if (n == null || !isValidPracticeRegistryNumberInput(n)) return null;
    return formatPracticeRegistryCode(
      year: _selectedYear,
      number: n,
    );
  }

  bool get _canSubmit {
    final n = _parsedNumber;
    if (!isValidPracticeRegistryNumberInput(n)) return false;
    final sameAsCurrent = n == widget.currentRegistryNumber &&
        _selectedYear == widget.currentRegistryYear;
    if (sameAsCurrent) return false;
    if (_reasonCtrl.text.trim().length < 5) return false;
    if (!_previewConfirmed) return false;
    if (_submitting) return false;
    return true;
  }

  Future<void> _onConfirm() async {
    if (!_canSubmit) return;
    setState(() {
      _submitting = true;
      _localError = null;
    });
    try {
      final result = await widget.repository.rectifyPracticeRegistryNumber(
        practiceDossierId: widget.practiceDossierId,
        newRegistryNumber: _parsedNumber!,
        reason: _reasonCtrl.text.trim(),
        registryYear: _selectedYear,
      );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      final msg = e is StateError ? e.message : e.toString();
      setState(() {
        _submitting = false;
        _localError = msg;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentCode = (widget.currentRegistryCode != null &&
            widget.currentRegistryCode!.trim().isNotEmpty)
        ? widget.currentRegistryCode!
        : formatPracticeRegistryCode(
            year: widget.currentRegistryYear,
            number: widget.currentRegistryNumber,
          );
    final preview = _previewCode;
              final conflictHint = (_parsedNumber != null &&
            _parsedNumber == widget.currentRegistryNumber &&
            _selectedYear == widget.currentRegistryYear)
        ? 'Il nuovo numero coincide con quello attuale.'
        : null;

    return AlertDialog(
      key: const ValueKey('rectify-practice-registry-dialog'),
      title: const Text('Modifica numero registro'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.studentFullName != null &&
                  widget.studentFullName!.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    widget.studentFullName!,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              Text('Numero attuale: $currentCode'),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                key: const ValueKey('rectify-registry-year-field'),
                // ignore: deprecated_member_use
                value: _selectedYear,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Anno del registro',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final y in practiceRegistrySelectableYears())
                    DropdownMenuItem(value: y, child: Text('$y')),
                ],
                onChanged: _submitting
                    ? null
                    : (y) {
                        if (y == null) return;
                        setState(() {
                          _selectedYear = y;
                          _previewConfirmed = false;
                          _localError = null;
                        });
                      },
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('rectify-registry-number-field'),
                controller: _numberCtrl,
                enabled: !_submitting,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(5),
                ],
                decoration: const InputDecoration(
                  labelText: 'Nuovo numero',
                  hintText: 'Es. 12',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {
                  _previewConfirmed = false;
                  _localError = null;
                }),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('rectify-registry-reason-field'),
                controller: _reasonCtrl,
                enabled: !_submitting,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Motivazione della rettifica',
                  hintText: 'Obbligatoria (minimo 5 caratteri)',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() => _localError = null),
              ),
              if (conflictHint != null) ...[
                const SizedBox(height: 8),
                Text(
                  conflictHint,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              if (preview != null) ...[
                const SizedBox(height: 12),
                Text(
                  'Anteprima: $currentCode → $preview',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                CheckboxListTile(
                  key: const ValueKey('rectify-registry-preview-confirm'),
                  contentPadding: EdgeInsets.zero,
                  value: _previewConfirmed,
                  onChanged: _submitting
                      ? null
                      : (v) => setState(() => _previewConfirmed = v ?? false),
                  title: const Text(
                    'Confermo l’anteprima. Modifica solo gestionale, '
                    'non aggiorna registri ufficiali esterni.',
                  ),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
              ],
              if (_localError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _localError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              if (_submitting) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Annulla'),
        ),
        FilledButton(
          key: const ValueKey('rectify-registry-confirm-button'),
          onPressed: _canSubmit ? _onConfirm : null,
          child: const Text('Conferma rettifica'),
        ),
      ],
    );
  }
}
