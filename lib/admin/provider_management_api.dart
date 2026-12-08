import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

@immutable
class ProviderService {
  const ProviderService({
    required this.service,
    required this.configurationReported,
    required this.primaryProvider,
    required this.fallbackProvider,
    required this.currentProvider,
    required this.routingControlSupported,
    required this.providers,
    required this.fallbackSupported,
    required this.updatedAt,
    required this.updatedBy,
    this.airtimeMarkupBps = 0,
    this.purchaseBlocked = false,
    this.electricityMarkupBps = 0,
  });

  final String service;
  final bool configurationReported;
  final String? primaryProvider;
  final String? fallbackProvider;
  final String? currentProvider;
  final bool routingControlSupported;
  final List<Map<String, dynamic>> providers;
  final bool fallbackSupported;
  final String? updatedAt;
  final String? updatedBy;
  final int airtimeMarkupBps;
  final bool purchaseBlocked;
  final int electricityMarkupBps;

  ProviderCapabilities capabilitiesFor(Map<String, dynamic> provider) =>
      ProviderCapabilities.fromJson(provider['capabilities']);

  factory ProviderService.fromJson(Map<String, dynamic> json) {
    final dynamic rawProviders = json['providers'];
    return ProviderService(
      service: (json['service'] ?? '').toString(),
      configurationReported: true,
      airtimeMarkupBps: int.tryParse(json['airtimeMarkupBps'].toString()) ?? 0,
      purchaseBlocked: json['purchaseBlocked'] == true,
      electricityMarkupBps: int.tryParse(json['electricityMarkupBps'].toString()) ?? 0,
      primaryProvider: _nullableString(json['primaryProvider']),
      fallbackProvider: _nullableString(json['fallbackProvider']),
      currentProvider: _nullableString(json['currentProvider']),
      routingControlSupported: json['routingControlSupported'] == true,
      providers: rawProviders is List
          ? rawProviders
              .whereType<Map>()
              .map((Map value) => Map<String, dynamic>.from(value))
              .toList(growable: false)
          : const <Map<String, dynamic>>[],
      fallbackSupported: json['fallbackSupported'] == true,
      updatedAt: _nullableString(json['updatedAt']),
      updatedBy: _nullableString(json['updatedBy']),
    );
  }

  factory ProviderService.notReported(String service) {
    const String reason =
        'The backend did not return this service configuration.';
    return ProviderService(
      service: service,
      configurationReported: false,
      primaryProvider: null,
      fallbackProvider: null,
      currentProvider: null,
      routingControlSupported: false,
      providers: <Map<String, dynamic>>[
        <String, dynamic>{'provider': 'NELLOBYTES', 'reason': reason},
        <String, dynamic>{
          'provider': 'TELECOM_ABODE',
          'reason': reason,
        },
      ],
      fallbackSupported: false,
      updatedAt: null,
      updatedBy: null,
    );
  }

  static String? _nullableString(dynamic value) {
    if (value == null || value.toString().trim().isEmpty) return null;
    return value.toString();
  }
}

@immutable
class ProviderCapabilities {
  const ProviderCapabilities({
    required this.adapterImplemented,
    required this.credentialsConfigured,
    required this.catalogAvailable,
    required this.purchaseSupported,
    required this.querySupported,
    required this.webhookSupported,
    required this.webhookVerified,
    required this.financialSafetyVerified,
    required this.productionReady,
    required this.readinessReasons,
  });

  final bool? adapterImplemented;
  final bool? credentialsConfigured;
  final bool? catalogAvailable;
  final bool? purchaseSupported;
  final bool? querySupported;
  final bool? webhookSupported;
  final bool? webhookVerified;
  final bool? financialSafetyVerified;
  final bool? productionReady;
  final List<String> readinessReasons;

  factory ProviderCapabilities.fromJson(dynamic json) {
    final Map<dynamic, dynamic>? values = json is Map ? json : null;
    final dynamic rawReasons = values?['readinessReasons'];
    return ProviderCapabilities(
      adapterImplemented: _reportedBoolean(values?['adapterImplemented']),
      credentialsConfigured: _reportedBoolean(values?['credentialsConfigured']),
      catalogAvailable: _reportedBoolean(values?['catalogAvailable']),
      purchaseSupported: _reportedBoolean(values?['purchaseSupported']),
      querySupported: _reportedBoolean(values?['querySupported']),
      webhookSupported: _reportedBoolean(values?['webhookSupported']),
      webhookVerified: _reportedBoolean(values?['webhookVerified']),
      financialSafetyVerified:
          _reportedBoolean(values?['financialSafetyVerified']),
      productionReady: _reportedBoolean(values?['productionReady']),
      readinessReasons: rawReasons is List
          ? rawReasons
              .whereType<String>()
              .where((String reason) => reason.trim().isNotEmpty)
              .toList(growable: false)
          : const <String>[],
    );
  }

