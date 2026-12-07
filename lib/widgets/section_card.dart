import 'package:flutter/material.dart';
import '../theme.dart';

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.child, this.borderColor, this.margin, this.color});
  final Widget child;
  final Color? borderColor;
  final Color? color; // 기본 흰색
  final EdgeInsetsGeometry? margin;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: margin ?? const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color ?? AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: borderColor == null
              ? Border.all(color: AppColors.cardLine)
              : Border.all(color: borderColor!, width: 1.5),
        ),
        child: child,
      );
}

