import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../constants/company_info.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/logo_mark.dart';
import 'form_skyline.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

const _panel = Color(0xFFE8F4EC);

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _userIdCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _userIdCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await context
        .read<AuthService>()
        .login(_userIdCtrl.text.trim(), _passCtrl.text.trim());
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (res['success'] != true) {
        _error = res['message']?.toString() ?? 'Sign in failed. Try again.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 860;
    return Scaffold(
      backgroundColor: wide ? _panel : AppColors.forest,
      body: wide
          ? Row(children: [
              const Expanded(flex: 6, child: _BrandPanel()),
              Expanded(flex: 5, child: _formPanel(size.height)),
            ])
          : SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: size.height),
                child: Column(children: [
                  SizedBox(
                    height: (size.height * 0.36).clamp(244, 380),
                    child: const SafeArea(
                      bottom: false,
                      child: Center(child: _Brand(markSize: 120, center: true)),
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    constraints: BoxConstraints(minHeight: size.height * 0.64),
                    padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
                    decoration: const BoxDecoration(
                      color: _panel,
                      borderRadius:
                          BorderRadius.vertical(top: Radius.circular(20)),
                    ),
                    child: _form(compact: true),
                  ),
                ]),
              ),
            ),
    );
  }

  Widget _formPanel(double height) {
    // Short windows need the room for the form itself
    final skyline = height >= 660 ? (height * 0.27).clamp(170.0, 300.0) : 0.0;
    return Column(children: [
      Expanded(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(40, 32, 40, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: _form(),
            ),
          ),
        ),
      ),
      if (skyline > 0)
        SizedBox(
          height: skyline,
          width: double.infinity,
          child: ListenableBuilder(
            listenable: Listenable.merge([_userIdCtrl, _passCtrl]),
            builder: (_, __) => FormSkyline(
              hasUser: _userIdCtrl.text.trim().isNotEmpty,
              hasPassword: _passCtrl.text.isNotEmpty,
            ),
          ),
        ),
    ]);
  }

  InputDecoration _decoration(IconData icon, {Widget? suffix}) {
    OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: c, width: w),
        );
    return InputDecoration(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      prefixIcon: Padding(
        padding: const EdgeInsets.only(left: 16, right: 12),
        child: Icon(icon, size: 22),
      ),
      prefixIconConstraints: const BoxConstraints(minHeight: 48),
      // Green while typing in this field, quiet otherwise
      prefixIconColor: WidgetStateColor.resolveWith((s) =>
          s.contains(WidgetState.error)
              ? AppColors.brick
              : s.contains(WidgetState.focused)
                  ? AppColors.green
                  : AppColors.muted),
      suffixIcon: suffix,
      errorStyle: const TextStyle(fontSize: 14, color: AppColors.brick),
      enabledBorder: border(const Color(0xFF86A594), 1),
      focusedBorder: border(AppColors.green, 2),
      errorBorder: border(AppColors.brick, 1),
      focusedErrorBorder: border(AppColors.brick, 2),
    );
  }

  Widget _form({bool compact = false}) {
    return AutofillGroup(
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Sign in',
                style: TextStyle(
                    fontSize: compact ? 34 : 44, height: 1.05, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text('Use the user ID your administrator gave you.',
                style: TextStyle(fontSize: 17, color: Color(0xFF45574D))),
            SizedBox(height: compact ? 20 : 30),
            _label('User ID'),
            TextFormField(
              controller: _userIdCtrl,
              autofillHints: const [AutofillHints.username],
              textInputAction: TextInputAction.next,
              autocorrect: false,
              decoration: _decoration(Icons.person_outline_rounded),
              style: const TextStyle(fontSize: 16),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Enter your user ID' : null,
            ),
            const SizedBox(height: 18),
            _label('Password'),
            TextFormField(
              controller: _passCtrl,
              obscureText: _obscure,
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _login(),
              style: const TextStyle(fontSize: 16),
              decoration: _decoration(
                Icons.lock_outline_rounded,
                suffix: IconButton(
                  tooltip: _obscure ? 'Show password' : 'Hide password',
                  icon: Icon(
                      _obscure
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: AppColors.muted,
                      size: 20),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              validator: (v) =>
                  (v ?? '').isEmpty ? 'Enter your password' : null,
            ),
            // The error opens in place, next to what needs fixing
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              child: _error == null
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Semantics(
                        liveRegion: true,
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.error_outline_rounded,
                                  size: 20, color: AppColors.brick),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(_error!,
                                    style: const TextStyle(
                                        fontSize: 15,
                                        color: AppColors.brick)),
                              ),
                            ]),
                      ),
                    ),
            ),
            SizedBox(height: compact ? 22 : 26),
            SizedBox(
              width: double.infinity,
              height: 58,
              child: ElevatedButton(
                onPressed: _loading ? null : _login,
                style: ElevatedButton.styleFrom(
                    disabledBackgroundColor: AppColors.green,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12))),
                child: _loading
                    ? const ButtonLoader()
                    : const Text('Sign in',
                        style: TextStyle(
                            fontSize: 19, fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
      );
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) => Container(
        color: AppColors.forest,
        height: double.infinity,
        padding: const EdgeInsets.all(56),
        child: LayoutBuilder(
          builder: (_, c) => Align(
            alignment: Alignment.bottomLeft,
            child: _Brand(markSize: (c.maxHeight * 0.55).clamp(140, 420)),
          ),
        ),
      );
}

class _Brand extends StatelessWidget {
  final double markSize;
  final bool center;
  const _Brand({required this.markSize, this.center = false});

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            center ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          LogoMark(size: markSize, onDark: true, animate: true),
          SizedBox(height: center ? 18 : 32),
          Text(CompanyInfo.name,
              style: TextStyle(
                  color: Colors.white,
                  fontSize: center ? 30 : 52,
                  height: 1.05,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(CompanyInfo.tagline,
              style: TextStyle(
                  color: const Color(0xFFB9D9C8), fontSize: center ? 15 : 19)),
        ],
      );
}
