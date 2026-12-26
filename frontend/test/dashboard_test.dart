import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mms_app/screens/auth/login_screen.dart';
import 'package:mms_app/screens/dashboard/dashboard_screen.dart';
import 'package:mms_app/services/auth_service.dart';
import 'package:mms_app/theme/app_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _today = '${DateTime.now().toIso8601String().substring(0, 10)}T10:00:00Z';
final _branch = {'_id': 'b1', 'name': 'Erode'};

/// Same shapes the backend returns.
final _api = <String, List>{
  '/stock/branch-wise': [
    {
      '_id': 'b1',
      'branch': _branch,
      'totalStored': 500,
      'totalMoveIn': 0,
      'totalMoveOut': 80,
      'totalBalance': 420,
      'materials': [
        {
          'material': {'name': 'Jockey', 'unit': 'pcs', 'category': 'c1'},
          'balance': 420
        }
      ],
    }
  ],
  '/payments': [
    // More than the API's default page of 50
    for (var i = 0; i < 60; i++)
      {'type': 'received', 'amount': 1000, 'date': _today, 'partyName': 'P$i'},
    {'type': 'paid', 'amount': 700, 'date': _today, 'partyName': 'Q'},
  ],
  '/branches': [_branch],
  '/employees': [
    {'_id': 'e1', 'branch': _branch},
    {'_id': 'e2', 'branch': _branch},
  ],
  '/attendance': [
    {'isPresent': true, 'date': _today, 'branch': _branch, 'employee': {'_id': 'e1'}},
  ],
  '/categories': [
    {'_id': 'c1', 'name': 'Shuttering'}
  ],
};

MockClient _server({Set<String> failing = const {}}) => MockClient((r) async {
      final path = r.url.path.replaceFirst('/api', '');
      if (failing.contains(path)) return http.Response('', 503);
      // Pages like the real server: 50 unless a limit is given
      final limit = int.parse(r.url.queryParameters['limit'] ?? '50');
      final data = (_api[path] ?? []).take(limit).toList();
      return http.Response(jsonEncode({'success': true, 'data': data}), 200);
    });

Future<void> _pump(WidgetTester tester, Widget child, Size size,
    Map<String, dynamic>? user) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider(
    create: (_) => AuthService()..currentUser = user,
    child: MaterialApp(theme: buildAppTheme(), home: child),
  ));
  for (var i = 0; i < 25; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const _admin = {'name': 'Demo Admin', 'role': 'admin'};

void main() {
  // An overflow at either size fails these tests.
  for (final size in const [Size(1360, 1600), Size(360, 2400)]) {
    testWidgets('dashboard shows real figures at ${size.width.toInt()}px',
        (tester) => http.runWithClient(() async {
              await _pump(tester, const DashboardScreen(), size, _admin);
              expect(find.text('420'), findsWidgets);
              expect(find.text('Shuttering'), findsOneWidget);
              expect(find.text('1 of 2'), findsOneWidget);
              // All 60 payments counted, not just the first page
              expect(find.text('₹60,000'), findsOneWidget);
              expect(find.text('₹700'), findsOneWidget);
              expect(find.text('Coimbatore'), findsNothing);

              await tester.tap(find.text('Paid out'));
              await tester.pumpAndSettle();
              expect(find.text('Q'), findsOneWidget);
            }, _server));
  }

  testWidgets('dashboard names what failed and keeps the rest',
      (tester) => http.runWithClient(() async {
            await _pump(tester, const DashboardScreen(), const Size(1360, 1600),
                _admin);
            expect(find.textContaining("Couldn't load payments"),
                findsOneWidget);
            expect(find.text('Shuttering'), findsOneWidget);
          }, () => _server(failing: {'/payments'})));

  testWidgets('menu lists only permitted screens',
      (tester) => http.runWithClient(() async {
            await _pump(tester, const DashboardScreen(),
                const Size(1360, 1000), {
              'name': 'Site User',
              'role': 'user',
              'userCategory': {
                'permissions': ['stock', 'expenses']
              },
            });
            expect(find.text('Dashboard'), findsNothing);
            expect(find.text('Payments'), findsNothing);
            expect(find.text('Material Stock'), findsWidgets);
            expect(find.text('Expenses'), findsOneWidget);
          }, _server));

  testWidgets('sign in asks for missing details', (tester) async {
    await _pump(tester, const LoginScreen(), const Size(360, 740), null);
    final signIn = find.widgetWithText(InkWell, 'Sign in');
    await tester.ensureVisible(signIn);
    await tester.pump();
    await tester.tap(signIn);
    await tester.pump();
    // Each shows twice: the empty field's hint and its error
    expect(find.text('Enter your user ID'), findsNWidgets(2));
    expect(find.text('Enter your password'), findsNWidgets(2));
  });
}
