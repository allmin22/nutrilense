import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:gap/gap.dart';
import 'package:lottie/lottie.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../widgets/app_logo.dart';
import '../../models/report.dart';
import '../../services/report_service.dart';
import '../../theme.dart';
import '../product_confirm/product_confirm_view.dart';
import '../report/report_view.dart';
import 'start_upload.dart';

/// 피그마: 분석 중 / 분석 중단 / 제품 확인 / 리포트를 status에 따라 한 화면에서 전환
class AnalysisFlowScreen extends StatelessWidget {
  const AnalysisFlowScreen({super.key, required this.reportId});
  final String reportId;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Report>(
      stream: context.read<ReportService>().watch(reportId),
      builder: (context, snap) {
        if (snap.hasError) return StoppedView(message: '리포트를 불러오지 못했어요: ${snap.error}');
        if (!snap.hasData) return const AnalyzingView(step: 1);
        final r = snap.data!;
        return switch (r.status) {
          ReportStatus.analyzing => const AnalyzingView(step: 2),
          ReportStatus.needs_product => ProductConfirmView(report: r),
          ReportStatus.comparing => const AnalyzingView(step: 3),
          ReportStatus.done => ReportView(report: r),
          ReportStatus.stopped => StoppedView(message: _reasonText(r.errorReason)),
        };
      },
    );
  }
}

/// 서버가 알려준 중단 이유 → 사용자 안내 문구
String? _reasonText(String? reason) => switch (reason) {
      'unreadable' => null, // 기본 문구 (광고 문구를 충분히 읽지 못했어요…)
      'llm_busy' => 'AI 분석 서버가 지금 붐벼요. 잠시 후 다시 업로드해 주세요. (llm_busy)',
      'server_error' => '분석 중 서버에서 문제가 생겼어요. 다시 시도해 주세요. (server_error)',
      null => null,
      _ => '분석이 중단되었어요. ($reason)',
    };

/// 피그마: 분석 중
class AnalyzingView extends StatelessWidget {
  const AnalyzingView({super.key, required this.step});
  final int step;

  static const _labels = {
    1: 'Step 1. 광고 문구를 읽는 중',
    2: 'Step 2. 식약처 DB에서 제품 후보 찾는 중',
    3: 'Step 3. 체크리스트 5개 항목 대조 중',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const BrandTitle('대조 중')),
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            // lottie: 돋보기가 광고 문구 위를 훑는 애니메이션 (assets/lottie/scan.json)
            Lottie.asset(
              'assets/lottie/scan.json',
              width: 180,
              height: 180,
              errorBuilder: (context, error, stackTrace) =>
                  const CircularProgressIndicator(color: AppColors.primary),
            ),
            const Gap(16),
            // flutter_animate: 단계가 바뀔 때마다 문구가 새로 떠오름
            Text(_labels[step] ?? '', style: const TextStyle(color: AppColors.ink))
                .animate(key: ValueKey(step))
                .fadeIn(duration: 400.ms)
                .slideY(begin: 0.3, end: 0),
          ]),
        ),
      );
}

/// 피그마: 분석 중단 (다시 업로드)
class StoppedView extends StatelessWidget {
  const StoppedView({super.key, this.message});
  final String? message;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const BrandTitle('대조 중단')),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Symbols.error, size: 56, color: AppColors.red),
            const Gap(12),
            const Text('대조가 중단되었어요',
                style: TextStyle(color: AppColors.ink, fontSize: 20, fontWeight: FontWeight.bold)),
            const Gap(8),
            Text(message ?? '광고 문구를 충분히 읽지 못했어요. 글자가 잘 보이게 다시 캡처해 주세요.',
                textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
            const Gap(24),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.red),
                onPressed: () => startUpload(context, replace: true),
                child: const Text('광고 다시 업로드하기'),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('홈으로', style: TextStyle(color: AppColors.muted)),
            ),
          ]),
        ),
      );
}
