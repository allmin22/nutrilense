import 'package:flutter/material.dart';
import '../theme.dart';

enum BadgeTone { ok, similar, check, neutral }

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.label, {super.key, this.tone = BadgeTone.ok, this.large = false});
  final String label;
  final BadgeTone tone;
  final bool large; // 리포트의 판정 라벨처럼 눈에 잘 띄어야 할 때
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      BadgeTone.ok => (AppColors.mintBg, AppColors.primary),
      BadgeTone.similar => (AppColors.amberBg, AppColors.ink),
      BadgeTone.check => (AppColors.redBg, AppColors.red),
      BadgeTone.neutral => (AppColors.neutralBg, AppColors.muted),
    };
    return Container(
      padding: large
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 5)
          : const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: large ? 14 : 11, color: fg, fontWeight: large ? FontWeight.bold : FontWeight.w600),
      ),
    );
  }
}
