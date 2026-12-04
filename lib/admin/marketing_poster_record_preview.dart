import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'marketing_api.dart';
import 'marketing_manager_shared.dart';
import 'marketing_poster_artwork.dart';
import 'marketing_poster_model.dart';

/// True if [e] from downloadAsset represents a 401/403.
bool posterAssetAuthFailure(Object e) =>
    mmIsAuthFailure(e) || RegExp(r'\((401|403)\)').hasMatch('$e');

/// Renders a saved designer poster exactly as it will export, for reviewers
/// in the Approval Center. The private image is downloaded with the admin
/// session; it is never fetched from a public URL.
class MarketingPosterRecordPreview extends StatefulWidget {
  const MarketingPosterRecordPreview(
      {super.key, required this.api, required this.record, this.onAuthFailure});
  final MarketingApi api;
  final Map<String, dynamic> record;
  final VoidCallback? onAuthFailure;
  @override
  State<MarketingPosterRecordPreview> createState() =>
      _MarketingPosterRecordPreviewState();
}

class _MarketingPosterRecordPreviewState
    extends State<MarketingPosterRecordPreview> {
  late final PosterDesign _design = PosterDesign.fromRecord(widget.record);
  Uint8List? _image;
  bool _loading = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    if (_design.assetId != null) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _problem = null;
    });
    try {
      final r = await widget.api.downloadAsset(_design.assetId!);
      if (!mounted) return;
      setState(() {
        _image = r.bodyBytes;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      if (posterAssetAuthFailure(e)) widget.onAuthFailure?.call();
      setState(() {
        _loading = false;
        _problem = posterAssetAuthFailure(e)
            ? 'The private image could not be opened with this session.'
            : 'The private poster image could not be downloaded. The layout below is shown without it.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = mmText(widget.record['status']).toUpperCase();
    final approved = {'APPROVED', 'PUBLISHED'}.contains(status);
    final (w, h) = _design.pixels;
    String label(List<(String, String)> o, String v) =>
        o.firstWhere((e) => e.$1 == v, orElse: () => (v, v)).$2;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320, maxHeight: 520),
        child: Stack(children: [
          MarketingPosterFrame(
              design: _design, image: _image, watermark: !approved),
          if (_loading)
            const Positioned(
                left: 8,
                top: 8,
                child: Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text('Loading private image'))),
        ]),
      ),
      const SizedBox(height: 8),
      Text(
          '${label(posterTemplates, _design.template)} template · $w x $h px · ${label(posterBackgrounds, _design.background)} background · logo ${label(posterLogoPlacements, _design.logo).toLowerCase()} · ${_design.language}',
          style: const TextStyle(color: MmColors.muted, fontSize: 12)),
      if (_design.contact.isNotEmpty)
        Text('Contact on poster: ${_design.contact}',
            style: const TextStyle(color: MmColors.muted, fontSize: 12)),
      if (_problem != null) ...[
        const SizedBox(height: 8),
        MmNotice(_problem!,
            error: true,
            action: OutlinedButton(
                onPressed: _loading ? null : _load,
                child: const Text('Retry image'))),
      ],
    ]);
  }
}
