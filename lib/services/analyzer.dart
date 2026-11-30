abstract class Analyzer {
  Future<void> start(String reportId); // 업로드 직후
  Future<void> continueAfterProduct(String reportId); // 제품 선택 직후
}
