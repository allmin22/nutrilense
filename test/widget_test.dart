// 기본 생성된 카운터 앱 테스트(MyApp)는 지웠습니다.
// Firebase를 쓰는 화면 테스트는 에뮬레이터 연결이 필요해서, 지금은 순수 위젯만 테스트합니다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilense/widgets/status_badge.dart';

void main() {
  testWidgets('StatusBadge가 글자를 보여준다', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: StatusBadge('DB 조회됨')));
    expect(find.text('DB 조회됨'), findsOneWidget);
  });
}