  static bool? _reportedBoolean(dynamic value) => value is bool ? value : null;
}

@immutable
class VirtualAccountProviderItem {
  const VirtualAccountProviderItem({
    required this.provider,
    required this.displayName,
    required this.priority,
    required this.roleLabel,
    required this.enabled,
    required this.credentialsConfigured,
    required this.webhookConfigured,
    required this.complianceApproved,
    required this.productionReady,
    required this.readinessReasons,
    required this.healthStatus,
    this.postponed = false,
    this.customerVisible = false,
    this.webhookEndpoint,
    this.webhookProcessedCount = 0,
    this.webhookFailedCount = 0,
    this.webhookLastEventAt,
    this.healthOk,
    this.healthLatencyMs,
    this.healthCategory,
    this.healthCheckedAt,
    this.updatedAt,
  });

  final String provider;
  final String displayName;
  final int priority;
  final String roleLabel;
  final bool enabled;
  final bool postponed;
  final bool customerVisible;
  final bool credentialsConfigured;
  final bool webhookConfigured;
  final bool complianceApproved;
  final bool productionReady;
  final List<String> readinessReasons;
  final String healthStatus;
  final String? webhookEndpoint;
  final int webhookProcessedCount;
  final int webhookFailedCount;
  final String? webhookLastEventAt;
  final bool? healthOk;
  final int? healthLatencyMs;
  final String? healthCategory;
  final String? healthCheckedAt;
  final String? updatedAt;

  factory VirtualAccountProviderItem.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> readiness = json['readiness'] is Map
        ? Map<String, dynamic>.from(json['readiness'] as Map)
        : const <String, dynamic>{};
    final Map<String, dynamic> health = json['health'] is Map
        ? Map<String, dynamic>.from(json['health'] as Map)
        : const <String, dynamic>{};
    final Map<String, dynamic> webhook = json['webhook'] is Map
        ? Map<String, dynamic>.from(json['webhook'] as Map)
        : const <String, dynamic>{};
    final dynamic rawReasons = readiness['readinessReasons'];
    return VirtualAccountProviderItem(
      provider: (json['provider'] ?? '').toString(),
      displayName: (json['displayName'] ?? json['provider'] ?? '').toString(),
      priority: int.tryParse(json['priority'].toString()) ?? 0,
      roleLabel: (json['roleLabel'] ?? '').toString(),
      enabled: json['enabled'] == true,
      postponed: json['postponed'] == true,
      customerVisible: json['customerVisible'] == true,
      credentialsConfigured: readiness['credentialsConfigured'] == true,
      webhookConfigured: readiness['webhookConfigured'] == true,
      complianceApproved: readiness['complianceApproved'] == true,
      productionReady: readiness['productionReady'] == true,
      readinessReasons: rawReasons is List
          ? rawReasons.map((dynamic e) => e.toString()).toList(growable: false)
          : const <String>[],
      healthStatus: (health['status'] ?? 'UNCHECKED').toString(),
      webhookEndpoint: webhook['endpoint']?.toString(),
      webhookProcessedCount: int.tryParse(webhook['processedCount'].toString()) ?? 0,
      webhookFailedCount: int.tryParse(webhook['failedCount'].toString()) ?? 0,
      webhookLastEventAt: webhook['lastEventAt']?.toString(),
      healthOk: health['ok'] is bool ? health['ok'] as bool : null,
      healthLatencyMs: int.tryParse(health['latencyMs'].toString()),
      healthCategory: health['category']?.toString(),
      healthCheckedAt: health['checkedAt']?.toString(),
      updatedAt: json['updatedAt']?.toString(),
    );
  }
}

@immutable
class RecentVirtualAccountFunding {
  const RecentVirtualAccountFunding({
    required this.id,
    required this.reference,
    required this.provider,
    required this.amount,
    required this.status,
    required this.customerName,
    required this.webhookVerified,
    this.providerReference,
    this.createdAt,
  });

  final String id;
  final String reference;
  final String provider;
  final double amount;
  final String status;
  final String customerName;
  final bool webhookVerified;
  final String? providerReference;
  final String? createdAt;

