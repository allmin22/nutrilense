import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:gap/gap.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:photo_view/photo_view.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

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
        // 맨 위: 조회 상태 라벨은 카드 밖, 카드 안에는 제품명·신고번호만
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: StatusBadge(noProduct ? '제품 없이 문구만 대조' : '식약처 품목제조신고 DB 조회됨',
                tone: noProduct ? BadgeTone.neutral : BadgeTone.ok, large: true),
          ),
        ),
        SectionCard(
          color: AppColors.mintBg,
          borderColor: AppColors.primary,
          margin: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${product?['name'] ?? report.extracted?['productName'] ?? '제품 미확인'}',
                style: const TextStyle(
                    color: AppColors.ink, fontSize: 20, fontWeight: FontWeight.bold)),
            if (!noProduct)
              Text('품목제조신고번호: ${product['reportNo'] ?? '-'}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13)),
          ]),
        ),
        _AdImageCard(imagePath: report.imagePath),
        // 원본 광고와 번호 카드 사이 구분
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 4),
          child: Row(children: [
            Icon(Symbols.checklist, color: AppColors.primary, size: 22),
            Gap(8),
            Text('식약처 기준 대조 결과',
                style: TextStyle(color: AppColors.ink, fontSize: 17, fontWeight: FontWeight.bold)),
            Gap(8),
            Expanded(child: Divider(color: AppColors.border, thickness: 1)),
          ]),
        ),
        if (!noProduct)
          _card(
            '1. 건강기능식품 신고 여부',
            item('registration')?['state'] == 'found'
                ? const StatusBadge('DB 조회됨')
                : const StatusBadge('조회되지 않음', tone: BadgeTone.neutral),
            [const Text('식약처 「식품안전나라」 품목제조신고 데이터에서 조회한 결과입니다.')],
          )
        else
          // 제품을 못 찾았거나 사용자가 고르지 않은 경우: 단정하지 않고 확인 방법 안내
          _card(
            '1. 건강기능식품 신고 여부',
            const StatusBadge('조회되지 않음', tone: BadgeTone.neutral),
            _notFoundGuide(
              skipped: report.candidates.isNotEmpty,
              claimCount: claims.where((c) => c['state'] == 'unverified').length,
            ),
          ),
        if (!noProduct)
          _card('2. 기능성 문구 대조', StatusBadge('${claims.length}개 문구'), [
            _criteriaButton(context),
            for (final c in claims) _claim(c),
          ])
        // 제품이 DB에 없는데 효능을 주장하는 문구 → 대조 기준이 없다는 사실만 보여줌
        else if (claims.isNotEmpty)
          _card('2. 효능 주장 문구', const StatusBadge('대조 기준 없음', tone: BadgeTone.check), [
            const Text('식약처 품목제조신고 DB에서 제품이 조회되지 않아, 아래 효능 주장을 인정 기능성과 대조할 수 없어요.',
                style: TextStyle(color: AppColors.muted, fontSize: 12)),
            _criteriaButton(context),
            for (final c in claims) _claim(c),
          ]),
        if (ruleHits.isNotEmpty || item('rules') != null)
          _card(
            '3. 질병·과장 표현 확인',
            ruleHits.isEmpty
                ? const StatusBadge('해당 표현 없음')
                : StatusBadge('${ruleHits.length}건 확인 필요', tone: BadgeTone.check),
            [for (final h in ruleHits) _ruleHit(h), if (ruleHits.isNotEmpty) _basisNote()],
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
            style: TextStyle(color: AppColors.muted, fontSize: 12),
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
                  style: const TextStyle(color: AppColors.ink, fontSize: 17, fontWeight: FontWeight.bold)),
            ),
            badge,
          ]),
          const Gap(8),
          ...body,
        ]),
      );

  /// 3번 카드 한 줄: 광고 문구 + 유형 + 찾은 방법(단어 일치 / AI 분류) + 근거 법령
  Widget _ruleHit(Map<String, dynamic> h) {
    final by = ((h['by'] as List?) ?? const ['regex']).map((e) => '$e').toSet();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('"${h['text']}"', style: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.w600)),
        const Gap(4),
        Wrap(spacing: 6, runSpacing: 4, children: [
          if ((h['title'] ?? '').toString().isNotEmpty) _basisChip('${h['title']}', strong: true),
          if (by.contains('regex')) _basisChip('단어 일치'),
          if (by.contains('ai')) _basisChip('AI 분류'),
        ]),
        const Gap(4),
        Text('${h['message'] ?? ''}', style: const TextStyle(color: AppColors.body, fontSize: 13)),
        Text('근거: ${h['law'] ?? ''}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
      ]),
    );
  }

  Widget _basisChip(String label, {bool strong = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: strong ? AppColors.redBg : AppColors.neutralBg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(label,
            style: TextStyle(
                color: strong ? AppColors.red : AppColors.muted,
                fontSize: strong ? 13 : 12,
                fontWeight: strong ? FontWeight.bold : FontWeight.w500)),
      );

  /// 3번 카드 아래 안내: 두 가지 확인 방법의 차이
  Widget _basisNote() => const Padding(
        padding: EdgeInsets.only(top: 6),
        child: Text(
          '· 단어 일치: 법령상 문제 될 수 있는 표현 목록과 글자가 일치한 문구\n'
          '· AI 분류: AI가 문맥을 보고 해당 유형으로 분류한 문구 (틀릴 수 있어요)',
          style: TextStyle(color: AppColors.muted, fontSize: 11),
        ),
      );

  /// 1번 카드: DB에서 조회되지 않을 때 안내
  /// skipped: 후보는 있었지만 사용자가 '목록에 없어요'를 고른 경우
  List<Widget> _notFoundGuide({required bool skipped, required int claimCount}) {
    const body = TextStyle(color: AppColors.body, fontSize: 14);
    const head = TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold, fontSize: 14);
    const small = TextStyle(color: AppColors.muted, fontSize: 12);
    return [
      Text(
        skipped
            ? '식약처 건강기능식품 품목제조신고 DB에 비슷한 제품이 있었지만, 이 광고의 제품으로 선택하지 않았어요.'
            : '식약처 건강기능식품 품목제조신고 DB에서 이 제품명을 찾지 못했어요.',
        style: body,
      ),
      if (claimCount > 0) ...[
        const Gap(10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppColors.amberBg, borderRadius: BorderRadius.circular(10)),
          child: Text('⚠️ 이 광고는 효능을 주장하는 문구가 $claimCount개 있어요.\n건강기능식품인지 꼭 확인해 보세요.',
              style: const TextStyle(color: AppColors.ink, fontSize: 14)),
        ),
      ],
      const Gap(14),
      const Text('이런 경우일 수 있어요', style: head),
      const Gap(4),
      const Text('· 건강기능식품이 아닌 일반식품\n'
          '· 광고 이름과 신고된 제품명이 다른 경우\n'
          '· 수입 제품이거나 최근에 신고된 제품', style: body),
      const Gap(14),
      const Text('직접 확인하는 방법', style: head),
      const Gap(4),
      const Text("① 포장이나 상세페이지에서 '건강기능식품' 문구와 인증 마크 찾기\n"
          '② 식품안전나라에서 제품명 검색', style: body),
      const Gap(6),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(foregroundColor: AppColors.primary),
        icon: const Icon(Symbols.open_in_new, size: 18),
        label: const Text('식품안전나라 열기'),
        onPressed: () => launchUrl(Uri.parse('https://www.foodsafetykorea.go.kr/'),
            mode: LaunchMode.externalApplication),
      ),
      const Gap(8),
      const Text('※ 조회되지 않는다고 해서 건강기능식품이 아니라는 뜻은 아니에요.', style: small),
    ];
  }

  /// ⓘ 판정 기준 보기 → 바텀시트로 라벨 뜻 설명
  Widget _criteriaButton(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          style: TextButton.styleFrom(
              padding: EdgeInsets.zero, visualDensity: VisualDensity.compact,
              foregroundColor: AppColors.primary),
          icon: const Icon(Symbols.info, size: 18),
          label: const Text('판정 기준 보기', style: TextStyle(fontSize: 13)),
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            showDragHandle: true,
            builder: (_) => const _CriteriaSheet(),
          ),
        ),
      );

  Widget _claim(Map<String, dynamic> c) {
    final (label, tone) = switch (c['state']) {
      'match' => ('인정 범위 내 표현', BadgeTone.ok),
      'similar' => ('인정 문구보다 강한 표현', BadgeTone.similar),
      'unverified' => ('효능 주장 · DB 미조회로 대조 불가', BadgeTone.check),
      'not_checked' => ('대조하지 못함', BadgeTone.neutral),
      _ => ('인정되지 않은 효능 주장', BadgeTone.check),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        StatusBadge(label, tone: tone, large: true),
        const Gap(6),
        Text('"${c['text']}"', style: const TextStyle(color: AppColors.ink, fontSize: 15)),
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
                  foregroundColor: Colors.white,
                  systemOverlayStyle: SystemUiOverlayStyle.light,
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

/// 2번 카드 판정 기준 설명
class _CriteriaSheet extends StatelessWidget {
  const _CriteriaSheet();

  static const _rows = [
    ('인정 범위 내 표현', BadgeTone.ok,
        '식약처가 이 제품에 인정한 기능성과 뜻이 같고, 효과를 더 세게 말하지 않아요.'),
    ('인정 문구보다 강한 표현', BadgeTone.similar,
        '같은 방향이지만 인정 문구보다 더 확실하거나 구체적인 효과를 약속해요. 원문과 인정 문구를 비교해 보세요.'),
    ('인정되지 않은 효능 주장', BadgeTone.check,
        '효능을 주장하지만 이 제품의 인정 기능성 목록에 같은 방향의 항목이 없어요.'),
    ('효능 주장 · DB 미조회로 대조 불가', BadgeTone.check,
        '제품이 식약처 품목제조신고 DB에서 조회되지 않아, 비교할 인정 기능성이 없어요.'),
  ];

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('기능성 문구 판정 기준',
                style: TextStyle(color: AppColors.ink, fontSize: 18, fontWeight: FontWeight.bold)),
            const Gap(4),
            const Text('광고 문구를 식약처가 그 제품에 인정한 기능성 문구와 비교한 결과예요.',
                style: TextStyle(color: AppColors.muted, fontSize: 13)),
            const Gap(16),
            for (final (label, tone, desc) in _rows) ...[
              StatusBadge(label, tone: tone, large: true),
              const Gap(6),
              Text(desc, style: const TextStyle(color: AppColors.body, fontSize: 14)),
              const Gap(14),
            ],
            const Text('※ 법적 판단이나 제품 평가가 아니라, 공공데이터와 비교한 결과예요. 효능 주장이 없는 문구(추천 대상, 인증 표시 등)는 목록에서 빠져요.',
                style: TextStyle(color: AppColors.muted, fontSize: 12)),
          ]),
        ),
      );
}
