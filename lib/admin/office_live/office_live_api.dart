import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../admin_api_configuration.dart';

/// Storage keys for the scoped office display credential. The token value is
/// never logged, placed in a URL, or rendered.
const String officeLiveDisplayTokenKey = 'office_live_display_token';
const String officeLiveDisplayExpiresAtKey = 'office_live_display_expires_at';

/// Existing Admin login cleanup list plus cached Admin identity/access keys.
const List<String> officeLiveAdminSignOutKeys = <String>[
  'auth_token',
  'token',
  'access_token',
  'accessToken',
  'admin_token',
  'jwt_token',
  'jwt',
  'user_id',
  'user_name',
  'user_phone',
  'user_email',
  'user_role',
  'user_status',
  'wallet_balance',
  'must_change_password',
  'forced_password_user_context',
  'admin_effective_permissions',
  'admin_access_scope',
];

/// West Africa Time is a fixed UTC+1 offset with no daylight saving.
const Duration watOffset = Duration(hours: 1);

DateTime toWat(DateTime value) => value.toUtc().add(watOffset);

enum OfficeLiveFailure { unauthorized, forbidden, unavailable }

class OfficeLiveException implements Exception {
  const OfficeLiveException(this.kind);
  final OfficeLiveFailure kind;
  @override
  String toString() => 'OfficeLiveException(${kind.name})';
}

class OfficeLiveCredential {
  const OfficeLiveCredential({required this.token, required this.scoped});
  final String token;

  /// True when this is the office-live display JWT rather than an Admin login.
  final bool scoped;
}

