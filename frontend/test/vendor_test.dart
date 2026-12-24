import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mms_app/screens/masters/vendor_screen.dart';
import 'package:mms_app/screens/reports/vendor_statement_screen.dart';
import 'package:mms_app/screens/transactions/vendor_entry_screen.dart';
import 'package:mms_app/services/auth_service.dart';
import 'package:mms_app/services/vendor_ledger.dart';
import 'package:mms_app/theme/app_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _vendor = {
  '_id': 'v1',
  'name': 'SNA Traders',
  'phone': '98765 43210',
  'address': 'Senthottam, Vilankuruchi\nCoimbatore - 641035',
  'gstNo': '33ABCDE1234F1Z5',
  'isActive': true,
  'openingBalance': 19994.56,
  'balance': 58096.52,
};

Map _entry(String kind, String date, double amount, String ref, [String note = '']) {
  final credit = kind == 'payment' || kind == 'adjust_less';
  return {
    '_id': ref,
    'kind': kind,
    'vendor': {'_id': 'v1', 'name': 'SNA Traders'},
    'date': '${date}T00:00:00.000Z',
    'refNo': ref,
    'paymentMode': kind == 'payment' ? 'upi' : null,
    'description': note,
    'amount': amount,
    'debit': credit ? 0 : amount,
    'credit': credit ? amount : 0,
  };
}

/// The figures from a real vendor statement.
final _rows = [
  _entry('purchase', '2026-06-01', 25295.96, '109', 'Outward Supply @18%'),
  _entry('payment', '2026-06-01', 20000, '40'),
  _entry('purchase', '2026-06-02', 7084, '114', 'Outward Supply @18%'),
  _entry('adjust_add', '2026-06-02', 2172, '11', 'SNA Hardware'),
  _entry('purchase', '2026-10-05', 34824, '304', 'Outward Supply @18%'),
  _entry('payment', '2026-10-05', 35000, '99'),
  _entry('purchase', '2026-10-05', 11400, '331', 'Outward Supply @18%'),
  _entry('adjust_add', '2026-10-05', 7136, '29', 'SNA Hardware'),
  _entry('purchase', '2026-10-12', 24000, '327', 'Outward Supply @18%'),
  _entry('adjust_add', '2026-10-12', 1190, '30', 'SNA Hardware'),
  _entry('payment', '2026-10-12', 20000, '108'),
];
final _statement = {
  'vendor': _vendor,
  'opening': 19994.56,
  'rows': _rows,
  'totalDebit': 133096.52,
  'totalCredit': 75000,
  'closing': 58096.52,
};

Map<String, dynamic>? _posted;

MockClient _server() => MockClient((r) async {
      final path = r.url.path.replaceFirst('/api', '');
      if (r.method == 'POST') {
        _posted = jsonDecode(r.body);
        return http.Response('{"success":true}', 201);
      }
      final Object data = switch (path) {
        '/vendors' => [_vendor],
        '/vendor-entries' => _rows.reversed.toList(),
        '/vendors/v1/statement' => _statement,
        _ => [],
      };
      return http.Response(jsonEncode({'success': true, 'data': data}), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });

Future<void> _pump(WidgetTester tester, Widget child, Size size) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider(
    create: (_) =>
        AuthService()..currentUser = {'name': 'Demo Admin', 'role': 'admin'},
    child: MaterialApp(theme: buildAppTheme(), home: child),
  ));
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  for (final size in const [Size(1280, 1100), Size(360, 1500)]) {
    final w = size.width.toInt();
    testWidgets('statement matches the vendor\'s own at ${w}px',
        (tester) => http.runWithClient(() async {
              await _pump(tester, const VendorStatementScreen(), size);
              expect(find.text('1,33,096.52'), findsNWidgets(3));
              expect(find.text('75,000.00'), findsOneWidget);
              expect(find.text('58,096.52'), findsOneWidget);
              expect(find.text('₹58,096.52'), findsOneWidget);
            }, _server));

    testWidgets('vendor list shows the balance at ${w}px',
        (tester) => http.runWithClient(() async {
              await _pump(tester, const VendorScreen(), size);
              expect(find.text('SNA Traders'), findsOneWidget);
              expect(find.text('₹58,096.52'), findsOneWidget);
              await tester.tap(find.byIcon(Icons.add_rounded));
              await tester.pumpAndSettle();
              await tester.tap(find.text('Save vendor'));
              await tester.pumpAndSettle();
              expect(find.text('Enter the vendor name'), findsOneWidget);
            }, _server));

    testWidgets('a payment can be entered at ${w}px',
        (tester) => http.runWithClient(() async {
              _posted = null;
              await _pump(tester, const VendorEntryScreen(), size);
              await tester.tap(find.byIcon(Icons.add_rounded));
              await tester.pumpAndSettle();
              final form = find.byType(VendorEntryForm);
              Finder inForm(Finder f) => find.descendant(of: form, matching: f);
              await tester.tap(inForm(find.text('Payment')));
              await tester.pumpAndSettle();
              await tester.tap(inForm(find.text('Vendor')));
              await tester.pumpAndSettle();
              await tester.tap(find.text('SNA Traders').last);
              await tester.pumpAndSettle();
              expect(inForm(find.text('Balance to pay ₹58,096.52')),
                  findsOneWidget);
              await tester.enterText(
                  inForm(find.byType(TextFormField)).first, '20,000');
              await tester.tap(find.text('Save entry'));
              await tester.pumpAndSettle();
              expect(_posted?['kind'], 'payment');
              expect(_posted?['vendor'], 'v1');
              expect(_posted?['amount'], 20000);
              expect(_posted?['paymentMode'], 'upi');
            }, _server));
  }

  test('statement PDF is created', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final bytes = await buildVendorLedgerPdf(VendorLedger.fromJson(_statement),
        DateTime(2026, 4, 1), DateTime(2026, 10, 23));
    expect(bytes.length, greaterThan(5000));
    final out = Platform.environment['PDF_OUT'];
    if (out != null) File(out).writeAsBytesSync(bytes);
  });
}
