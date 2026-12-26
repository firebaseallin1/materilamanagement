import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/intl.dart';
import 'package:mms_app/screens/reports/account_report_screen.dart';
import 'package:mms_app/screens/transactions/attendance_screen.dart';
import 'package:mms_app/screens/transactions/transport_screen.dart';
import 'package:mms_app/screens/reports/attendance_report_screen.dart';
import 'package:mms_app/screens/reports/expense_report_screen.dart';
import 'package:mms_app/screens/reports/profit_loss_screen.dart';
import 'package:mms_app/screens/reports/reports_screen.dart';
import 'package:mms_app/screens/reports/vendor_statement_screen.dart';
import 'package:mms_app/screens/reports/villa_report_screen.dart';
import 'package:mms_app/services/auth_service.dart';
import 'package:mms_app/services/report_pdf.dart';
import 'package:mms_app/theme/app_theme.dart';
import 'package:mms_app/widgets/report_kit.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Folder to save screenshots in: flutter test --dart-define=SHOTS=<folder>
const _shots = String.fromEnvironment('SHOTS');

final _today = DateUtils.dateOnly(DateTime.now());
String _d(int daysAgo) =>
    DateFormat('yyyy-MM-dd').format(_today.subtract(Duration(days: daysAgo)));
// Dates inside this week, so every default period includes them
String _w(int i) {
  final sun = _today.subtract(Duration(days: _today.weekday % 7));
  final d = sun.add(Duration(days: i));
  return '${DateFormat('yyyy-MM-dd').format(d.isAfter(_today) ? _today : d)}T00:00:00.000Z';
}

final _branch = {'_id': 'b1', 'name': 'Saibaba Colony'};
final _emp1 = {'_id': 'e1', 'name': 'Murugan K', 'empCode': 'E014'};
final _emp2 = {'_id': 'e2', 'name': 'Selvi R', 'empCode': 'E022'};

