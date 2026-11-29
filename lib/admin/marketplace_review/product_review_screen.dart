import 'package:flutter/material.dart';

import 'product_image_gallery.dart';
import 'product_review_api.dart';

const _ink = Color(0xFF12372A);
const _muted = Color(0xFF667085);
const _brand = Color(0xFF08783E);
const _line = Color(0xFFE4E9E6);
const _canvas = Color(0xFFF7F9F8);

/// Product inspection screen. Always loads the product from
/// GET /admin/marketplace/products/:id before any decision is allowed.
class AdminProductReviewScreen extends StatefulWidget {
  const AdminProductReviewScreen({
    super.key,
    required this.productId,
    this.requireReason = false,
    this.api,
  });

  final String productId;

  /// When true (Operations context) every action needs a 10+ char reason.
  final bool requireReason;
  final ProductReviewApi? api;

  @override
  State<AdminProductReviewScreen> createState() =>
      _AdminProductReviewScreenState();
}

class _AdminProductReviewScreenState extends State<AdminProductReviewScreen> {
  late final ProductReviewApi _api = widget.api ?? ProductReviewApi();

  ReviewProduct? _product;
  String? _loadError;
  bool _loading = true;
  bool _submitting = false;
  bool _changed = false;

  /// Set after a 409: decisions stay locked until the reviewer confirms they
  /// looked at the reloaded product again.
  bool _needsReinspection = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final product = await _api.fetchProduct(widget.productId);
      if (!mounted) return;
      setState(() => _product = product);
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadError = error is ReviewApiException
          ? error.message
          : 'Unable to load this Marketplace product.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _decide(ProductReviewDecision decision) async {
    final product = _product;
    if (product == null || _submitting || _needsReinspection) return;
    final reasonRequired =
        widget.requireReason || decision.alwaysRequiresReason;
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => ReviewDecisionDialog(
        decision: decision,
        productTitle: product.title,
        reasonRequired: reasonRequired,
      ),
    );
    if (reason == null || !mounted) return;

    setState(() => _submitting = true);
    try {
      final message = await _api.submitDecision(
        product: product,
        decision: decision,
        reason: reason,
      );
      _changed = true;
      _toast(message);
      await _load();
    } on ReviewApiException catch (error) {
      if (error.isConflict) {
        setState(() => _needsReinspection = true);
        _toast('This product changed since you opened it. '
            'Your decision was not saved. Inspect the latest version.');
        await _load();
      } else {
        _toast(error.message);
      }
    } catch (_) {
      _toast('Unable to complete Marketplace action.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: _canvas,
        appBar: AppBar(
          title: const Text('Inspect product',
              style: TextStyle(fontWeight: FontWeight.w700)),
          actions: [
            IconButton(
              tooltip: 'Reload product',
              onPressed: _loading || _submitting ? null : _load,
              icon: const Icon(Icons.refresh_rounded),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: _body(),
      ),
    );
  }

  Widget _body() {
    final product = _product;
    if (_loading && product == null) return const _DetailSkeleton();
    if (product == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded,
                  size: 48, color: Color(0xFFB42318)),
              const SizedBox(height: 12),
              Text(_loadError ?? 'Unable to load this Marketplace product.',
                  textAlign: TextAlign.center),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= 900;
      final gallery = _Section(
        title: 'Photos',
        child: ProductImageGallery(images: product.images),
      );
      final details = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ProductFacts(product: product),
          const SizedBox(height: 14),
          _BusinessFacts(business: product.business),
          const SizedBox(height: 14),
          _ReviewHistory(product: product),
        ],
      );
      return Column(
        children: [
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                  wide ? 28 : 14, 14, wide ? 28 : 14, 24),
              children: [
                if (_needsReinspection) ...[
                  _conflictBanner(),
                  const SizedBox(height: 14),
                ],
                _summary(product),
                const SizedBox(height: 14),
                const _ManualNotice(),
                const SizedBox(height: 14),
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: gallery),
                      const SizedBox(width: 20),
                      Expanded(flex: 2, child: details),
                    ],
                  )
                else ...[
                  gallery,
                  const SizedBox(height: 14),
                  details,
                ],
              ],
            ),
          ),
          _actionBar(product, wide),
        ],
      );
    });
  }

  Widget _summary(ReviewProduct product) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            StatusPill(status: product.status),
            Text('Revision ${product.reviewRevision}',
                key: const Key('review-revision'),
                style: const TextStyle(color: _muted, fontSize: 12.5)),
          ],
        ),
        const SizedBox(height: 8),
        Text(product.title,
            style: const TextStyle(
                fontSize: 22, fontWeight: FontWeight.w800, color: _ink)),
        if (product.merchantName != null) ...[
          const SizedBox(height: 4),
          Text(product.merchantName!, style: const TextStyle(color: _muted)),
        ],
      ],
    );
  }

  Widget _conflictBanner() {
    return Container(
      key: const Key('review-conflict-banner'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF5B85B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Product changed during your review',
              style: TextStyle(fontWeight: FontWeight.w800, color: _ink)),
          const SizedBox(height: 4),
          const Text(
            'Your decision was not saved. The latest version has been loaded. '
            'Inspect every photo and detail again before deciding.',
            style: TextStyle(color: Color(0xFF7A4B00)),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            key: const Key('review-reinspected'),
            onPressed: _loading
                ? null
                : () => setState(() => _needsReinspection = false),
            child: const Text('I have re-inspected this version'),
          ),
        ],
      ),
    );
  }

  Widget _actionBar(ReviewProduct product, bool wide) {
    final locked = _submitting || _loading || _needsReinspection;
    VoidCallback? on(ProductReviewDecision d) =>
        locked ? null : () => _decide(d);
    final status = product.status;
    final buttons = <Widget>[
      FilledButton.icon(
        key: const Key('review-approve'),
        onPressed: status == 'ACTIVE' ? null : on(ProductReviewDecision.approve),
        icon: const Icon(Icons.check_circle_outline),
        label: const Text('APPROVE PRODUCT'),
      ),
      OutlinedButton.icon(
        key: const Key('review-request-image'),
        onPressed: on(ProductReviewDecision.requestBetterImage),
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('REQUEST BETTER IMAGE'),
      ),
      OutlinedButton.icon(
        key: const Key('review-request-info'),
        onPressed: on(ProductReviewDecision.requestProductInformation),
        icon: const Icon(Icons.edit_note_rounded),
        label: const Text('REQUEST PRODUCT INFORMATION'),
      ),
      OutlinedButton.icon(
        key: const Key('review-reject'),
        style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFB42318)),
        onPressed:
            status == 'REJECTED' ? null : on(ProductReviewDecision.reject),
        icon: const Icon(Icons.cancel_outlined),
        label: const Text('REJECT PRODUCT'),
      ),
      TextButton.icon(
        key: const Key('review-suspend'),
        style: TextButton.styleFrom(foregroundColor: const Color(0xFFB54708)),
        onPressed:
            status == 'SUSPENDED' ? null : on(ProductReviewDecision.suspend),
        icon: const Icon(Icons.pause_circle_outline),
        label: const Text('Suspend'),
      ),
    ];
    return Material(
      color: Colors.white,
      elevation: 8,
      shadowColor: const Color(0x2212372A),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_submitting)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text('Submitting decision...',
                      style: TextStyle(color: _muted)),
                ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: wide ? WrapAlignment.end : WrapAlignment.start,
                children: buttons,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ReviewDecisionDialog extends StatefulWidget {
  const ReviewDecisionDialog({
    super.key,
    required this.decision,
    required this.productTitle,
    required this.reasonRequired,
  });

  final ProductReviewDecision decision;
  final String productTitle;
  final bool reasonRequired;

  @override
  State<ReviewDecisionDialog> createState() => _ReviewDecisionDialogState();
}

