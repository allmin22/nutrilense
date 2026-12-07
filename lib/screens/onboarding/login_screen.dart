import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:provider/provider.dart';

import '../../widgets/app_logo.dart';
import '../../services/auth_service.dart';
import '../../theme.dart';

/// 피그마: 온보딩 (Google 로그인)
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _busy = false;

  // 로그인에 성공하면 AuthGate가 알아서 다음 화면으로 바꿔 준다
  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('로그인 실패: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthService>();
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            const Spacer(),
            const AppLogo(size: 96),
            const Gap(16),
            const Text('Nutrilense',
                style: TextStyle(color: AppColors.ink, fontSize: 28, fontWeight: FontWeight.bold)),
            const Gap(8),
            const Text('광고 캡처 한 장으로\n식약처 기준을 확인해요',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 16)),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: Colors.white, foregroundColor: AppColors.ink,
                    side: const BorderSide(color: AppColors.border)),
                onPressed: _busy ? null : () => _run(() => auth.signInWithGoogle()),
                child: const Text('Google로 계속하기'),
              ),
            ),
            const Gap(8),
            TextButton(
              onPressed: _busy ? null : () => _run(() => auth.signInAsGuest()),
              child: const Text('로그인 없이 둘러보기', style: TextStyle(color: AppColors.muted)),
            ),
            const Text('계속하면 이용약관 및 개인정보처리방침에 동의하게 됩니다.',
                style: TextStyle(color: AppColors.muted, fontSize: 11)),
          ]),
        ),
      ),
    );
  }
}
