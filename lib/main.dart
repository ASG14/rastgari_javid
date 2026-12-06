import 'package:flutter/material.dart';

import 'app/app_shell.dart';
import 'core/design/app_theme_controller.dart';
import 'core/design/app_typography.dart';
import 'core/design/design_context.dart';
import 'core/network/api_client.dart';
import 'core/theme/app_spacing.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/models/auth_user.dart';
import 'features/auth/presentation/screens/login_screen.dart';

void main() {
  runApp(const RastgariJavidApp());
}

class RastgariJavidApp extends StatefulWidget {
  const RastgariJavidApp({super.key});

  @override
  State<RastgariJavidApp> createState() => _RastgariJavidAppState();
}

class _RastgariJavidAppState extends State<RastgariJavidApp> {
  late final AuthRepository _authRepository;

  AuthUser? _currentUser;
  bool _isCheckingSession = true;
  String? _sessionError;

  @override
  void initState() {
    super.initState();
    _authRepository = AuthRepository();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    setState(() {
      _isCheckingSession = true;
      _sessionError = null;
    });

    try {
      final user = await _authRepository.getCurrentUser();

      if (!mounted) return;

      setState(() {
        _currentUser = user;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _sessionError = error is ApiException
            ? error.message
            : 'ارتباط با سرور برقرار نشد. اتصال خود را بررسی کن.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isCheckingSession = false;
        });
      }
    }
  }

  void _continueToLogin() {
    setState(() {
      _currentUser = null;
      _sessionError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppThemeController.mode,
      builder: (context, mode, _) {
        return MaterialApp(
          title: 'رستگاری جاوید',
          debugShowCheckedModeBanner: false,
          themeMode: mode,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          home: Builder(builder: (context) => _buildHome(context)),
        );
      },
    );
  }

  Widget _buildHome(BuildContext context) {
    final colors = context.colors;

    if (_isCheckingSession) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: colors.primary),
              const SizedBox(height: AppSpacing.s5),
              Text(
                'در حال بررسی وضعیت ورود...',
                style: AppTypography.t7.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_sessionError != null) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.s7),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.cloud_off_outlined,
                    size: 64,
                    color: colors.warning,
                  ),
                  const SizedBox(height: AppSpacing.s5),
                  Text(
                    'بررسی وضعیت ورود ناموفق بود.',
                    textAlign: TextAlign.center,
                    style: AppTypography.t4.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s4),
                  Text(
                    _sessionError!,
                    textAlign: TextAlign.center,
                    style: AppTypography.t7.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s7),
                  FilledButton(
                    onPressed: _restoreSession,
                    child: const Text('تلاش مجدد'),
                  ),
                  TextButton(
                    onPressed: _continueToLogin,
                    child: const Text('رفتن به صفحه ورود'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (_currentUser != null) {
      return AppShell(user: _currentUser!, authRepository: _authRepository);
    }

    return LoginScreen(authRepository: _authRepository);
  }
}
