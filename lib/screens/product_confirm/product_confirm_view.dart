import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../widgets/app_logo.dart';
import '../../models/report.dart';
import '../../services/report_service.dart';
import '../../theme.dart';
import '../../widgets/section_card.dart';
import '../../widgets/status_badge.dart';

/// 피그마: 제품 확인 (후보 선택). "제품 조회 안 됨"은 오늘은 하단 시트로 대신한다.
class ProductConfirmView extends StatefulWidget {
  const ProductConfirmView({super.key, required this.report});
  final Report report;

  @override
  State<ProductConfirmView> createState() => _ProductConfirmViewState();
}

class _ProductConfirmViewState extends State<ProductConfirmView> {
  int? _selected;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.report.candidates.isNotEmpty) _selected = 0; // 첫 후보 미리 선택
  }

  // 선택하면 status가 comparing으로 바뀌고, AnalysisFlowScreen이 화면을 알아서 바꾼다
  Future<void> _confirm(Map<String, dynamic>? product) async {
    final service = context.read<ReportService>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await service.selectProduct(widget.report.id, product);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('저장 실패: $e')));
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showNotFound() {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('식약처 DB에서 제품을 찾지 못했어요',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const Gap(8),
            const Text('제품명이 다르게 신고되었거나 수입·단종 제품일 수 있어요. '
                '건강기능식품이 아니라는 뜻은 아니에요.'),
            const Gap(16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                onPressed: () {
                  Navigator.pop(sheet);
                  _confirm(null);
                },
                child: const Text('제품 없이 문구만 대조하기'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final cands = r.candidates;
    return Scaffold(
      appBar: AppBar(title: const BrandTitle('제품 확인')),
      body: ListView(padding: const EdgeInsets.symmetric(vertical: 16), children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('2 / 3 단계 · 제품 확인',
                style: TextStyle(color: AppColors.mint, fontSize: 12, fontWeight: FontWeight.bold)),
            Gap(4),
            Text('이 광고의 제품이 맞나요?',
                style: TextStyle(color: AppColors.ink, fontSize: 22, fontWeight: FontWeight.bold)),
            Gap(4),
            Text('광고에서 읽은 정보로 식약처 품목제조신고 DB를 검색했어요.',
                style: TextStyle(color: AppColors.muted)),
          ]),
        ),
        SectionCard(
          child: Text(
            '광고에서 읽은 정보\n제품명: ${r.extracted?['productName'] ?? '-'} · 업체명: ${r.extracted?['company'] ?? '-'}',
            style: const TextStyle(color: AppColors.ink),
          ),
        ),
        if (cands.isEmpty)
          const SectionCard(
            child: Text(
              '식약처 품목제조신고 DB에서 비슷한 이름의 제품을 찾지 못했어요.\n'
              '아래 버튼을 누르면 광고 문구에 효능 주장이나 질병·과장 표현이 있는지 확인할 수 있어요.',
              style: TextStyle(color: AppColors.ink),
            ),
          ),
        for (var i = 0; i < cands.length; i++)
          GestureDetector(
            onTap: () => setState(() => _selected = i),
            child: SectionCard(
              borderColor: _selected == i ? AppColors.primary : null,
              child: Row(children: [
                Icon(_selected == i ? Symbols.radio_button_checked : Symbols.radio_button_unchecked,
                    color: AppColors.primary),
                const Gap(12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${cands[i]['name']}',
                        style: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold)),
                    Text('${cands[i]['company']} · ${cands[i]['reportNo']}',
                        style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                    const Gap(4),
                    StatusBadge('${cands[i]['ingredient'] ?? ''}', tone: BadgeTone.neutral),
                  ]),
                ),
              ]),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            // 후보가 없으면: 고를 제품이 없으니 '문구만 대조' 버튼 하나만 크게
            if (cands.isEmpty)
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: _busy ? null : () => _confirm(null),
                  child: Text(_busy ? '대조 중…' : '제품 없이 문구만 대조하기'),
                ),
              )
            else ...[
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                onPressed:
                    _busy || _selected == null ? null : () => _confirm(cands[_selected!]),
                child: const Text('이 제품으로 대조하기'),
              ),
            ),
            const Gap(8),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.ink,
                    side: const BorderSide(color: AppColors.border)),
                onPressed: _busy ? null : _showNotFound,
                child: const Text('목록에 없어요'),
              ),
            ),
            ],
          ]),
        ),
      ]),
    );
  }
}
