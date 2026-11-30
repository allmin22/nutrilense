import 'package:cloud_firestore/cloud_firestore.dart';

// ignore: constant_identifier_names
enum ReportStatus { analyzing, needs_product, comparing, done, stopped }

/// Firestore의 중첩 map은 플랫폼에 따라 `Map<Object?, Object?>`로 올 수 있어서
/// 화면에서 쓰기 전에 `Map<String, dynamic>`으로 맞춰 준다.
Map<String, dynamic>? asMap(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : null;

List<Map<String, dynamic>> asMapList(dynamic v) =>
    v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];

class Report {
  final String id, uid, imagePath;
  final String? errorReason; // 서버가 분석을 멈춘 이유 (unreadable / llm_busy / server_error)
  final ReportStatus status;
  final DateTime? createdAt;
  final Map<String, dynamic>? extracted, selectedProduct, result;
  final List<Map<String, dynamic>> candidates;

  Report({
    required this.id,
    required this.uid,
    required this.imagePath,
    required this.status,
    this.errorReason,
    this.createdAt,
    this.extracted,
    this.selectedProduct,
    this.result,
    this.candidates = const [],
  });

  factory Report.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data()!;
    return Report(
      id: doc.id,
      uid: d['uid'] as String,
      imagePath: d['imagePath'] as String,
      status: ReportStatus.values.byName(d['status'] as String),
      errorReason: d['errorReason'] as String?,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      extracted: asMap(d['extracted']),
      selectedProduct: asMap(d['selectedProduct']),
      result: asMap(d['result']),
      candidates: asMapList(d['candidates']),
    );
  }
}