  factory RecentVirtualAccountFunding.fromJson(Map<String, dynamic> json) {
    return RecentVirtualAccountFunding(
      id: (json['id'] ?? '').toString(),
      reference: (json['reference'] ?? '').toString(),
      provider: (json['provider'] ?? 'SECUREWAVENG').toString(),
      amount: double.tryParse(json['amount'].toString()) ?? 0.0,
      status: (json['status'] ?? 'SUCCESSFUL').toString(),
      customerName: (json['customerName'] ?? 'Customer').toString(),
      webhookVerified: json['webhookVerified'] == true,
      providerReference: json['providerReference']?.toString(),
      createdAt: json['createdAt']?.toString(),
    );
  }
}

@immutable
class VirtualAccountProvidersOverview {
  const VirtualAccountProvidersOverview({
    required this.priorityOrder,
    required this.providers,
    this.recentFundingTransactions = const <RecentVirtualAccountFunding>[],
    this.updatedAt,
  });

  final List<String> priorityOrder;
  final List<VirtualAccountProviderItem> providers;
  final List<RecentVirtualAccountFunding> recentFundingTransactions;
  final String? updatedAt;

  factory VirtualAccountProvidersOverview.fromJson(Map<String, dynamic> json) {
    final dynamic rawOrder = json['priorityOrder'];
    final dynamic rawProviders = json['providers'];
    final dynamic rawRecent = json['recentFundingTransactions'];
    return VirtualAccountProvidersOverview(
      priorityOrder: rawOrder is List
          ? rawOrder.map((dynamic e) => e.toString()).toList(growable: false)
          : const <String>[],
      providers: rawProviders is List
          ? rawProviders
              .whereType<Map>()
              .map((Map item) => VirtualAccountProviderItem.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList(growable: false)
          : const <VirtualAccountProviderItem>[],
      recentFundingTransactions: rawRecent is List
          ? rawRecent
              .whereType<Map>()
              .map((Map item) => RecentVirtualAccountFunding.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList(growable: false)
          : const <RecentVirtualAccountFunding>[],
      updatedAt: json['updatedAt']?.toString(),
    );
  }
}

class ProviderManagementApi {
  ProviderManagementApi({http.Client? client, String? baseUrl})
      : _client = client ?? http.Client(),
        baseUrl = baseUrl ?? _defaultBaseUrl;

  static const String _defaultBaseUrl = String.fromEnvironment(
    'SERVICEPAY_API_BASE_URL',
    defaultValue: 'https://api.servicepay.ng/api',
  );
  static const String _resource =
      '/admin/fintech-operations/provider-management';
  static const String _vaResource =
      '/admin/fintech-operations/virtual-account-providers';

  final http.Client _client;
  final String baseUrl;

  Uri _buildUri(String path) {
    final String normalizedBase = baseUrl.replaceFirst(RegExp(r'/+$'), '');
    final Uri configuredUri = Uri.parse('$normalizedBase$path');
    return configuredUri.hasScheme
        ? configuredUri
        : Uri.base.resolveUri(configuredUri);
  }

  Uri get _resourceUri => _buildUri(_resource);
  Uri get _vaResourceUri => _buildUri(_vaResource);
  Uri get _vaHealthUri => _buildUri('$_vaResource/health-check');

  Future<Map<String, String>> _headers() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    String token = '';
    for (final String key in const <String>[
      'auth_token',
      'token',
      'access_token',
      'accessToken',
      'jwt_token',
      'jwt',
    ]) {
      token = (prefs.getString(key) ?? '').trim();
      if (token.isNotEmpty) break;
    }
    if (token.startsWith('Bearer ')) token = token.substring(7);
    if (token.isEmpty) {
      throw Exception('Admin session not found. Sign in again.');
    }
    return <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  Future<List<ProviderService>> loadServices() async {
    final http.Response response = await _client.get(
      _resourceUri,
      headers: await _headers(),
    );
    final dynamic decoded = _decode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_message(decoded, 'Unable to load provider settings.'));
    }
    if (decoded is! Map ||
        decoded['success'] != true ||
        decoded['data'] is! Map) {
      throw Exception(
          _message(decoded, 'Provider settings response was invalid.'));
    }
    final dynamic rawItems = (decoded['data'] as Map)['items'];
    if (rawItems is! List) {
      throw Exception('Provider settings response did not include items.');
    }
    final List<ProviderService> returned = rawItems
        .whereType<Map>()
        .map((Map item) =>
            ProviderService.fromJson(Map<String, dynamic>.from(item)))
        .toList(growable: false);
    const List<String> serviceOrder = <String>[
      'AIRTIME',
      'DATA',
      'ELECTRICITY',
      'CABLE',
    ];
    String serviceKey(String service) =>
        service.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

    final Map<String, ProviderService> byService = <String, ProviderService>{};
    for (final ProviderService service in returned) {
      byService.putIfAbsent(serviceKey(service.service), () => service);
    }

    final List<ProviderService> ordered = serviceOrder
        .map((String key) =>
            byService.remove(key) ?? ProviderService.notReported(key))
        .toList(growable: true);
    final List<ProviderService> additional = byService.values.toList()
      ..sort((ProviderService a, ProviderService b) =>
          a.service.compareTo(b.service));
    return <ProviderService>[...ordered, ...additional];
  }

