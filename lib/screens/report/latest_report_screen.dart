import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../widgets/app_logo.dart';
import '../../models/report.dart';
import '../../services/report_service.dart';
import 'report_view.dart';
import '../../theme.dart';

/// 하단 "검증결과" 탭: 가장 최근에 완료된 리포트
class LatestReportScreen extends StatelessWidget {
  const LatestReportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Report>>(
      stream: context.read<ReportService>().watchMine(),
      builder: (context, snap) {
        final latest = snap.data?.where((r) => r.status == ReportStatus.done).firstOrNull;
        if (latest == null) {
          return Scaffold(
            appBar: AppBar(title: const BrandTitle('검증결과')),
            body: const Center(
              child: Text('아직 완료된 대조가 없어요', style: TextStyle(color: AppColors.muted)),
            ),
          );
        }
        return ReportView(report: latest);
      },
    );
  }
}
