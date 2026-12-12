import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendsmart/utils/design.dart';

void main() {
  testWidgets('AppTapTarget enforces the 44dp minimum touch target', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AppTapTarget(child: SizedBox(width: 10, height: 10)),
        ),
      ),
    );
    await tester.pump();

    final size = tester.getSize(find.byType(AppTapTarget));
    expect(size.width, greaterThanOrEqualTo(44));
    expect(size.height, greaterThanOrEqualTo(44));
  }, timeout: const Timeout(Duration(seconds: 40)));
}
