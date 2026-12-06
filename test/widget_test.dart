import 'package:flutter_test/flutter_test.dart';
import 'package:student_affairs/main.dart';

void main() {
  testWidgets('تطبيق نظام شؤون الطلاب يبدأ بشاشة تسجيل الدخول',
      (WidgetTester tester) async {
    await tester.pumpWidget(const StudentAffairsApp());
    await tester.pump();
    expect(find.text('نظام شؤون الطلاب'), findsOneWidget);
    expect(find.text('تسجيل الدخول'), findsOneWidget);
  });
}
