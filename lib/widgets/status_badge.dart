import 'package:flutter/material.dart';
import '../theme.dart';

enum BadgeTone { ok, similar, check, neutral }

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.label, {super.key, this.tone = BadgeTone.ok});
  final String label;
  final BadgeTone tone;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      BadgeTone.ok => (AppColors.mintBg, AppColors.primary),
      BadgeTone.similar => (AppColors.amberBg, AppColors.ink),
      BadgeTone.check => (AppColors.redBg, AppColors.red),
      BadgeTone.neutral => (AppColors.neutralBg, AppColors.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, color: fg, fontWeight: FontWeight.w600),
      ),
    );
  }
}
