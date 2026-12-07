import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../theme.dart';

/// 피그마 로고 (assets/images/logo.png). 파일이 없으면 임시 아이콘을 보여 준다.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 28});
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.22),
        child: Image.asset(
          'assets/images/logo.png',
          width: size,
          height: size,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stack) =>
              Icon(Symbols.medication, size: size, color: AppColors.mint),
        ),
      );
}

/// 피그마 헤더: [로고] Nutrilense | 화면이름
class BrandTitle extends StatelessWidget {
  const BrandTitle(this.page, {super.key});
  final String page;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        const AppLogo(size: 28),
        const Gap(8),
        const Text('Nutrilense', style: TextStyle(fontWeight: FontWeight.bold)),
        Text('  |  $page', style: const TextStyle(fontSize: 15, color: AppColors.barMuted)),
      ]);
}
