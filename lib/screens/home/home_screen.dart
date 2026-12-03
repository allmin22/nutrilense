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
    '질병 예방·치료 관련 표현 확인',
    '심의필 번호 표기 여부',
    '섭취 시 주의사항 (식약처 DB)',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const BrandTitle('홈')),
      body: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
        GestureDetector(
          onTap: () => startUpload(context),
          child: const SectionCard(
            child: Column(children: [
              Gap(24),
              Icon(Symbols.add_photo_alternate, size: 48, color: AppColors.primary),
              Gap(8),
              Text('광고 캡처 이미지 올리기',
                  style: TextStyle(color: AppColors.ink, fontSize: 16, fontWeight: FontWeight.bold)),
              Text('화면을 탭하여 이미지 추가', style: TextStyle(color: AppColors.muted)),
              Gap(24),
            ]),
          ),
        ),
        SectionCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('한국소비자원 권장', style: TextStyle(color: AppColors.muted, fontSize: 12)),
            const Text('구매 전 5대 필수 체크리스트',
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
