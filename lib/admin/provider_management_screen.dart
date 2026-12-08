import 'package:flutter/material.dart';

import 'provider_management_api.dart';

bool providerManagementActionIsLocked({
  required String service,
  required String provider,
  bool configurationReported = true,
  bool available = true,
  bool routingControlSupported = false,
  bool? productionReady,
}) {
  final String normalizedService =
      service.toLowerCase().replaceAll(RegExp(r'[_\-\s]+'), '');
  final String normalizedProvider =
      provider.toLowerCase().replaceAll(RegExp(r'[_\-\s]+'), '');
  if (!configurationReported || !available) return true;
  if (normalizedService == 'airtime' || normalizedService == 'electricity') {
    return !routingControlSupported;
  }
  if (normalizedService.contains('cable')) {
    return true;
  }
  final bool isTelecomAbode =
      normalizedProvider == 'ta' || normalizedProvider == 'telecomabode';
  if (normalizedService == 'data') {
    return !routingControlSupported ||
        (isTelecomAbode && productionReady != true);
  }
  return isTelecomAbode;
}

class ProviderManagementScreen extends StatefulWidget {
  const ProviderManagementScreen({super.key, this.api});

  final ProviderManagementApi? api;

  @override
  State<ProviderManagementScreen> createState() =>
      _ProviderManagementScreenState();
}

class _ProviderManagementScreenState extends State<ProviderManagementScreen> {
  static const Color _green = Color(0xFF08783E);
  static const Color _ink = Color(0xFF18342A);
  static const Color _canvas = Color(0xFFF4F7F3);
  late final ProviderManagementApi _api = widget.api ?? ProviderManagementApi();

