import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mms_app/screens/masters/transporter_screen.dart';
import 'package:mms_app/screens/reports/vendor_statement_screen.dart';
import 'package:mms_app/screens/transactions/payment_screen.dart';
import 'package:mms_app/screens/transactions/transport_screen.dart';
import 'package:mms_app/services/auth_service.dart';
import 'package:mms_app/theme/app_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kps = {
  '_id': 't1',
  'name': 'KPS Transport',
  'phone': '98765 43210',
  'isActive': true,
  'openingBalance': 0,
  'balance': 900,
  'trips': 2,
};
const _ravi = {
  '_id': 't2',
  'name': 'Ravi Lorry',
  'isActive': true,
  'balance': 0,
  'trips': 0,
};

final _statement = {
  'party': _kps,
  'opening': 600,
  'rows': [
    {
      '_id': 's1',
      'kind': 'trip',
      'date': '2026-11-05T00:00:00.000Z',
      'refNo': '',
      'description': 'TN45AB1234, Trichy to Salem',
      'amount': 300,
      'debit': 300,
      'credit': 0,
    },
  ],
  'totalDebit': 900,
  'totalCredit': 0,
  'closing': 900,
};

Map<String, dynamic>? _posted;

MockClient _server() => MockClient((r) async {
      final path = r.url.path.replaceFirst('/api', '');
      if (r.method == 'POST') {
        _posted = jsonDecode(r.body);
        return http.Response('{"success":true}', 201);
      }
      final Object data = switch (path) {
        '/transporters' => [_kps, _ravi],
        '/transporters/t1/statement' => _statement,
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

    testWidgets('transport statement shows trips and balance at ${w}px',
        (tester) => http.runWithClient(() async {
              await _pump(
                  tester, const VendorStatementScreen(transport: true), size);
              expect(find.text('Transport Statement'), findsOneWidget);
              expect(find.text('TN45AB1234, Trichy to Salem'), findsOneWidget);
              expect(find.text('₹900.00'), findsOneWidget);
              expect(
                  find.text(
                      'Debit is what the trips cost. Credit is what we paid.'),
                  findsOneWidget);
            }, _server));

    testWidgets('transporter list shows the balance at ${w}px',
        (tester) => http.runWithClient(() async {
              await _pump(tester, const TransporterScreen(), size);
              expect(find.text('KPS Transport'), findsOneWidget);
              expect(find.text('₹900.00'), findsOneWidget);
              expect(find.text('Settled'), findsOneWidget);
              await tester.tap(find.byIcon(Icons.add_rounded));
              await tester.pumpAndSettle();
              await tester.tap(find.text('Save transporter'));
              await tester.pumpAndSettle();
              expect(find.text('Enter the transporter name'), findsOneWidget);
            }, _server));

    testWidgets('a transporter is paid from the payment screen at ${w}px',
        (tester) => http.runWithClient(() async {
              _posted = null;
              await _pump(
                  tester,
                  Scaffold(
                      body: PaymentFormPanel(
                          defaultType: 'paid', onSaved: () {})),
                  size);
              await tester.tap(find.text('Transport').first);
              await tester.pumpAndSettle();
              await tester.tap(find.text('Transporter'));
              await tester.pumpAndSettle();
              await tester.tap(find.text('KPS Transport').last);
              await tester.pumpAndSettle();
              expect(find.text('₹900.00'),
                  findsWidgets);
              // Pay part of the balance
              await tester.enterText(find.widgetWithText(TextFormField, '900.00'), '500');
              await tester.pumpAndSettle();
              expect(find.text('₹400.00'), findsOneWidget);
              await tester.ensureVisible(find.text('Record Payment'));
              await tester.tap(find.text('Record Payment'));
              await tester.pumpAndSettle();
              expect(_posted?['category'], 'transport');
              expect(_posted?['transporter'], 't1');
              expect(_posted?['partyName'], 'KPS Transport');
              expect(_posted?['amount'], 500);
              expect(_posted?['thisWeekOutstanding'], 400);
            }, _server));
  }

  testWidgets('an older trip is linked by its typed name',
      (tester) => http.runWithClient(() async {
            await _pump(
                tester,
                Scaffold(
                  body: TransportFormPanel(
                    item: const {
                      '_id': 'x',
                      'transportName': ' kps transport ',
                      'vehicleNo': 'TN45AB1234',
                      'driverName': 'Mani',
                    },
                    onSaved: () {},
                  ),
                ),
                const Size(800, 1200));
            expect(find.text('KPS Transport'), findsOneWidget);
            expect(find.textContaining('Saved as'), findsNothing);
          }, _server));
}
