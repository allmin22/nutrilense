import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthService {
  final _auth = FirebaseAuth.instance;

  /// google-services.json의 웹 클라이언트 ID (client_type 3).
  /// Android에서 Google ID 토큰을 받으려면 필요하다.
  static const _webClientId =
      '538011636104-rdmi765g2dstdkkg73bqem0qids4mpv4.apps.googleusercontent.com';
  static bool _googleReady = false;

  // userChanges: 로그인·로그아웃뿐 아니라 게스트→Google 연결도 감지
  Stream<User?> authChanges() => _auth.userChanges();
  User? get currentUser => _auth.currentUser;

  /// 브라우저를 거치지 않고 Android 기본 Google 계정 선택 창으로 로그인한다.
  /// (signInWithProvider의 브라우저 방식은 에뮬레이터에서 앱이 종료되는 문제가 있었음)
  Future<OAuthCredential> _googleCredential() async {
    final google = GoogleSignIn.instance;
    if (!_googleReady) {
      await google.initialize(serverClientId: _webClientId);
      _googleReady = true;
    }
    final account = await google.authenticate();
    final idToken = account.authentication.idToken;
    return GoogleAuthProvider.credential(idToken: idToken);
  }

  Future<User> signInWithGoogle() async {
    final credential = await _googleCredential();
    final current = _auth.currentUser;

    // 게스트 → Google: uid 유지하면서 연결
    if (current != null && current.isAnonymous) {
      try {
        return (await current.linkWithCredential(credential)).user!;
      } on FirebaseAuthException catch (e) {
        // 이미 가입된 Google 계정이면 연결 대신 그 계정으로 로그인
        // (이 경우 게스트 때 만든 리포트는 옮겨지지 않음)
        if (e.code != 'credential-already-in-use') rethrow;
      }
    }
    return (await _auth.signInWithCredential(credential)).user!;
  }

  Future<User> signInAsGuest() async => (await _auth.signInAnonymously()).user!;

  Future<void> signOut() async {
    try {
      await GoogleSignIn.instance.signOut(); // 다음 로그인 때 계정 선택 창이 다시 뜨도록
    } catch (_) {}
    await _auth.signOut();
  }
}
