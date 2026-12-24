import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'services/auth_service.dart';
import 'screens/auth/login_screen.dart';
import 'screens/dashboard/dashboard_screen.dart';
import 'theme/app_theme.dart';
import 'widgets/common_widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Draw behind transparent system bars; the app is mostly on dark green
  // headers, so use light status bar icons
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthService()),
      ],
      child: const MMSApp(),
    ),
  );
}

class MMSApp extends StatelessWidget {
  const MMSApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MSM & CO',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      // Keep content clear of Android's gesture / navigation bar
      builder: (context, child) => ColoredBox(
        color: Colors.white,
        child: SafeArea(
            top: false, left: false, right: false, child: child!),
      ),
      home: const AuthWrapper(),
    );
  }
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});
  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AuthService>().checkAuth();
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    if (auth.isLoading) {
      return const Scaffold(
        body: AppLoader(message: 'Signing you in…'),
      );
    }
    return auth.isLoggedIn ? const DashboardScreen() : const LoginScreen();
  }
}