  List<ProviderService> _services = <ProviderService>[];
  VirtualAccountProvidersOverview? _vaOverview;
  String? _vaError;
  bool _loading = true;
  bool _vaBusy = false;
  String? _error;
  final Set<String> _saving = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _vaError = null;
    });
    List<ProviderService> services = _services;
    String? servicesError;
    VirtualAccountProvidersOverview? vaOverview;
    String? vaError;

    await Future.wait<void>(<Future<void>>[
      () async {
        try {
          services = await _api.loadServices();
        } catch (error) {
          servicesError = _cleanError(error);
        }
      }(),
      () async {
        try {
          vaOverview = await _api.loadVirtualAccountProviders();
        } catch (error) {
          vaOverview = null;
          vaError = _cleanError(error);
        }
      }(),
    ]);

    if (!mounted) return;
    setState(() {
      _services = services;
      _error = servicesError;
      _vaOverview = vaOverview;
      _vaError = vaError;
      _loading = false;
    });
  }

  Future<void> _toggleVirtualAccountProvider(
    VirtualAccountProviderItem item,
    bool enabled,
  ) async {
    if (!enabled) {
      final bool confirmed = await _confirmDisableProvider(
        item.displayName,
        'Virtual Accounts',
      );
      if (!confirmed || !mounted) return;
    }
    setState(() => _vaBusy = true);
    try {
      final VirtualAccountProvidersOverview updated =
          await _api.updateVirtualAccountProviders(
        providers: <String, Map<String, bool>>{
          item.provider: <String, bool>{'enabled': enabled},
        },
        reason: enabled
            ? 'Enabled ${item.displayName} virtual account provider'
            : 'Disabled ${item.displayName} virtual account provider',
      );
      if (!mounted) return;
      setState(() {
        _vaOverview = updated;
        _vaBusy = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${item.displayName} ${enabled ? 'enabled' : 'disabled'} for virtual accounts.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _vaBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_cleanError(error)),
          backgroundColor: const Color(0xFF9A3028),
        ),
      );
    }
  }

  Future<void> _moveVirtualAccountProviderPriority(int index, int delta) async {
    final VirtualAccountProvidersOverview? overview = _vaOverview;
    if (overview == null) return;
    final int target = index + delta;
    if (target < 0 || target >= overview.priorityOrder.length) return;
    final List<String> nextOrder = List<String>.from(overview.priorityOrder);
    final String moved = nextOrder.removeAt(index);
    nextOrder.insert(target, moved);

    setState(() => _vaBusy = true);
    try {
      final VirtualAccountProvidersOverview updated =
          await _api.updateVirtualAccountProviders(
        priorityOrder: nextOrder,
        reason: 'Updated virtual account provider priority order',
      );
      if (!mounted) return;
      setState(() {
        _vaOverview = updated;
        _vaBusy = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Virtual account provider priority updated.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _vaBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_cleanError(error)),
          backgroundColor: const Color(0xFF9A3028),
        ),
      );
    }
  }

  Future<void> _runVirtualAccountHealthCheck() async {
    setState(() => _vaBusy = true);
    try {
      final VirtualAccountProvidersOverview updated =
          await _api.checkVirtualAccountProvidersHealth();
      if (!mounted) return;
      setState(() {
        _vaOverview = updated;
        _vaBusy = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Virtual account provider health check completed.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _vaBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_cleanError(error)),
          backgroundColor: const Color(0xFF9A3028),
        ),
      );
    }
  }

  String _cleanError(Object error) =>
      error.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');

  String _normalized(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[_\-\s]+'), '');

  String _providerKey(Map<String, dynamic> provider) =>
      (provider['provider'] ?? '').toString();

  bool _isTelecomAbodeProvider(Map<String, dynamic> provider) {
    final String key = _normalized(_providerKey(provider));
    return key == 'ta' || key == 'telecomabode';
  }

  bool _lockedService(ProviderService service) {
    final String name = _serviceKey(service.service);
    return !service.configurationReported ||
        name == 'AIRTIME' ||
        (name == 'DATA' && !service.routingControlSupported) ||
        name == 'CABLE';
  }

  String _serviceKey(String service) =>
      service.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  String _serviceLabel(String service) {
    switch (_serviceKey(service)) {
      case 'AIRTIME':
        return 'Airtime';
      case 'DATA':
        return 'Data';
      case 'ELECTRICITY':
        return 'Electricity';
      case 'CABLE':
        return 'Cable';
      default:
        return service;
    }
  }

  bool _lockedProvider(
          ProviderService service, Map<String, dynamic> provider) =>
      providerManagementActionIsLocked(
        service: service.service,
        provider: _providerKey(provider),
        configurationReported: service.configurationReported,
        available: _operationallyConfigurable(service, provider),
        routingControlSupported: service.routingControlSupported,
        productionReady: service.capabilitiesFor(provider).productionReady,
      );

  bool _operationallyConfigurable(ProviderService service, Map<String, dynamic> provider) =>
    provider['available'] == true || service.service == 'ELECTRICITY' &&
      _providerKey(provider) == 'TELECOM_ABODE' && service.capabilitiesFor(provider).catalogAvailable == true;

  Future<void> _editAirtimePricing(ProviderService service) async {
    final field = TextEditingController(text: ((service.service == 'ELECTRICITY'
      ? service.electricityMarkupBps : service.airtimeMarkupBps) / 100).toStringAsFixed(2));
    final value = await showDialog<int>(context: context, builder: (context) => AlertDialog(
      title: Text('${service.service} selling-price markup'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Added to face value. Unconfirmed cost does not create profit or commission.'),
        TextField(controller: field, keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Markup (%) — 0 to 100')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () {
          final percent = double.tryParse(field.text);
          if (percent != null && percent.isFinite && percent >= 0 && percent <= 100)
            Navigator.pop(context, (percent * 100).round());
        }, child: const Text('Save')),
      ]));
    if (value == null) return;
    try { await _api.updateAirtimePricing(value, service: service.service); await _load(); }
    catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()))); }
  }

  bool _isPrimaryProvider(
    ProviderService service,
    Map<String, dynamic> provider,
  ) {
    final String primary = _normalized(service.primaryProvider ?? '');
    final String candidate = _normalized(_providerKey(provider));
    if (primary.isEmpty || candidate.isEmpty) return false;
    const Set<String> clubKonnectKeys = <String>{'clubkonnect', 'nellobytes'};
    return primary == candidate ||
        (clubKonnectKeys.contains(primary) &&
            clubKonnectKeys.contains(candidate));
  }

  String _lockReason(ProviderService service) {
    if (!service.configurationReported) {
      return 'Provider status and routing configuration were not returned by the backend. Controls are locked until confirmed.';
    }
    if (_serviceKey(service.service) == 'AIRTIME') {
      return 'Existing purchases continue through ClubKonnect. The backend rejects routing-control changes, so these controls are read-only.';
    }
    if (_serviceKey(service.service) == 'DATA') {
      return 'Data provider controls are read-only until the backend explicitly confirms that this purchase route supports provider changes.';
    }
    if (_serviceKey(service.service) == 'CABLE') {
      return 'Provider controls are locked: cable purchases are not available on a live purchase route.';
    }
    return 'Telecom Abode provider actions are not supported yet.';
  }

  Future<void> _act(
    ProviderService service,
    Map<String, dynamic> provider,
    String action,
  ) async {
    final String id = _providerKey(provider);
    if (_lockedProvider(service, provider) || id.isEmpty) return;
    final bool enabled = provider['enabled'] == true;
    final bool available = _operationallyConfigurable(service, provider);
    if (action == 'setFallback' && !service.fallbackSupported) return;
    if ((action == 'setPrimary' || action == 'setFallback') &&
        (!enabled || !available)) {
      return;
    }
    final bool isCurrent =
        _normalized(id) == _normalized(service.currentProvider ?? '');
    if (action == 'disable' && enabled && available) {
      final bool confirmed = await _confirmDisableProvider(
        id,
        _serviceLabel(service.service),
      );
      if (!confirmed || !mounted) return;
    }
    if (action == 'setPrimary' &&
        enabled &&
        available &&
        service.currentProvider != null &&
        !isCurrent) {
      final bool confirmed = await _confirmPrimarySwitch(
        id,
        _serviceLabel(service.service),
      );
      if (!confirmed || !mounted) return;
    }
    final String key = '${service.service}:$id:$action';
    setState(() => _saving.add(key));
    try {
      await _api.updateProvider(
        service: service.service,
        action: action,
        provider: id,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Provider settings updated.')),
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_cleanError(error)),
          backgroundColor: const Color(0xFF9A3028),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving.remove(key));
    }
  }

  Future<bool> _confirmDisableProvider(String provider, String service) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded, color: Color(0xFF9A5A18)),
        title: const Text('Disable live provider?'),
        content: Text(
          '$provider is enabled and available for $service. Disabling it may stop new $service purchases. Transactions already admitted may still finish.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep provider active'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF9A3028),
            ),
            child: const Text('Confirm disable'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<bool> _confirmPrimarySwitch(String provider, String service) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        icon: const Icon(Icons.swap_horiz_rounded, color: Color(0xFF9A5A18)),
        title: const Text('Switch primary provider?'),
        content: Text(
          'New $service purchases will use $provider if the backend accepts this change. Transactions already admitted may still finish.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep current provider'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirm switch'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  String _date(String? value) {
    if (value == null) return 'No recorded update';
    final DateTime? parsed = DateTime.tryParse(value);
    if (parsed == null) return value;
    final DateTime local = parsed.toLocal();
    String two(int number) => number.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} · '
        '${two(local.hour)}:${two(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _canvas,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          color: _green,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: <Widget>[
              SliverToBoxAdapter(child: _header()),
              if (_error != null)
                SliverToBoxAdapter(child: _errorPanel(_error!)),
              if (!_loading && _vaOverview != null)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  sliver: SliverToBoxAdapter(
                    child: _virtualAccountProvidersCard(_vaOverview!),
                  ),
                )
              else if (!_loading && _vaError != null)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  sliver: SliverToBoxAdapter(
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFEFEC),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFEBC6BF)),
                      ),
                      child: Row(
                        children: <Widget>[
                          const Icon(Icons.error_outline, color: Color(0xFF9A3028)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Virtual Account Providers could not load: $_vaError',
                              style: const TextStyle(color: _ink, fontSize: 12),
                            ),
                          ),
                          TextButton(
                            onPressed: _load,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (_loading)
                SliverToBoxAdapter(child: _loadingPanel())
              else if (_error == null && _services.isEmpty)
                SliverToBoxAdapter(child: _emptyPanel())
              else if (!_loading)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                  sliver: SliverList.separated(
                    itemCount: _services.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 16),
                    itemBuilder: (BuildContext context, int index) =>
                        _serviceCard(_services[index]),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 22, 18, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0xFFE1EFE5),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.hub_outlined, color: _green),
              ),
              const SizedBox(width: 13),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'HEAD OFFICE · OPERATIONS',
                      style: TextStyle(
                        color: _green,
                        fontSize: 10,
                        letterSpacing: 1.35,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Provider Management',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 23,
                        height: 1.1,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Refresh provider settings',
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh_rounded),
                color: _green,
              ),
            ],
          ),
          const SizedBox(height: 17),
          const Text(
            'Control live service routing from one audited view. Changes apply only to supported provider routes.',
            style: TextStyle(color: Color(0xFF62736B), height: 1.45),
          ),
        ],
      ),
    );
  }

  Widget _errorPanel(String error) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFFEFEC),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFEBC6BF)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Icon(Icons.error_outline, color: Color(0xFF9A3028)),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      'Could not load provider settings',
                      style: TextStyle(
                        color: Color(0xFF7A2822),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(error, style: const TextStyle(color: _ink)),
                    TextButton.icon(
                      onPressed: _load,
                      icon: const Icon(Icons.refresh, size: 17),
                      label: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  Widget _loadingPanel() => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          children: List<Widget>.generate(
            2,
            (int index) => Container(
              margin: const EdgeInsets.only(bottom: 14),
              height: 178,
              decoration: BoxDecoration(
                color: const Color(0xFFE8EEE8),
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
        ),
      );

  Widget _emptyPanel() => Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(26),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Column(
            children: <Widget>[
              Icon(Icons.hub_outlined, size: 36, color: _green),
              SizedBox(height: 12),
              Text(
                'No provider services returned',
                style: TextStyle(fontWeight: FontWeight.w800, color: _ink),
              ),
              SizedBox(height: 5),
              Text(
                'Refresh to check the latest routing configuration.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF62736B)),
              ),
            ],
          ),
        ),
      );

  Widget _serviceCard(ProviderService service) {
    final bool locked = _lockedService(service);
    return Container(
      key: ValueKey<String>('service-${service.service}'),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2EAE3)),
        boxShadow: const <BoxShadow>[
          BoxShadow(
              color: Color(0x0A163C28), blurRadius: 18, offset: Offset(0, 6)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    _serviceLabel(service.service),
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                _pill(
                  !service.configurationReported
                      ? 'STATUS NOT REPORTED'
                      : (_serviceKey(service.service) == 'DATA' &&
                                  !service.routingControlSupported)
                          ? 'READ ONLY'
                          : locked
                              ? 'LOCKED'
                              : 'LIVE CONFIG',
                  locked ? const Color(0xFFFFF0DF) : const Color(0xFFE4F3E8),
                  locked ? const Color(0xFF865019) : _green,
                  locked ? Icons.lock_outline : Icons.check_circle_outline,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                _routeChip('PRIMARY', service.primaryProvider),
                _routeChip('FALLBACK', service.fallbackProvider),
                _routeChip('CURRENT', service.currentProvider),
              ],
            ),
            if (['AIRTIME', 'ELECTRICITY'].contains(service.service) && service.routingControlSupported)
              TextButton(onPressed: () => _editAirtimePricing(service),
                child: Text('Selling-price markup: ${((service.service == 'ELECTRICITY'
                  ? service.electricityMarkupBps : service.airtimeMarkupBps) / 100).toStringAsFixed(2)}% — Edit')),
            if (service.service == 'ELECTRICITY' && service.primaryProvider == 'TELECOM_ABODE' && service.purchaseBlocked)
              const Padding(padding: EdgeInsets.only(top: 12), child: Text(
                'Catalogue ready. Electricity activation awaits provider minimum-amount confirmation and a controlled live proof. Purchases remain blocked.',
                style: TextStyle(color: Color(0xFF865019)))),
            if (locked) ...<Widget>[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7EA),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Icon(Icons.lock_outline,
                        size: 18, color: Color(0xFF865019)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _lockReason(service),
                        style: const TextStyle(
                          color: Color(0xFF704A20),
                          height: 1.35,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (service.providers.isEmpty)
              const Text('No providers are configured for this service.')
            else
              ...service.providers.map(
                (Map<String, dynamic> provider) =>
                    _providerRow(service, provider, locked),
              ),
            if (!service.fallbackSupported) ...<Widget>[
              const SizedBox(height: 10),
              const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(Icons.lock_outline, size: 15, color: Color(0xFF865019)),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Fallback provider selection is not supported for this service.',
                      style: TextStyle(
                        color: Color(0xFF865019),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const Divider(height: 24, color: Color(0xFFE9EEE9)),
            Row(
              children: <Widget>[
                const Icon(Icons.history, size: 15, color: Color(0xFF819087)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${_date(service.updatedAt)} · ${service.updatedBy ?? 'Unknown actor'}',
                    style: const TextStyle(
                      color: Color(0xFF718078),
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _providerRow(
    ProviderService service,
    Map<String, dynamic> provider,
    bool serviceLocked,
  ) {
    final String id = _providerKey(provider);
    final String label = _providerDisplayName(provider);
    final bool statusReported = service.configurationReported &&
        provider['enabled'] is bool &&
        provider['available'] is bool;
    final bool enabled = provider['enabled'] == true;
    final bool available = _operationallyConfigurable(service, provider);
    final String? reason = provider['reason']?.toString();
    final ProviderCapabilities capabilities = service.capabilitiesFor(provider);
    final bool locked =
        serviceLocked || _lockedProvider(service, provider) || id.isEmpty;
    return Container(
      margin: const EdgeInsets.only(top: 9),
      padding: const EdgeInsets.fromLTRB(12, 11, 9, 11),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAF7),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFECF0EC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: const TextStyle(
              color: _ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 7),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              _status(
                _isPrimaryProvider(service, provider)
                    ? 'Primary'
                    : 'Not Primary',
                _isPrimaryProvider(service, provider),
              ),
              _status(
                statusReported
                    ? (enabled ? 'Enabled' : 'Disabled')
                    : 'Not reported',
                statusReported && enabled,
              ),
              _status(
                statusReported
                    ? (available ? 'Available' : 'Unavailable')
                    : 'Not reported',
                statusReported && available,
              ),
            ],
          ),
          const SizedBox(height: 10),
          _capabilityReadiness(capabilities),
          if (reason != null && reason.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 5),
            Text(
              reason,
              style: const TextStyle(
                color: Color(0xFF718078),
                fontSize: 11,
                height: 1.3,
              ),
            ),
          ],
          if (_isTelecomAbodeProvider(provider)) ...<Widget>[
            const SizedBox(height: 5),
            if (locked)
              Text(
                _serviceKey(service.service) == 'DATA'
                    ? 'Telecom Abode remains locked until Data routing support, provider availability, and production readiness are confirmed.'
                    : 'Telecom Abode remains locked for this service.',
                style: const TextStyle(
                  color: Color(0xFF865019),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
          if (service.configurationReported) ...<Widget>[
            const SizedBox(height: 9),
            Wrap(
              spacing: 7,
              runSpacing: 6,
              children: <Widget>[
                _actionButton(
                  label: enabled ? 'Disable' : 'Enable',
                  icon: enabled
                      ? Icons.pause_circle_outline
                      : Icons.play_circle_outline,
                  action: enabled ? 'disable' : 'enable',
                  service: service,
                  provider: provider,
                  locked: locked,
                ),
                _actionButton(
                  label: 'Set primary',
                  icon: Icons.radio_button_checked,
                  action: 'setPrimary',
                  service: service,
                  provider: provider,
                  locked: locked || !enabled || !available,
                ),
                _actionButton(
                  label: 'Set fallback',
                  icon: Icons.alt_route,
                  action: 'setFallback',
                  service: service,
                  provider: provider,
                  locked: locked ||
                      !service.fallbackSupported ||
                      !enabled ||
                      !available,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _providerDisplayName(Map<String, dynamic> provider) {
    final String key = _providerKey(provider);
    if (<String>{'nellobytes', 'clubkonnect'}.contains(_normalized(key))) {
      return 'ClubKonnect / Nellobyte';
    }
    final String label = (provider['label'] ?? key).toString();
    return label;
  }

  String _routeProviderName(String? value) {
    if (value != null &&
        <String>{'nellobytes', 'clubkonnect'}.contains(_normalized(value))) {
      return 'ClubKonnect / Nellobyte';
    }
    return value ?? '—';
  }

  Widget _actionButton({
    required String label,
    required IconData icon,
    required String action,
    required ProviderService service,
    required Map<String, dynamic> provider,
    required bool locked,
  }) {
    final String id = _providerKey(provider);
    final bool saving = _saving.contains('${service.service}:$id:$action');
    return OutlinedButton.icon(
      onPressed:
          locked || saving ? null : () => _act(service, provider, action),
      icon: saving
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(locked ? Icons.lock_outline : icon, size: 15),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: _green,
        disabledForegroundColor: const Color(0xFF9AA69E),
        visualDensity: VisualDensity.compact,
        textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        side: const BorderSide(color: Color(0xFFDCE7DE)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      ),
    );
  }

  Widget _routeChip(String label, String? value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F6F1),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        '$label  ${_routeProviderName(value)}',
        style: const TextStyle(
          color: Color(0xFF496054),
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _status(String text, bool positive) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: positive ? const Color(0xFFE5F2E8) : const Color(0xFFF0F1EF),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: positive ? _green : const Color(0xFF69766E),
            fontSize: 9,
            fontWeight: FontWeight.w800,
          ),
        ),
      );

  Widget _capabilityReadiness(ProviderCapabilities capabilities) {
    final bool? ready = capabilities.productionReady;
    final String readyText = ready == null
        ? 'Production readiness: Not reported'
        : 'Production readiness: ${ready ? 'Ready' : 'Not ready'}';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F5F0),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            readyText,
            style: TextStyle(
              color: ready == true ? _green : const Color(0xFF6D5A3F),
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 7),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              _capabilityStatus(
                'Adapter implemented',
                capabilities.adapterImplemented,
              ),
              _capabilityStatus(
                'Credentials configured',
                capabilities.credentialsConfigured,
              ),
              _capabilityStatus(
                'Catalog available',
                capabilities.catalogAvailable,
              ),
              _capabilityStatus(
                'Purchase supported',
                capabilities.purchaseSupported,
              ),
              _capabilityStatus(
                'Query supported',
                capabilities.querySupported,
              ),
              _capabilityStatus(
                'Webhook supported',
                capabilities.webhookSupported,
              ),
              _capabilityStatus(
                'Webhook verified',
                capabilities.webhookVerified,
              ),
              _capabilityStatus(
                'Financial safety verified',
                capabilities.financialSafetyVerified,
              ),
            ],
          ),
          if (capabilities.readinessReasons.isNotEmpty) ...<Widget>[
            const SizedBox(height: 7),
            const Text(
              'Readiness checks:',
              style: TextStyle(
                color: Color(0xFF58685F),
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 3),
            ...capabilities.readinessReasons.map(
              (String reason) => Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      '• ',
                      style: TextStyle(color: Color(0xFF865019)),
                    ),
                    Expanded(
                      child: Text(
                        reason,
                        style: const TextStyle(
                          color: Color(0xFF704A20),
                          fontSize: 10,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _capabilityStatus(String label, bool? value) {
    final String status =
        value == null ? 'Not reported' : (value ? 'Yes' : 'No');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      decoration: BoxDecoration(
        color:
            value == true ? const Color(0xFFE5F2E8) : const Color(0xFFE9ECE9),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        '$label: $status',
        style: TextStyle(
          color: value == true ? _green : const Color(0xFF59665E),
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _virtualAccountProvidersCard(VirtualAccountProvidersOverview overview) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFDCE5DD)),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Virtual Account Providers',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Configure primary and backup NGN virtual account routing, priority order, and live provider health.',
                      style: TextStyle(
                        color: Color(0xFF53635A),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                key: const Key('va_health_check_button'),
                onPressed: _vaBusy ? null : _runVirtualAccountHealthCheck,
                icon: const Icon(Icons.monitor_heart_outlined, size: 16),
                label: const Text('Health Check'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (int i = 0; i < overview.providers.length; i++) ...<Widget>[
            _virtualAccountProviderRow(
              overview.providers[i],
              index: i,
              total: overview.providers.length,
            ),
            if (i < overview.providers.length - 1) const SizedBox(height: 10),
          ],
          if (overview.recentFundingTransactions.isNotEmpty) ...<Widget>[
            const SizedBox(height: 16),
            const Divider(height: 1, color: Color(0xFFE1E8E2)),
            const SizedBox(height: 12),
            const Text(
              'Recent Virtual Account Funding Transactions',
              style: TextStyle(
                color: _ink,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            for (final RecentVirtualAccountFunding tx
                in overview.recentFundingTransactions.take(8))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAF8),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE6ECE7)),
                  ),
                  child: Row(
                    children: <Widget>[
                      _pill(
                        tx.provider,
                        const Color(0xFFE5F2E8),
                        _green,
                        Icons.account_balance_outlined,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              tx.customerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _ink,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              tx.reference,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFF53635A),
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          Text(
                            '₦${tx.amount.toStringAsFixed(2)}',
                            style: const TextStyle(
                              color: _green,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            tx.webhookVerified ? 'Verified • ${tx.status}' : tx.status,
                            style: const TextStyle(
                              color: Color(0xFF53635A),
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _virtualAccountProviderRow(
    VirtualAccountProviderItem item, {
    required int index,
    required int total,
  }) {
    return Container(
      key: Key('va_provider_row_${item.provider}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAF8),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE1E8E2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              _pill(
                '#${item.priority} ${item.roleLabel}',
                item.priority == 1
                    ? const Color(0xFFE5F2E8)
                    : const Color(0xFFEBF0F5),
                item.priority == 1 ? _green : const Color(0xFF284B6E),
                Icons.layers_outlined,
              ),
              Text(
                item.displayName,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              _pill(
                item.enabled ? 'ENABLED' : 'DISABLED',
                item.enabled
                    ? const Color(0xFFE5F2E8)
                    : const Color(0xFFF0F1EF),
                item.enabled ? _green : const Color(0xFF69766E),
                item.enabled
                    ? Icons.toggle_on_outlined
                    : Icons.toggle_off_outlined,
              ),
              _vaHealthBadge(item),
              IconButton(
                key: Key('va_move_up_${item.provider}'),
                tooltip: 'Move up priority',
                onPressed: _vaBusy || index == 0
                    ? null
                    : () => _moveVirtualAccountProviderPriority(index, -1),
                icon: const Icon(Icons.arrow_upward_rounded, size: 18),
              ),
              IconButton(
                key: Key('va_move_down_${item.provider}'),
                tooltip: 'Move down priority',
                onPressed: _vaBusy || index >= total - 1
                    ? null
                    : () => _moveVirtualAccountProviderPriority(index, 1),
                icon: const Icon(Icons.arrow_downward_rounded, size: 18),
              ),
              Switch(
                key: Key('va_toggle_${item.provider}'),
                value: item.enabled,
                activeColor: _green,
                onChanged: _vaBusy
                    ? null
                    : (bool value) => _toggleVirtualAccountProvider(item, value),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              _vaReadinessChip('Credentials', item.credentialsConfigured),
              _vaReadinessChip('Webhook', item.webhookConfigured),
              _vaReadinessChip('Compliance Approved', item.complianceApproved),
              _vaVisibilityChip(item),
              if (item.healthLatencyMs != null)
                _vaReadinessChip('${item.healthLatencyMs} ms', item.healthOk == true),
            ],
          ),
          if (item.webhookEndpoint != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              'Webhook: ${item.webhookEndpoint} • ${item.webhookProcessedCount} processed, ${item.webhookFailedCount} failed',
              style: const TextStyle(
                color: Color(0xFF53635A),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (item.postponed) ...<Widget>[
            const SizedBox(height: 6),
            const Text(
              'Postponed until future phase — kept disabled and hidden from customer selection.',
              style: TextStyle(
                color: Color(0xFF6B5A2C),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (item.readinessReasons.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              item.readinessReasons.join(' '),
              style: const TextStyle(
                color: Color(0xFF7A4B12),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _vaReadinessChip(String label, bool ok) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: ok ? const Color(0xFFE5F2E8) : const Color(0xFFF6ECE8),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          '$label: ${ok ? 'Ready' : 'Pending'}',
          style: TextStyle(
            color: ok ? _green : const Color(0xFF8C3B2B),
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  Widget _vaVisibilityChip(VirtualAccountProviderItem item) {
    final String label = item.postponed
        ? 'Customer Visible: Postponed'
        : (item.customerVisible
            ? 'Customer Visible: Yes'
            : 'Customer Visible: Hidden');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: item.customerVisible
            ? const Color(0xFFE5F2E8)
            : const Color(0xFFF0F1EF),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: item.customerVisible ? _green : const Color(0xFF53635A),
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _vaHealthBadge(VirtualAccountProviderItem item) {
    final String status = item.healthStatus.toUpperCase();
    final Color bg;
    final Color fg;
    final IconData icon;
    if (status == 'HEALTHY') {
      bg = const Color(0xFFE5F2E8);
      fg = _green;
      icon = Icons.check_circle_outline;
    } else if (status == 'DEGRADED') {
      bg = const Color(0xFFFCE9E7);
      fg = const Color(0xFF9A3028);
      icon = Icons.error_outline;
    } else {
      bg = const Color(0xFFECEFED);
      fg = const Color(0xFF53635A);
      icon = Icons.help_outline;
    }
    return _pill(status, bg, fg, icon);
  }

  Widget _pill(
          String text, Color background, Color foreground, IconData icon) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, color: foreground, size: 13),
            const SizedBox(width: 5),
            Text(
              text,
              style: TextStyle(
                color: foreground,
                fontSize: 9,
                letterSpacing: .5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      );
}
