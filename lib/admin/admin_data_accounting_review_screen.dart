import 'dart:convert';

import 'package:flutter/material.dart';

import 'admin_data_accounting_review_api.dart';

const Color _navy = Color(0xFF102D3A);
const Color _teal = Color(0xFF007C78);
const Color _canvas = Color(0xFFF3F7F6);
const Color _amber = Color(0xFFFFEBC9);
const Color _mint = Color(0xFFDDF2E9);
const Color _rose = Color(0xFFF9DCD8);

const String kNoExecutionNotice =
    'Recording or approving a review does NOT execute corrections, release holds, '
    'or mark jobs paid or reconciled. It only writes an audit record.';

const Map<String, String> kDecisionLabels = <String, String>{
  'HOLD_SUPPLIER_EVIDENCE': 'Hold: supplier evidence',
  'FLAG_AMOUNT_MISMATCH': 'Flag amount mismatch',
  'FLAG_DUPLICATE_CONFLICT': 'Flag duplicate / conflict',
  'ESCALATE_FINANCE': 'Escalate to Finance',
  'APPROVE_VERIFIED_CORRECTION': 'Approve verified correction',
};

String accountingMoney(num? value) =>
    value == null ? 'Unverified' : '\u20A6${value.toStringAsFixed(2)}';

String _koboMoney(dynamic kobo) {
  final num? v = accountingAmount(kobo);
  return v == null ? 'Unverified' : '\u20A6${(v / 100).toStringAsFixed(2)}';
}

String _label(String v) => v.replaceAll('_', ' ');

Color _classColor(String c) => c == 'FULLY_VERIFIED_RECONCILED'
    ? _mint
    : c == 'AMOUNT_MISMATCH' || c == 'DUPLICATE_OR_CONFLICTING'
        ? _rose
        : _amber;

Widget _tag(String text, {Color? color}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(color: color ?? _amber, borderRadius: BorderRadius.circular(5)),
      child: Text(_label(text), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: _navy)),
    );

Widget _notice(String text, {IconData icon = Icons.info_outline, Color color = _amber}) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Icon(icon, size: 18, color: _navy),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 12, color: _navy, fontWeight: FontWeight.w600))),
      ]),
    );

class AdminDataAccountingReviewScreen extends StatefulWidget {
  const AdminDataAccountingReviewScreen({super.key, this.api});
  final AdminDataAccountingReviewApi? api;
  @override
  State<AdminDataAccountingReviewScreen> createState() => _SummaryState();
}

