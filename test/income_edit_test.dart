import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendsmart/models/income.dart';
import 'package:spendsmart/providers/app_settings_provider.dart';
import 'package:spendsmart/providers/income_provider.dart';
import 'package:spendsmart/providers/service_provider.dart';
import 'package:spendsmart/screens/income_screen.dart';
import 'package:spendsmart/services/storage_service.dart';
import 'package:spendsmart/utils/theme.dart';

/// Income uses a real Hive box (the notifier reads it through
/// [StorageService.incomeBox] directly), so the box is opened on a temp dir
/// and the real [StorageService] is shared between provider and widget tests.
///
/// Hive writes hit the disk. Inside `testWidgets` the body runs in a
/// fake-async zone that never yields to the real event loop, so awaiting a
/// write there would hang until the test times out. Every widget-test
/// interaction that persists therefore goes through [settleStorage], which
/// walks the real I/O and the fake-zone microtask queue forward together.
///
/// The box is also never cleared from `setUp`: Hive serializes backend
/// operations through Completer chains (`ReadWriteSync`) created by whichever
/// zone started the previous write. A clear issued after a widget test chains
/// behind a completer whose completion microtasks belong to that test's
/// discarded fake-async zone, so it (and `Hive.close()` behind it) never
/// returns. Each test therefore establishes its own starting state: plain
/// provider tests clear in their real-async bodies, widget tests clear inside
/// `runAsync` in [pumpScreen], and [settleStorage] repairs the chain after
/// every button-initiated write (see there).
void main() {
  late Directory tempDir;
  late StorageService storage;
  late Box<Income> box;

  Income income({
    String id = 'inc1',
    double amount = 50000,
    String source = 'Salary',
    DateTime? date,
    String note = 'Jan salary',
  }) => Income(
    id: id,
    amount: amount,
    source: source,
    date: date ?? DateTime(2026, 1, 15),
    note: note,
  );

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('spendsmart_income_');
    Hive.init(tempDir.path);
    if (!Hive.isAdapterRegistered(4)) {
      Hive.registerAdapter(IncomeAdapter());
    }
    await Hive.openBox<Income>(StorageService.incomeBoxName);
    storage = StorageService();
    box = Hive.box<Income>(StorageService.incomeBoxName);
  });

  tearDownAll(() async {
    // A healthy chain closes immediately; the timeout only guards against a
    // failed test leaving a poisoned chain, so teardown cannot hang the run.
    try {
      await Hive.close().timeout(const Duration(seconds: 10));
    } on TimeoutException {
      // Leave the temp dir behind rather than hang; the failure that
      // poisoned the chain has already been reported by its test.
    }
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {
      // Best-effort cleanup: if a timed-out close left files open, stealing
      // the failure here would only mask the real test result.
    }
  });

  /// Pumps in bounded 100ms steps until no frame is scheduled, instead of
  /// `pumpAndSettle` (whose 10-minute default turns a never-settling tree --
  /// e.g. the save spinner waiting on disk I/O -- into a hang). Throws after
  /// 10 fake seconds so a stuck tree fails fast and loudly.
  Future<void> settleFrames(WidgetTester tester) async {
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (!tester.binding.hasScheduledFrame) return;
    }
    throw StateError('widget tree did not settle within 10 fake seconds');
  }

  /// Waits for a button-initiated Hive write to land, then pumps whatever
  /// the completion scheduled.
  ///
  /// The write is initiated in the fake-async zone (button handler), so its
  /// completion continuations are queued as fake-zone microtasks and only
  /// run when pumped, while the I/O itself only progresses during
  /// [WidgetTester.runAsync]. Alternating short real drains with pumps
  /// walks both queues forward until [until] flips. [until] must observe
  /// post-write UI state (sheet popped, banner shown, tile restored): Hive
  /// makes a write visible in its keystore at transaction begin, long
  /// before the backend write -- and Hive's internal completer -- finishes.
  ///
  /// Once landed and frames settle, one real-zone `flush` repairs Hive's
  /// operation chain: the fake-initiated write replaced `ReadWriteSync`'s
  /// write completer with one belonging to the discarded fake zone, and
  /// later read-write operations (`clear`, `close`) chained behind it hang.
  /// A real-zone-initiated `syncWrite` (registered on the now-completed
  /// completer) replaces it with a healthy real-zone one.
  Future<void> settleStorage(
    WidgetTester tester, {
    bool Function()? until,
  }) async {
    if (until != null) {
      for (var i = 0; i < 100; i++) {
        if (until()) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      if (!until()) {
        throw StateError('persisted write did not land');
      }
    }
    await settleFrames(tester);
    await tester.runAsync(() => box.flush());
    await settleFrames(tester);
  }

  group('provider updateIncome', () {
    test('editing preserves the id and stores the picked date', () async {
      await box.clear();
      final container = ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(incomeProvider.notifier);

      await notifier.addIncome(income());
      await notifier.updateIncome(
        income(amount: 60000, date: DateTime(2026, 1, 20)),
      );

      final stored = container.read(incomeProvider);
      expect(stored, hasLength(1));
      expect(stored.single.id, 'inc1');
      expect(stored.single.amount, 60000);
      expect(stored.single.date, DateTime(2026, 1, 20));
      expect(box.get('inc1')!.date, DateTime(2026, 1, 20));
    });

    test('updating an unknown id creates nothing', () async {
      await box.clear();
      final container = ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      await container
          .read(incomeProvider.notifier)
          .updateIncome(income(id: 'ghost'));

      expect(container.read(incomeProvider), isEmpty);
      expect(box.values, isEmpty);
    });
  });

  group('IncomeScreen', () {
    Future<SharedPreferences> pumpScreen(
      WidgetTester tester, {
      bool seed = true,
    }) async {
      late SharedPreferences prefs;
      await tester.runAsync(() async {
        await box.clear();
        if (seed) await box.put('inc1', income());
        SharedPreferences.setMockInitialValues({'currency': '₹'});
        prefs = await SharedPreferences.getInstance();
      });
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageServiceProvider.overrideWithValue(storage),
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const IncomeScreen(),
          ),
        ),
      );
      await settleFrames(tester);
      return prefs;
    }

    testWidgets('edit sheet is pre-filled and a picked date is stored', (
      tester,
    ) async {
      await pumpScreen(tester);
      expect(find.text('Salary'), findsOneWidget);

      await tester.tap(find.byTooltip('Edit income'));
      await settleFrames(tester);

      expect(find.text('Edit Income'), findsOneWidget);
      expect(find.text('Update'), findsOneWidget);
      final amountField = tester.widget<TextField>(
        find.byType(TextField).first,
      );
      expect(amountField.controller!.text, '50000.0');

      // The date button opens on the stored day; pick the 20th of the same
      // month (a mid-month number the calendar shows only once).
      final dateButton = find.widgetWithText(OutlinedButton, '15 Jan 2026');
      expect(dateButton, findsOneWidget);
      await tester.tap(dateButton);
      await settleFrames(tester);
      await tester.tap(find.text('20'));
      await settleFrames(tester);
      await tester.tap(find.text('OK'));
      await settleFrames(tester);
      expect(
        find.widgetWithText(OutlinedButton, '20 Jan 2026'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField).first, '60000');
      await tester.pump();
      await tester.tap(find.text('Update'));
      // The sheet pops only after updateIncome's write completes.
      await settleStorage(
        tester,
        until: () => find.text('Edit Income').evaluate().isEmpty,
      );

      final stored = box.get('inc1');
      expect(box.values, hasLength(1));
      expect(stored, isNotNull);
      expect(stored!.amount, 60000);
      expect(stored.date, DateTime(2026, 1, 20));
      expect(stored.source, 'Salary');
      expect(stored.note, 'Jan salary');
    }, timeout: const Timeout(Duration(seconds: 40)));

    testWidgets('delete then Undo restores the entry (item 1.6)', (
      tester,
    ) async {
      await pumpScreen(tester);

      await tester.tap(find.byTooltip('Delete income'));
      // The banner is shown only after deleteIncome's write completes.
      await settleStorage(
        tester,
        until: () => find.byType(MaterialBanner).evaluate().isNotEmpty,
      );

      expect(find.byType(MaterialBanner), findsOneWidget);
      expect(box.get('inc1'), isNull);
      expect(find.text('Salary'), findsNothing);

      await tester.tap(find.text('UNDO'));
      // The tile reappears only after addIncome's write completes and the
      // notifier publishes the restored list.
      await settleStorage(
        tester,
        until: () => find.text('Salary').evaluate().isNotEmpty,
      );

      // The banner callback must not touch the removed tile's ref; with the
      // notifier captured before the delete the entry comes back.
      expect(box.get('inc1'), isNotNull);
      expect(find.text('Salary'), findsOneWidget);
    }, timeout: const Timeout(Duration(seconds: 40)));
  });
}