class _ReviewDecisionDialogState extends State<ReviewDecisionDialog> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _consequence => switch (widget.decision) {
        ProductReviewDecision.approve =>
          'The product becomes ACTIVE and visible to customers.',
        ProductReviewDecision.reject =>
          'The product becomes REJECTED. The merchant sees your reason.',
        ProductReviewDecision.requestBetterImage =>
          'The product stays PENDING. The merchant is asked for clearer photos.',
        ProductReviewDecision.requestProductInformation =>
          'The product stays PENDING. The merchant is asked to correct details.',
        ProductReviewDecision.suspend =>
          'The product becomes SUSPENDED and is removed from browsing.',
      };

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.decision.label),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('"${widget.productTitle}"',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(_consequence, style: const TextStyle(color: _muted)),
              const SizedBox(height: 14),
              TextFormField(
                key: const Key('review-reason'),
                controller: _controller,
                minLines: 3,
                maxLines: 5,
                maxLength: 500,
                decoration: InputDecoration(
                  labelText: widget.reasonRequired
                      ? 'Reason for merchant (required, 10-500 characters)'
                      : 'Reason (optional)',
                  border: const OutlineInputBorder(),
                ),
                validator: (v) =>
                    validateReviewReason(v, required: widget.reasonRequired),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('review-confirm'),
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              Navigator.pop(context, _controller.text.trim());
            }
          },
          child: const Text('Confirm'),
        ),
      ],
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'ACTIVE' => const Color(0xFF067647),
      'REJECTED' => const Color(0xFFB42318),
      'SUSPENDED' => const Color(0xFFB54708),
      _ => const Color(0xFF8A5A00),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(status,
          style: TextStyle(
              color: color, fontWeight: FontWeight.w800, fontSize: 12)),
    );
  }
}