class _SummaryState extends State<AdminDataAccountingReviewScreen> {
  late final AdminDataAccountingReviewApi _api = widget.api ?? AdminDataAccountingReviewApi();
  AccountingSummary? _summary;
  AccountingReviewException? _error;
  bool _loading = true;
  String _filter = 'ALL';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final AccountingSummary s = await _api.summary();
      if (mounted) setState(() => _summary = s);
    } on AccountingReviewException catch (e) {
      if (mounted) setState(() => _error = e);
    } catch (e) {
      if (mounted) setState(() => _error = AccountingReviewException('$e'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(AccountingJob job) async {
    final bool? decided = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
      builder: (_) => AccountingJobDetailScreen(api: _api, jobId: job.jobId),
    ));
    if (decided == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final AccountingSummary? s = _summary;
    return Scaffold(
      backgroundColor: _canvas,
      appBar: AppBar(
        backgroundColor: _navy,
        foregroundColor: Colors.white,
        title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Text('Data Accounting Review', style: TextStyle(fontWeight: FontWeight.w800)),
          Text('EVIDENCE ONLY \u00B7 NO FINANCIAL EXECUTION', style: TextStyle(fontSize: 10, letterSpacing: 1.1)),
        ]),
        actions: <Widget>[
          IconButton(tooltip: 'Refresh review', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: _error != null && s == null
          ? _ErrorView(error: _error!, onRetry: _load)
          : s == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 36),
                    children: <Widget>[
                      if (_loading) const LinearProgressIndicator(),
                      if (_error != null) _notice(_error!.message, icon: Icons.error_outline, color: _rose),
                      const Text('UNRESOLVED UNTIL PROVEN',
                          style: TextStyle(color: _teal, fontWeight: FontWeight.w800, fontSize: 11, letterSpacing: 1.1)),
                      const SizedBox(height: 4),
                      Text('${s.jobs.length} of ${s.cohortSize ?? '?'} jobs inspectable \u00B7 as of ${s.asOf}',
                          style: const TextStyle(color: _navy, fontSize: 17, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 12),
                      _notice(kNoExecutionNotice),
                      if (!s.financialExecutionEnabled)
                        _notice('Financial execution is disabled on the server.', icon: Icons.lock_outline, color: _mint),
                      if (!s.canReview)
                        _notice('Read-only: your role can inspect evidence but cannot record decisions.',
                            icon: Icons.visibility_outlined),
                      _totals(s),
                      const SizedBox(height: 14),
                      _filters(s),
                      const SizedBox(height: 10),
                      ..._visible(s).map(_jobCard),
                      if (_visible(s).isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: Text('No jobs in this classification.')),
                        ),
                    ],
                  ),
                ),
    );
  }

  List<AccountingJob> _visible(AccountingSummary s) =>
      _filter == 'ALL' ? s.jobs : s.jobs.where((j) => j.classification == _filter).toList();

  Widget _totals(AccountingSummary s) {
    final Map<String, dynamic> t = s.totals;
    final List<List<String>> items = <List<String>>[
      <String>['JOBS', '${t['jobs'] ?? '-'}'],
      <String>['FULLY RECONCILED', '${t['fullyReconciled'] ?? '-'}'],
      <String>['SUPPLIER EVIDENCE MISSING', '${t['supplierEvidenceMissing'] ?? '-'}'],
      <String>['AMOUNT MISMATCH', '${t['amountMismatch'] ?? '-'}'],
      <String>['DUPLICATE / CONFLICTING', '${t['duplicateOrConflicting'] ?? '-'}'],
      <String>['MANUAL APPROVAL', '${t['requiresManualApproval'] ?? '-'}'],
      <String>['CUSTOMER CHARGED', accountingMoney(accountingAmount(t['customerCharged']))],
      <String>['RECORDED SUPPLIER COSTS', accountingMoney(accountingAmount(t['recordedSupplierCosts']))],
      <String>['VERIFIED SUPPLIER COSTS', accountingMoney(accountingAmount(t['verifiedSupplierCosts']))],
      <String>['COMMISSIONS CREDITED', accountingMoney(accountingAmount(t['commissionsCredited']))],
    ];
    return LayoutBuilder(builder: (_, BoxConstraints c) {
      final int cols = c.maxWidth > 900 ? 5 : c.maxWidth > 520 ? 3 : 2;
      final double w = (c.maxWidth - 8 * (cols - 1)) / cols;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: items
            .map((i) => Container(
                  width: w,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: _navy, borderRadius: BorderRadius.circular(14)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                    Text(i[0], style: const TextStyle(color: Color(0xFFAFC7C3), fontSize: 9, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(i[1],
                          style: TextStyle(
                              color: i[1] == 'Unverified' ? const Color(0xFFFFC66B) : Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w800)),
                    ),
                  ]),
                ))
            .toList(),
      );
    });
  }

  Widget _filters(AccountingSummary s) {
    final List<String> keys = <String>[
      'ALL',
      'FULLY_VERIFIED_RECONCILED',
      'SUPPLIER_EVIDENCE_MISSING',
      'AMOUNT_MISMATCH',
      'DUPLICATE_OR_CONFLICTING',
      'REQUIRES_MANUAL_FINANCIAL_APPROVAL',
    ];
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: keys
          .map((k) => ChoiceChip(
                label: Text(_label(k), style: const TextStyle(fontSize: 11)),
                selected: _filter == k,
                onSelected: (_) => setState(() => _filter = k),
              ))
          .toList(),
    );
  }

  Widget _jobCard(AccountingJob job) => Card(
        key: ValueKey<String>('job-${job.jobId}'),
        margin: const EdgeInsets.only(bottom: 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _open(job),
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Row(children: <Widget>[
                Expanded(
                  child: Text(job.jobId,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                const Icon(Icons.chevron_right, color: _teal),
              ]),
              const SizedBox(height: 5),
              Wrap(spacing: 5, runSpacing: 4, children: <Widget>[
                _tag(job.classification, color: _classColor(job.classification)),
                ...job.flags.map((f) => _tag(f)),
              ]),
              const SizedBox(height: 6),
              Text(
                'Charged ${accountingMoney(job.amountCharged)} \u00B7 Recorded cost ${accountingMoney(job.recordedSupplierCost)} \u00B7 Verified cost ${accountingMoney(job.verifiedSupplierCost)}',
                style: const TextStyle(fontSize: 12),
              ),
              if (job.missingEvidence.isNotEmpty)
                Text('Missing: ${job.missingEvidence.map(_label).join(', ')}',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF9A4A10))),
            ]),
          ),
        ),
      );
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.error, required this.onRetry});
  final AccountingReviewException error;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(26),
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            Icon(error.forbidden ? Icons.lock_outline : Icons.manage_search_outlined, color: _teal, size: 34),
            const SizedBox(height: 8),
            Text(error.forbidden ? 'Access restricted' : 'Accounting review unavailable',
                style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(error.message, textAlign: TextAlign.center),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ]),
        ),
      );
}

