import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/currencies.dart';
import '../../core/constants/payment_methods.dart';
import '../../core/utils/date_helpers.dart';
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
  bool prefillFullAmount = true,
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
      prefillFullAmount: prefillFullAmount,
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
    required this.prefillFullAmount,
  });

  final String title;
  final String subtitle;
  final int remainingMinor;
  final CurrencyConfig currency;
  final String confirmLabel;
  final bool prefillFullAmount;

  @override
  State<_RecordPaymentSheetBody> createState() =>
      _RecordPaymentSheetBodyState();
}

class _RecordPaymentSheetBodyState extends State<_RecordPaymentSheetBody> {
  late final TextEditingController _amountCtrl;
  final TextEditingController _noteCtrl = TextEditingController();
  PaymentMethod _method = PaymentMethod.blik;
  DateTime _paidAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(
      text: widget.prefillFullAmount ? _formatInput(widget.remainingMinor) : '',
    );
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  String _formatInput(int minor) => MoneyFormatter.formatInput(
    minor,
    decimalSeparator: widget.currency.decimalSeparator,
  );

  void _setAmount(int minor) {
    HapticFeedback.selectionClick();
    setState(() => _amountCtrl.text = _formatInput(minor));
  }

  Future<void> _selectDate() async {
    FocusScope.of(context).unfocus();
    final picked = await showDatePicker(
      context: context,
      helpText: 'Date received',
      initialDate: _paidAt,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (picked == null || !mounted) return;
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

  void _submit(int amount) {
    Navigator.of(context).pop(
      PaymentSheetResult(
        amountMinor: amount,
        method: _method,
        note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
        paidAt: _paidAt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final remaining = widget.remainingMinor;
    final balance = MoneyFormatter.format(remaining, widget.currency);
    final amount = MoneyFormatter.parseToMinorUnits(
      _amountCtrl.text,
      maxMinorUnits: remaining,
    );
    final isValid = amount != null && amount > 0;
    final helper = !isValid
        ? 'Outstanding balance · $balance'
        : amount == remaining
        ? 'This clears the balance.'
        : '${MoneyFormatter.format(remaining - amount, widget.currency)} left after payment';
    final minimum = MoneyFormatter.format(1, widget.currency);

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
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
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      selectAllOnFocus: true,
                      autofocus: !widget.prefillFullAmount,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                      decoration: InputDecoration(
                        labelText: 'Amount received',
                        suffixText: widget.currency.symbol,
                        helperText: helper,
                        helperMaxLines: 2,
                        errorMaxLines: 3,
                        errorText:
                            !isValid && _amountCtrl.text.trim().isNotEmpty
                            ? 'Enter $minimum to $balance with up to 2 decimal places.'
                            : null,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        ActionChip(
                          label: Text('Full · $balance'),
                          onPressed: () => _setAmount(remaining),
                        ),
                        if (remaining > 1)
                          ActionChip(
                            label: const Text('50%'),
                            onPressed: () =>
                                _setAmount(remaining ~/ 2 + remaining % 2),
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
                    TextField(
                      controller: _noteCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Note (optional)',
                        hintText: 'e.g. Transfer reference',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: _selectDate,
                      icon: const Icon(Icons.calendar_today_rounded, size: 18),
                      label: Text('Received ${DateHelpers.shortDate(_paidAt)}'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: isValid ? () => _submit(amount) : null,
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