final _data = <String, Object>{
  '/branches': [
    _branch,
    {'_id': 'b2', 'name': 'Vilankurichi Yard'}
  ],
  '/payments': [
    {
      'type': 'received',
      'category': 'measurement',
      'amount': 185000,
      'paymentMode': 'online',
      'partyName': 'Sri Vari Builders',
      'date': _w(1),
      'branch': _branch
    },
    {
      'type': 'received',
      'category': 'regular',
      'amount': 42500,
      'paymentMode': 'upi',
      'partyName': 'Kovai Homes',
      'date': _w(2)
    },
    {
      'type': 'paid',
      'category': 'labor',
      'amount': 38400,
      'paymentMode': 'cash',
      'partyName': 'Weekly wages',
      'date': _w(2),
      'employee': 'e1'
    },
    {
      'type': 'paid',
      'category': 'transport',
      'amount': 12600,
      'paymentMode': 'upi',
      'partyName': 'KPS Transport',
      'date': _w(3)
    },
    {
      'type': 'paid',
      'category': 'vendor',
      'amount': 75000,
      'paymentMode': 'online',
      'partyName': 'SNA Traders',
      'date': _w(3)
    },
  ],
  '/expenses': [
    {
      'category': 'Diesel',
      'description': 'JCB, 60 litres',
      'amount': 5820,
      'date': _w(1),
      'branch': _branch
    },
    {
      'category': 'Tea and snacks',
      'description': 'Site crew',
      'amount': 640,
      'date': _w(2),
      'branch': _branch
    },
    {
      'category': 'Diesel',
      'description': 'Tipper lorry',
      'amount': 4210.5,
      'date': _w(3),
      'branch': {'name': 'Vilankurichi Yard'}
    },
    {
      'category': 'Tools',
      'description':
          'Measuring tape, trowels and two spirit levels for the new crew',
      'amount': 2380,
      'date': _w(3)
    },
  ],
  '/advances': [
    {'type': 'given', 'amount': 3000, 'date': _w(1), 'employee': _emp2},
    {'type': 'returned', 'amount': 1000, 'date': _w(3), 'employee': _emp2},
  ],
  '/measurements': [
    {
      'dcNo': 'DC-2291',
      'totalAmount': 128450,
      'location': 'Vadavalli',
      'villaNo': 'Villa 12',
      'date': _w(1)
    },
    {
      'dcNo': 'DC-2296',
      'totalAmount': 96320,
      'location': 'Thudiyalur',
      'site': 'Block B',
      'date': _w(2)
    },
    // Villa 5 is the sample villa sheet: 4 lines, ₹84,433.80
    {
      'dcNo': 'DC-101',
      'amount': 55,
      'totalAmount': 23038.4,
      'villaNo': 'Villa 5',
      'date': _w(0),
      'rows': [
        {'type': 'inside', 'total': 418.88, 'measurementTypeName': 'Footing'}
      ]
    },
    {
      'dcNo': 'DC-102',
      'amount': 55,
      'totalAmount': 37612.85,
      'villaNo': 'villa 5 ',
      'date': _w(1),
      'rows': [
        {
          'type': 'inside',
          'total': 683.87,
          'measurementTypeName': 'Plinth beam'
        }
      ]
    },
    {
      'dcNo': 'DC-103',
      'amount': 55,
      'totalAmount': 23782.55,
      'villaNo': 'Villa 5',
      'date': _w(2),
      'rows': [
        {
          'type': 'inside',
          'total': 342.25,
          'measurementTypeName': 'Column covering'
        },
        {
          'type': 'inside',
          'total': 90.16,
          'measurementTypeName': 'Basement beam'
        }
      ]
    },
  ],
  '/attendance': [
    for (var i = 0; i <= _today.weekday % 7; i++) ...[
      {
        'employee': _emp1,
        'branch': _branch,
        'date': '${_d(i)}T00:00:00.000Z',
        'isPresent': true,
        'otHours': i == 0 ? 2 : 0,
        'hourRate': 75,
        'otEnabled': true
      },
      {
        'employee': _emp2,
        'branch': _branch,
        'date': '${_d(i)}T00:00:00.000Z',
        'isPresent': i != 1,
        'otHours': 0,
        'hourRate': 62.5
      },
    ],
  ],
  '/attendance/summary': [
    {
      '_id': 'e1',
      'name': 'Murugan K',
      'empCode': 'E014',
      'earnings': 4500,
      'previousOutstanding': 1200
    },
    {
      '_id': 'e2',
      'name': 'Selvi R',
      'empCode': 'E022',
      'earnings': 3000,
      'previousOutstanding': 0
    },
  ],
  '/materials': [
    {'_id': 'm1', 'name': 'Cement', 'unit': 'bags'},
    {'_id': 'm2', 'name': 'TMT Steel 12mm', 'unit': 'kg'},
    {'_id': 'm3', 'name': 'M Sand', 'unit': 'units'},
  ],
  '/employees': [
    _emp1,
    _emp2,
    {'_id': 'e3', 'name': 'Ravi P', 'empCode': 'E031'}
  ],
  '/users': [
    {'_id': 'u1', 'name': 'Kannan', 'userId': 'kannan'},
  ],
  '/user-expenses/ledger': {
    'user': {'name': 'Kannan'},
    'previousPending': 2500,
    'attendanceTotal': 7500,
    'expenseTotal': 1240,
    'total': 11240,
    'paidTotal': 8000,
    'pending': 3240,
    'expenses': [
      {'category': 'Fuel', 'description': 'Bike', 'amount': 1240, 'date': _w(1)}
    ],
    'payments': [
      {'_id': 'p9', 'paymentMode': 'cash', 'amount': 8000, 'date': _w(2)}
    ],
    'attendance': [
      {
        'employee': _emp1,
        'branch': _branch,
        'date': '${_d(0)}T00:00:00.000Z',
        'isPresent': true,
        'otHours': 1,
        'hourRate': 75
      },
    ],
  },
  '/vendors': [
    {
      '_id': 'v1',
      'name': 'SNA Traders',
      'address': 'Gandhipuram, Coimbatore',
      'gstNo': '33ABCDE1234F1Z5'
    },
  ],
  '/vendors/v1/statement': {
    'vendor': {
      '_id': 'v1',
      'name': 'SNA Traders',
      'address': 'Gandhipuram, Coimbatore',
      'gstNo': '33ABCDE1234F1Z5'
    },
    'opening': 19994.56,
    'rows': [
      {
        'kind': 'purchase',
        'date': _w(1),
        'refNo': '1182',
        'description': '',
        'debit': 113101.96,
        'credit': 0
      },
      {
        'kind': 'payment',
        'date': _w(2),
        'refNo': '',
        'description': '',
        'paymentMode': 'online',
        'debit': 0,
        'credit': 75000
      },
    ],
    'totalDebit': 133096.52,
    'totalCredit': 75000,
    'closing': 58096.52,
  },
};

