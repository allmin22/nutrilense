import 'package:cloud_firestore/cloud_firestore.dart';

class UserService {
  final _users = FirebaseFirestore.instance.collection('users');

  Stream<DocumentSnapshot<Map<String, dynamic>>> watch(String uid) =>
      _users.doc(uid).snapshots();

  Future<void> create(String uid, String nickname) => _users.doc(uid).set({
        'nickname': nickname,
        'reportCount': 0,
        'createdAt': FieldValue.serverTimestamp(),
      });

  Future<void> updateNickname(String uid, String nickname) =>
      _users.doc(uid).update({'nickname': nickname});
}