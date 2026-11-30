import 'package:flutter/material.dart';

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.child, this.borderColor, this.margin});
  final Widget child;
  final Color? borderColor;
  final EdgeInsetsGeometry? margin;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: margin ?? const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: borderColor == null ? null : Border.all(color: borderColor!),
        ),
        child: child,
      );
}

