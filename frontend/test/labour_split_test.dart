import 'package:flutter_test/flutter_test.dart';
import 'package:mms_app/screens/reports/attendance_report_screen.dart';
import 'package:mms_app/screens/transactions/payment_screen.dart';

void main() {
  test('labour payment is split by earnings and adds up', () {
    final s = splitLabourPayment(10000, [6700, 3500, 4156.25]);
    expect(s.length, 3);
    expect(s.fold(0.0, (a, b) => a + b), closeTo(10000, 0.001));
    expect(s[0], closeTo(10000 * 6700 / 14356.25, 0.01));
  });
  test('nothing earned shares equally', () {
    expect(splitLabourPayment(300, [0, 0, 0]), [100, 100, 100]);
  });
  test('no employees gives no shares', () {
    expect(splitLabourPayment(500, []), isEmpty);
  });

  // (earnings, present days) for the November employees
  const week = [
    (6700.0, 6),
    (3500.0, 4),
    (4156.25, 4),
    (9112.5, 7),
  ];
  test('one employee paid is found by earnings and days', () {
    expect(matchPaidGroup(week, count: 1, earnings: 3500, days: 4), [1]);
  });
  test('a group of two is found', () {
    expect(matchPaidGroup(week, count: 2, earnings: 7656.25, days: 8), [1, 2]);
  });
  test('no match gives nobody', () {
    expect(matchPaidGroup(week, count: 1, earnings: 1234, days: 3), isNull);
  });
  test('two equal matches give nobody', () {
    expect(
        matchPaidGroup(const [(3500.0, 4), (3500.0, 4)],
            count: 1, earnings: 3500, days: 4),
        isNull);
  });
}