  Future<void> updateAirtimePricing(int markupBps, {String service = 'AIRTIME'}) async {
    final response = await _client.patch(_resourceUri, headers: await _headers(),
      body: jsonEncode({'service': service, 'provider': 'TELECOM_ABODE',
        'action': 'setPricing', if (service == 'ELECTRICITY') 'electricityMarkupBps': markupBps,
        if (service != 'ELECTRICITY') 'airtimeMarkupBps': markupBps}));
    final decoded = _decode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 ||
        decoded is! Map || decoded['success'] != true) {
      throw Exception(_message(decoded, 'Airtime pricing could not be saved.'));
    }
  }

  Future<void> updateProvider({
    required String service,
    required String action,
    required String provider,
  }) async {
    final Uri uri = _resourceUri;
    final http.Response response = await _client.patch(
      uri,
      headers: await _headers(),
      body: jsonEncode(<String, String>{
        'service': service,
        'action': action,
        'provider': provider,
      }),
    );
    final dynamic decoded = _decode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_message(decoded, 'Unable to update provider settings.'));
    }
    if (decoded is! Map || decoded['success'] != true) {
      throw Exception(_message(decoded, 'Provider update was not confirmed.'));
    }
  }

  Future<VirtualAccountProvidersOverview?> loadVirtualAccountProviders() async {
    final Uri freshUri = _vaResourceUri.replace(
      queryParameters: <String, String>{
        ..._vaResourceUri.queryParameters,
        '_ts': DateTime.now().millisecondsSinceEpoch.toString(),
      },
    );
    final Map<String, String> headers = <String, String>{
      ...await _headers(),
      'Cache-Control': 'no-cache',
    };
    final http.Response response = await _client.get(
      freshUri,
      headers: headers,
    );
    if (response.statusCode == 404) {
      return null;
    }
    final dynamic decoded = _decode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        _message(decoded, 'Unable to load virtual account providers.'),
      );
    }
    if (decoded is! Map ||
        decoded['success'] != true ||
        decoded['data'] is! Map) {
      return null;
    }
    return VirtualAccountProvidersOverview.fromJson(
      Map<String, dynamic>.from(decoded['data'] as Map),
    );
  }

  Future<VirtualAccountProvidersOverview> updateVirtualAccountProviders({
    Map<String, Map<String, bool>>? providers,
    List<String>? priorityOrder,
    String? reason,
  }) async {
    final Map<String, dynamic> body = <String, dynamic>{
      if (providers != null) 'providers': providers,
      if (priorityOrder != null) 'priorityOrder': priorityOrder,
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    };
    final http.Response response = await _client.patch(
      _vaResourceUri,
      headers: await _headers(),
      body: jsonEncode(body),
    );
    final dynamic decoded = _decode(response.body);
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        decoded is! Map ||
        decoded['success'] != true ||
        decoded['data'] is! Map) {
      throw Exception(
        _message(decoded, 'Unable to update virtual account providers.'),
      );
    }
    return VirtualAccountProvidersOverview.fromJson(
      Map<String, dynamic>.from(decoded['data'] as Map),
    );
  }

  Future<VirtualAccountProvidersOverview> checkVirtualAccountProvidersHealth() async {
    final http.Response response = await _client.post(
      _vaHealthUri,
      headers: await _headers(),
      body: jsonEncode(const <String, dynamic>{}),
    );
    final dynamic decoded = _decode(response.body);
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        decoded is! Map ||
        decoded['success'] != true ||
        decoded['data'] is! Map) {
      throw Exception(
        _message(decoded, 'Unable to run virtual account provider health check.'),
      );
    }
    return VirtualAccountProvidersOverview.fromJson(
      Map<String, dynamic>.from(decoded['data'] as Map),
    );
  }

  dynamic _decode(String body) {
    try {
      return jsonDecode(body);
    } on FormatException {
      return const <String, dynamic>{};
    }
  }

  String _message(dynamic decoded, String fallback) {
    if (decoded is Map) {
      final dynamic message = decoded['message'] ?? decoded['error'];
      if (message != null && message.toString().trim().isNotEmpty) {
        return message.toString();
      }
    }
    return fallback;
  }

  @visibleForTesting
  void close() => _client.close();
}
