import 'package:material_ui/material_ui.dart';

enum PurchaseCategory {
  cinema('cinema', 'Cinema & Movies', Icons.movie_rounded, Color(0xFF7C3AED)),
  food('food', 'Food & Dining', Icons.restaurant_rounded, Color(0xFFEA580C)),
  drinks('drinks', 'Drinks & Bar', Icons.local_bar_rounded, Color(0xFFDB2777)),
  tickets('tickets', 'Events & Tickets', Icons.confirmation_number_rounded, Color(0xFF2563EB)),
  trips('trips', 'Trips & Rides', Icons.directions_car_rounded, Color(0xFF0D9488)),
  shopping('shopping', 'Shopping', Icons.shopping_bag_rounded, Color(0xFF0284C7)),
  gifts('gifts', 'Gifts', Icons.card_giftcard_rounded, Color(0xFFE11D48)),
  bills('bills', 'Bills & Subs', Icons.receipt_long_rounded, Color(0xFF4F46E5)),
  other('other', 'Other', Icons.category_rounded, Color(0xFF64748B));

  const PurchaseCategory(this.id, this.label, this.icon, this.color);

  final String id;
  final String label;
  final IconData icon;
  final Color color;

  static PurchaseCategory fromId(String id) {
    return PurchaseCategory.values.firstWhere(
      (c) => c.id == id,
      orElse: () => PurchaseCategory.other,
    );
  }
}