// ---------------------------------------------------------------- parsing --

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
num _num(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;
num? _numOrNull(Object? v) => v is num ? v : num.tryParse('${v ?? ''}');
String _str(Object? v) => v == null ? '' : '$v';
DateTime? _date(Object? v) =>
    v == null ? null : DateTime.tryParse('$v')?.toUtc();
Map<String, dynamic> _map(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _list(Object? v) => v is List
    ? v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
    : <Map<String, dynamic>>[];

class OfficeLiveCoverage {
  OfficeLiveCoverage(Map<String, dynamic> j)
      : start = _date(j['start']),
        end = _date(j['end']),
        transactionBasis = _str(j['transactionBasis']);
  final DateTime? start;
  final DateTime? end;
  final String transactionBasis;
}

class OfficeLiveKpis {
  OfficeLiveKpis(Map<String, dynamic> j)
      : todayTransactions = _int(j['todayTransactions']),
        volume = _num(j['volume']),
        successfulVolume = _num(j['successfulVolume']),
        successful = _int(j['successful']),
        failed = _int(j['failed']),
        pending = _int(j['pending']),
        refunded = _int(j['refunded']),
        other = _int(j['other']),
        successRate = _numOrNull(j['successRate']),
        registeredCustomers = _int(j['registeredCustomers']),
        activeCustomers30d = _int(j['activeCustomers30d']),
        newCustomersToday = _int(j['newCustomersToday']);
  final int todayTransactions;
  final num volume;
  final num successfulVolume;
  final int successful, failed, pending, refunded, other;
  final num? successRate;
  final int registeredCustomers, activeCustomers30d, newCustomersToday;
}

class OfficeLiveRevenue {
  OfficeLiveRevenue(Map<String, dynamic> j)
      : knownAmount = _numOrNull(j['knownAmount']),
        grossProfit = _numOrNull(j['grossProfit']),
        supplierCost = _numOrNull(j['supplierCost']),
        telecomAbodeRevenue = _numOrNull(j['telecomAbodeRevenue']),
        vtugateRevenue = _numOrNull(j['vtugateRevenue']),
        complete = j['complete'] == true,
        knownTransactions = _int(j['knownTransactions']),
        confirmedTransactions = _int(j['confirmedTransactions']),
        unverifiedTransactions = _int(j['unverifiedTransactions']),
        asOf = _date(j['asOf']);
  final num? knownAmount, grossProfit, supplierCost, telecomAbodeRevenue, vtugateRevenue;
  final bool complete;
  final int knownTransactions, confirmedTransactions, unverifiedTransactions;
  final DateTime? asOf;
}

class OfficeLiveTrendPoint {
  OfficeLiveTrendPoint(Map<String, dynamic> j)
      : label = _str(j['label']),
        transactions = _int(j['transactions']),
        volume = _num(j['volume']),
        successful = _int(j['successful']),
        failed = _int(j['failed']),
        pending = _int(j['pending']);
  final String label;
  final int transactions;
  final num volume;
  final int successful, failed, pending;
  int get otherCount {
    final int rest = transactions - successful - failed - pending;
    return rest < 0 ? 0 : rest;
  }
}

class OfficeLiveService {
  OfficeLiveService(Map<String, dynamic> j)
      : serviceType = _str(j['serviceType']),
        count = _int(j['count']),
        volume = _num(j['volume']),
        successful = _int(j['successful']),
        failed = _int(j['failed']),
        pending = _int(j['pending']),
        refunded = _int(j['refunded']),
        other = _int(j['other']);
  final String serviceType;
  final int count;
  final num volume;
  final int successful, failed, pending, refunded, other;
}

class OfficeLiveVirtualAccounts {
  OfficeLiveVirtualAccounts(Map<String, dynamic> j)
      : assigned = _int(j['assigned']),
        pending = _int(j['pending']),
        failed = _int(j['failed']),
        notCreated = _int(j['notCreated']),
        other = _int(j['other']);
  final int assigned, pending, failed, notCreated, other;
  int get total => assigned + pending + failed + notCreated + other;
}

class OfficeLiveTarget {
  OfficeLiveTarget(Map<String, dynamic> j)
      : metric = _str(j['metric']),
        target = _num(j['target']),
        actual = j['actual'] is num ? j['actual'] as num : null;
  final String metric;
  final num target;
  final num? actual;
}

class OfficeLiveStaff {
  OfficeLiveStaff(Map<String, dynamic> j)
      : label = _str(j['label']),
        role = _str(j['role']),
        transactions = _int(j['transactions']),
        volume = _num(j['volume']),
        registrations = _int(j['registrations']),
        targets = _list(j['targets']).map(OfficeLiveTarget.new).toList();
  final String label, role;
  final int transactions;
  final num volume;
  final int registrations;
  final List<OfficeLiveTarget> targets;
}

class OfficeLiveRecentGroup {
  OfficeLiveRecentGroup(Map<String, dynamic> j)
      : service = _str(j['service']),
        status = _str(j['status']),
        count = _int(j['count']),
        volume = _num(j['volume']),
        at = _date(j['at']);
  final String service, status;
  final int count;
  final num volume;
  final DateTime? at;
}

class OfficeLiveProvider {
  OfficeLiveProvider(Map<String, dynamic> j)
      : name = _str(j['name']),
        status = _str(j['status']).toUpperCase(),
        lastActivityAt = _date(j['lastActivityAt']),
        total = _int(j['total']),
        successful = _int(j['successful']),
        failed = _int(j['failed']),
        pending = _int(j['pending']),
        refunded = _int(j['refunded']),
        other = _int(j['other']),
        volume = _num(j['volume']),
        verifiedRevenue = _numOrNull(j['verifiedRevenue']),
        successRate = _numOrNull(j['successRate']),
        configuredServices = _list(j['configuredServices'])
            .map((item) =>
                '${_str(item['service'])}: ${item['enabled'] == true ? 'enabled' : 'disabled'}${item['primary'] == true ? ' (primary)' : ''}')
            .toList();
  final String name, status;
  final DateTime? lastActivityAt;
  final int total, successful, failed, pending, refunded, other;
  final num volume;
  final num? verifiedRevenue, successRate;
  final List<String> configuredServices;
}

class OfficeLiveHealth {
  OfficeLiveHealth(Map<String, dynamic> j)
      : api = _str(j['api']).toUpperCase(),
        database = _str(j['database']).toUpperCase(),
        databaseQueryMs = _numOrNull(j['databaseQueryMs']),
        providers = _list(j['providers']).map(OfficeLiveProvider.new).toList(),
        recordedServerErrors15m = _int(j['recordedServerErrors15m']),
        openCriticalAlerts = _int(j['openCriticalAlerts']);
  final String api, database;
  final num? databaseQueryMs;
  final List<OfficeLiveProvider> providers;
  final int recordedServerErrors15m, openCriticalAlerts;
}

class OfficeLiveAlert {
  OfficeLiveAlert(Map<String, dynamic> j)
      : severity = _str(j['severity']).toUpperCase(),
        title = _str(j['title']),
        detail = _str(j['detail']);
  final String severity, title, detail;
}

class OfficeLiveCommissionQueue {
  OfficeLiveCommissionQueue(Map<String, dynamic> j)
      : available = j['available'] == true,
        status = _str(j['status']),
        pending = _int(j['pending']),
        processing = _int(j['processing']),
        completed = _int(j['completed']),
        failed = _int(j['failed']),
        reversalPending = _int(j['reversalPending']),
        companyVerificationPending = j['companyVerificationPending'] is num
            ? _int(j['companyVerificationPending'])
            : null,
        lastProcessedAt = _date(j['lastProcessedAt']),
        windowStart = _date(j['windowStart']),
        errorCodes = _list(j['recentErrors'])
            .map((j) => '${_str(j['code'])} (${_int(j['count'])})')
            .toList();
  final bool available;
  final String status;
  final int pending, processing, completed, failed, reversalPending;
  final int? companyVerificationPending;
  final DateTime? lastProcessedAt, windowStart;
  final List<String> errorCodes;
}

class OfficeLiveSnapshot {
  OfficeLiveSnapshot._(Map<String, dynamic> d)
      : asOf = _date(d['asOf']),
        timezone = _str(d['timezone']),
        refreshAfterSeconds = _int(d['refreshAfterSeconds']),
        coverage = OfficeLiveCoverage(_map(d['coverage'])),
        kpis = OfficeLiveKpis(_map(d['kpis'])),
        revenue = OfficeLiveRevenue(_map(d['revenue'])),
        trends = <String, List<OfficeLiveTrendPoint>>{
          for (final String k in const <String>[
            'hourly',
            'daily',
            'weekly',
            'monthly'
          ])
            k: _list(_map(d['trends'])[k])
                .map(OfficeLiveTrendPoint.new)
                .toList(),
        },
        services = _list(d['services']).map(OfficeLiveService.new).toList(),
        virtualAccounts = d['virtualAccounts'] is Map
            ? OfficeLiveVirtualAccounts(_map(d['virtualAccounts']))
            : null,
        staff = _list(d['staff']).map(OfficeLiveStaff.new).toList(),
        recent = _list(d['recent']).map(OfficeLiveRecentGroup.new).toList(),
        health = OfficeLiveHealth(_map(d['health'])),
        commissionQueue = OfficeLiveCommissionQueue(_map(d['commissionQueue'])),
        alerts = _list(d['alerts']).map(OfficeLiveAlert.new).toList();

  /// Parses the envelope `{success:true,data:{...}}`. Throws [FormatException]
  /// when the shape is not the agreed contract.
  factory OfficeLiveSnapshot.fromEnvelope(Object? decoded) {
    if (decoded is! Map || decoded['success'] != true) {
      throw const FormatException('Unexpected office live envelope');
    }
    final Object? data = decoded['data'];
    if (data is! Map || data['kpis'] is! Map || data['asOf'] == null) {
      throw const FormatException('Unexpected office live data');
    }
    return OfficeLiveSnapshot._(Map<String, dynamic>.from(data));
  }

  final DateTime? asOf;
  final String timezone;
  final int refreshAfterSeconds;
  final OfficeLiveCoverage coverage;
  final OfficeLiveKpis kpis;
  final OfficeLiveRevenue revenue;
  final Map<String, List<OfficeLiveTrendPoint>> trends;
  final List<OfficeLiveService> services;
  final OfficeLiveVirtualAccounts? virtualAccounts;
  final List<OfficeLiveStaff> staff;
  final List<OfficeLiveRecentGroup> recent;
  final OfficeLiveHealth health;
  final OfficeLiveCommissionQueue commissionQueue;
  final List<OfficeLiveAlert> alerts;
}

// -------------------------------------------------------------- session --

class OfficeLiveSessionStore {
  OfficeLiveSessionStore({
    Future<SharedPreferences> Function()? preferencesLoader,
    DateTime Function()? now,
  })  : _prefs = preferencesLoader ?? SharedPreferences.getInstance,
        _now = now ?? DateTime.now;

  final Future<SharedPreferences> Function() _prefs;
  final DateTime Function() _now;

  static String _clean(String? v) => (v ?? '')
      .trim()
      .replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '');

  /// Display credential wins when present and unexpired; otherwise the normal
  /// Admin login token. Expired display tokens are removed.
  Future<OfficeLiveCredential?> load() async {
    final SharedPreferences p = await _prefs();
    final String display = _clean(p.getString(officeLiveDisplayTokenKey));
    if (display.isNotEmpty) {
      final DateTime? exp =
          DateTime.tryParse(p.getString(officeLiveDisplayExpiresAtKey) ?? '');
      if (exp != null && exp.toUtc().isAfter(_now().toUtc())) {
        return OfficeLiveCredential(token: display, scoped: true);
      }
      await clearDisplay();
    }
    final String admin = _clean(p.getString('auth_token') ??
        p.getString('token') ??
        p.getString('access_token'));
    if (admin.isEmpty) return null;
    return OfficeLiveCredential(token: admin, scoped: false);
  }

  Future<bool> hasDisplaySession() async => (await load())?.scoped == true;

  Future<void> clearDisplay() async {
    final SharedPreferences p = await _prefs();
    await p.remove(officeLiveDisplayTokenKey);
    await p.remove(officeLiveDisplayExpiresAtKey);
  }

  /// Persists the scoped token and verifies it by read-back. Only after that
  /// succeeds is the ordinary Admin session removed from this browser.
  Future<void> persistDisplayAndSignOutAdmin(
      String token, DateTime expiresAt) async {
    final SharedPreferences p = await _prefs();
    final bool a = await p.setString(officeLiveDisplayTokenKey, token);
    final bool b = await p.setString(
        officeLiveDisplayExpiresAtKey, expiresAt.toUtc().toIso8601String());
    if (!a || !b || p.getString(officeLiveDisplayTokenKey) != token) {
      await clearDisplay();
      throw const OfficeLiveException(OfficeLiveFailure.unavailable);
    }
    for (final String key in officeLiveAdminSignOutKeys) {
      if (!await p.remove(key)) {
        await clearDisplay();
        throw const OfficeLiveException(OfficeLiveFailure.unavailable);
      }
    }
  }
}

// ------------------------------------------------------------------ api --

class OfficeLiveApi {
  OfficeLiveApi({
    http.Client? client,
    OfficeLiveSessionStore? store,
    this.baseUrl = AdminApiConfiguration.baseUrl,
    this.timeout = const Duration(seconds: 20),
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null,
        store = store ?? OfficeLiveSessionStore();

  final http.Client _client;
  final bool _ownsClient;
  final OfficeLiveSessionStore store;
  final String baseUrl;
  final Duration timeout;

  Future<OfficeLiveSnapshot> fetchSnapshot() async {
    final OfficeLiveCredential? cred = await store.load();
    if (cred == null) {
      throw const OfficeLiveException(OfficeLiveFailure.unauthorized);
    }
    final http.Response res;
    try {
      res = await _client.get(
        Uri.parse('$baseUrl/admin/office-live/snapshot'),
        headers: <String, String>{
          'Accept': 'application/json',
          'Authorization': 'Bearer ${cred.token}',
        },
      ).timeout(timeout);
    } catch (_) {
      throw const OfficeLiveException(OfficeLiveFailure.unavailable);
    }
    if (res.statusCode == 401) {
      if (cred.scoped) await store.clearDisplay();
      throw const OfficeLiveException(OfficeLiveFailure.unauthorized);
    }
    if (res.statusCode == 403) {
      throw const OfficeLiveException(OfficeLiveFailure.forbidden);
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw const OfficeLiveException(OfficeLiveFailure.unavailable);
    }
    try {
      return OfficeLiveSnapshot.fromEnvelope(jsonDecode(res.body));
    } on FormatException {
      throw const OfficeLiveException(OfficeLiveFailure.unavailable);
    }
  }

  /// Mints a scoped display token with the Admin JWT, persists it, then signs
  /// the Admin out of this browser. Any failure leaves the Admin signed in.
  Future<void> startDisplaySession() async {
    final OfficeLiveCredential? cred = await store.load();
    if (cred == null || cred.scoped) {
      throw const OfficeLiveException(OfficeLiveFailure.unauthorized);
    }
    final http.Response res;
    try {
      res = await _client
          .post(
            Uri.parse('$baseUrl/admin/office-live/display-session'),
            headers: <String, String>{
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${cred.token}',
            },
            body: '{}',
          )
          .timeout(timeout);
    } catch (_) {
      throw const OfficeLiveException(OfficeLiveFailure.unavailable);
    }
    if (res.statusCode == 401) {
      throw const OfficeLiveException(OfficeLiveFailure.unauthorized);
    }
    if (res.statusCode == 403) {
      throw const OfficeLiveException(OfficeLiveFailure.forbidden);
    }
    String token = '';
    DateTime? expiresAt;
    try {
      final Object? decoded = jsonDecode(res.body);
      if (decoded is Map && decoded['success'] == true) {
        final Map<String, dynamic> data = _map(decoded['data']);
        token = _str(data['token']).trim();
        expiresAt = _date(data['expiresAt']);
      }
    } catch (_) {}
    if (res.statusCode < 200 ||
        res.statusCode >= 300 ||
        token.isEmpty ||
        expiresAt == null) {
      throw const OfficeLiveException(OfficeLiveFailure.unavailable);
    }
    await store.persistDisplayAndSignOutAdmin(token, expiresAt);
  }

  Future<void> endDisplaySession() => store.clearDisplay();

  void close() {
    if (_ownsClient) _client.close();
  }
}