class AccountingJobDetailScreen extends StatefulWidget {
  const AccountingJobDetailScreen({super.key, required this.api, required this.jobId});
  final AdminDataAccountingReviewApi api;
  final String jobId;
  @override
  State<AccountingJobDetailScreen> createState() => _DetailState();
}

class _DetailState extends State<AccountingJobDetailScreen> {
  AccountingDetail? _detail;
  List<AccountingReview> _reviews = <AccountingReview>[];
  String? _cursor;
  AccountingReviewException? _error;
  bool _loading = true;
  bool _loadingHistory = false;
  bool _submitting = false;
  bool _stale = false;
  bool _decided = false;
  String? _decision;
  String? _pendingKey;
  String? _submitError;
  AccountingReview? _saved;
  final TextEditingController _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final AccountingDetail d = await widget.api.detail(widget.jobId);
      if (!mounted) return;
      setState(() {
        _detail = d;
        _reviews = d.reviews;
        _cursor = d.nextReviewCursor;
        _stale = false;
        _pendingKey = null;
        _submitError = null;
        if (_decision == 'APPROVE_VERIFIED_CORRECTION' && !(d.job.approvalEligible && d.canReview)) {
          _decision = null;
        }
      });
    } on AccountingReviewException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _more() async {
    final String? c = _cursor;
    if (c == null || _loadingHistory) return;
    setState(() => _loadingHistory = true);
    try {
      final AccountingHistoryPage p = await widget.api.history(widget.jobId, c);
      if (mounted) {
        setState(() {
          _reviews = <AccountingReview>[..._reviews, ...p.reviews];
          _cursor = p.nextReviewCursor;
        });
      }
    } on AccountingReviewException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  Future<void> _submit() async {
    final AccountingDetail? d = _detail;
    if (_submitting || d == null || _decision == null || _stale) return;
    final String note = _note.text.trim();
    if (note.isEmpty) {
      setState(() => _submitError = 'A note is required for the audit record.');
      return;
    }
    _pendingKey ??= AdminDataAccountingReviewApi.newIdempotencyKey();
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    try {
      final AccountingDecisionResult r = await widget.api.decide(
        jobId: d.job.jobId,
        decision: _decision!,
        note: note,
        evidenceDigest: d.job.evidenceDigest,
        idempotencyKey: _pendingKey!,
      );
      if (!mounted) return;
      setState(() {
        _saved = r.review;
        _reviews = <AccountingReview>[r.review, ..._reviews.where((x) => x.id != r.review.id)];
        _pendingKey = null;
        _decision = null;
        _decided = true;
        _note.clear();
      });
    } on AccountingReviewException catch (e) {
      if (!mounted) return;
      setState(() {
        if (e.staleEvidence) {
          _stale = true;
          _pendingKey = null;
          _submitError = 'Evidence changed since you opened this job. Reload before recording another decision.';
        } else if (e.uncertain) {
          _submitError = '${e.message} Retry will reuse the same idempotency key so it cannot be recorded twice.';
        } else {
          _pendingKey = null;
          _submitError = e.message;
        }
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AccountingDetail? d = _detail;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop) Navigator.of(context).pop(_decided);
      },
      child: Scaffold(
        backgroundColor: _canvas,
        appBar: AppBar(
          backgroundColor: _navy,
          foregroundColor: Colors.white,
          title: Text(widget.jobId, overflow: TextOverflow.ellipsis),
          actions: <Widget>[
            IconButton(tooltip: 'Reload evidence', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh)),
          ],
        ),
        body: _error != null && d == null
            ? _ErrorView(error: _error!, onRetry: _load)
            : d == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                    children: <Widget>[
                      if (_loading) const LinearProgressIndicator(),
                      if (_error != null) _notice(_error!.message, icon: Icons.error_outline, color: _rose),
                      ..._evidence(d.job),
                      _decisionPanel(d),
                      _history(),
                    ],
                  ),
      ),
    );
  }

  Widget _card(String title, List<Widget> children) => Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _navy)),
            const SizedBox(height: 8),
            ...children,
          ]),
        ),
      );

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Wrap(spacing: 8, children: <Widget>[
          Text(k.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: _teal)),
          SelectableText(v,
              style: TextStyle(
                  fontWeight: FontWeight.w600, color: v == 'Unverified' ? const Color(0xFF9A4A10) : _navy)),
        ]),
      );

  String _b(dynamic v) => v == true ? 'Yes' : v == false ? 'No' : 'Unknown';

  List<Widget> _evidence(AccountingJob j) {
    final Map<String, dynamic> p = j.provider;
    final Map<String, dynamic>? cp = j.correctionProposal;
    return <Widget>[
      Wrap(spacing: 5, runSpacing: 4, children: <Widget>[
        _tag(j.classification, color: _classColor(j.classification)),
        ...j.flags.map((f) => _tag(f)),
      ]),
      const SizedBox(height: 10),
      _notice(kNoExecutionNotice),
      _card('Amounts', <Widget>[
        _row('Amount charged', accountingMoney(j.amountCharged)),
        _row('Recorded supplier cost', accountingMoney(j.recordedSupplierCost)),
        _row('Provider reported amount', accountingMoney(j.providerReportedAmount)),
        _row('Verified supplier cost', accountingMoney(j.verifiedSupplierCost)),
        _row('Commissions credited', accountingMoney(j.commissionsCredited)),
        _row('Eligible commission', accountingMoney(j.eligibleCommission)),
        const Text(
          'The difference between the original sale and the recorded cost is not an independently verified loss.',
          style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
        ),
      ]),
      _card('Status and recommendation', <Widget>[
        _row('Purchase status', j.purchaseStatus),
        _row('Accounting status', j.accountingStatus),
        _row('Purchased at', j.purchaseCreatedAt ?? '-'),
        _row('Recommendation', j.recommendation),
        _row('Evidence digest', j.evidenceDigest),
        if (j.missingEvidence.isEmpty)
          const Text('No missing evidence reported.')
        else
          ...j.missingEvidence.map((m) => Text('Missing: ${_label(m)}', style: const TextStyle(color: Color(0xFF9A4A10)))),
        if (cp != null) ...<Widget>[
          const Divider(),
          _row('Proposal kind', '${cp['kind'] ?? '-'}'),
          _row('Planned commission', _koboMoney(cp['plannedCommissionKobo'])),
          _row('Maximum profit', _koboMoney(cp['maximumProfitKobo'])),
        ],
      ]),
      _card('Provider evidence', <Widget>[
        _row('Reference', '${p['reference'] ?? '-'}'),
        _row('Lookup at', '${p['lookupAt'] ?? 'Not looked up'}'),
        _row('Lookup matched', _b(p['lookupMatched'])),
        _row('Provider status', '${p['status'] ?? '-'}'),
        _row('Reported amount', accountingMoney(accountingAmount(p['reportedAmount']))),
        _row('Supplier debit verified', _b(p['supplierDebitVerified'])),
        _row('Supplier debit', accountingMoney(accountingAmount(p['supplierDebit']))),
        _row('Proof source', '${p['proofSource'] ?? 'None'}'),
      ]),
      _card('Integrity checks', j.integrity.entries.map((e) => _row(_camel(e.key), e.value is bool ? _b(e.value) : '${e.value}')).toList()),
      _card('Ledger records (${j.ledger.length})', <Widget>[
        if (j.ledger.isEmpty) const Text('No ledger records exist for this job.'),
        ...j.ledger.map((l) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '${l['direction']} \u00B7 ${l['status']} \u00B7 ${accountingMoney(accountingAmount(l['amount']))}\n'
                'Ref ${l['reference'] ?? '-'} \u00B7 Opening ${accountingMoney(accountingAmount(l['openingBalance']))} \u00B7 Closing ${accountingMoney(accountingAmount(l['closingBalance']))}',
                style: const TextStyle(fontSize: 12),
              ),
            )),
      ]),
      _card('Commissions (${j.commissions.length})', <Widget>[
        if (j.commissions.isEmpty) const Text('No commission records exist.'),
        ...j.commissions.map((c) => Text(
            '${c['beneficiaryRole']} ${c['beneficiaryId'] ?? ''} \u00B7 ${accountingMoney(accountingAmount(c['amount']))} \u00B7 ${c['status']}',
            style: const TextStyle(fontSize: 12))),
      ]),
      _card('Captured beneficiaries', <Widget>[
        if (j.beneficiaries.isEmpty) const Text('No beneficiaries captured.'),
        ...j.beneficiaries.map((b) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '${b['role']}: ${b['name'] ?? 'Unknown'} (${b['id'] ?? 'no id'}) \u00B7 now ${b['currentRole'] ?? '-'} / ${b['currentStatus'] ?? '-'} \u00B7 ${b['captured'] == true ? 'captured at purchase' : 'NOT captured at purchase'}',
                style: const TextStyle(fontSize: 12),
              ),
            )),
        const Divider(),
        _row('Rule captured at', '${j.historicalRule['capturedAt'] ?? 'Unknown'}'),
        _row('Rule updated at', '${j.historicalRule['updatedAt'] ?? 'Unknown'}'),
        _row('Rule digest', '${j.historicalRule['ruleDigest'] ?? 'Unknown'}'),
        _row('Updated after purchase', _b(j.historicalRule['updatedAfterPurchase'])),
      ]),
    ];
  }

  String _camel(String k) => k.replaceAllMapped(RegExp(r'([A-Z])'), (m) => ' ${m[1]}');

  Widget _decisionPanel(AccountingDetail d) {
    final bool approvalAllowed = d.job.approvalEligible && d.canReview;
    final bool disabled = !d.canReview || _stale || _submitting;
    return _card('Record review decision', <Widget>[
      _notice(kNoExecutionNotice, icon: Icons.gpp_maybe_outlined),
      if (_saved != null)
        _notice(
          'Audit record saved: ${kDecisionLabels[_saved!.decision] ?? _saved!.decision} by ${_saved!.actorName} at ${_saved!.createdAt}. Execution: ${_saved!.execution}. No financial writes were made.',
          icon: Icons.verified_outlined,
          color: _mint,
        ),
      if (!d.canReview) _notice('Your role cannot record decisions on this job.', icon: Icons.lock_outline),
      if (!approvalAllowed)
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text('Approval is blocked: this job is not approval eligible or you cannot review.',
              style: TextStyle(fontSize: 12, color: Color(0xFF9A4A10))),
        ),
      ...kDecisionLabels.entries.map((e) {
        final bool enabled = !disabled && (e.key != 'APPROVE_VERIFIED_CORRECTION' || approvalAllowed);
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: ChoiceChip(
            key: ValueKey<String>('decision-${e.key}'),
            label: Text(e.value),
            selected: _decision == e.key,
            onSelected: enabled && _pendingKey == null ? (_) => setState(() => _decision = e.key) : null,
          ),
        );
      }),
      TextField(
        key: const ValueKey<String>('decision-note'),
        controller: _note,
        enabled: !disabled && _pendingKey == null,
        maxLines: 3,
        decoration: const InputDecoration(labelText: 'Audit note', border: OutlineInputBorder()),
      ),
      if (_submitError != null) ...<Widget>[
        const SizedBox(height: 8),
        _notice(_submitError!, icon: Icons.error_outline, color: _rose),
      ],
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
        FilledButton.icon(
          key: const ValueKey<String>('submit-decision'),
          onPressed: disabled || _decision == null ? null : _submit,
          icon: _submitting
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.fact_check_outlined),
          label: Text(_pendingKey != null ? 'Retry same submission' : 'Record audit decision'),
        ),
        if (_stale)
          OutlinedButton.icon(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh), label: const Text('Reload evidence')),
      ]),
    ]);
  }

  Widget _history() => _card('Review history', <Widget>[
        if (_reviews.isEmpty) const Text('No reviews have been recorded for this job.'),
        ..._reviews.map(_reviewTile),
        if (_cursor != null)
          TextButton.icon(
            onPressed: _loadingHistory ? null : _more,
            icon: const Icon(Icons.expand_more),
            label: const Text('Load older reviews'),
          ),
      ]);

  Widget _reviewTile(AccountingReview r) {
    final AccountingJob? snap = r.evidenceSnapshot;
    return ExpansionTile(
      key: ValueKey<String>('review-${r.id}'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(left: 8, bottom: 10),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      leading: const Icon(Icons.history, color: _teal),
      title: Text(kDecisionLabels[r.decision] ?? r.decision),
      subtitle: Text('${r.actorName} ${r.actorRole} \u00B7 ${r.createdAt} \u00B7 ${r.execution}\n${r.note}'),
      children: <Widget>[
        const Text('Evidence at decision time',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: _navy)),
        const SizedBox(height: 6),
        _row('Decision evidence digest', r.evidenceDigest.isEmpty ? 'Not recorded' : r.evidenceDigest),
        if (snap == null)
          const Text('No evidence snapshot was preserved for this record.',
              style: TextStyle(fontSize: 12, color: Color(0xFF9A4A10)))
        else ...<Widget>[
          _row('Snapshot digest', snap.evidenceDigest),
          _row('Classification', _label(snap.classification)),
          _row('Flags', snap.flags.isEmpty ? 'None' : snap.flags.map(_label).join(', ')),
          _row('Missing evidence', snap.missingEvidence.isEmpty ? 'None' : snap.missingEvidence.map(_label).join(', ')),
          _row('Amount charged', accountingMoney(snap.amountCharged)),
          _row('Recorded supplier cost', accountingMoney(snap.recordedSupplierCost)),
          _row('Provider reported amount', accountingMoney(snap.providerReportedAmount)),
          _row('Verified supplier cost', accountingMoney(snap.verifiedSupplierCost)),
          _row('Commissions credited', accountingMoney(snap.commissionsCredited)),
          _row('Eligible commission', accountingMoney(snap.eligibleCommission)),
          _row('Approval eligible', _b(snap.approvalEligible)),
          _row('Provider reference', '${snap.provider['reference'] ?? '-'}'),
          _row('Supplier debit verified', _b(snap.provider['supplierDebitVerified'])),
          _row('Supplier debit', accountingMoney(accountingAmount(snap.provider['supplierDebit']))),
          _row('Ledger records', '${snap.ledger.length}'),
          _row('Commission records', '${snap.commissions.length}'),
          _row('Beneficiaries captured', '${snap.beneficiaries.where((b) => b['captured'] == true).length} of ${snap.beneficiaries.length}'),
          _row('Recommendation', snap.recommendation),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Full original evidence', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            children: <Widget>[
              SizedBox(
                width: double.infinity,
                child: SelectableText(const JsonEncoder.withIndent('  ').convert(snap.raw),
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
