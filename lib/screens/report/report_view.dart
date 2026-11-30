import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:gap/gap.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:photo_view/photo_view.dart';
import 'package:provider/provider.dart';

import '../../widgets/app_logo.dart';
import '../../models/report.dart';
import '../../services/report_service.dart';
import '../../theme.dart';
import '../../widgets/section_card.dart';
import '../../widgets/status_badge.dart';

/// 피그마: 식약처 기준 대조 리포트
/// "문구만 대조"(selectedProduct == null)이면 제품이 필요한 1·2·5번을 숨긴다.
class ReportView extends StatelessWidget {
  const ReportView({super.key, required this.report});
  final Report report;

  @override
  Widget build(BuildContext context) {
    final items = asMapList(report.result?['items']);
    Map<String, dynamic>? item(String key) =>
        items.where((e) => e['key'] == key).firstOrNull;

    final product = report.selectedProduct;
    final noProduct = product == null;
    final claims = asMapList(item('claims')?['claims']);
    final hits = ((item('disease')?['hits'] as List?) ?? const []).map((e) => '$e').toList();
    final ruleHits = asMapList(item('rules')?['hits']);
    final review = item('review');
    final reviewShown = review?['shown'] == true;

    return Scaffold(
      appBar: AppBar(title: const BrandTitle('검증결과')),
      body: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: <Widget>[
        _AdImageCard(imagePath: report.imagePath),
        SectionCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            StatusBadge(noProduct ? '제품 없이 문구만 대조' : '식약처 품목제조신고 DB 조회됨',
                tone: noProduct ? BadgeTone.neutral : BadgeTone.ok),
            const Gap(8),
            Text('${product?['name'] ?? report.extracted?['productName'] ?? '제품 미확인'}',
                style: const TextStyle(
                    color: AppColors.ink, fontSize: 18, fontWeight: FontWeight.bold)),
            if (!noProduct)
              Text('품목제조신고번호: ${product['reportNo'] ?? '-'}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13)),
          ]),
        ),
        if (!noProduct)
          _card(
            '1. 건강기능식품 신고 여부',
            item('registration')?['state'] == 'found'
                ? const StatusBadge('DB 조회됨')
                : const StatusBadge('조회되지 않음', tone: BadgeTone.neutral),
            [const Text('식약처 「식품안전나라」 품목제조신고 데이터에서 조회한 결과입니다.')],
          ),
        if (!noProduct)
          _card('2. 기능성 문구 대조', StatusBadge('${claims.length}개 문구'), [
            for (final c in claims) _claim(c),
          ])
        // 제품이 DB에 없는데 효능을 주장하는 문구 → 대조 기준이 없다는 사실만 보여줌
        else if (claims.isNotEmpty)
          _card('2. 효능 주장 문구', const StatusBadge('대조 기준 없음', tone: BadgeTone.check), [
            const Text('식약처 품목제조신고 DB에서 제품이 조회되지 않아, 아래 효능 주장을 인정 기능성과 대조할 수 없어요.',
                style: TextStyle(color: AppColors.muted, fontSize: 12)),
            for (final c in claims) _claim(c),
          ]),
        if (ruleHits.isNotEmpty || item('rules') != null)
          _card(
            '3. 질병·과장 표현 확인',
            ruleHits.isEmpty
                ? const StatusBadge('해당 표현 없음')
                : StatusBadge('${ruleHits.length}건 확인 필요', tone: BadgeTone.check),
            [for (final h in ruleHits) _ruleHit(h)],
          )
        else
          _card(
            '3. 질병 예방·치료 관련 표현',
            hits.isEmpty
                ? const StatusBadge('없음')
                : StatusBadge('${hits.length}건 포함', tone: BadgeTone.check),
            [
              for (final h in hits) Text('"$h"', style: const TextStyle(color: AppColors.ink)),
              if (hits.isNotEmpty)
                Text('근거: ${item('disease')?['law'] ?? ''}',
                    style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ],
          ),
        _card(
          '4. 표시·광고 심의필 표기',
          reviewShown
              ? const StatusBadge('표기 있음')
              : const StatusBadge('표기 없음', tone: BadgeTone.neutral),
          [
            if (reviewShown) Text('광고에 표기된 번호: ${review?['number'] ?? '-'}'),
            const Text('번호의 진위는 한국건강기능식품협회 심의 조회에서 확인해 주세요.',
                style: TextStyle(color: AppColors.muted, fontSize: 12)),
          ],
        ),
        if (!noProduct)
          _card('5. 섭취 시 주의사항', const StatusBadge('식약처 DB'),
              [Text('${item('caution')?['text'] ?? '-'}')]),
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Nutrilense는 식약처 공공데이터와 관련 법령을 기준으로 대조 결과만 보여주며, 제품을 평가하지 않습니다.',
            style: TextStyle(color: Colors.white60, fontSize: 12),
          ),
        ),
      ]
          // flutter_animate: 카드 5개가 0.08초 간격으로 차례로 나타남
          .animate(interval: 80.ms)
          .fadeIn(duration: 300.ms)
          .slideY(begin: 0.08, end: 0)),
    );
  }

  Widget _card(String title, Widget badge, List<Widget> body) => SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(title,
                  style: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold)),
            ),
            badge,
          ]),
          const Gap(8),
          ...body,
        ]),
      );

  /// 규칙표에 걸린 광고 문구 + 왜 확인이 필요한지 + 근거 법령
  Widget _ruleHit(Map<String, dynamic> h) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('"${h['text']}"', style: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.w600)),
          Text('${h['message'] ?? ''}', style: const TextStyle(color: AppColors.body, fontSize: 13)),
          Text('근거: ${h['law'] ?? ''}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
        ]),
      );

  Widget _claim(Map<String, dynamic> c) {
    final (label, tone) = switch (c['state']) {
      'match' => ('인정 문구와 일치', BadgeTone.ok),
      'similar' => ('유사 (표현 다름)', BadgeTone.similar),
      'unverified' => ('효능 주장 · 대조 불가', BadgeTone.check),
      'not_checked' => ('대조하지 못함', BadgeTone.neutral),
      _ => ('인정 목록에 없음', BadgeTone.check),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        StatusBadge(label, tone: tone),
        const Gap(4),
        Text('"${c['text']}"', style: const TextStyle(color: AppColors.ink)),
        if (c['source'] != null)
          Text('식약처 인정 기능성: ${c['source']}',
              style: const TextStyle(color: AppColors.muted, fontSize: 12)),
      ]),
    );
  }
}

