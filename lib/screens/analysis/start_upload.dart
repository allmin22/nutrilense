import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/report_service.dart';
import 'analysis_flow_screen.dart';

/// 홈의 "광고 캡처 이미지 올리기"와 하단 "검증하기"가 함께 쓰는 함수.
/// replace: 분석 중단 화면에서 다시 올릴 때 중단 화면을 새 화면으로 대체
Future<void> startUpload(BuildContext context, {bool replace = false}) async {
  final nav = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final service = context.read<ReportService>();
  try {
    final id = await service.create(); // 갤러리 → 업로드 → 문서 생성
    if (id == null) return; // 사용자가 취소
    final route = MaterialPageRoute<void>(builder: (_) => AnalysisFlowScreen(reportId: id));
    if (replace) {
      nav.pushReplacement(route);
    } else {
      nav.push(route);
    }
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('업로드 실패: $e')));
  }
}
