import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'home/home_screen.dart';
import 'archive/archive_screen.dart';
import 'report/latest_report_screen.dart';
import 'mypage/mypage_screen.dart';
import 'analysis/start_upload.dart';
import '../theme.dart';

/// 하단 탭 번호 (0 홈, 1 보관함, 2 검증하기, 3 검증결과, 4 마이페이지). 다른 화면에서 탭을 바꿀 때 사용
final mainTab = ValueNotifier<int>(0);

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  static const _tabs = [
    HomeScreen(), ArchiveScreen(), SizedBox(), LatestReportScreen(), MyPageScreen(),
  ];

  @override
  void initState() {
    super.initState();
    mainTab.value = 0; // 로그인할 때마다 홈에서 시작
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: mainTab,
      builder: (context, index, _) => Scaffold(
      body: IndexedStack(index: index, children: _tabs),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) {
          if (i == 2) { startUpload(context); return; } // 탭 전환 없이 업로드
          mainTab.value = i;
        },
        destinations: const [
          NavigationDestination(icon: Icon(Symbols.grid_view), selectedIcon: Icon(Symbols.grid_view, fill: 1), label: '홈'),
          NavigationDestination(icon: Icon(Symbols.bookmark), selectedIcon: Icon(Symbols.bookmark, fill: 1), label: '보관함'),
          // 가운데 검증하기: 흰 원 + 민트 테두리로 다른 탭과 구분 (여기서 검증을 시작한다는 걸 바로 알 수 있게)
          NavigationDestination(icon: _VerifyButton(), label: '검증하기'),
          NavigationDestination(icon: Icon(Symbols.fact_check), selectedIcon: Icon(Symbols.fact_check, fill: 1), label: '검증결과'),
          NavigationDestination(icon: Icon(Symbols.person), selectedIcon: Icon(Symbols.person, fill: 1), label: '마이페이지'),
        ],
      ),
      ),
    );
  }
}

/// 하단 탭 가운데 '검증하기' 버튼 모양
class _VerifyButton extends StatelessWidget {
  const _VerifyButton();
  @override
  Widget build(BuildContext context) => Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.mint, width: 3),
          boxShadow: const [
            BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 2)),
          ],
        ),
        child: const Icon(Symbols.document_scanner, color: AppColors.primary, size: 28, fill: 1),
      );
}
