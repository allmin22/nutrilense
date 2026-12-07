import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:gap/gap.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../widgets/app_logo.dart';
import '../../models/report.dart';
import '../../services/report_service.dart';
import '../../theme.dart';
import '../../widgets/section_card.dart';
import '../../widgets/status_badge.dart';
import '../analysis/analysis_flow_screen.dart';
import '../report/report_view.dart';

const statusLabels = {
  ReportStatus.analyzing: '분석 중',
  ReportStatus.needs_product: '제품 확인 필요',
  ReportStatus.comparing: '대조 중',
  ReportStatus.done: '완료',
  ReportStatus.stopped: '중단',
};

/// 보관함 정렬 기준
enum ArchiveSort { latest, needsCheck }

const _sortLabels = {
  ArchiveSort.latest: '최신순',
  ArchiveSort.needsCheck: '확인 필요 많은 순',
};

/// 피그마: 저장된 광고 리포트 보관함 (오른쪽 위에서 정렬 변경)
class ArchiveScreen extends StatefulWidget {
  const ArchiveScreen({super.key});
  @override
  State<ArchiveScreen> createState() => _ArchiveScreenState();
}

class _ArchiveScreenState extends State<ArchiveScreen> {
  ArchiveSort _sort = ArchiveSort.latest;

  static int _needsCheck(Report r) =>
      ((r.result?['summary'] as Map?)?['needsCheck'] as num?)?.toInt() ?? -1; // 분석 안 끝난 건 맨 뒤

  static int _latest(Report a, Report b) {
    final da = a.createdAt, db = b.createdAt;
    if (da == null || db == null) return da == null ? (db == null ? 0 : -1) : 1; // 방금 만든 것(시간 없음)이 맨 앞
    return db.compareTo(da);
  }

  List<Report> _sorted(List<Report> list) {
    final out = [...list];
    out.sort(switch (_sort) {
      ArchiveSort.latest => _latest,
      ArchiveSort.needsCheck => (a, b) {
          final c = _needsCheck(b).compareTo(_needsCheck(a));
          return c != 0 ? c : _latest(a, b);
        },
    });
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const BrandTitle('보관함'),
        actions: [
          PopupMenuButton<ArchiveSort>(
            tooltip: '정렬',
            icon: const Icon(Symbols.filter_list),
            initialValue: _sort,
            onSelected: (v) => setState(() => _sort = v),
            itemBuilder: (_) => [
              for (final v in ArchiveSort.values)
                CheckedPopupMenuItem(value: v, checked: v == _sort, child: Text(_sortLabels[v]!)),
            ],
          ),
        ],
      ),
      body: StreamBuilder<List<Report>>(
        stream: context.read<ReportService>().watchMine(),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('불러오기 실패: ${snap.error}',
                    style: const TextStyle(color: AppColors.ink)),
              ),
            );
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = _sorted(snap.data!);
          if (list.isEmpty) {
            return const Center(
              child: Text('보관된 리포트가 없어요', style: TextStyle(color: AppColors.muted)),
            );
          }
          return ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(children: [
                Expanded(
                  child: Text('보관된 대조 목록 (${list.length})',
                      style: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold)),
                ),
                Text(_sortLabels[_sort]!, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              ]),
            ),
            for (final r in list) _ReportTile(key: ValueKey(r.id), report: r),
          ]);
        },
      ),
    );
  }
}

class _ReportTile extends StatelessWidget {
  const _ReportTile({super.key, required this.report});
  final Report report;

  String get _date {
    final d = report.createdAt;
    if (d == null) return '방금';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}.${two(d.month)}.${two(d.day)}';
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final service = context.read<ReportService>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('이 리포트를 삭제할까요?'),
        content: const Text('광고 이미지도 함께 삭제돼요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('삭제')),
        ],
      ),
    );
    if (ok == true) await service.delete(report);
  }

  @override
  Widget build(BuildContext context) {
    final r = report;
    final s = r.result?['summary'] as Map?;
    final name =
        r.selectedProduct?['name'] ?? r.extracted?['productName'] ?? '분석 중인 광고';
    // flutter_slidable: 카드를 왼쪽으로 밀면 삭제 버튼
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Slidable(
      key: ValueKey('slide-${r.id}'),
      endActionPane: ActionPane(
        motion: const DrawerMotion(),
        extentRatio: 0.28,
        children: [
          SlidableAction(
            onPressed: (_) => _confirmDelete(context),
            backgroundColor: AppColors.red,
            foregroundColor: Colors.white,
            icon: Symbols.delete,
            label: '삭제',
            borderRadius: const BorderRadius.horizontal(right: Radius.circular(16)),
          ),
        ],
      ),
      child: GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => r.status == ReportStatus.done
            ? ReportView(report: r)
            : AnalysisFlowScreen(reportId: r.id),
      )),
      child: SectionCard(
        margin: EdgeInsets.zero,
        child: Row(children: [
          FutureBuilder<String>(
            future: context.read<ReportService>().imageUrl(r.imagePath),
            builder: (context, img) => ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: img.hasData
                  ? Image.network(img.data!, width: 56, height: 56, fit: BoxFit.cover)
                  : Container(width: 56, height: 56, color: AppColors.neutralBg),
            ),
          ),
          const Gap(12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$name',
                  style: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold)),
              Text('$_date · ${statusLabels[r.status]}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              if (s != null) ...[
                const Gap(6),
                Wrap(spacing: 4, runSpacing: 4, children: [
                  StatusBadge('일치 ${s['match']}'),
                  StatusBadge('강한 표현 ${s['similar']}', tone: BadgeTone.similar),
                  StatusBadge('확인 필요 ${s['needsCheck']}', tone: BadgeTone.check),
                ]),
              ],
            ]),
          ),
          IconButton(
            icon: const Icon(Symbols.more_vert, color: AppColors.muted),
            onPressed: () => _confirmDelete(context),
          ),
        ]),
      ),
      ),
      ),
    );
  }
}