class _ManualNotice extends StatelessWidget {
  const _ManualNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('review-manual-notice'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF2FB),
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.visibility_outlined, color: Color(0xFF1D4F91)),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Manual inspection. ServicePay does not automatically check '
              'photos for blur, relevance or prohibited content. Open each '
              'photo at full size and compare it with the product details '
              'before deciding.',
              style: TextStyle(color: Color(0xFF1D3B63), height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title.toUpperCase(),
              style: const TextStyle(
                  fontSize: 11.5,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w800,
                  color: _brand)),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);
  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final missing = value == null || value!.trim().isEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: _muted, fontSize: 12)),
          const SizedBox(height: 2),
          Text(
            missing ? 'Not provided' : value!.trim(),
            style: TextStyle(
              color: missing ? const Color(0xFF98A2B3) : _ink,
              fontStyle: missing ? FontStyle.italic : FontStyle.normal,
              fontWeight: missing ? FontWeight.w400 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductFacts extends StatelessWidget {
  const _ProductFacts({required this.product});
  final ReviewProduct product;

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: 'Product details',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Fact('Description', product.description),
          _Fact('Category', product.category),
          _Fact(
              'Price',
              product.price == null
                  ? null
                  : '\u20A6${product.price!.toStringAsFixed(2)}'),
          _Fact('Stock', product.stock),
          _Fact('Product ID', product.id),
          _Fact('Submitted', _date(product.createdAt)),
          _Fact('Last updated', _date(product.updatedAt)),
        ],
      ),
    );
  }
}

class _BusinessFacts extends StatelessWidget {
  const _BusinessFacts({required this.business});
  final Map<String, dynamic>? business;

  @override
  Widget build(BuildContext context) {
    final b = business;
    if (b == null) {
      return const _Section(
        title: 'Business',
        child: Text(
          'No business profile was returned for this merchant.',
          key: Key('review-business-missing'),
          style: TextStyle(color: _muted, fontStyle: FontStyle.italic),
        ),
      );
    }
    String? s(String k) => b[k]?.toString();
    return _Section(
      title: 'Business',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Fact('Store name', s('storeName')),
          _Fact('Business name', s('businessName')),
          _Fact('Profile status', s('status')),
          _Fact('Description', s('description')),
          _Fact('Phone', s('phone')),
          _Fact('Email', s('email')),
          _Fact('Address', s('address')),
          _Fact('State', s('state')),
          _Fact('LGA', s('lga')),
        ],
      ),
    );
  }
}

class _ReviewHistory extends StatelessWidget {
  const _ReviewHistory({required this.product});
  final ReviewProduct product;

  @override
  Widget build(BuildContext context) {
    final review = product.review;
    if (review == null) {
      return const _Section(
        title: 'Last review',
        child: Text('No review decision recorded yet.',
            style: TextStyle(color: _muted)),
      );
    }
    final stale = review.reviewedRevision != null &&
        review.reviewedRevision! < product.reviewRevision;
    return _Section(
      title: 'Last review',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (stale)
            Container(
              key: const Key('review-resubmitted'),
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF4E5),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Merchant resubmitted after this decision '
                '(reviewed revision ${review.reviewedRevision}, '
                'current ${product.reviewRevision}).',
                style: const TextStyle(color: Color(0xFF7A4B00)),
              ),
            ),
          _Fact('Decision',
              ProductReviewDecision.fromWire(review.decision)?.label ??
                  review.decision),
          _Fact('Reason', review.reason),
          _Fact('Reviewed', _date(review.reviewedAt)),
          _Fact('Reviewer', review.reviewerId),
        ],
      ),
    );
  }
}

String? _date(DateTime? d) {
  if (d == null) return null;
  final l = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget bar(double h, [double? w]) => Container(
          height: h,
          width: w,
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFE6ECE8),
            borderRadius: BorderRadius.circular(12),
          ),
        );
    return ListView(
      key: const Key('review-skeleton'),
      padding: const EdgeInsets.all(14),
      children: [bar(64), bar(260), bar(18, 200), bar(120), bar(120)],
    );
  }
}
