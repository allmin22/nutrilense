import 'analyzer.dart';

/// 실제 분석기 (Cloud Functions).
/// 분석은 서버가 Firestore 문서 변화를 보고 알아서 시작하므로 앱에서 할 일이 없다.
///   - 리포트 문서 생성(status: analyzing)        → 서버 analyzeAd 실행
///   - 제품 선택(status: comparing)               → 서버 compareClaims 실행
/// 앱은 ReportService.watch()로 status가 바뀌는 것만 지켜보면 된다.
class FunctionsAnalyzer implements Analyzer {
  @override
  Future<void> start(String reportId) async {}

  @override
  Future<void> continueAfterProduct(String reportId) async {}
}
