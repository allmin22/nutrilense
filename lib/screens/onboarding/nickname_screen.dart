import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:provider/provider.dart';

import '../../services/auth_service.dart';
import '../../services/user_service.dart';
import '../../theme.dart';

/// 피그마: 온보딩 2 (닉네임). Google 첫 가입 때만 보인다.
class NicknameScreen extends StatefulWidget {
  const NicknameScreen({super.key, required this.initial});
  final String initial; // 기본값 = Google 이름

  @override
  State<NicknameScreen> createState() => _NicknameScreenState();
}

class _NicknameScreenState extends State<NicknameScreen> {
  late final _c = TextEditingController(text: widget.initial);
  String? _error;
  bool _busy = false;

  Future<void> _save() async {
    final name = _c.text.trim();
    if (name.length < 2 || name.length > 12) {
      setState(() => _error = '2~12자로 입력해 주세요');
      return;
    }
    final uid = context.read<AuthService>().currentUser!.uid; // await 전에 꺼내기
    final users = context.read<UserService>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await users.create(uid, name); // 문서가 생기면 AuthGate가 홈으로 전환
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '저장 실패: $e';
        });
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('닉네임 설정')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Nutrilense에서 쓸 이름을 정해 주세요',
              style: TextStyle(color: AppColors.ink, fontSize: 20, fontWeight: FontWeight.bold)),
          const Gap(16),
          TextField(
            controller: _c,
            maxLength: 12,
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              errorText: _error,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const Spacer(),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton(
              onPressed: _busy ? null : _save,
              child: const Text('Nutrilense 시작하기'),
            ),
          ),
        ]),
      ),
    );
  }
}
