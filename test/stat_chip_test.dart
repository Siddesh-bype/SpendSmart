import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendsmart/utils/theme.dart';
import 'package:spendsmart/widgets/stat_chip.dart';

const _hugeAmount = '₹9,99,99,999.99';

Future<void> _pumpChip(WidgetTester tester, double scale) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme,
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(360, 800),
          textScaler: TextScaler.linear(scale),
        ),
        child: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: StatChip(label: 'Balance', value: _hugeAmount),
          ),
        ),
      ),
    ),
  );
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (!tester.binding.hasScheduledFrame) break;
  }
}

void main() {
  testWidgets('extreme amount fits at 2.0x text scale', (tester) async {
    await _pumpChip(tester, 2.0);

    expect(tester.takeException(), isNull);
    // The FittedBox(scaleDown) shrinks the value to fit; the text itself is
    // intact, never ellipsized away or crashing layout.
    expect(find.text(_hugeAmount), findsOneWidget);
  }, timeout: const Timeout(Duration(seconds: 40)));

  testWidgets('extreme amount fits at 3.0x text scale', (tester) async {
    await _pumpChip(tester, 3.0);

    expect(tester.takeException(), isNull);
    expect(find.text(_hugeAmount), findsOneWidget);
  }, timeout: const Timeout(Duration(seconds: 40)));
}
