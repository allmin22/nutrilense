import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';

import '../models/report.dart';
import 'analyzer.dart';

/// 리포트 CRUD. 화면은 Firebase를 직접 부르지 않고 항상 이 서비스를 거친다.
class ReportService {
  ReportService(this.analyzer);
  final Analyzer analyzer;
  final _reports = FirebaseFirestore.instance.collection('reports');
  final _storage = FirebaseStorage.instance;
  String get _uid => FirebaseAuth.instance.currentUser!.uid;

  // ---------- Create ----------
  /// 갤러리에서 고르고 업로드. 취소하면 null
  Future<String?> create() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85, // 용량·비용 절감
    );
    if (picked == null) return null;

    final ref = _reports.doc(); // 1. ID 먼저
    final path = 'ads/$_uid/${ref.id}.jpg';
    await _storage.ref(path).putFile( // 2. 업로드
          File(picked.path),
          SettableMetadata(contentType: 'image/jpeg'),
        );
    await ref.set({ // 3. 문서 생성
      'uid': _uid,
      'imagePath': path,
      'status': 'analyzing',
      'selectedProduct': null,
      'createdAt': FieldValue.serverTimestamp(),
    });
    // 분석은 기다리지 않고 뒤에서 진행 (화면은 Firestore 변경을 실시간으로 받음)
    analyzer.start(ref.id);
    return ref.id;
  }

  // ---------- Read ----------
  Stream<Report> watch(String id) =>
      _reports.doc(id).snapshots().map(Report.fromDoc);

  Stream<List<Report>> watchMine() => _reports
      .where('uid', isEqualTo: _uid)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(Report.fromDoc).toList());

  Future<String> imageUrl(String path) => _storage.ref(path).getDownloadURL();

  Future<int> myReportCount() async =>
      (await _reports.where('uid', isEqualTo: _uid).count().get()).count ?? 0;

  // ---------- Update ----------
  /// product == null 이면 "제품 없이 문구만 대조"
  Future<void> selectProduct(String id, Map<String, dynamic>? product) async {
    await _reports.doc(id).update({
      'selectedProduct': product,
      'status': 'comparing',
    });
    analyzer.continueAfterProduct(id);
  }

  // ---------- Delete ----------
  Future<void> delete(Report r) async {
    try {
      await _storage.ref(r.imagePath).delete();
    } catch (_) {
      // 이미지가 이미 없어도 문서는 지운다
    }
    await _reports.doc(r.id).delete();
  }
}
