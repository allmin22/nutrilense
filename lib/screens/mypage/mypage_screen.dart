import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:gap/gap.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:random_avatar/random_avatar.dart';

import '../../widgets/app_logo.dart';
import '../../services/auth_service.dart';
import '../../models/report.dart';
import '../../services/report_service.dart';
import '../../services/user_service.dart';
import '../../theme.dart';
import '../../widgets/section_card.dart';
import '../main_shell.dart';

/// 피그마: 마이페이지
class MyPageScreen extends StatelessWidget {
  const MyPageScreen({super.key});

  Future<void> _editNickname(BuildContext context, String uid, String current) async {
    final users = context.read<UserService>();
    final c = TextEditingController(text: current);
    final next = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('닉네임 수정'),
        content: TextField(controller: c, maxLength: 12),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('저장')),
        ],
      ),
    );
    if (next != null && next.length >= 2) await users.updateNickname(uid, next);
  }

  Future<void> _linkGoogle(BuildContext context) async {
    final auth = context.read<AuthService>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await auth.signInWithGoogle(); // 연결되면 AuthGate가 닉네임 화면으로 보냄
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Google 로그인 실패: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthService>();
    final user = auth.currentUser;
    if (user == null) return const SizedBox.shrink(); // 로그아웃 직후 잠깐
    const titleStyle =
        TextStyle(color: AppColors.ink, fontSize: 18, fontWeight: FontWeight.bold);

    return Scaffold(
      appBar: AppBar(title: const BrandTitle('마이페이지')),
      body: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
        SectionCard(
          child: user.isAnonymous
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    _Avatar(seed: user.uid),
                    const Gap(12),
                    const Text('게스트', style: titleStyle),
                  ]),
                  const Gap(8),
                  const Text('Google로 로그인하면 지금까지의 기록이 그대로 유지돼요.',
                      style: TextStyle(color: AppColors.muted)),
                  const Gap(12),
                  FilledButton(
                    onPressed: () => _linkGoogle(context),
                    child: const Text('Google로 로그인'),
                  ),
                ])
              : StreamBuilder(
                  stream: context.read<UserService>().watch(user.uid),
                  builder: (context, snap) {
                    final nick = '${snap.data?.data()?['nickname'] ?? ''}';
                    return Row(children: [
                      _Avatar(seed: user.uid),
                      const Gap(12),
                      Expanded(child: Text('$nick 님', style: titleStyle)),
                      IconButton(
                        icon: const Icon(Symbols.edit, color: AppColors.primary),
                        onPressed: () => _editNickname(context, user.uid, nick),
                      ),
                    ]);
                  },
                ),
        ),
        const _ClaimStatsCard(),
        const SectionCard(
          child: Text('식약처 식품안전나라 건강기능식품 품목제조신고 데이터와 대조해요.\n데이터 기준일: 2026-11-29',
              style: TextStyle(color: AppColors.muted)),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.ink, side: const BorderSide(color: AppColors.border)),
            onPressed: () => auth.signOut(),
            child: const Text('로그아웃'),
          ),
        ),
      ]),
    );
  }
}

/// fl_chart: 지금까지 대조한 광고 문구가 어떻게 나뉘었는지 (점수가 아니라 분포)
class _ClaimStatsCard extends StatelessWidget {
  const _ClaimStatsCard();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Report>>(
      stream: context.read<ReportService>().watchMine(),
      builder: (context, snap) {
        final reports = snap.data ?? const <Report>[];
        var match = 0, similar = 0, check = 0;
        for (final r in reports) {
          final s = asMap(r.result?['summary']);
          if (s == null) continue;
          match += (s['match'] as num?)?.toInt() ?? 0;
          similar += (s['similar'] as num?)?.toInt() ?? 0;
          check += (s['needsCheck'] as num?)?.toInt() ?? 0;
        }
        final total = match + similar + check;
        const title = TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold);

        return SectionCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('총 ${reports.length}개 광고 대조', style: title),
            const Text('내가 확인한 광고 문구가 식약처 기준과 어떻게 대조됐는지 모아봤어요.',
                style: TextStyle(color: AppColors.muted, fontSize: 12)),
            const Gap(12),
            if (total == 0)
              const Text('아직 대조가 끝난 광고가 없어요.', style: TextStyle(color: AppColors.muted))
            else
              // 차트를 누르면 '검증결과' 탭(가장 최근 리포트)으로 이동
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => mainTab.value = 3,
                child: Row(children: [
                SizedBox(
                  width: 120,
                  height: 120,
                  child: PieChart(PieChartData(
                    centerSpaceRadius: 34,
                    sectionsSpace: 2,
                    sections: [
                      // 값이 0인 조각은 넣지 않음
                      if (match > 0) _section(match, const Color(0xFF2BB673)),
                      if (similar > 0) _section(similar, AppColors.amber),
                      if (check > 0) _section(check, AppColors.red),
                    ],
                  )),
                ),
                const Gap(16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _legend(const Color(0xFF2BB673), '인정 범위 내 표현', match),
                    _legend(AppColors.amber, '인정 문구보다 강한 표현', similar),
                    _legend(AppColors.red, '확인 필요', check),
                    const Gap(4),
                    Text('문구 $total개', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                    const Text('눌러서 최근 검증결과 보기 ›',
                        style: TextStyle(color: AppColors.primary, fontSize: 12, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ]),
              ),
          ]),
        );
      },
    );
  }

  PieChartSectionData _section(int v, Color c) => PieChartSectionData(
        value: v.toDouble(),
        color: c,
        radius: 22,
        title: '$v',
        titleStyle: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
      );

  Widget _legend(Color c, String label, int v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const Gap(6),
          Expanded(child: Text(label, style: const TextStyle(color: AppColors.body, fontSize: 13))),
          Text('$v', style: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold)),
        ]),
      );
}

/// random_avatar: 계정(uid)마다 항상 같은 캐릭터가 자동 생성됨 (사진 업로드 없음)
class _Avatar extends StatelessWidget {
  const _Avatar({required this.seed});
  final String seed;

  @override
  Widget build(BuildContext context) => Container(
        width: 56,
        height: 56,
        padding: const EdgeInsets.all(4),
        decoration: const BoxDecoration(color: AppColors.mintBg, shape: BoxShape.circle),
        child: RandomAvatar(seed, trBackground: true, width: 48, height: 48),
      );
}
