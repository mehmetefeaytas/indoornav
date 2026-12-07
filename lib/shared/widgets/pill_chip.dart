/// Tam kontrollü seçim çipi.
///
/// Material `ChoiceChip`/`FilterChip` tema durumlarına göre etiket rengini
/// kaybedebiliyor (özellikle özel temalarda ve test ortamlarında). Bu bileşen
/// rengi, yazıyı ve seçili durumu açıkça yönetir.
library;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class PillChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;
  final Color? color;

  const PillChip({
    super.key,
    required this.label,
    this.icon,
    this.selected = false,
    this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final accent = color ?? AppTheme.primary;
    final fg = selected ? Colors.white : const Color(0xFF3D4C5C);
    return Material(
      color: selected ? accent : Colors.white,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: icon == null ? 12 : 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: selected ? accent : const Color(0xFFE0E6EF),
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: selected ? Colors.white : const Color(0xFF7C8A9A)),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