/// photo_view: 원본 광고 썸네일 → 탭하면 전체 화면에서 두 손가락으로 확대
class _AdImageCard extends StatelessWidget {
  const _AdImageCard({required this.imagePath});
  final String imagePath;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: context.read<ReportService>().imageUrl(imagePath),
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox.shrink();
        final url = snap.data!;
        return GestureDetector(
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              backgroundColor: Colors.black,
              appBar: AppBar(
                  backgroundColor: Colors.black,
                  title: const Text('원본 광고 (두 손가락으로 확대)')),
              body: PhotoView(
                imageProvider: NetworkImage(url),
                heroAttributes: PhotoViewHeroAttributes(tag: imagePath),
                minScale: PhotoViewComputedScale.contained,
                maxScale: PhotoViewComputedScale.covered * 4,
              ),
            ),
          )),
          child: SectionCard(
            child: Row(children: [
              Hero(
                tag: imagePath,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(url, width: 72, height: 72, fit: BoxFit.cover),
                ),
              ),
              const Gap(12),
              const Expanded(
                child: Text('원본 광고 보기\n탭하면 크게 확대해서 볼 수 있어요',
                    style: TextStyle(color: AppColors.ink)),
              ),
              const Icon(Symbols.zoom_in, color: AppColors.primary),
            ]),
          ),
        );
      },
    );
  }
}
