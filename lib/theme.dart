import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  static const primary   = Color(0xFF006C49); // 주 버튼·아이콘·강조 글자
  static const bar       = Color(0xFF006C49); // 헤더·하단 탭 배경 (진한 초록)
  static const barFg     = Colors.white;      // 헤더·하단 탭 위 글자·아이콘
  static const barMuted  = Colors.white70;    // 선택 안 된 탭
  static const dark      = Color(0xFF142921); // (이전 화면 배경)
  static const bg        = Color(0xFFF1F6F2); // 화면 배경 (세이지 화이트)
  static const card      = Colors.white;      // 카드 배경
  static const cardLine  = Color(0xFFD7E3DA); // 카드 테두리
  static const ink       = Color(0xFF0B1C30); // 카드 안 제목
  static const body      = Color(0xFF3C4A42); // 본문
  static const muted     = Color(0xFF5B6B62); // 보조 글자
  static const border    = Color(0xFFBBCABF);
  static const mint      = Color(0xFF82F5C1); // 일치·확인 배지
  static const mintBg    = Color(0xFFE6FBF1);
  static const blueBg    = Color(0xFFEFF4FF); // 광고 문구 박스
  static const amber     = Color(0xFFF2C94C); // 인정 문구보다 강한 표현
  static const amberBg   = Color(0xFFFFF7E0);
  static const red       = Color(0xFFBA1A1A); // 목록에 없음·질병 표현
  static const redBg     = Color(0xFFFFEDEA);
  static const neutralBg = Color(0xFFEEF0EF); // DB에서 조회되지 않음
}

ThemeData buildTheme() {
  final base = ThemeData(useMaterial3: true);
  return ThemeData(
      useMaterial3: true,
      // 피그마 글꼴: Noto Sans KR (google_fonts 오픈소스)
      textTheme: GoogleFonts.notoSansKrTextTheme(base.textTheme),
      colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.primary, primary: AppColors.primary),
      scaffoldBackgroundColor: AppColors.bg,
      appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.bar,
          foregroundColor: AppColors.barFg,
          systemOverlayStyle: SystemUiOverlayStyle.light), // 진한 헤더 → 상태 표시줄 아이콘 밝게
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.bar,
        indicatorColor: AppColors.mint,
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? AppColors.dark // 민트 알약 위 아이콘
                : AppColors.barMuted)),
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.bold : FontWeight.normal,
            color: states.contains(WidgetState.selected)
                ? AppColors.barFg
                : AppColors.barMuted)),
      ),
    );
}
