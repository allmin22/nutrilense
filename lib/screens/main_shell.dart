import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'home/home_screen.dart';
import 'archive/archive_screen.dart';
import 'report/latest_report_screen.dart';
import 'mypage/mypage_screen.dart';
import 'analysis/start_upload.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  static const _tabs = [
    HomeScreen(), ArchiveScreen(), SizedBox(), LatestReportScreen(), MyPageScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _tabs),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) {
          if (i == 2) { startUpload(context); return; } // 탭 전환 없이 업로드
          setState(() => _index = i);
        },
        destinations: const [
          NavigationDestination(icon: Icon(Symbols.grid_view), selectedIcon: Icon(Symbols.grid_view, fill: 1), label: '홈'),
          NavigationDestination(icon: Icon(Symbols.bookmark), selectedIcon: Icon(Symbols.bookmark, fill: 1), label: '보관함'),
          NavigationDestination(icon: Icon(Symbols.document_scanner), selectedIcon: Icon(Symbols.document_scanner, fill: 1), label: '검증하기'),
          NavigationDestination(icon: Icon(Symbols.fact_check), selectedIcon: Icon(Symbols.fact_check, fill: 1), label: '검증결과'),
          NavigationDestination(icon: Icon(Symbols.person), selectedIcon: Icon(Symbols.person, fill: 1), label: '마이페이지'),
        ],
      ),
    );
  }
}