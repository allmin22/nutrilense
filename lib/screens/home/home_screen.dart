import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../widgets/app_logo.dart';
import '../../theme.dart';
import '../../widgets/section_card.dart';
import '../analysis/start_upload.dart';

/// 피그마: 홈 대시보드
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  static const _checks = [
    '건강기능식품 신고 여부 (식약처 DB)',
    '인정 기능성 문구 대조 (인정 범위 내·강한 표현·인정 안 됨)',
    '질병·과장 표현 확인 (법령상 문제 될 수 있는 유형)',
    '심의필 번호 표기 여부',
    '섭취 시 주의사항 (식약처 DB)',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const BrandTitle('홈')),
      body: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
        // 휴대폰 캡처처럼 세로로 긴 업로드 칸 (실제 광고 이미지를 올리는 느낌)
        GestureDetector(
          onTap: () => startUpload(context),
          child: SectionCard(
            child: Column(children: [
              const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                AppLogo(size: 28),
                Gap(8),
                Text('Nutrilense',
                    style: TextStyle(color: AppColors.primary, fontSize: 20, fontWeight: FontWeight.bold)),
              ]),
              const Gap(12),
              Center(
              child: SizedBox(
                width: 220,
                child: AspectRatio(
                  aspectRatio: 3 / 4.6,
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.mintBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.5), width: 2),
                    ),
                    child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Symbols.add_photo_alternate, size: 56, color: AppColors.primary),
                      Gap(12),
                      Text('광고 캡처 이미지 올리기',
                          style: TextStyle(color: AppColors.ink, fontSize: 16, fontWeight: FontWeight.bold)),
                      Gap(4),
                      Text('화면을 탭하여 이미지 추가', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                    ]),
                  ),
                ),
              ),
              ),
            ]),
          ),
        ),
        SectionCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('광고 한 장으로', style: TextStyle(color: AppColors.muted, fontSize: 12)),
            const Text('Nutrilense가 확인하는 5가지',
                style: TextStyle(color: AppColors.ink, fontSize: 16, fontWeight: FontWeight.bold)),
            const Gap(8),
            for (var i = 0; i < _checks.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  CircleAvatar(
                    radius: 11,
                    backgroundColor: AppColors.primary,
                    child: Text('${i + 1}',
                        style: const TextStyle(color: Colors.white, fontSize: 11)),
                  ),
                  const Gap(10),
                  Expanded(
                    child: Text(_checks[i], style: const TextStyle(color: AppColors.body)),
                  ),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}
