import 'package:couple_ledger/month_calendar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('month cells show that day income and expense, tap opens the day',
      (tester) async {
    DateTime? tapped;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MonthCalendar(
          month: DateTime(2026, 12),
          selectedDay: DateTime(2026, 12, 1),
          today: DateTime(2026, 12, 18),
          entries: const [
            {
              'date': '2026-12-18',
              'type': 'expense',
              'amount': 1234,
              'deleted_at': null,
            },
            {
              'date': '2026-12-18',
              'type': 'income',
              'amount': 5000,
              'deleted_at': null,
            },
            {
              'date': '2026-12-18',
              'type': 'expense',
              'amount': 10000,
              'deleted_at': '2026-12-18T00:00:00Z',
            },
            {
              'date': '2026-11-30',
              'type': 'expense',
              'amount': 999,
              'deleted_at': null,
            },
          ],
          onDaySelected: (day) => tapped = day,
        ),
      ),
    ));

    expect(find.text('−12.34'), findsOneWidget);
    expect(find.text('+50'), findsOneWidget);
    expect(find.text('−9.99'), findsNothing);

    await tester.tap(find.text('−12.34'));
    await tester.pump();
    expect(tapped, DateTime(2026, 12, 18));
  });
}
