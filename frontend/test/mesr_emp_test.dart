import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mms_app/screens/transactions/mesr_emp_screen.dart';
import 'package:mms_app/services/auth_service.dart';
import 'package:mms_app/theme/app_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _today = DateTime.now().toIso8601String().substring(0, 10);

const _dc1 = {
  '_id': 'd1',
  'dcNo': '2026-12-0001',
  'villaNo': '001',
  'floor': 'Footing column',
  'rows': [
    {'type': 'inside', 'total': 17.5, 'measurementTypeName': 'Grand Beam'},
    {'type': 'inside', 'total': 25, 'measurementTypeName': 'Footing column'},
  ],
};
const _dc2 = {
  '_id': 'd2',
  'dcNo': '2026-12-0002',
  'villaNo': '02',
  'floor': 'F.F (Lintel shuttering)',
  'rows': [
    {'type': 'inside', 'total': 52, 'measurementTypeName': 'Footing column'},
  ],
};

Map<String, dynamic>? _posted;

MockClient _server() => MockClient((r) async {
      final path = r.url.path.replaceFirst('/api', '');
      if (r.method == 'POST') {
        _posted = jsonDecode(r.body);
        return http.Response('{"success":true}', 201);
      }
      final Object data = switch (path) {
        '/measurements' => [_dc1, _dc2],
        '/employees' => [
            {'_id': 'e1', 'name': 'Murugan K', 'empCode': 'E1', 'hourRate': 100},
            {'_id': 'e2', 'name': 'Ravi S', 'empCode': 'E2', 'hourRate': 80},
          ],
        '/mesr-work' => [
            {
              '_id': 'w1',
              'date': '${_today}T00:00:00.000Z',
              'rows': [
                {
                  'measurement': _dc1,
                  'measurementType': 'Grand Beam',
                  'employees': [
                    {
                      'employee': {'_id': 'e1', 'name': 'Murugan K'},
                      'hours': 8,
                      'rate': 120
                    },
                    {
                      'employee': {'_id': 'e2', 'name': 'Ravi S', 'hourRate': 80},
                      'hours': 4.5
                    },
                  ],
                },
              ],
            }
          ],
        _ => [],
      };
      return http.Response(jsonEncode({'success': true, 'data': data}), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });

Future<void> _pump(WidgetTester tester, Size size) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider(
    create: (_) =>
        AuthService()..currentUser = {'name': 'Demo Admin', 'role': 'admin'},
    child: MaterialApp(theme: buildAppTheme(), home: const MesrEmpScreen()),
  ));
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  test('types come from the DC rows, openings left out', () {
    expect(dcTypes(_dc1), ['Grand Beam', 'Footing column']);
    expect(dcTitle(_dc2), 'DC 2026-12-0002, Villa 02, F.F (Lintel shuttering)');
    expect(hoursText(4.5), '4.5');
    expect(hoursText(8), '8');
  });

  for (final size in const [Size(1280, 1100), Size(390, 1400)]) {
    final w = size.width.toInt();
    testWidgets('lists entries and saves rows for two DCs at ${w}px',
        (tester) => http.runWithClient(() async {
              _posted = null;
              await _pump(tester, size);
              expect(find.text('Murugan K'), findsOneWidget);
              expect(find.text('12.5 h'), findsWidgets);
              // Murugan's saved rate 120; Ravi's entry has none, so his hour rate 80
              expect(find.text('8 h × ₹120.00'), findsOneWidget);
              expect(find.text('4.5 h × ₹80.00'), findsOneWidget);
              expect(find.text('₹1,320.00'), findsWidgets);

              await tester.tap(find.byIcon(Icons.add_rounded).first);
              await tester.pumpAndSettle();
              final form = find.byType(MesrEmpForm);
              Finder inForm(Finder f) =>
                  find.descendant(of: form, matching: f);

              Future<void> fillRow(int i, String dcNo, String type,
                  List<String> names, List<String> hours,
                  {int skip = 0}) async {
                await tester.tap(inForm(find.text('Choose a DC')).first);
                await tester.pumpAndSettle();
                await tester.tap(find.textContaining('DC $dcNo').last);
                await tester.pumpAndSettle();
                // A DC with one type picks it by itself
                if (type != 'auto') {
                  await tester.tap(inForm(
                      find.byType(DropdownButtonFormField<String>)).at(i));
                  await tester.pumpAndSettle();
                  await tester.tap(find.text(type).last);
                  await tester.pumpAndSettle();
                }
                await tester.tap(inForm(find.text('Choose employees')).first);
                await tester.pumpAndSettle();
                for (final n in names) {
                  await tester.tap(find.text(n).last);
                  await tester.pump();
                }
                await tester.tap(find.byType(FilledButton).last);
                await tester.pumpAndSettle();
                final fields = inForm(find.widgetWithText(TextFormField, 'Hours'));
                for (var k = 0; k < hours.length; k++) {
                  await tester.enterText(fields.at(skip + k), hours[k]);
                }
                await tester.pump();
              }

              await fillRow(0, '2026-12-0001', 'Footing column',
                  ['Murugan K', 'Ravi S'], ['6', '7.5']);
              await tester.ensureVisible(inForm(find.text('Add row')));
              await tester.tap(inForm(find.text('Add row')));
              await tester.pumpAndSettle();
              await fillRow(1, '2026-12-0002', 'auto', ['Ravi S'], ['3'],
                  skip: 2);
              expect(inForm(find.text('16.5')), findsOneWidget);
              // Rates come from the master: 6×100 + 7.5×80 + 3×80
              expect(inForm(find.text('₹1,440.00')), findsOneWidget);

              await tester.tap(find.text('Save entry'));
              await tester.pumpAndSettle();
              expect(_posted, isNotNull);
              expect(_posted!['rows'], [
                {
                  'measurement': 'd1',
                  'measurementType': 'Footing column',
                  'employees': [
                    {'employee': 'e1', 'hours': 6.0, 'rate': 100.0},
                    {'employee': 'e2', 'hours': 7.5, 'rate': 80.0},
                  ],
                },
                {
                  'measurement': 'd2',
                  'measurementType': 'Footing column',
                  'employees': [
                    {'employee': 'e2', 'hours': 3.0, 'rate': 80.0},
                  ],
                },
              ]);
            }, _server));
  }

  testWidgets('saving asks for a DC first', (tester) => http.runWithClient(() async {
        _posted = null;
        await _pump(tester, const Size(1280, 1100));
        await tester.tap(find.byIcon(Icons.add_rounded).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save entry'));
        await tester.pump();
        expect(find.text('Row 1: choose a DC.'), findsOneWidget);
        expect(_posted, isNull);
      }, _server));

  testWidgets('the list prints as a PDF', (tester) async {
    final entries = [
      {
        'date': '${_today}T00:00:00.000Z',
        'rows': [
          {
            'measurement': _dc1,
            'measurementType': 'Grand Beam',
            'employees': [
              {'employee': {'_id': 'e1', 'name': 'Murugan K'}, 'hours': 8, 'rate': 120},
              {'employee': {'_id': 'e2', 'name': 'Ravi S'}, 'hours': 4.5},
            ],
          },
          {
            'measurement': _dc2,
            'measurementType': 'Footing column',
            'employees': [
              {'employee': {'_id': 'e2', 'name': 'Ravi S'}, 'hours': 3},
            ],
          },
        ],
      }
    ];
    final day = DateTime.now();
    final bytes = await tester
        .runAsync(() => buildMesrEmpPdf(entries, from: day, to: day));
    expect(bytes, isNotNull);
    expect(String.fromCharCodes(bytes!.take(5)), '%PDF-');
    const out = String.fromEnvironment('SHOTS');
    if (out.isNotEmpty) File('$out/mesr_emp.pdf').writeAsBytesSync(bytes);
  });

  testWidgets('PDF button is on the screen', (tester) => http.runWithClient(() async {
        await _pump(tester, const Size(390, 1400));
        expect(tester.takeException(), isNull);
        expect(find.text('PDF'), findsOneWidget);
      }, _server));

  test('filters keep only the matching lines', () {
    final entries = [
      {
        '_id': 'w1',
        'rows': [
          {
            'measurement': _dc1,
            'measurementType': 'Grand Beam',
            'employees': [
              {'employee': {'_id': 'e1'}, 'hours': 8, 'rate': 100},
              {'employee': {'_id': 'e2'}, 'hours': 4, 'rate': 50},
            ],
          },
          {
            'measurement': _dc2,
            'measurementType': 'Footing column',
            'employees': [
              {'employee': {'_id': 'e1'}, 'hours': 2, 'rate': 100},
            ],
          },
        ],
      },
    ];
    final ravi = filterEntries(entries, employee: 'e2');
    expect(ravi.length, 1);
    expect(entryHours(ravi.first), 4);
    expect(entryAmount(ravi.first), 200);
    expect(entryAmount(filterEntries(entries, dc: 'd2').first), 200);
    expect(entryHours(filterEntries(entries, type: 'Grand Beam').first), 12);
    expect(filterEntries(entries, employee: 'e2', dc: 'd2'), isEmpty);
    // The original entry is untouched
    expect(entryAmount(entries.first), 1200);
  });

  testWidgets('the employee filter narrows the list',
      (tester) => http.runWithClient(() async {
            await _pump(tester, const Size(1280, 1100));
            await tester.tap(find.text('All employees'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Ravi S').last);
            await tester.pumpAndSettle();
            expect(find.text('Murugan K'), findsNothing);
            expect(find.text('₹360.00'), findsWidgets);
            await tester.tap(find.text('Clear filters'));
            await tester.pumpAndSettle();
            expect(find.text('Murugan K'), findsOneWidget);
          }, _server));
}
