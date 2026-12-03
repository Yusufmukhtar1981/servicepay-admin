import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'admin_api_configuration.dart';

typedef AccountingTokenLoader = Future<String> Function();

/// Error raised by the accounting review client. [uncertain] is true when the
/// server outcome is unknown (timeout, transport failure, 5xx), in which case a
/// retry must reuse the same idempotency key.
class AccountingReviewException implements Exception {
  AccountingReviewException(this.message, {this.statusCode, this.uncertain = false});
  final String message;
  final int? statusCode;
  final bool uncertain;
  bool get forbidden => statusCode == 403;
  bool get staleEvidence => statusCode == 409;
  @override
  String toString() => message;
}

/// Converts nullable amounts without ever turning unknown into zero.
num? accountingAmount(dynamic value) {
  if (value == null) return null;
  if (value is num) return value;
  return num.tryParse('$value');
}

List<Map<String, dynamic>> _maps(dynamic value) => (value as List? ?? const <dynamic>[])
    .whereType<Map>()
    .map((Map m) => Map<String, dynamic>.from(m))
    .toList();

Map<String, dynamic> _map(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

class AccountingJob {
  AccountingJob(this.raw);
  final Map<String, dynamic> raw;
  String get jobId => '${raw['jobId'] ?? ''}';
  String get classification => '${raw['classification'] ?? 'UNKNOWN'}';
  String get purchaseStatus => '${raw['purchaseStatus'] ?? '-'}';
  String get accountingStatus => '${raw['accountingStatus'] ?? '-'}';
  String? get purchaseCreatedAt => raw['purchaseCreatedAt']?.toString();
  List<String> get flags => (raw['flags'] as List? ?? const <dynamic>[]).map((e) => '$e').toList();
  List<String> get missingEvidence =>
      (raw['missingEvidence'] as List? ?? const <dynamic>[]).map((e) => '$e').toList();
  num? get amountCharged => accountingAmount(raw['amountCharged']);
  num? get recordedSupplierCost => accountingAmount(raw['recordedSupplierCost']);
  num? get providerReportedAmount => accountingAmount(raw['providerReportedAmount']);
  num? get verifiedSupplierCost => accountingAmount(raw['verifiedSupplierCost']);
  num? get commissionsCredited => accountingAmount(raw['commissionsCredited']);
  num? get eligibleCommission => accountingAmount(raw['eligibleCommission']);
  String get evidenceDigest => '${raw['evidenceDigest'] ?? ''}';
  String get recommendation => '${raw['recommendation'] ?? ''}';
  bool get approvalEligible => raw['approvalEligible'] == true;
  Map<String, dynamic>? get correctionProposal =>
      raw['correctionProposal'] is Map ? _map(raw['correctionProposal']) : null;
  Map<String, dynamic> get provider => _map(raw['provider']);
  List<Map<String, dynamic>> get ledger => _maps(raw['ledger']);
  List<Map<String, dynamic>> get commissions => _maps(raw['commissions']);
  List<Map<String, dynamic>> get beneficiaries => _maps(raw['beneficiaries']);
  Map<String, dynamic> get historicalRule => _map(raw['historicalRule']);
  Map<String, dynamic> get integrity => _map(raw['integrity']);
}

class AccountingReview {
  AccountingReview(this.raw);
  final Map<String, dynamic> raw;
  String get id => '${raw['id'] ?? ''}';
  String get actorName => '${raw['actorName'] ?? raw['actorId'] ?? 'Unknown actor'}';
  String get actorRole => '${raw['actorRole'] ?? ''}';
  String get createdAt => '${raw['createdAt'] ?? ''}';
  String get decision => '${raw['decision'] ?? ''}';
  String get note => '${raw['note'] ?? ''}';
  String get evidenceDigest => '${raw['evidenceDigest'] ?? ''}';
  String get execution => '${raw['execution'] ?? 'NOT_EXECUTED'}';
  AccountingJob? get evidenceSnapshot =>
      raw['evidenceSnapshot'] is Map ? AccountingJob(_map(raw['evidenceSnapshot'])) : null;
}

class AccountingSummary {
  AccountingSummary(this.raw)
      : jobs = _maps(raw['jobs']).map(AccountingJob.new).toList(),
        totals = _map(raw['totals']);
  final Map<String, dynamic> raw;
  final List<AccountingJob> jobs;
  final Map<String, dynamic> totals;
  String get asOf => '${raw['asOf'] ?? ''}';
  int? get cohortSize => raw['cohortSize'] is num ? (raw['cohortSize'] as num).toInt() : null;
  bool get canReview => raw['canReview'] == true;
  bool get financialExecutionEnabled => raw['financialExecutionEnabled'] == true;
}

class AccountingDetail {
  AccountingDetail(this.job, this.reviews, this.nextReviewCursor, this.canReview);
  final AccountingJob job;
  final List<AccountingReview> reviews;
  final String? nextReviewCursor;
  final bool canReview;
}

class AccountingHistoryPage {
  AccountingHistoryPage(this.reviews, this.nextReviewCursor);
  final List<AccountingReview> reviews;
  final String? nextReviewCursor;
}

class AccountingDecisionResult {
  AccountingDecisionResult(this.review, this.financialWrites, this.executed);
  final AccountingReview review;
  final int financialWrites;
  final bool executed;
}

/// Read-mostly client for /admin/data-accounting-review. Decisions are
/// audit records only; the backend performs no financial writes.
class AdminDataAccountingReviewApi {
  AdminDataAccountingReviewApi({http.Client? client, AccountingTokenLoader? tokenLoader})
      : _client = client ?? http.Client(),
        _tokenLoader = tokenLoader ?? loadStoredAdminToken;

  final http.Client _client;
  final AccountingTokenLoader _tokenLoader;
  static const Duration _timeout = Duration(seconds: 30);
  static String get endpoint => '${AdminApiConfiguration.baseUrl}/admin/data-accounting-review';

  static String newIdempotencyKey() {
    final Random r = Random.secure();
    return 'dar-${DateTime.now().microsecondsSinceEpoch}-${r.nextInt(1 << 31)}-${r.nextInt(1 << 31)}';
  }

  /// Same token lookup used by the established Admin clients.
  static Future<String> loadStoredAdminToken() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    String token = '';
    for (final String key in <String>['auth_token', 'token', 'access_token', 'accessToken', 'jwt_token', 'jwt']) {
      token = prefs.getString(key)?.trim() ?? '';
      if (token.isNotEmpty) break;
    }
    if (token.toLowerCase().startsWith('bearer ')) token = token.substring(7);
    return token;
  }

  Future<AccountingSummary> summary() async => AccountingSummary(await _send('GET', ''));

  Future<AccountingDetail> detail(String jobId) async {
    final Map<String, dynamic> body = await _send('GET', '/${Uri.encodeComponent(jobId)}');
    return AccountingDetail(
      AccountingJob(_map(body['job'])),
      _maps(body['reviews']).map(AccountingReview.new).toList(),
      body['nextReviewCursor']?.toString(),
      body['canReview'] == true,
    );
  }

  Future<AccountingHistoryPage> history(String jobId, String cursor) async {
    final Map<String, dynamic> body = await _send(
      'GET',
      '/${Uri.encodeComponent(jobId)}/history',
      query: <String, String>{'cursor': cursor},
    );
    return AccountingHistoryPage(
      _maps(body['reviews']).map(AccountingReview.new).toList(),
      body['nextReviewCursor']?.toString(),
    );
  }

  Future<AccountingDecisionResult> decide({
    required String jobId,
    required String decision,
    required String note,
    required String evidenceDigest,
    required String idempotencyKey,
  }) async {
    final Map<String, dynamic> body = await _send(
      'POST',
      '/${Uri.encodeComponent(jobId)}/decisions',
      headers: <String, String>{'Idempotency-Key': idempotencyKey, 'Content-Type': 'application/json'},
      body: jsonEncode(<String, String>{'decision': decision, 'note': note, 'evidenceDigest': evidenceDigest}),
    );
    return AccountingDecisionResult(
      AccountingReview(_map(body['review'])),
      body['financialWrites'] is num ? (body['financialWrites'] as num).toInt() : -1,
      body['executed'] == true,
    );
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, String>? headers,
    String? body,
  }) async {
    final String token = (await _tokenLoader()).trim();
    if (token.isEmpty) {
      throw AccountingReviewException('Your login session was not found. Please sign in again.', statusCode: 401);
    }
    Uri uri = Uri.parse('$endpoint$path');
    if (query != null) uri = uri.replace(queryParameters: query);
    final Map<String, String> h = <String, String>{
      'Authorization': 'Bearer $token',
      'Accept': 'application/json',
      ...?headers,
    };
    http.Response response;
    try {
      response = method == 'POST'
          ? await _client.post(uri, headers: h, body: body).timeout(_timeout)
          : await _client.get(uri, headers: h).timeout(_timeout);
    } on TimeoutException {
      throw AccountingReviewException('The server did not respond in time. The outcome is unknown.', uncertain: true);
    } catch (_) {
      throw AccountingReviewException('Network failure. The outcome is unknown.', uncertain: true);
    }
    final int code = response.statusCode;
    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {}
    if (code < 200 || code >= 300) {
      String message = code == 403
          ? 'Your account is not authorized for accounting review.'
          : code == 409
              ? 'Evidence changed since this job was loaded. Reload before deciding.'
              : 'Unable to complete this request (HTTP $code).';
      if (decoded is Map && decoded['message'] != null) message = '${decoded['message']}';
      throw AccountingReviewException(message, statusCode: code, uncertain: code >= 500);
    }
    if (decoded is! Map || decoded['success'] != true) {
      throw AccountingReviewException('The accounting review service returned an invalid response.',
          statusCode: code, uncertain: method == 'POST');
    }
    return Map<String, dynamic>.from(decoded);
  }
}
