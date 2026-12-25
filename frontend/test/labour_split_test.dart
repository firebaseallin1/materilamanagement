import 'package:flutter_test/flutter_test.dart';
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
}
