import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/currencies.dart';
import '../../core/constants/payment_methods.dart';
import '../../core/utils/money_formatter.dart';

class PaymentSheetResult {
  const PaymentSheetResult({
    required this.amountMinor,
    required this.method,
    this.note,
    required this.paidAt,
  });

  final int amountMinor;
  final PaymentMethod method;
  final String? note;
  final DateTime paidAt;
}

/// Reusable bottom sheet for recording a full/partial payment on a single share
/// OR recording a bulk FIFO repayment on a friend's profile.
Future<PaymentSheetResult?> showRecordPaymentSheet(
  BuildContext context, {
  required String title,
  required String subtitle,
  required int remainingMinor,
  required CurrencyConfig currency,
  String confirmLabel = 'Record Payment',
}) {
  return showModalBottomSheet<PaymentSheetResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _RecordPaymentSheetBody(
      title: title,
      subtitle: subtitle,
      remainingMinor: remainingMinor,
      currency: currency,
      confirmLabel: confirmLabel,
    ),
  );
}

class _RecordPaymentSheetBody extends StatefulWidget {
  const _RecordPaymentSheetBody({
    required this.title,
    required this.subtitle,
    required this.remainingMinor,
    required this.currency,
    required this.confirmLabel,
  });

  final String title;
  final String subtitle;
  final int remainingMinor;
  final CurrencyConfig currency;
  final String confirmLabel;

  @override
  State<_RecordPaymentSheetBody> createState() =>
      _RecordPaymentSheetBodyState();
}

class _RecordPaymentSheetBodyState extends State<_RecordPaymentSheetBody> {
  late final TextEditingController _amountCtrl;
  final TextEditingController _noteCtrl = TextEditingController();
  PaymentMethod _method = PaymentMethod.blik;
  DateTime _paidAt = DateTime.now();
  String? _error;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(
      text: MoneyFormatter.formatInput(
        widget.remainingMinor,
        decimalSeparator: widget.currency.decimalSeparator,
      ),
    );
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _setQuickFraction(double fraction) {
    HapticFeedback.selectionClick();
    final minor =
        (widget.remainingMinor * fraction).round().clamp(1, widget.remainingMinor);
    _amountCtrl.text = MoneyFormatter.formatInput(
      minor,
      decimalSeparator: widget.currency.decimalSeparator,
    );
    setState(() => _error = null);
  }

  void _submit() {
    final parsed = MoneyFormatter.parseToMinorUnits(_amountCtrl.text);
    if (parsed == null || parsed <= 0) {
      setState(() => _error = 'Enter a valid amount greater than 0.');
      return;
    }
    if (parsed > widget.remainingMinor) {
      setState(
        () => _error =
            'Amount exceeds remaining ${MoneyFormatter.format(widget.remainingMinor, widget.currency)}.',
      );
      return;
    }
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(
      PaymentSheetResult(
        amountMinor: parsed,
        method: _method,
        note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
        paidAt: _paidAt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.outline,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              widget.title,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              widget.subtitle,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _amountCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              autofocus: false,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
              decoration: InputDecoration(
                labelText: 'Amount received (${widget.currency.symbol})',
                errorText: _error,
                suffixText: widget.currency.symbol,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                ActionChip(
                  label: Text(
                    'Full (${MoneyFormatter.format(widget.remainingMinor, widget.currency)})',
                  ),
                  onPressed: () => _setQuickFraction(1.0),
                ),
                if (widget.remainingMinor >= 200)
                  ActionChip(
                    label: const Text('50%'),
                    onPressed: () => _setQuickFraction(0.5),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Payment method',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: PaymentMethod.values.map((m) {
                final selected = _method == m;
                return ChoiceChip(
                  selected: selected,
                  avatar: Icon(
                    m.icon,
                    size: 16,
                    color: selected
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).textTheme.bodySmall?.color,
                  ),
                  label: Text(m.label),
                  onSelected: (_) {
                    HapticFeedback.selectionClick();
                    setState(() => _method = m);
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _noteCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Note (optional)',
                      hintText: 'e.g. BLIK transfer',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _paidAt,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now().add(const Duration(days: 1)),
                    );
                    if (picked != null && mounted) {
                      setState(() {
                        _paidAt = DateTime(
                          picked.year,
                          picked.month,
                          picked.day,
                          _paidAt.hour,
                          _paidAt.minute,
                        );
                      });
                    }
                  },
                  icon: const Icon(Icons.calendar_today_rounded, size: 16),
                  label: Text('${_paidAt.day}/${_paidAt.month}'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.check_circle_rounded),
                label: Text(widget.confirmLabel),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
