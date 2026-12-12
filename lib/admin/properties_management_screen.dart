import 'package:flutter/material.dart';

import 'properties_management_api.dart';

String _fmtNgn(num amount) {
  final String digits = amount.abs().round().toString();
  final StringBuffer out = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    final int rem = digits.length - i;
    if (i > 0 && rem % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return '${amount < 0 ? '-' : ''}₦$out';
}

class PropertiesManagementScreen extends StatefulWidget {
  const PropertiesManagementScreen({super.key, this.api});

  final PropertiesManagementApi? api;

  @override
  State<PropertiesManagementScreen> createState() =>
      _PropertiesManagementScreenState();
}

class _PropertiesManagementScreenState extends State<PropertiesManagementScreen>
    with SingleTickerProviderStateMixin {
  static const Color _forestDark = Color(0xFF0B3D24);
  static const Color _forestMid = Color(0xFF14532D);
  static const Color _emerald = Color(0xFF15803D);
  static const Color _surface = Color(0xFFF4F7F5);
  static const Color _card = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF0F172A);
  static const Color _muted = Color(0xFF475569);
  static const Color _border = Color(0xFFCBD5E1);
  static const Color _borderSubtle = Color(0xFFE2E8F0);
  static const Color _danger = Color(0xFFB91C1C);

  ThemeData _adminPropertiesTheme() {
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: _forestMid,
      brightness: Brightness.light,
    ).copyWith(
      primary: _forestMid,
      onPrimary: Colors.white,
      secondary: _emerald,
      onSecondary: Colors.white,
      surface: _card,
      onSurface: _ink,
      onSurfaceVariant: _muted,
      outline: _border,
      error: _danger,
      onError: Colors.white,
    );
    final OutlineInputBorder enabled = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: _border, width: 1.2),
    );
    final OutlineInputBorder focused = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: _forestDark, width: 2.0),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: _surface,
      canvasColor: _card,
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: _forestDark,
        selectionColor: Color(0x4416A34A),
      ),
      cardTheme: CardThemeData(
        color: _card,
        surfaceTintColor: Colors.transparent,
        elevation: 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: _borderSubtle),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: _card,
        border: enabled,
        enabledBorder: enabled,
        focusedBorder: focused,
        labelStyle: const TextStyle(color: _muted, fontWeight: FontWeight.w600),
        floatingLabelStyle: const TextStyle(color: _forestDark, fontWeight: FontWeight.w700),
        hintStyle: const TextStyle(color: Color(0xFF64748B)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: _forestMid,
          foregroundColor: Colors.white,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: _forestDark,
          side: const BorderSide(color: _forestMid),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: _forestDark,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: _card,
        selectedColor: _forestMid,
        checkmarkColor: Colors.white,
        side: const BorderSide(color: _border),
        labelStyle: const TextStyle(color: _ink, fontWeight: FontWeight.w700, fontSize: 12),
        secondaryLabelStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: _card,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: const TextStyle(color: _ink, fontSize: 18, fontWeight: FontWeight.w800),
        contentTextStyle: const TextStyle(color: _ink, fontSize: 14),
      ),
      listTileTheme: const ListTileThemeData(
        textColor: _ink,
        iconColor: _forestMid,
      ),
    );
  }

  Widget _statusBadge(String status) {
    final String upper = status.trim().toUpperCase();
    final Color bg;
    final Color fg;
    final Color border;
    if (upper.contains('AVAILABLE') || upper.contains('APPROVED') || upper.contains('VERIFIED') || upper.contains('ACTIVE') || upper.contains('RESOLVED')) {
      bg = const Color(0xFFECFDF5);
      fg = const Color(0xFF065F46);
      border = const Color(0xFFA7F3D0);
    } else if (upper.contains('PENDING') || upper.contains('OPEN')) {
      bg = const Color(0xFFFFFBEB);
      fg = const Color(0xFF92400E);
      border = const Color(0xFFFDE68A);
    } else if (upper.contains('REJECTED') || upper.contains('SUSPENDED')) {
      bg = const Color(0xFFFEF2F2);
      fg = _danger;
      border = const Color(0xFFFCA5A5);
    } else if (upper.contains('RENTED') || upper.contains('SOLD')) {
      bg = const Color(0xFFEFF6FF);
      fg = const Color(0xFF1E40AF);
      border = const Color(0xFFBFDBFE);
    } else {
      bg = const Color(0xFFF1F5F9);
      fg = _ink;
      border = _border;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
      ),
      child: Text(
        status.replaceAll('_', ' '),
        style: TextStyle(color: fg, fontSize: 11.5, fontWeight: FontWeight.w800),
      ),
    );
  }

  late final PropertiesManagementApi _api;
  late final TabController _tabController;

  bool _loading = true;
  String? _error;

  Map<String, dynamic> _overview = <String, dynamic>{};
  Map<String, dynamic> _analytics = <String, dynamic>{};
  List<Map<String, dynamic>> _listings = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _agents = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _reports = <Map<String, dynamic>>[];

  String _listingStatusFilter = 'ALL';
  String _agentKycFilter = 'ALL';

  // Plans & Payments state
  Map<String, dynamic> _plansSummary = <String, dynamic>{};
  List<Map<String, dynamic>> _planPayments = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _subscriptions = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _pricingAuditLogs = <Map<String, dynamic>>[];
  String _paymentTypeFilter = 'ALL';
  String _subscriptionStatusFilter = 'ALL';
  final TextEditingController _plansSearchCtrl = TextEditingController();
  final TextEditingController _startDateCtrl = TextEditingController();
  final TextEditingController _endDateCtrl = TextEditingController();
  bool _loadingPlans = false;

  // Pricing controls (initialized to official ServicePay Property Marketplace prices)
  bool _paidEnabled = true;
  final TextEditingController _basicFeeCtrl = TextEditingController(text: '500');
  final TextEditingController _basicDaysCtrl = TextEditingController(text: '30');
  final TextEditingController _featuredFeeCtrl = TextEditingController(text: '1000');
  final TextEditingController _featuredDaysCtrl = TextEditingController(text: '14');
  final TextEditingController _subFeeCtrl = TextEditingController(text: '5000');
  final TextEditingController _subDaysCtrl = TextEditingController(text: '30');
  final TextEditingController _promoFeeCtrl = TextEditingController(text: '0');
  final TextEditingController _promoDaysCtrl = TextEditingController(text: '14');
  bool _savingPricing = false;

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? PropertiesManagementApi();
    _tabController = TabController(length: 5, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _plansSearchCtrl.dispose();
    _startDateCtrl.dispose();
    _endDateCtrl.dispose();
    _basicFeeCtrl.dispose();
    _basicDaysCtrl.dispose();
    _featuredFeeCtrl.dispose();
    _featuredDaysCtrl.dispose();
    _subFeeCtrl.dispose();
    _subDaysCtrl.dispose();
    _promoFeeCtrl.dispose();
    _promoDaysCtrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _asList(dynamic raw) {
    if (raw is! List) return <Map<String, dynamic>>[];
    return raw.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final List<Map<String, dynamic>> results = await Future.wait<Map<String, dynamic>>([
        _api.getOverview(),
        _api.listProperties(<String, String>{
          if (_listingStatusFilter != 'ALL') 'status': _listingStatusFilter,
        }),
        _api.listAgents(<String, String>{
          if (_agentKycFilter != 'ALL') 'kycStatus': _agentKycFilter,
        }),
        _api.listReports(),
        _api.getPlansAndPayments(<String, String>{
          if (_paymentTypeFilter != 'ALL') 'paymentType': _paymentTypeFilter,
          if (_subscriptionStatusFilter != 'ALL') 'subscriptionStatus': _subscriptionStatusFilter,
          if (_plansSearchCtrl.text.trim().isNotEmpty) 'search': _plansSearchCtrl.text.trim(),
          if (_startDateCtrl.text.trim().isNotEmpty) 'startDate': _startDateCtrl.text.trim(),
          if (_endDateCtrl.text.trim().isNotEmpty) 'endDate': _endDateCtrl.text.trim(),
        }).catchError((_) => <String, dynamic>{}),
      ]);
      if (!mounted) return;
      final Map<String, dynamic> ov = results[0];
      final Map<String, dynamic> pricing = ov['pricing'] is Map
          ? Map<String, dynamic>.from(ov['pricing'] as Map)
          : <String, dynamic>{};
      final Map<String, dynamic> plansData = results[4];

      setState(() {
        _overview = ov['overview'] is Map
            ? Map<String, dynamic>.from(ov['overview'] as Map)
            : <String, dynamic>{};
        _analytics = ov['analytics'] is Map
            ? Map<String, dynamic>.from(ov['analytics'] as Map)
            : <String, dynamic>{};
        _listings = _asList(results[1]['items']);
        _agents = _asList(results[2]['items']);
        _reports = _asList(results[3]['items']);
        _plansSummary = plansData['summary'] is Map
            ? Map<String, dynamic>.from(plansData['summary'] as Map)
            : <String, dynamic>{};
        _planPayments = _asList(plansData['payments']);
        _subscriptions = _asList(plansData['subscriptions']);
        _pricingAuditLogs = _asList(plansData['pricingAuditLogs']);

        _paidEnabled = pricing['paidListingsEnabled'] != false;
        _basicFeeCtrl.text = '${pricing['basicListingFee'] ?? 500}';
        _basicDaysCtrl.text = '${pricing['basicListingDurationDays'] ?? 30}';
        _featuredFeeCtrl.text = '${pricing['featuredListingFee'] ?? 1000}';
        _featuredDaysCtrl.text = '${pricing['featuredListingDurationDays'] ?? 14}';
        _subFeeCtrl.text = '${pricing['premiumSubscriptionFee'] ?? 5000}';
        _subDaysCtrl.text = '${pricing['premiumSubscriptionDurationDays'] ?? 30}';
        _promoFeeCtrl.text = '${pricing['promotionalListingFee'] ?? 0}';
        _promoDaysCtrl.text = '${pricing['promotionalListingDurationDays'] ?? 14}';
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  List<String> _extractImageUrls(Map<String, dynamic> p) {
    final dynamic raw = p['images'];
    if (raw is! List) return <String>[];
    final List<String> urls = <String>[];
    for (final dynamic item in raw) {
      final String url = item is Map
          ? (item['url']?.toString().trim() ?? '')
          : item.toString().trim();
      if (url.isNotEmpty) urls.add(url);
    }
    return urls;
  }

  String _formatPaymentTerms(String? terms) {
    switch ((terms ?? '').toUpperCase()) {
      case 'ANNUAL':
        return '/ year';
      case 'MONTHLY':
        return '/ month';
      case 'DAILY':
        return '/ night';
      case 'OUTRIGHT':
        return 'Outright Sale';
      case 'INSTALLMENT':
        return 'Installment';
      case 'NEGOTIABLE':
        return 'Negotiable';
      default:
        return terms?.replaceAll('_', ' ') ?? '';
    }
  }

  Widget _networkImageBox(
    String url, {
    BoxFit fit = BoxFit.cover,
    double? width,
    double? height,
    bool compactError = false,
  }) {
    return Image.network(
      url,
      width: width,
      height: height,
      fit: fit,
      loadingBuilder: (BuildContext ctx, Widget child, ImageChunkEvent? progress) {
        if (progress == null) return child;
        final double? value = progress.expectedTotalBytes != null &&
                progress.expectedTotalBytes! > 0
            ? progress.cumulativeBytesLoaded / progress.expectedTotalBytes!
            : null;
        return Container(
          width: width,
          height: height,
          color: const Color(0xFFE2E8F0),
          alignment: Alignment.center,
          child: SizedBox(
            width: compactError ? 20 : 28,
            height: compactError ? 20 : 28,
            child: CircularProgressIndicator(
              value: value,
              strokeWidth: 2.2,
              color: _forestMid,
            ),
          ),
        );
      },
      errorBuilder: (BuildContext ctx, Object err, StackTrace? st) {
        return Container(
          width: width,
          height: height,
          color: const Color(0xFFFEE2E2),
          padding: const EdgeInsets.all(6),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.broken_image_outlined,
                color: _danger,
                size: compactError ? 20 : 34,
              ),
              if (!compactError) ...[
                const SizedBox(height: 6),
                const Text(
                  'Unable to load property photo. Check image URL or network connection.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _danger,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _openFullScreenGallery({
    required List<String> images,
    required String title,
    int initialIndex = 0,
  }) async {
    if (images.isEmpty) return;
    final PageController pageCtrl = PageController(initialPage: initialIndex);
    int current = initialIndex;
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.92),
      builder: (BuildContext ctx) => Theme(
        data: _adminPropertiesTheme(),
        child: StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setLocal) => Dialog.fullscreen(
            backgroundColor: Colors.black,
            child: SafeArea(
              child: Column(
                children: [
                  Container(
                    color: _forestDark,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                              Text(
                                'Photo ${current + 1} of ${images.length}${current == 0 ? ' • Main Photo' : ''}',
                                style: const TextStyle(
                                  color: Color(0xFFD1FAE5),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          key: const Key('admin_fullscreen_gallery_close'),
                          tooltip: 'Close full screen',
                          icon: const Icon(Icons.close_rounded, color: Colors.white),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        PageView.builder(
                          controller: pageCtrl,
                          itemCount: images.length,
                          onPageChanged: (int i) => setLocal(() => current = i),
                          itemBuilder: (_, int i) => InteractiveViewer(
                            minScale: 0.8,
                            maxScale: 4.0,
                            child: Center(
                              child: _networkImageBox(
                                images[i],
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                        ),
                        if (images.length > 1 && current > 0)
                          Positioned(
                            left: 12,
                            child: Material(
                              color: Colors.black54,
                              shape: const CircleBorder(),
                              child: IconButton(
                                key: const Key('admin_fullscreen_prev_btn'),
                                icon: const Icon(Icons.chevron_left_rounded, color: Colors.white, size: 32),
                                onPressed: () => pageCtrl.previousPage(
                                  duration: const Duration(milliseconds: 200),
                                  curve: Curves.easeOut,
                                ),
                              ),
                            ),
                          ),
                        if (images.length > 1 && current < images.length - 1)
                          Positioned(
                            right: 12,
                            child: Material(
                              color: Colors.black54,
                              shape: const CircleBorder(),
                              child: IconButton(
                                key: const Key('admin_fullscreen_next_btn'),
                                icon: const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 32),
                                onPressed: () => pageCtrl.nextPage(
                                  duration: const Duration(milliseconds: 200),
                                  curve: Curves.easeOut,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    pageCtrl.dispose();
  }

  Future<void> _openPropertyReviewDialog(Map<String, dynamic> p) async {
    final String id = p['id'].toString();
    final String title = p['title']?.toString() ?? 'Property Listing';
    final String code = p['propertyCode']?.toString() ?? '';
    final List<String> images = _extractImageUrls(p);
    final List<String> features = (p['features'] is List)
        ? (p['features'] as List).map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : <String>[];
    final Map<String, dynamic>? agent =
        p['agent'] is Map ? Map<String, dynamic>.from(p['agent'] as Map) : null;
    final PageController pageCtrl = PageController();
    int activeIdx = 0;
    bool busy = false;

    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => Theme(
        data: _adminPropertiesTheme(),
        child: StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setLocal) => Dialog(
            backgroundColor: _card,
            insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760, maxHeight: 820),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    color: _forestDark,
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                    child: Row(
                      children: [
                        const Icon(Icons.fact_check_outlined, color: Colors.white, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Property Review${code.isNotEmpty ? ' — $code' : ''}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: busy ? null : () => Navigator.of(ctx).pop(),
                          icon: const Icon(Icons.close_rounded, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Property Photo Gallery Preview
                          if (images.isEmpty)
                            Container(
                              height: 150,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFFBEB),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFFDE68A)),
                              ),
                              alignment: Alignment.center,
                              child: const Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.no_photography_outlined, size: 36, color: Color(0xFF92400E)),
                                  SizedBox(height: 6),
                                  Text(
                                    'No property photos uploaded for this listing.',
                                    style: TextStyle(
                                      color: Color(0xFF92400E),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else ...[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                height: 240,
                                color: const Color(0xFFE2E8F0),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    PageView.builder(
                                      controller: pageCtrl,
                                      itemCount: images.length,
                                      onPageChanged: (int i) => setLocal(() => activeIdx = i),
                                      itemBuilder: (_, int i) => GestureDetector(
                                        key: Key('admin_review_main_photo_$i'),
                                        onTap: () => _openFullScreenGallery(
                                          images: images,
                                          title: title,
                                          initialIndex: i,
                                        ),
                                        child: _networkImageBox(images[i], fit: BoxFit.cover),
                                      ),
                                    ),
                                    Positioned(
                                      top: 10,
                                      left: 10,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: _forestDark.withValues(alpha: 0.88),
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          activeIdx == 0
                                              ? 'Main Photo (1 / ${images.length})'
                                              : 'Photo ${activeIdx + 1} / ${images.length}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      bottom: 10,
                                      right: 10,
                                      child: FilledButton.icon(
                                        key: const Key('admin_review_fullscreen_btn'),
                                        style: FilledButton.styleFrom(
                                          backgroundColor: Colors.black.withValues(alpha: 0.72),
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                          minimumSize: const Size(0, 34),
                                        ),
                                        onPressed: () => _openFullScreenGallery(
                                          images: images,
                                          title: title,
                                          initialIndex: activeIdx,
                                        ),
                                        icon: const Icon(Icons.fullscreen_rounded, size: 18),
                                        label: const Text('Full Screen', style: TextStyle(fontSize: 12)),
                                      ),
                                    ),
                                    if (images.length > 1 && activeIdx > 0)
                                      Positioned(
                                        left: 8,
                                        top: 0,
                                        bottom: 0,
                                        child: Center(
                                          child: Material(
                                            color: Colors.black54,
                                            shape: const CircleBorder(),
                                            child: IconButton(
                                              icon: const Icon(Icons.chevron_left_rounded, color: Colors.white),
                                              onPressed: () => pageCtrl.previousPage(
                                                duration: const Duration(milliseconds: 200),
                                                curve: Curves.easeOut,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    if (images.length > 1 && activeIdx < images.length - 1)
                                      Positioned(
                                        right: 8,
                                        top: 0,
                                        bottom: 0,
                                        child: Center(
                                          child: Material(
                                            color: Colors.black54,
                                            shape: const CircleBorder(),
                                            child: IconButton(
                                              icon: const Icon(Icons.chevron_right_rounded, color: Colors.white),
                                              onPressed: () => pageCtrl.nextPage(
                                                duration: const Duration(milliseconds: 200),
                                                curve: Curves.easeOut,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            if (images.length > 1) ...[
                              const SizedBox(height: 10),
                              SizedBox(
                                height: 68,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: images.length,
                                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                                  itemBuilder: (_, int i) {
                                    final bool selected = i == activeIdx;
                                    return GestureDetector(
                                      key: Key('admin_review_thumb_$i'),
                                      onTap: () {
                                        pageCtrl.animateToPage(
                                          i,
                                          duration: const Duration(milliseconds: 200),
                                          curve: Curves.easeOut,
                                        );
                                        setLocal(() => activeIdx = i);
                                      },
                                      child: Container(
                                        width: 84,
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(
                                            color: selected ? _forestMid : _border,
                                            width: selected ? 2.4 : 1,
                                          ),
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: _networkImageBox(
                                          images[i],
                                          width: 84,
                                          height: 68,
                                          compactError: true,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ],
                          const SizedBox(height: 14),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  title,
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: _ink,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _statusBadge('${p['status'] ?? ''}'),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(
                                _fmtNgn((p['price'] as num?) ?? 0),
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  color: _forestMid,
                                ),
                              ),
                              if ((p['paymentTerms']?.toString() ?? '').isNotEmpty)
                                Text(
                                  _formatPaymentTerms(p['paymentTerms']?.toString()),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: _muted,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            [
                              p['address'],
                              p['neighborhood'],
                              p['lga'],
                              p['city'],
                              p['state'],
                            ]
                                .where((e) => e != null && e.toString().trim().isNotEmpty)
                                .join(', '),
                            style: const TextStyle(fontSize: 13.5, color: _muted),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              if ((p['category']?.toString() ?? '').isNotEmpty)
                                Chip(label: Text('${p['category']}'.replaceAll('_', ' '))),
                              if ((p['transactionType']?.toString() ?? '').isNotEmpty)
                                Chip(label: Text('${p['transactionType']}')),
                              if (((p['bedrooms'] as num?) ?? 0) > 0)
                                Chip(label: Text('${p['bedrooms']} Bedrooms')),
                              if (((p['bathrooms'] as num?) ?? 0) > 0)
                                Chip(label: Text('${p['bathrooms']} Bathrooms')),
                              if ((p['furnishingStatus']?.toString() ?? '').isNotEmpty)
                                Chip(label: Text('${p['furnishingStatus']}'.replaceAll('_', ' '))),
                            ],
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Description',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: _ink),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            (p['description']?.toString().trim().isNotEmpty ?? false)
                                ? p['description'].toString()
                                : 'No description provided.',
                            style: const TextStyle(fontSize: 13.5, color: _ink, height: 1.45),
                          ),
                          if (features.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            const Text(
                              'Features & Facilities',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: _ink),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: features
                                  .map(
                                    (f) => Chip(
                                      backgroundColor: const Color(0xFFECFDF5),
                                      side: const BorderSide(color: Color(0xFFA7F3D0)),
                                      label: Text(
                                        f,
                                        style: const TextStyle(
                                          color: Color(0xFF065F46),
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ],
                          if (agent != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: _surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: _borderSubtle),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Submitted By',
                                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: _ink),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${agent['fullName'] ?? 'Agent'}${(agent['accountType']?.toString().isNotEmpty ?? false) ? ' (${agent['accountType']})' : ''}${(agent['agentCode']?.toString().isNotEmpty ?? false) ? ' • ${agent['agentCode']}' : ''}',
                                    style: const TextStyle(fontWeight: FontWeight.w700, color: _ink),
                                  ),
                                  if ((agent['phone']?.toString().isNotEmpty ?? false) ||
                                      (agent['businessName']?.toString().isNotEmpty ?? false))
                                    Text(
                                      [agent['businessName'], agent['phone']]
                                          .where((e) => e != null && e.toString().trim().isNotEmpty)
                                          .join(' • '),
                                      style: const TextStyle(fontSize: 12.5, color: _muted),
                                    ),
                                ],
                              ),
                            ),
                          ],
                          if ((p['rejectionReason']?.toString() ?? '').isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF2F2),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFFCA5A5)),
                              ),
                              child: Text(
                                'Rejection reason: ${p['rejectionReason']}',
                                style: const TextStyle(color: _danger, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Container(
                    decoration: const BoxDecoration(
                      color: _surface,
                      border: Border(top: BorderSide(color: _borderSubtle)),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        TextButton(
                          onPressed: busy ? null : () => Navigator.of(ctx).pop(),
                          child: const Text('Close'),
                        ),
                        OutlinedButton(
                          key: Key('admin_review_reject_$id'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _danger,
                            side: const BorderSide(color: _danger),
                          ),
                          onPressed: busy
                              ? null
                              : () async {
                                  final String? r = await _askReason('Reject Property');
                                  if (r == null || r.isEmpty) return;
                                  setLocal(() => busy = true);
                                  try {
                                    await _api.moderateProperty(id, 'REJECT', reason: r);
                                    if (ctx.mounted) Navigator.of(ctx).pop();
                                    if (mounted) _snack('Property rejected.');
                                    await _loadAll();
                                  } catch (e) {
                                    setLocal(() => busy = false);
                                    if (mounted) _snack(e.toString(), error: true);
                                  }
                                },
                          child: const Text('Reject'),
                        ),
                        FilledButton(
                          key: Key('admin_review_approve_$id'),
                          style: FilledButton.styleFrom(
                            backgroundColor: _emerald,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: busy
                              ? null
                              : () async {
                                  setLocal(() => busy = true);
                                  try {
                                    await _api.moderateProperty(id, 'APPROVE');
                                    if (ctx.mounted) Navigator.of(ctx).pop();
                                    if (mounted) _snack('Property approved.');
                                    await _loadAll();
                                  } catch (e) {
                                    setLocal(() => busy = false);
                                    if (mounted) _snack(e.toString(), error: true);
                                  }
                                },
                          child: const Text('Approve Listing'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    pageCtrl.dispose();
  }

  Future<String?> _askReason(String title) async {
    final TextEditingController ctrl = TextEditingController();
    final String? res = await showDialog<String>(
      context: context,
      builder: (BuildContext ctx) => Theme(
        data: _adminPropertiesTheme(),
        child: AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(
            child: TextField(
              controller: ctrl,
              maxLines: 3,
              minLines: 2,
              textAlignVertical: TextAlignVertical.top,
              scrollPadding: const EdgeInsets.only(bottom: 140),
              style: const TextStyle(color: _ink),
              decoration: const InputDecoration(
                labelText: 'Reason',
                alignLabelWithHint: true,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _forestMid,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
              child: const Text('Confirm'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    return res;
  }

  Future<void> _savePricing() async {
    setState(() => _savingPricing = true);
    try {
      await _api.updatePricing(<String, dynamic>{
        'paidListingsEnabled': _paidEnabled,
        'basicListingFee': double.tryParse(_basicFeeCtrl.text.trim()) ?? 0,
        'basicListingDurationDays': int.tryParse(_basicDaysCtrl.text.trim()) ?? 30,
        'featuredListingFee': double.tryParse(_featuredFeeCtrl.text.trim()) ?? 0,
        'featuredListingDurationDays': int.tryParse(_featuredDaysCtrl.text.trim()) ?? 14,
        'premiumSubscriptionFee': double.tryParse(_subFeeCtrl.text.trim()) ?? 0,
        'premiumSubscriptionDurationDays': int.tryParse(_subDaysCtrl.text.trim()) ?? 30,
        'promotionalListingFee': double.tryParse(_promoFeeCtrl.text.trim()) ?? 0,
        'promotionalListingDurationDays': int.tryParse(_promoDaysCtrl.text.trim()) ?? 14,
      });
      if (mounted) _snack('Properties pricing settings saved.');
      await _loadAll();
    } catch (e) {
      if (mounted) _snack(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _savingPricing = false);
    }
  }

  Future<void> _openAnnouncementDialog() async {
    final TextEditingController titleCtrl = TextEditingController();
    final TextEditingController msgCtrl = TextEditingController();
    bool sending = false;
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => Theme(
        data: _adminPropertiesTheme(),
        child: StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setLocal) => AlertDialog(
            title: const Text('Notify Properties Agents'),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleCtrl,
                      scrollPadding: const EdgeInsets.only(bottom: 120),
                      style: const TextStyle(color: _ink),
                      decoration: const InputDecoration(
                        labelText: 'Announcement Title',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: msgCtrl,
                      maxLines: 4,
                      minLines: 3,
                      textAlignVertical: TextAlignVertical.top,
                      scrollPadding: const EdgeInsets.only(bottom: 140),
                      style: const TextStyle(color: _ink),
                      decoration: const InputDecoration(
                        labelText: 'Message',
                        alignLabelWithHint: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: sending ? null : () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _forestMid,
                  foregroundColor: Colors.white,
                ),
                onPressed: sending
                    ? null
                    : () async {
                        setLocal(() => sending = true);
                        try {
                          final Map<String, dynamic> r = await _api.sendAnnouncement(
                            title: titleCtrl.text.trim(),
                            message: msgCtrl.text.trim(),
                          );
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          if (mounted) {
                            _snack('Announcement sent to ${r['delivered'] ?? 0} active agents.');
                          }
                        } catch (e) {
                          setLocal(() => sending = false);
                          if (mounted) _snack(e.toString(), error: true);
                        }
                      },
                child: const Text('Send Notification'),
              ),
            ],
          ),
        ),
      ),
    );
    titleCtrl.dispose();
    msgCtrl.dispose();
  }

  void _snack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        ),
        backgroundColor: error ? _danger : _forestMid,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: _adminPropertiesTheme(),
      child: Scaffold(
        backgroundColor: _surface,
        appBar: AppBar(
          backgroundColor: _forestDark,
          foregroundColor: Colors.white,
          title: const Text('Properties Management'),
          actions: [
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              onPressed: _openAnnouncementDialog,
              icon: const Icon(Icons.campaign_outlined, color: Colors.white, size: 18),
              label: const Text('Announce', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            ),
            IconButton(
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _loadAll,
            ),
          ],
          bottom: TabBar(
            controller: _tabController,
            isScrollable: true,
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: const Color(0xFFD1FAE5),
            tabs: [
              const Tab(text: 'Overview & Analytics'),
              Tab(text: 'Listings (${_listings.length})'),
              Tab(text: 'Agents (${_agents.length})'),
              const Tab(text: 'Plans & Payments'),
              Tab(text: 'Fraud Reports (${_reports.length})'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: _ink)),
                        const SizedBox(height: 12),
                        FilledButton(onPressed: _loadAll, child: const Text('Retry')),
                      ],
                    ),
                  )
                : TabBarView(
                    controller: _tabController,
                    children: [
                      _buildOverviewTab(),
                      _buildListingsTab(),
                      _buildAgentsTab(),
                      _buildPricingTab(),
                      _buildReportsTab(),
                    ],
                  ),
      ),
    );
  }

  Widget _buildOverviewTab() {
    final List<Map<String, dynamic>> topViewed =
        _asList(_analytics['mostViewedProperties']);
    final List<Map<String, dynamic>> topAgents =
        _asList(_analytics['mostActiveAgents']);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _kpi('Total Properties', '${_overview['totalProperties'] ?? 0}', _forestMid),
            _kpi('Available', '${_overview['availableProperties'] ?? 0}', _emerald),
            _kpi('Pending Approval', '${_overview['pendingApproval'] ?? 0}', Colors.amber.shade800),
            _kpi('Rejected', '${_overview['rejectedProperties'] ?? 0}', Colors.red.shade700),
            _kpi('Rented', '${_overview['rentedProperties'] ?? 0}', Colors.blue.shade700),
            _kpi('Sold', '${_overview['soldProperties'] ?? 0}', Colors.indigo.shade700),
            _kpi('Total Views', '${_analytics['totalPropertyViews'] ?? 0}', _ink),
            _kpi('Customer Inquiries', '${_analytics['totalCustomerInquiries'] ?? 0}', _forestDark),
            _kpi('Listing Revenue', _fmtNgn((_analytics['listingRevenue'] as num?) ?? 0), _emerald),
            _kpi('Monthly Revenue', _fmtNgn((_analytics['monthlyRevenue'] as num?) ?? 0), _forestMid),
          ],
        ),
        const SizedBox(height: 18),
        _sectionCard(
          title: 'Most Viewed Properties',
          child: topViewed.isEmpty
              ? const Text('No properties recorded yet.', style: TextStyle(color: _muted))
              : Column(
                  children: topViewed
                      .map(
                        (p) => ListTile(
                          dense: true,
                          title: Text('${p['title']} (${p['propertyCode']})'),
                          subtitle: Text('${p['city']}, ${p['state']} • ${_fmtNgn((p['price'] as num?) ?? 0)}'),
                          trailing: Text(
                            '${p['viewsCount'] ?? 0} views',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      )
                      .toList(),
                ),
        ),
        const SizedBox(height: 14),
        _sectionCard(
          title: 'Most Active Agents',
          child: topAgents.isEmpty
              ? const Text('No agents recorded yet.', style: TextStyle(color: _muted))
              : Column(
                  children: topAgents
                      .map(
                        (a) => ListTile(
                          dense: true,
                          title: Text(a['fullName']?.toString() ?? 'Agent'),
                          subtitle: Text(a['businessName']?.toString() ?? ''),
                          trailing: Text(
                            '${a['listingsCount'] ?? 0} listings • ${a['totalViews'] ?? 0} views',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      )
                      .toList(),
                ),
        ),
      ],
    );
  }

  Widget _buildListingsTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Wrap(
            spacing: 8,
            children: const ['ALL', 'PENDING_APPROVAL', 'AVAILABLE', 'REJECTED', 'RENTED', 'SOLD', 'SUSPENDED']
                .map(
                  (st) => ChoiceChip(
                    label: Text(st),
                    selected: _listingStatusFilter == st,
                    onSelected: (_) {
                      setState(() => _listingStatusFilter = st);
                      _loadAll();
                    },
                  ),
                )
                .toList(),
          ),
        ),
        Expanded(
          child: _listings.isEmpty
              ? const Center(child: Text('No property listings found.', style: TextStyle(color: _muted)))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _listings.length,
                  itemBuilder: (_, int i) {
                    final Map<String, dynamic> p = _listings[i];
                    final String id = p['id'].toString();
                    final List<String> images = _extractImageUrls(p);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: InkWell(
                                    onTap: () => _openPropertyReviewDialog(p),
                                    child: Text(
                                      '${p['title']} (${p['propertyCode']})',
                                      style: const TextStyle(fontWeight: FontWeight.w800, color: _ink, fontSize: 15),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _statusBadge('${p['status']}'),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${_fmtNgn((p['price'] as num?) ?? 0)}${(p['paymentTerms']?.toString().isNotEmpty ?? false) ? ' ${_formatPaymentTerms(p['paymentTerms']?.toString())}' : ''} • ${p['city']}, ${p['state']} • Views: ${p['viewsCount'] ?? 0} • Reports: ${p['reportsCount'] ?? 0}',
                              style: const TextStyle(fontSize: 12.5, color: _muted, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 10),
                            if (images.isNotEmpty)
                              SizedBox(
                                height: 74,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: images.length > 5 ? 5 : images.length,
                                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                                  itemBuilder: (_, int imgIdx) {
                                    final bool isOverflowTile = imgIdx == 4 && images.length > 5;
                                    return GestureDetector(
                                      key: Key('admin_listing_${id}_thumb_$imgIdx'),
                                      onTap: () => _openFullScreenGallery(
                                        images: images,
                                        title: p['title']?.toString() ?? 'Property Photos',
                                        initialIndex: imgIdx,
                                      ),
                                      child: Container(
                                        width: 96,
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: _border),
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            _networkImageBox(
                                              images[imgIdx],
                                              width: 96,
                                              height: 74,
                                              compactError: true,
                                            ),
                                            if (imgIdx == 0)
                                              Positioned(
                                                bottom: 3,
                                                left: 3,
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: _forestDark.withValues(alpha: 0.85),
                                                    borderRadius: BorderRadius.circular(4),
                                                  ),
                                                  child: const Text(
                                                    'Main',
                                                    style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                                                  ),
                                                ),
                                              ),
                                            if (isOverflowTile)
                                              Container(
                                                color: Colors.black54,
                                                alignment: Alignment.center,
                                                child: Text(
                                                  '+${images.length - 4}',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 16,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              )
                            else
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFFBEB),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFFFDE68A)),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.no_photography_outlined, size: 15, color: Color(0xFF92400E)),
                                    SizedBox(width: 6),
                                    Text(
                                      'No photos uploaded',
                                      style: TextStyle(
                                        color: Color(0xFF92400E),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                OutlinedButton.icon(
                                  key: Key('admin_prop_review_$id'),
                                  onPressed: () => _openPropertyReviewDialog(p),
                                  icon: const Icon(Icons.photo_library_outlined, size: 16),
                                  label: Text('Review & Photos (${images.length})'),
                                ),
                                FilledButton(
                                  key: Key('admin_prop_approve_$id'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: _emerald,
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: () async {
                                    await _api.moderateProperty(id, 'APPROVE');
                                    _snack('Property approved.');
                                    _loadAll();
                                  },
                                  child: const Text('Approve'),
                                ),
                                OutlinedButton(
                                  onPressed: () async {
                                    final String? r = await _askReason('Reject Property');
                                    if (r != null && r.isNotEmpty) {
                                      await _api.moderateProperty(id, 'REJECT', reason: r);
                                      _snack('Property rejected.');
                                      _loadAll();
                                    }
                                  },
                                  child: const Text('Reject'),
                                ),
                                OutlinedButton(
                                  onPressed: () async {
                                    await _api.moderateProperty(id, 'MARK_RENTED');
                                    _snack('Marked as Rented.');
                                    _loadAll();
                                  },
                                  child: const Text('Mark Rented'),
                                ),
                                OutlinedButton(
                                  onPressed: () async {
                                    await _api.moderateProperty(id, 'MARK_SOLD');
                                    _snack('Marked as Sold.');
                                    _loadAll();
                                  },
                                  child: const Text('Mark Sold'),
                                ),
                                OutlinedButton(
                                  onPressed: () async {
                                    final String? r = await _askReason('Suspend Property');
                                    if (r != null) {
                                      await _api.moderateProperty(id, 'SUSPEND', reason: r);
                                      _snack('Property suspended.');
                                      _loadAll();
                                    }
                                  },
                                  child: const Text('Suspend'),
                                ),
                                TextButton(
                                  onPressed: () async {
                                    await _api.deleteProperty(id, reason: 'Removed by Head Office');
                                    _snack('Property deleted.');
                                    _loadAll();
                                  },
                                  child: Text('Delete', style: TextStyle(color: Colors.red.shade700)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildAgentsTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Wrap(
            spacing: 8,
            children: const ['ALL', 'PENDING', 'VERIFIED', 'REJECTED']
                .map(
                  (st) => ChoiceChip(
                    label: Text(st),
                    selected: _agentKycFilter == st,
                    onSelected: (_) {
                      setState(() => _agentKycFilter = st);
                      _loadAll();
                    },
                  ),
                )
                .toList(),
          ),
        ),
        Expanded(
          child: _agents.isEmpty
              ? const Center(child: Text('No registered agents yet.', style: TextStyle(color: _muted)))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _agents.length,
                  itemBuilder: (_, int i) {
                    final Map<String, dynamic> a = _agents[i];
                    final String id = a['id'].toString();
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${a['fullName']} (${a['accountType']})${(a['agentCode']?.toString().isNotEmpty ?? false) ? ' • ${a['agentCode']}' : ''}',
                                    style: const TextStyle(fontWeight: FontWeight.w800, color: _ink),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _statusBadge('${a['kycStatus']} • ${a['status']}'),
                              ],
                            ),
                            Text(
                              '${(a['businessName']?.toString().isNotEmpty ?? false) ? '${a['businessName']} • ' : ''}${a['phone'] ?? ''}${(a['email']?.toString().isNotEmpty ?? false) ? ' • ${a['email']}' : ''}',
                              style: const TextStyle(fontSize: 12, color: _muted),
                            ),
                            if ((a['kycIdType']?.toString().isNotEmpty ?? false) ||
                                (a['kycIdNumber']?.toString().isNotEmpty ?? false))
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  'ID: ${a['kycIdType'] ?? ''} ${a['kycIdNumber'] ?? ''} • Listings: ${a['listingsCount'] ?? 0} • Views: ${a['viewsCount'] ?? 0}',
                                  style: const TextStyle(fontSize: 12, color: _muted),
                                ),
                              ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                if ((a['profilePhotoUrl']?.toString().isNotEmpty ?? false) ||
                                    (a['kycDocumentUrl']?.toString().isNotEmpty ?? false))
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.verified_user_outlined, size: 16),
                                    onPressed: () {
                                      showDialog<void>(
                                        context: context,
                                        builder: (BuildContext ctx) => Theme(
                                          data: _adminPropertiesTheme(),
                                          child: AlertDialog(
                                            title: Text('KYC Review — ${a['fullName']}'),
                                            content: SingleChildScrollView(
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text('ID Type: ${a['kycIdType'] ?? '-'}', style: const TextStyle(color: _ink)),
                                                  Text('ID Number: ${a['kycIdNumber'] ?? '-'}', style: const TextStyle(color: _ink)),
                                                  Text('Office: ${a['officeAddress'] ?? '-'}', style: const TextStyle(color: _ink)),
                                                  const SizedBox(height: 10),
                                                  if (a['profilePhotoUrl']?.toString().isNotEmpty ?? false) ...[
                                                    const Text('Profile Photo:', style: TextStyle(fontWeight: FontWeight.w700, color: _ink)),
                                                    const SizedBox(height: 4),
                                                    Image.network(a['profilePhotoUrl'].toString(), height: 140, fit: BoxFit.contain),
                                                    const SizedBox(height: 10),
                                                  ],
                                                  if (a['kycDocumentUrl']?.toString().isNotEmpty ?? false) ...[
                                                    const Text('KYC Document:', style: TextStyle(fontWeight: FontWeight.w700, color: _ink)),
                                                    const SizedBox(height: 4),
                                                    Image.network(a['kycDocumentUrl'].toString(), height: 220, fit: BoxFit.contain),
                                                  ],
                                                ],
                                              ),
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () => Navigator.of(ctx).pop(),
                                                child: const Text('Close'),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                    label: const Text('Review KYC'),
                                  ),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: _emerald,
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: () async {
                                    await _api.moderateAgent(id, 'VERIFY');
                                    _snack('${a['accountType'] == 'OWNER' ? 'Owner' : 'Agent'} approved.');
                                    _loadAll();
                                  },
                                  child: Text(a['accountType'] == 'OWNER' ? 'Approve Owner' : 'Verify Agent'),
                                ),
                                OutlinedButton(
                                  onPressed: () async {
                                    final String? r = await _askReason('Reject Agent Verification');
                                    if (r != null && r.isNotEmpty) {
                                      await _api.moderateAgent(id, 'REJECT', reason: r);
                                      _snack('Agent verification rejected.');
                                      _loadAll();
                                    }
                                  },
                                  child: const Text('Reject'),
                                ),
                                OutlinedButton(
                                  onPressed: () async {
                                    final String? r = await _askReason('Suspend Agent');
                                    if (r != null) {
                                      await _api.moderateAgent(id, 'SUSPEND', reason: r);
                                      _snack('Agent suspended.');
                                      _loadAll();
                                    }
                                  },
                                  child: const Text('Suspend'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _reloadPlansAndPayments() async {
    setState(() => _loadingPlans = true);
    try {
      final Map<String, dynamic> plansData = await _api.getPlansAndPayments(<String, String>{
        if (_paymentTypeFilter != 'ALL') 'paymentType': _paymentTypeFilter,
        if (_subscriptionStatusFilter != 'ALL') 'subscriptionStatus': _subscriptionStatusFilter,
        if (_plansSearchCtrl.text.trim().isNotEmpty) 'search': _plansSearchCtrl.text.trim(),
        if (_startDateCtrl.text.trim().isNotEmpty) 'startDate': _startDateCtrl.text.trim(),
        if (_endDateCtrl.text.trim().isNotEmpty) 'endDate': _endDateCtrl.text.trim(),
      });
      if (!mounted) return;
      setState(() {
        _plansSummary = plansData['summary'] is Map
            ? Map<String, dynamic>.from(plansData['summary'] as Map)
            : <String, dynamic>{};
        _planPayments = _asList(plansData['payments']);
        _subscriptions = _asList(plansData['subscriptions']);
        _pricingAuditLogs = _asList(plansData['pricingAuditLogs']);
        _loadingPlans = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingPlans = false);
      _snack(e.toString(), error: true);
    }
  }

  String _fmtIsoDate(dynamic raw) {
    final String s = raw?.toString() ?? '';
    if (s.length >= 10) return s.substring(0, 10);
    return s.isEmpty ? '—' : s;
  }

  Widget _buildPricingTab() {
    final num totalRev = (_plansSummary['totalRevenue'] as num?) ?? (_analytics['listingRevenue'] as num?) ?? 0;
    final num basicRev = (_plansSummary['basicListingRevenue'] as num?) ?? 0;
    final num featRev = (_plansSummary['featuredListingRevenue'] as num?) ?? 0;
    final num premRev = (_plansSummary['premiumSubscriptionRevenue'] as num?) ?? 0;
    final int activeSubs = (_plansSummary['activeSubscriptionsCount'] as num?)?.toInt() ?? 0;
    final int soonSubs = (_plansSummary['expiringSoonSubscriptionsCount'] as num?)?.toInt() ?? 0;
    final int expiredSubs = (_plansSummary['expiredSubscriptionsCount'] as num?)?.toInt() ?? 0;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _kpi('Total Marketplace Revenue', _fmtNgn(totalRev), _forestMid),
              _kpi('Basic Listings (₦500)', '${_fmtNgn(basicRev)} (${_plansSummary['basicListingCount'] ?? 0})', const Color(0xFF0F766E)),
              _kpi('Featured (₦1,000 / 14d)', '${_fmtNgn(featRev)} (${_plansSummary['featuredListingCount'] ?? 0})', const Color(0xFFB45309)),
              _kpi('Premium Agents (₦5,000 / 30d)', '${_fmtNgn(premRev)} (${_plansSummary['premiumSubscriptionCount'] ?? 0})', const Color(0xFF1D4ED8)),
              _kpi('Active Subs', '$activeSubs', _emerald),
              _kpi('Expiring Soon', '$soonSubs', const Color(0xFFB45309)),
              _kpi('Expired Subs', '$expiredSubs', _danger),
            ],
          ),
          const SizedBox(height: 16),
          _sectionCard(
            title: 'Search & Filter Plans & Payments',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    SizedBox(
                      width: 240,
                      child: TextField(
                        controller: _plansSearchCtrl,
                        style: const TextStyle(color: _ink),
                        decoration: const InputDecoration(
                          labelText: 'Search agent, property, or reference',
                          prefixIcon: Icon(Icons.search_rounded),
                        ),
                        onSubmitted: (_) => _reloadPlansAndPayments(),
                      ),
                    ),
                    SizedBox(
                      width: 150,
                      child: TextField(
                        controller: _startDateCtrl,
                        style: const TextStyle(color: _ink),
                        decoration: const InputDecoration(
                          labelText: 'Start Date',
                          hintText: 'YYYY-MM-DD',
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 150,
                      child: TextField(
                        controller: _endDateCtrl,
                        style: const TextStyle(color: _ink),
                        decoration: const InputDecoration(
                          labelText: 'End Date',
                          hintText: 'YYYY-MM-DD',
                        ),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: _loadingPlans ? null : _reloadPlansAndPayments,
                      icon: const Icon(Icons.filter_alt_rounded, size: 18),
                      label: Text(_loadingPlans ? 'Loading...' : 'Apply Filters'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final String pt in const ['ALL', 'BASIC_LISTING', 'FEATURED_LISTING', 'AGENT_SUBSCRIPTION'])
                      ChoiceChip(
                        label: Text(pt == 'ALL' ? 'All Payments' : pt.replaceAll('_', ' ')),
                        selected: _paymentTypeFilter == pt,
                        onSelected: (_) {
                          setState(() => _paymentTypeFilter = pt);
                          _reloadPlansAndPayments();
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final String st in const ['ALL', 'ACTIVE', 'EXPIRING_SOON', 'EXPIRED', 'CANCELLED'])
                      ChoiceChip(
                        label: Text(st == 'ALL' ? 'All Subscriptions' : st.replaceAll('_', ' ')),
                        selected: _subscriptionStatusFilter == st,
                        onSelected: (_) {
                          setState(() => _subscriptionStatusFilter = st);
                          _reloadPlansAndPayments();
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _sectionCard(
            title: 'Premium Agent Subscriptions (${_subscriptions.length})',
            child: _subscriptions.isEmpty
                ? const Text('No matching agent subscriptions.', style: TextStyle(color: _muted))
                : Column(
                    children: _subscriptions.map((s) {
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${s['fullName'] ?? 'Agent'} (${s['agentCode'] ?? s['accountType'] ?? 'AGENT'})',
                          style: const TextStyle(fontWeight: FontWeight.w700, color: _ink),
                        ),
                        subtitle: Text(
                          'Start: ${_fmtIsoDate(s['startedAt'])} • Expiry: ${_fmtIsoDate(s['expiresAt'])} • Remaining: ${s['remainingDays'] ?? 0}d',
                          style: const TextStyle(color: _muted, fontSize: 12.5),
                        ),
                        trailing: _statusBadge(s['status']?.toString() ?? 'NONE'),
                      );
                    }).toList(),
                  ),
          ),
          const SizedBox(height: 14),
          _sectionCard(
            title: 'Agent & Owner Payment History (${_planPayments.length})',
            child: _planPayments.isEmpty
                ? const Text('No matching property payments yet.', style: TextStyle(color: _muted))
                : Column(
                    children: _planPayments.map((pay) {
                      final Map<String, dynamic>? ag = pay['agent'] is Map
                          ? Map<String, dynamic>.from(pay['agent'] as Map)
                          : null;
                      final Map<String, dynamic>? pr = pay['property'] is Map
                          ? Map<String, dynamic>.from(pay['property'] as Map)
                          : null;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${(pay['paymentType']?.toString() ?? '').replaceAll('_', ' ')} • ${_fmtNgn((pay['amount'] as num?) ?? 0)}',
                          style: const TextStyle(fontWeight: FontWeight.w800, color: _ink),
                        ),
                        subtitle: Text(
                          '${ag?['fullName'] ?? 'User'} (${pay['accountType'] ?? 'AGENT'})'
                          '${pr != null ? ' • ${pr['title']}' : ''}\n'
                          'Ref: ${pay['reference'] ?? ''} • ${_fmtIsoDate(pay['createdAt'])}'
                          '${pay['expiresAt'] != null ? ' • Exp: ${_fmtIsoDate(pay['expiresAt'])}' : ''}',
                          style: const TextStyle(color: _muted, fontSize: 12.5),
                        ),
                        isThreeLine: true,
                        trailing: _statusBadge(pay['status']?.toString() ?? 'SUCCESSFUL'),
                      );
                    }).toList(),
                  ),
          ),
          const SizedBox(height: 14),
          _sectionCard(
            title: 'Head Office Pricing Configuration',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Enable Paid Listings & Boosts'),
                  subtitle: const Text(
                    'Official defaults: Basic ₦500, Featured ₦1,000 (14 days), Premium Agent ₦5,000 (30 days). All price changes are audit-logged.',
                  ),
                  value: _paidEnabled,
                  onChanged: (v) => setState(() => _paidEnabled = v),
                ),
                const SizedBox(height: 10),
                _feeRow('Basic Listing Fee (₦)', _basicFeeCtrl, 'Duration (days)', _basicDaysCtrl),
                const SizedBox(height: 10),
                _feeRow('Featured Listing Fee (₦)', _featuredFeeCtrl, 'Duration (days)', _featuredDaysCtrl),
                const SizedBox(height: 10),
                _feeRow('Premium Agent Subscription (₦)', _subFeeCtrl, 'Duration (days)', _subDaysCtrl),
                const SizedBox(height: 10),
                _feeRow('Promotional Listing Fee (₦)', _promoFeeCtrl, 'Duration (days)', _promoDaysCtrl),
                const SizedBox(height: 16),
                FilledButton(
                  key: const Key('admin_prop_save_pricing_btn'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _forestMid,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: _savingPricing ? null : _savePricing,
                  child: Text(_savingPricing ? 'Saving...' : 'Save Pricing Configuration'),
                ),
                if (_pricingAuditLogs.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Text(
                    'Recent Pricing Audit Log',
                    style: TextStyle(fontWeight: FontWeight.w800, color: _ink, fontSize: 13.5),
                  ),
                  const SizedBox(height: 6),
                  ..._pricingAuditLogs.take(5).map(
                    (log) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '${_fmtIsoDate(log['createdAt'])} • ${log['adminEmail'] ?? 'HEAD_OFFICE'}: ${log['summary'] ?? ''}',
                        style: const TextStyle(color: _muted, fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReportsTab() {
    if (_reports.isEmpty) {
      return const Center(
        child: Text('No reported property listings.', style: TextStyle(color: _muted)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _reports.length,
      itemBuilder: (_, int i) {
        final Map<String, dynamic> r = _reports[i];
        final Map<String, dynamic>? prop =
            r['property'] is Map ? Map<String, dynamic>.from(r['property'] as Map) : null;
        final String id = r['_id'].toString();
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${r['reason']} • ${prop?['title'] ?? 'Property'}',
                        style: const TextStyle(fontWeight: FontWeight.w800, color: _ink),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _statusBadge('${r['status']}'),
                  ],
                ),
                if ((r['details']?.toString() ?? '').isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(r['details'].toString(), style: const TextStyle(color: _ink)),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: _danger,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () async {
                        await _api.reviewReport(
                          id,
                          status: 'RESOLVED',
                          adminNotes: 'Listing suspended after fraud review',
                          suspendListing: true,
                        );
                        _snack('Report resolved and listing suspended.');
                        _loadAll();
                      },
                      child: const Text('Suspend Listing & Resolve'),
                    ),
                    OutlinedButton(
                      onPressed: () async {
                        await _api.reviewReport(
                          id,
                          status: 'DISMISSED',
                          adminNotes: 'Reviewed and dismissed',
                        );
                        _snack('Report dismissed.');
                        _loadAll();
                      },
                      child: const Text('Dismiss'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _feeRow(
    String labelA,
    TextEditingController ctrlA,
    String labelB,
    TextEditingController ctrlB,
  ) =>
      Row(
        children: [
          Expanded(
            flex: 2,
            child: TextField(
              controller: ctrlA,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: labelA,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: ctrlB,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: labelB,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
        ],
      );

  Widget _kpi(String label, String val, Color color) => Container(
        width: 180,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 12, color: _muted)),
            const SizedBox(height: 6),
            Text(
              val,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: color),
            ),
          ],
        ),
      );

  Widget _sectionCard({required String title, required Widget child}) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _ink)),
              const SizedBox(height: 10),
              child,
            ],
          ),
        ),
      );
}