MockClient _server() => MockClient((r) async {
      final path = r.url.path.replaceFirst('/api', '');
      return http.Response(
          jsonEncode({'success': true, 'data': _data[path] ?? []}), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });

bool _fontsLoaded = false;
Future<void> _loadFonts() async {
  if (_fontsLoaded || _shots.isEmpty) return;
  _fontsLoaded = true;
  final anek = FontLoader('AnekLatin');
  for (final w in [400, 500, 600, 700]) {
    anek.addFont(rootBundle.load('assets/fonts/AnekLatin-$w.ttf'));
  }
  await anek.load();
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '';
  final icons = File(
      '$flutterRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf');
  if (icons.existsSync()) {
    final l = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
    await l.load();
  }
}

final _shotKey = GlobalKey();

Future<void> _pump(WidgetTester tester, Widget child, Size size,
    {String role = 'admin'}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.runAsync(_loadFonts);
  await tester.pumpWidget(RepaintBoundary(
    key: _shotKey,
    child: ChangeNotifierProvider(
      create: (_) =>
          AuthService()..currentUser = {'name': 'Demo Admin', 'role': role},
      child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          home: child),
    ),
  ));
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  if (_shots.isEmpty) return;
  final boundary =
      _shotKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final img = await boundary.toImage();
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

const _wide = Size(1280, 900), _phone = Size(360, 1400);

void main() {
  final screens = <String, Widget Function()>{
    'profit_loss': () => const ProfitLossScreen(),
    'expense': () => const ExpenseReportScreen(),
    'account': () => const AccountReportScreen(),
    'measurements': () => const ReportsScreen(),
    'vendor': () => const VendorStatementScreen(),
    'attendance': () => const AttendanceReportScreen(),
    'villa': () => const VillaReportScreen(),
  };

  for (final e in screens.entries) {
    for (final (label, size) in [('wide', _wide), ('phone', _phone)]) {
      testWidgets('${e.key} report fits a $label screen', (tester) async {
        await http.runWithClient(() async {
          await _pump(tester, e.value(), size);
          expect(tester.takeException(), isNull);
          await _shot(tester, '${e.key}_$label');
        }, _server);
      });
    }
  }

  testWidgets('villa report shows all villas with a summary first',
      (tester) async {
    await http.runWithClient(() async {
      await _pump(tester, const VillaReportScreen(), _wide);
      expect(find.text('All villas'), findsOneWidget);
      expect(find.text('Summary of Saibaba Colony'), findsOneWidget);
      // Villa 5 sorts before Villa 12, and 'villa 5 ' is the same villa
      final v5 = tester.getTopLeft(find.text('Villa 5').first).dy;
      final v12 = tester.getTopLeft(find.text('Villa 12').first).dy;
      expect(v5, lessThan(v12));
      // Villa 12's DC has no rows, so its saved amount is used
      expect(find.text('₹1,28,450.00'), findsWidgets);
      expect(find.text('₹2,12,883.80'), findsWidgets);
    }, _server);
  });

  testWidgets('villa report lists every DC of one villa with its total',
      (tester) async {
    await http.runWithClient(() async {
      await _pump(tester, const VillaReportScreen(), _wide);
      await tester.tap(find.text('All villas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Villa 5').last);
      await tester.pumpAndSettle();
      expect(find.text('Saibaba Colony, Villa 5'), findsOneWidget);
      expect(find.text('Villa 12'), findsNothing);
      expect(find.text('DC-103'), findsOneWidget);
      expect(find.text('Column covering, Basement beam'), findsOneWidget);
      expect(find.text('Footing'), findsOneWidget);
      expect(find.text('₹84,433.80'), findsWidgets);
      expect(find.text('1,535.16'), findsWidgets);
    }, _server);
  });

  test('Excel has the summary sheet first, then one sheet per villa', () {
    final day = DateTime(2026, 12, 1);
    final xlsx = buildVillaXlsx(
      branch: 'Royal Kalpataru',
      from: day,
      to: day,
      villas: [
        VillaTotals(
            'Villa 1', 1, [VillaLine(day, 'DC-1', 'Footing', 418.88, 55)]),
        VillaTotals('Villa 2', 0, []),
      ],
    );
    final zip = ZipDecoder().decodeBytes(xlsx);
    String part(String name) => utf8.decode(zip.findFile(name)!.content);
    final book = part('xl/workbook.xml');
    expect(
        RegExp(r'<sheet name="([^"]+)"')
            .allMatches(book)
            .map((m) => m[1])
            .toList(),
        ['Summary', 'Villa 1', 'Villa 2']);
    final sum = part('xl/worksheets/sheet1.xml');
    expect(sum, contains('ROYAL KALPATARU - ALL VILLAS'));
    expect(sum, contains('<f>SUM(E4:E5)</f><v>23038.4</v>'));
    final v1 = part('xl/worksheets/sheet2.xml');
    expect(v1, contains('DC-1'));
    expect(v1, contains('<f>E4*F4</f><v>23038.4</v>'));
    if (_shots.isNotEmpty) File('$_shots/villa.xlsx').writeAsBytesSync(xlsx);
  });

  test('one line per DC, named by its floor, net of openings', () {
    final lines = villaLines([
      {
        'dcNo': '9',
        'amount': 50,
        'floor': 'G.F',
        'date': '2026-12-02',
        'rows': [
          {'type': 'inside', 'total': 120, 'measurementTypeName': 'Lintel'},
          {'type': 'open', 'total': 20},
        ]
      },
      {
        'dcNo': '8',
        'amount': 60,
        'date': '2026-12-01',
        'rows': [
          {'type': 'inside', 'total': 200, 'measurementTypeName': 'Roof slab'},
          {'type': 'inside', 'total': 50, 'measurementTypeName': 'Sunshade'},
          {'type': 'open', 'total': 10},
        ]
      },
    ]);
    expect([
      for (final l in lines) '${l.dcNo} ${l.description} ${l.qty}'
    ], [
      '8 Roof slab, Sunshade 240.0',
      '9 G.F 100.0',
    ]);
    expect(lines.fold(0.0, (s, l) => s + l.amount), 14400 + 5000);
  });

  testWidgets('attendance filters several employees and offers a PDF',
      (tester) async {
    await http.runWithClient(() async {
      await _pump(tester, const AttendanceScreen(), _wide);
      expect(tester.takeException(), isNull);
      final all = find.textContaining('Murugan K').evaluate().length;
      expect(all, greaterThan(0));
      expect(find.text('PDF'), findsOneWidget);

      await tester.tap(find.text('All Employees'));
      await tester.pumpAndSettle();
      expect(find.text('Choose employees'), findsOneWidget);
      Finder inDialog(String t) =>
          find.descendant(of: find.byType(AlertDialog), matching: find.text(t));
      await tester.tap(inDialog('Selvi R'));
      await tester.tap(inDialog('Ravi P'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show 2 employees'));
      await tester.pumpAndSettle();
      expect(find.text('2 employees'), findsOneWidget);
      expect(find.textContaining('Murugan K'), findsNothing);
      expect(find.textContaining('Selvi R'), findsWidgets);
      await _shot(tester, 'attendance_screen_multi');
    }, _server);
  });

  test('a place links its branch only when it names one', () {
    final branches = [
      {'_id': 'b1', 'name': 'Saibaba Colony'},
      {'_id': 'b2', 'name': 'Vilankurichi Yard'},
    ];
    expect(branchIdFor('Saibaba Colony', branches), 'b1');
    expect(branchIdFor('  saibaba   colony ', branches), 'b1');
    expect(branchIdFor('gandhipuram', branches), isNull);
    expect(branchIdFor('Saibaba', branches), isNull);
    expect(branchIdFor('', branches), isNull);
  });

  test('a trip shows its typed place, or an older trip its branch', () {
    expect(transportPlace({'fromPlace': ' Ukkadam yard '}, from: true),
        'Ukkadam yard');
    expect(
        transportPlace({
          'fromPlace': '',
          'toBranch': {'name': 'Saibaba Colony'}
        }, from: false),
        'Saibaba Colony');
    expect(transportPlace({}, from: true, empty: '—'), '—');
  });

  testWidgets('transport form takes any typed place and suggests branches',
      (tester) async {
    await http.runWithClient(() async {
      await _pump(
          tester,
          Scaffold(
              body: TransportFormPanel(item: const {
            'vehicleNo': 'TN 38 AB 1234',
            'driverName': 'Mani',
            'fromBranch': {'_id': 'b1', 'name': 'Saibaba Colony'},
            'toPlace': 'Customer site, Annur',
            'date': '2026-12-20T00:00:00.000Z',
          }, onSaved: () {})),
          _phone);
      expect(tester.takeException(), isNull);
      // An older trip opens with its branch name as the typed place
      expect(find.text('Saibaba Colony'), findsOneWidget);
      expect(find.text('Customer site, Annur'), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<String>).evaluate().length,
          lessThan(3)); // only transporter and material remain
      final to = find.widgetWithText(TextFormField, 'Customer site, Annur');
      await tester.enterText(to, 'Vilan');
      await tester.pumpAndSettle();
      expect(find.text('Vilankurichi Yard'), findsOneWidget);
      await _shot(tester, 'transport_form');
      await tester.tap(find.text('Vilankurichi Yard'));
      await tester.pumpAndSettle();

      // Material is picked from a searchable list
      await tester.tap(find.text('Material'));
      await tester.pumpAndSettle();
      expect(find.text('Choose material'), findsOneWidget);
      expect(find.text('Cement'), findsOneWidget);
      await tester.enterText(
          find.descendant(
              of: find.byType(AlertDialog), matching: find.byType(TextField)),
          'steel');
      await tester.pumpAndSettle();
      expect(find.text('Cement'), findsNothing);
      await _shot(tester, 'transport_material_search');
      await tester.tap(find.text('TMT Steel 12mm'));
      await tester.pumpAndSettle();
      expect(find.text('Choose material'), findsNothing);
      expect(find.text('TMT Steel 12mm'), findsOneWidget);
    }, _server);
  });

  testWidgets('profit and loss adds up', (tester) async {
    await http.runWithClient(() async {
      await _pump(tester, const ProfitLossScreen(), _wide);
      // In 2,27,500; out 1,26,000 paid + 13,050.50 expenses + 2,000 advances
      expect(find.text('₹2,27,500.00'), findsWidgets);
      expect(find.text('₹1,41,050.50'), findsWidgets);
      expect(find.text('Net profit'), findsOneWidget);
      expect(find.text('₹86,449.50'), findsOneWidget);
    }, _server);
  });

  testWidgets('expense category filter narrows the total', (tester) async {
    await http.runWithClient(() async {
      await _pump(tester, const ExpenseReportScreen(), _wide);
      expect(find.text('₹13,050.50'), findsWidgets);
      await tester.tap(find.text('All categories'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Diesel').last);
      await tester.pumpAndSettle();
      expect(find.text('₹10,030.50'), findsWidgets);
    }, _server);
  });

  testWidgets('a user sees their own credit, not the date presets',
      (tester) async {
    await http.runWithClient(() async {
      await _pump(tester, const AttendanceReportScreen(), _phone, role: 'user');
      expect(tester.takeException(), isNull);
      expect(find.text('Credit for Kannan'), findsOneWidget);
      expect(find.text('₹3,240.00'), findsOneWidget);
      expect(find.text('This month'), findsNothing);
      expect(find.text('Attendance PDF'), findsNothing);
      await _shot(tester, 'attendance_user_phone');
    }, _server);
  });

  testWidgets('presets pick whole weeks, months and the April year', (_) async {
    final now = DateTime(2026, 12, 24); // a Thursday
    expect(ReportPreset.week.range(now),
        (DateTime(2026, 12, 20), DateTime(2026, 12, 26)));
    expect(ReportPreset.lastMonth.range(now),
        (DateTime(2026, 11, 1), DateTime(2026, 11, 30)));
    expect(ReportPreset.year.range(DateTime(2027, 2, 3)),
        (DateTime(2026, 4, 1), DateTime(2027, 3, 31)));
  });

  testWidgets('report PDF is created with the app font', (tester) async {
    final bytes = await tester.runAsync(() => buildReportPdf(
          title: 'Expense Report',
          from: DateTime(2026, 12, 1),
          to: DateTime(2026, 12, 31),
          filters: ['Branch: All branches'],
          figures: [PdfFigure('Total spent', rupees(13050.5), strong: true)],
          tables: [
            PdfTable(
              title: 'Every expense',
              columns: const [
                PdfCol('Date', width: 58),
                PdfCol('Category'),
                PdfCol('Amount (₹)', width: 80, numeric: true),
              ],
              rows: [
                for (var i = 0; i < 120; i++)
                  PdfRow(['1 Dec 26', 'Diesel – JCB', amountOrDash(i * 10.5)]),
              ],
              total: PdfRow(['', 'Total', amountOrDash(75000)]),
            ),
          ],
        ));
    expect(bytes, isNotNull);
    expect(String.fromCharCodes(bytes!.take(5)), '%PDF-');
    if (_shots.isNotEmpty) File('$_shots/report.pdf').writeAsBytesSync(bytes);
  });
}
