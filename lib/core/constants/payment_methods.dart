import 'package:material_ui/material_ui.dart';

enum PaymentMethod {
  blik('blik', 'BLIK', Icons.bolt_rounded),
  bankTransfer('bank_transfer', 'Bank Transfer', Icons.account_balance_rounded),
  revolut('revolut', 'Revolut', Icons.currency_exchange_rounded),
  cash('cash', 'Cash', Icons.payments_rounded),
  card('card', 'Card / Tap', Icons.credit_card_rounded),
  other('other', 'Other', Icons.more_horiz_rounded);

  const PaymentMethod(this.id, this.label, this.icon);

  final String id;
  final String label;
  final IconData icon;

  static PaymentMethod fromId(String id) {
    return PaymentMethod.values.firstWhere(
      (m) => m.id == id,
      orElse: () => PaymentMethod.other,
    );
  }
}
