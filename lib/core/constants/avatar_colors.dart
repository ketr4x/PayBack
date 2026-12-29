import 'package:material_ui/material_ui.dart';

const List<int> kAvatarColorValues = [
  0xFF059669, // Emerald
  0xFF2563EB, // Royal Blue
  0xFF7C3AED, // Violet
  0xFFEA580C, // Tangerine
  0xFF0D9488, // Teal
  0xFFDB2777, // Rose
  0xFF4F46E5, // Indigo
  0xFFD97706, // Amber
  0xFF0284C7, // Sky
  0xFFDC2626, // Crimson
];

Color avatarColorFromValue(int value) => Color(value);

String initialsFromName(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) {
    return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
  }
  return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
}
