import 'dart:async';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'marketing_api.dart';
import 'marketing_manager_shared.dart';
import 'marketing_poster_artwork.dart';
import 'marketing_poster_jpg.dart';
import 'marketing_poster_model.dart';
import 'marketing_poster_record_preview.dart';

enum PosterSaveResult { saved, cancelled, downloadStarted }

/// Receives final exported bytes. Throw to report a failure.
typedef PosterSaveSink = Future<PosterSaveResult> Function(
    String fileName, String extension, Uint8List bytes);

class PosterPickedImage {
  const PosterPickedImage(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

typedef PosterImagePicker = Future<PosterPickedImage?> Function();
typedef PosterImageProbe = Future<(int, int)> Function(Uint8List bytes);
typedef PosterJpgEncoder = Future<Uint8List> Function(
    Uint8List png, int width, int height);

Future<PosterSaveResult> _defaultSink(
    String fileName, String extension, Uint8List bytes) async {
  final path = await FilePicker.platform.saveFile(
    dialogTitle: 'Save ServicePay poster',
    fileName: fileName,
    type: FileType.custom,
    allowedExtensions: [extension],
    bytes: bytes,
  );
  if (path != null) return PosterSaveResult.saved;
  // On the web the browser downloads directly and no path is returned.
  return kIsWeb ? PosterSaveResult.downloadStarted : PosterSaveResult.cancelled;
}

Future<PosterPickedImage?> _defaultPicker() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
    withData: true,
  );
  if (result == null || result.files.isEmpty) return null;
  final f = result.files.first;
  final bytes = f.bytes;
  if (bytes == null) throw StateError('The selected file could not be read.');
  return PosterPickedImage(f.name, bytes);
}

Future<(int, int)> _defaultProbe(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    final frame = await codec.getNextFrame();
    final size = (frame.image.width, frame.image.height);
    frame.image.dispose();
    return size;
  } finally {
    codec.dispose();
  }
}

/// Native, immediately usable poster editor for Head Office staff. Drafts
/// are saved through the existing manager records API and submitted only
/// for human review. It never approves, publishes or spends.
class MarketingPosterDesigner extends StatefulWidget {
  const MarketingPosterDesigner({
    super.key,
    required this.api,
    required this.onAuthFailure,
    this.actorId = '',
    this.onChanged,
    this.saveSink,
    this.imagePicker,
    this.imageProbe,
    this.jpgEncoder,
    this.jpgSupported,
  });
  final MarketingApi api;
  final VoidCallback onAuthFailure;
  final String actorId;
  final VoidCallback? onChanged;
  final PosterSaveSink? saveSink;
  final PosterImagePicker? imagePicker;
  final PosterImageProbe? imageProbe;
  final PosterJpgEncoder? jpgEncoder;
  final bool? jpgSupported;

  @override
  State<MarketingPosterDesigner> createState() =>
      _MarketingPosterDesignerState();
}

class _MarketingPosterDesignerState extends State<MarketingPosterDesigner> {
  static const _limit = 12;
  static const _starter = PosterDesign(
    title: 'Your next ServicePay campaign',
    headline: 'ServicePay. Built around your day.',
    message:
        'Check available services in the ServicePay app. Add your approved campaign message here.',
    cta: 'Open ServicePay',
  );

  // Saved posters list
  int _page = 1;
  int _total = 0;
  int _listToken = 0;
  bool _listLoading = true;
  String? _listError;
  List<Map<String, dynamic>> _items = [];

  // Editor
  Map<String, dynamic>? _record;
  PosterDesign _design = _starter;
  String _savedPrint = '';
  bool _neverSaved = true;
  String _createKey = mmIdempotencyKey('poster');
  final _boundary = GlobalKey();

  late final _title = TextEditingController();
  late final _headline = TextEditingController();
  late final _message = TextEditingController();
  late final _cta = TextEditingController();
  late final _contact = TextEditingController();

  Uint8List? _image;
  bool _imageBusy = false;
  String? _imageProblem;
  String? _uploadKey;
  int _imageToken = 0;

  bool _saving = false;
  bool _submitting = false;
  bool _exporting = false;
  bool _conflict = false;
  String? _error;
  String? _notice;
  List<String> _issues = const [];
  bool _filling = false;

  bool get _dirty => _neverSaved || _design.fingerprint != _savedPrint;
  String get _status => mmText(_record?['status'], 'DRAFT').toUpperCase();
  bool get _locked => {'SUBMITTED', 'APPROVED', 'PUBLISHED'}.contains(_status);
  bool get _approved =>
      {'APPROVED', 'PUBLISHED'}.contains(_status) && !_dirty;
  bool get _busy => _saving || _submitting || _imageBusy || _exporting;
  bool get _imageReady => _design.assetId == null || _image != null;
  bool get _jpgOk => widget.jpgSupported ?? posterJpgSupported;

  @override
  void initState() {
    super.initState();
    _fill(_starter);
    for (final c in [_title, _headline, _message, _cta, _contact]) {
      c.addListener(_fromFields);
    }
    _loadList();
  }

  @override
  void dispose() {
    _listToken++;
    _imageToken++;
    for (final c in [_title, _headline, _message, _cta, _contact]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(PosterDesign d) {
    _filling = true;
    _title.text = d.title;
    _headline.text = d.headline;
    _message.text = d.message;
    _cta.text = d.cta;
    _contact.text = d.contact;
    _filling = false;
  }

  void _fromFields() {
    if (_filling) return;
    final next = _design.copyWith(
        title: _title.text,
        headline: _headline.text,
        message: _message.text,
        cta: _cta.text,
        contact: _contact.text);
    if (next.fingerprint == _design.fingerprint) return;
    setState(() {
      _design = next;
      _notice = null;
      if (_issues.isNotEmpty) _issues = next.validate();
    });
  }

  void _set(PosterDesign d) => setState(() {
        _design = d;
        _notice = null;
      });

  void _auth() {
    _listToken++;
    _imageToken++;
    if (mounted) {
      setState(() {
        _items = [];
        _record = null;
        _image = null;
      });
    }
    widget.onAuthFailure();
  }

  // ---------------- list ----------------

  Future<void> _loadList() async {
    final token = ++_listToken;
    setState(() {
      _listLoading = true;
      _listError = null;
    });
    try {
      final data = await widget.api.managerRecords('content',
          category: 'poster', page: _page, limit: _limit);
      if (!mounted || token != _listToken) return;
      setState(() {
        _items = mmMaps(data['items']);
        _total = mmInt(data['total']);
        _listLoading = false;
      });
    } catch (e) {
      if (!mounted || token != _listToken) return;
      if (mmIsAuthFailure(e)) return _auth();
      setState(() {
        _listLoading = false;
        _listError = mmSafeError(e);
      });
    }
  }

  int get _pages => _total <= 0 ? 1 : (_total + _limit - 1) ~/ _limit;

  Future<bool> _confirmDiscard() async {
    if (!_dirty || (_neverSaved && _record == null && _design.fingerprint == _starter.fingerprint)) {
      return true;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard unsaved changes?'),
        content: const Text(
            'This poster has edits that are not saved. They will be lost.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep editing')),
          FilledButton(
              style: mmPrimary(),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Discard')),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _newPoster() async {
    if (!await _confirmDiscard() || !mounted) return;
    _imageToken++;
    setState(() {
      _record = null;
      _design = _starter;
      _neverSaved = true;
      _savedPrint = '';
      _createKey = mmIdempotencyKey('poster');
      _image = null;
      _imageProblem = null;
      _uploadKey = null;
      _conflict = false;
      _error = null;
      _issues = const [];
      _notice = 'New poster started from the brand starter.';
    });
    _fill(_starter);
  }

  Future<void> _open(Map<String, dynamic> record, {bool confirm = true}) async {
    if (confirm && !await _confirmDiscard()) return;
    if (!mounted) return;
    final d = PosterDesign.fromRecord(record);
    final legacy = !PosterDesign.isDesigned(record);
    _imageToken++;
    setState(() {
      _record = Map<String, dynamic>.from(record);
      _design = d;
      _savedPrint = d.fingerprint;
      _neverSaved = false;
      _image = null;
      _imageProblem = null;
      _uploadKey = null;
      _conflict = false;
      _error = null;
      _issues = const [];
      _notice = legacy
          ? 'Legacy poster opened. Brand defaults are shown; saving adds the design settings.'
          : 'Opened "${mmText(record['title'], 'Untitled')}".';
    });
    _fill(d);
    if (d.assetId != null) _downloadImage(d.assetId!);
  }

  Future<void> _downloadImage(String id) async {
    final token = ++_imageToken;
    setState(() {
      _imageBusy = true;
      _imageProblem = null;
    });
    try {
      final r = await widget.api.downloadAsset(id);
      if (!mounted || token != _imageToken) return;
      setState(() {
        _image = r.bodyBytes;
        _imageBusy = false;
      });
    } catch (e) {
      if (!mounted || token != _imageToken) return;
      if (posterAssetAuthFailure(e)) {
        setState(() => _imageBusy = false);
        return _auth();
      }
      setState(() {
        _imageBusy = false;
        _imageProblem =
            'The saved private image could not be downloaded. The poster still renders without it.';
      });
    }
  }

  // ---------------- image ----------------

  Future<void> _pickImage() async {
    setState(() {
      _imageProblem = null;
      _imageBusy = true;
    });
    try {
      final picked = await (widget.imagePicker ?? _defaultPicker)();
      if (!mounted) return;
      if (picked == null) {
        setState(() => _imageBusy = false);
        return;
      }
      final bytes = picked.bytes;
      final mime = posterImageMime(bytes);
      String? problem;
      if (bytes.length > PosterLimits.imageBytes) {
        problem = 'Image is larger than 8 MB. Choose a smaller file.';
      } else if (mime == null) {
        problem = 'Only PNG, JPG or WEBP images can be used.';
      } else {
        try {
          final (w, h) = await (widget.imageProbe ?? _defaultProbe)(bytes);
          problem = posterImageProblem(bytes, w, h);
        } catch (_) {
          problem = 'This image could not be decoded. It may be damaged.';
        }
      }
      if (!mounted) return;
      if (problem != null) {
        setState(() {
          _imageBusy = false;
          _imageProblem = problem;
        });
        return;
      }
      _uploadKey ??= mmIdempotencyKey('posterimg');
      final ext = switch (mime) {
        'image/png' => 'png',
        'image/webp' => 'webp',
        _ => 'jpg',
      };
      final res = await widget.api.uploadAsset(
          'servicepay-poster-image.$ext', mime!, bytes,
          idempotencyKey: _uploadKey!);
      final asset = mmMap(res['asset']).isNotEmpty ? mmMap(res['asset']) : res;
      final id = mmText(asset['_id'] ?? asset['id'] ?? asset['assetId']);
      if (!mounted) return;
      if (id.isEmpty) {
        setState(() {
          _imageBusy = false;
          _imageProblem =
              'Upload finished without an asset reference. The image was not attached.';
        });
        return;
      }
      _imageToken++;
      setState(() {
        _uploadKey = null;
        _image = bytes;
        _imageBusy = false;
        _design = _design.copyWith(assetId: id);
        _notice = 'Private image attached. Save to keep it on this poster.';
      });
    } catch (e) {
      if (!mounted) return;
      if (mmIsAuthFailure(e)) {
        setState(() => _imageBusy = false);
        return _auth();
      }
      setState(() {
        _imageBusy = false;
        _imageProblem = e is MarketingApiException && e.statusCode < 500
            ? 'Upload refused: ${mmSafeError(e)}'
            : 'Private image upload is unavailable right now. Built-in templates still work without an image.';
      });
    }
  }

  void _removeImage() {
    _imageToken++;
    setState(() {
      _image = null;
      _imageProblem = null;
      _design = _design.copyWith(clearAsset: true);
      _notice = 'Image removed. Save to apply.';
    });
  }

  // ---------------- save / submit ----------------

  Map<String, dynamic> _recordFrom(Map<String, dynamic> res) {
    final inner = mmMap(res['record']);
    return inner.isNotEmpty ? inner : res;
  }

  Future<void> _save() async {
    final issues = _design.validate();
    if (issues.isNotEmpty) {
      setState(() {
        _issues = issues;
        _error = null;
      });
      return;
    }
    final snapshot = _design;
    setState(() {
      _saving = true;
      _issues = const [];
      _error = null;
      _notice = null;
    });
    try {
      final existing = _record;
      final res = existing == null
          ? await widget.api.managerCreateRecord(
              'content', snapshot.payload(), idempotencyKey: _createKey)
          : await widget.api.managerUpdateRecord('content', mmId(existing),
              snapshot.payload(existing: existing));
      if (!mounted) return;
      var rec = _recordFrom(res);
      if (mmId(rec).isEmpty || rec['revision'] is! int) {
        throw StateError('The server did not confirm the saved poster revision. Refresh saved posters before retrying.');
      }
      setState(() {
        _saving = false;
        if (mmId(rec).isNotEmpty) _record = rec;
        _savedPrint = snapshot.fingerprint;
        _neverSaved = mmId(rec).isEmpty;
        _notice = mmId(rec).isEmpty
            ? 'Saved. Reopen it from Saved posters to keep editing.'
            : 'Draft saved · revision ${mmInt(rec['revision'])}.';
      });
      _loadList();
      widget.onChanged?.call();
    } catch (e) {
      if (!mounted) return;
      if (mmIsAuthFailure(e)) {
        setState(() => _saving = false);
        return _auth();
      }
      setState(() {
        _saving = false;
        _conflict = e is MarketingApiException && e.statusCode == 409;
        _error = _conflict
            ? 'This poster changed on the server (or is locked for review) since you opened it. Your edits are kept here; reload the latest version before saving again.'
            : mmIsAmbiguous(e) && _record == null
                ? '${mmSafeError(e)} Retrying uses the same request, so it will not create a duplicate.'
                : mmSafeError(e);
      });
    }
  }

  Future<void> _reloadLatest() async {
    final id = _record == null ? '' : mmId(_record!);
    if (id.isEmpty) return;
    try {
      for (var page = 1; page <= 10; page++) {
        final data = await widget.api.managerRecords('content',
            category: 'poster', page: page, limit: 50);
        final hit = mmMaps(data['items']).where((r) => mmId(r) == id);
        if (hit.isNotEmpty) {
          if (!mounted) return;
          await _open(hit.first, confirm: true);
          return;
        }
        if (page * 50 >= mmInt(data['total'])) break;
      }
      if (mounted) {
        setState(() => _error =
            'The latest version could not be found. Reopen it from Saved posters.');
      }
    } catch (e) {
      if (!mounted) return;
      if (mmIsAuthFailure(e)) return _auth();
      setState(() => _error = mmSafeError(e));
    }
  }

  Future<void> _submit() async {
    final rec = _record;
    if (rec == null || _dirty) {
      setState(() => _error =
          'Save your changes before submitting. Reviewers only see saved revisions.');
      return;
    }
    var reason = '';
    String? local;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Submit for human review'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(
                    'Revision ${mmInt(rec['revision'])} will be sent to the Approval Center. An independent administrator must review it. Submitting does not publish or spend anything.',
                    style: const TextStyle(color: MmColors.muted, height: 1.4)),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('poster-submit-reason'),
                  onChanged: (value) => reason = value,
                  maxLines: 3,
                  maxLength: 500,
                  decoration: const InputDecoration(
                      labelText: 'Reason for reviewers',
                      border: OutlineInputBorder()),
                ),
                if (local != null) MmNotice(local!, error: true),
              ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
                style: mmPrimary(),
                onPressed: () {
                  if (reason.trim().length < 3) {
                    set(() => local = 'Add a short reason for the audit record.');
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                child: const Text('Submit')),
          ],
        ),
      ),
    );
    final why = reason.trim();
    if (ok != true || !mounted) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final res = await widget.api.managerAction('content', mmId(rec), {
        'revision': mmInt(rec['revision']),
        'status': 'SUBMITTED',
        'reason': why,
      });
      if (!mounted) return;
      final back = _recordFrom(res);
      if (mmId(back) != mmId(rec) || back['revision'] is! int ||
          back['status'] != 'SUBMITTED') {
        throw StateError('Submission was not confirmed. Refresh saved posters to check its status.');
      }
      setState(() {
        _submitting = false;
        _record = {
          ...rec,
          ...back,
          '_id': mmId(rec),
          'status': back['status'],
        };
        _notice =
            'Submitted for human review. The poster is locked until a reviewer decides.';
      });
      _loadList();
      widget.onChanged?.call();
    } catch (e) {
      if (!mounted) return;
      if (mmIsAuthFailure(e)) {
        setState(() => _submitting = false);
        return _auth();
      }
      setState(() {
        _submitting = false;
        _conflict = e is MarketingApiException && e.statusCode == 409;
        _error = _conflict
            ? 'The poster changed since this revision. Reload the latest version before submitting.'
            : mmSafeError(e);
      });
    }
  }

  // ---------------- export ----------------

  String _fileBase() {
    final slug = _design.title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final s = slug.isEmpty ? 'poster' : (slug.length > 40 ? slug.substring(0, 40) : slug);
    return 'servicepay-$s-${_design.size}${_approved ? '' : '-draft'}';
  }

  Future<void> _export(String ext) async {
    setState(() {
      _exporting = true;
      _error = null;
      _notice = null;
    });
    try {
      await WidgetsBinding.instance.endOfFrame;
      final png = await capturePosterPng(_boundary, _design);
      final (w, h) = _design.pixels;
      final bytes = ext == 'png'
          ? png
          : await (widget.jpgEncoder ?? posterPngToJpg)(png, w, h);
      final result =
          await (widget.saveSink ?? _defaultSink)('${_fileBase()}.$ext', ext, bytes);
      if (!mounted) return;
      setState(() {
        _exporting = false;
        _notice = switch (result) {
          PosterSaveResult.saved =>
            '${ext.toUpperCase()} saved · $w x $h px${_approved ? '' : ' · draft watermark included'}.',
          PosterSaveResult.downloadStarted =>
            '${ext.toUpperCase()} download started · $w x $h px${_approved ? '' : ' · draft watermark included'}.',
          PosterSaveResult.cancelled => 'Export cancelled. Nothing was saved.',
        };
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _exporting = false;
        _error = e is UnsupportedError
            ? 'JPG export is only available in the web Admin. Export PNG instead.'
            : '${ext.toUpperCase()} export failed. The file was not saved; try again.';
      });
    }
  }

  // ---------------- UI ----------------

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 1040;
      final header = _header();
      final saved = _savedStrip();
      if (wide) {
        return Column(children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8), child: header),
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: saved),
          const SizedBox(height: 10),
          Expanded(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: 400,
                child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 10, 32),
                    children: _controls()),
              ),
              Expanded(
                child: ListView(
                    padding: const EdgeInsets.fromLTRB(10, 4, 20, 32),
                    children: [_stage(context, c.maxHeight - 260)]),
              ),
            ]),
          ),
        ]);
      }
      return ListView(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 40),
        children: [
          header,
          const SizedBox(height: 10),
          saved,
          const SizedBox(height: 12),
          _stage(context, 560),
          const SizedBox(height: 14),
          ..._controls(),
        ],
      );
    });
  }

  Widget _header() => MmHeading(
        'Poster Designer',
        'Bilingual ServicePay campaign posters, rendered here and exported as PNG or JPG. Drafts go to a person for review; nothing is published or paid for.',
        trailing: Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
            onPressed: _busy ? null : _newPoster,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('New poster'),
          ),
          FilledButton.icon(
            style: mmPrimary(),
            onPressed: _busy || _locked ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.save_outlined, size: 18),
            label: Text(_saving ? 'Saving...' : 'Save draft'),
          ),
        ]),
      );

  Widget _savedStrip() {
    Widget body;
    if (_listLoading) {
      body = SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
        for (var i = 0; i < 3; i++)
          Container(
            width: 210,
            height: 66,
            margin: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
                color: const Color(0xffe3ede8),
                borderRadius: BorderRadius.circular(12)),
          ),
      ]));
    } else if (_listError != null) {
      body = MmNotice(_listError!,
          error: true,
          action: OutlinedButton(
              onPressed: _loadList, child: const Text('Try again')));
    } else if (_items.isEmpty) {
      body = const Text(
          'No saved posters yet. Your first save will appear here.',
          style: TextStyle(color: MmColors.muted, fontSize: 13));
    } else {
      body = SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [for (final r in _items) _savedCard(r)]),
      );
    }
    return MmPanel(
      padding: 12,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            Text('Saved posters${_total > 0 ? ' · $_total' : ''}',
                style: const TextStyle(
                    fontWeight: FontWeight.w800, color: MmColors.ink)),
            IconButton(
                tooltip: 'Refresh saved posters',
                visualDensity: VisualDensity.compact,
                onPressed: _listLoading ? null : _loadList,
                icon: const Icon(Icons.refresh, size: 18)),
            IconButton(
                tooltip: 'Previous page',
                visualDensity: VisualDensity.compact,
                onPressed: _page > 1 && !_listLoading
                    ? () {
                        _page--;
                        _loadList();
                      }
                    : null,
                icon: const Icon(Icons.chevron_left)),
            Text('Page $_page of $_pages',
                style: const TextStyle(color: MmColors.muted, fontSize: 12)),
            IconButton(
                tooltip: 'Next page',
                visualDensity: VisualDensity.compact,
                onPressed: _page < _pages && !_listLoading
                    ? () {
                        _page++;
                        _loadList();
                      }
                    : null,
                icon: const Icon(Icons.chevron_right)),
          ],
        ),
        const SizedBox(height: 6),
        body,
      ]),
    );
  }

  Widget _savedCard(Map<String, dynamic> r) {
    final active = _record != null && mmId(r) == mmId(_record!);
    final legacy = !PosterDesign.isDesigned(r);
    final d = mmMap(r['data']);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: active ? MmColors.greenSoft : MmColors.paper,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: _busy ? null : () => _open(r),
          child: Container(
            width: 220,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: active ? MmColors.forest : MmColors.line,
                  width: active ? 1.5 : 1),
            ),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(mmText(r['title'], 'Untitled'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, color: MmColors.ink)),
                  const SizedBox(height: 4),
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    MmStatus(mmText(r['status'])),
                    Text(
                        legacy
                            ? 'Legacy · Rev ${mmInt(r['revision'])}'
                            : '${mmPretty(mmText(d['posterSize']))} · Rev ${mmInt(r['revision'])}',
                        style: const TextStyle(
                            color: MmColors.muted, fontSize: 11)),
                  ]),
                ]),
          ),
        ),
      ),
    );
  }

  Widget _stage(BuildContext context, double maxH) {
    final (w, h) = _design.pixels;
    final bounded = maxH.clamp(360.0, 900.0);
    return MmPanel(
      color: const Color(0xffe6f0eb),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            MmStatus(_record == null ? 'NEW' : _status),
            if (_record != null)
              Text('Revision ${mmInt(_record!['revision'])}',
                  style: const TextStyle(color: MmColors.muted, fontSize: 12)),
            _pill(_dirty ? 'Unsaved changes' : 'All changes saved',
                _dirty ? MmColors.amberSoft : MmColors.greenSoft,
                _dirty ? MmColors.amber : MmColors.forest),
            Text('$w x $h px',
                style: const TextStyle(
                    color: MmColors.muted,
                    fontSize: 12,
                    fontFeatures: [FontFeature.tabularFigures()])),
          ],
        ),
        const SizedBox(height: 12),
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: bounded, maxWidth: 640),
            child: Semantics(
              label: 'Poster preview, ${_design.headline}',
              child: MarketingPosterFrame(
                  design: _design,
                  image: _image,
                  watermark: !_approved,
                  boundaryKey: _boundary),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_locked)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: MmNotice(_status == 'SUBMITTED'
                ? 'Submitted for human review. Editing is locked; the server rejects changes until a reviewer decides.'
                : 'Approved artwork is locked. Exports from this revision carry no draft watermark.'),
          ),
        if (_notice != null)
          Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: MmNotice(_notice!)),
        if (_issues.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: MmNotice(_issues.join('\n'), error: true),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: MmNotice(_error!,
                error: true,
                action: _conflict && _record != null
                    ? OutlinedButton(
                        onPressed: _reloadLatest,
                        child: const Text('Reload latest version'))
                    : null),
          ),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
            onPressed: _busy || !_imageReady ? null : () => _export('png'),
            icon: const Icon(Icons.image_outlined, size: 18),
            label: const Text('Export PNG'),
          ),
          Tooltip(
            message: _jpgOk
                ? 'Export JPG'
                : 'JPG export is only available in the web Admin.',
            child: OutlinedButton.icon(
              onPressed: _busy || !_imageReady || !_jpgOk ? null : () => _export('jpg'),
              icon: const Icon(Icons.photo_outlined, size: 18),
              label: const Text('Export JPG'),
            ),
          ),
          FilledButton.icon(
            style: mmPrimary(),
            onPressed: _record == null || _locked || _busy || !_imageReady ? null : _submit,
            icon: _submitting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.fact_check_outlined, size: 18),
            label: const Text('Submit for review'),
          ),
        ]),
        const SizedBox(height: 6),
        Text(
            _record == null
                ? 'Save the poster before it can be submitted for review.'
                : _dirty && !_locked
                    ? 'Save your changes before submitting for review.'
                    : 'Exports are rendered at exact size from this preview.${_approved ? '' : ' Drafts include a watermark.'}',
            style: const TextStyle(color: MmColors.muted, fontSize: 12)),
      ]),
    );
  }

  Widget _pill(String t, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
        child: Text(t,
            style: TextStyle(
                color: fg, fontSize: 11, fontWeight: FontWeight.w800)),
      );

  Widget _section(String title, List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: MmPanel(
          padding: 14,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title.toUpperCase(),
                style: const TextStyle(
                    color: MmColors.forest,
                    fontSize: 11,
                    letterSpacing: 1.4,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            ...children,
          ]),
        ),
      );

  Widget _field(String key, TextEditingController c, String label, int max,
          {int lines = 1, String? hint}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          key: Key('poster-$key'),
          controller: c,
          enabled: !_locked && !_busy,
          minLines: 1,
          maxLines: lines,
          maxLength: max,
          maxLengthEnforcement: MaxLengthEnforcement.enforced,
          decoration: InputDecoration(
              labelText: label,
              hintText: hint,
              isDense: true,
              border: const OutlineInputBorder()),
        ),
      );

  Widget _choice(String label, List<(String, String)> options, String value,
          ValueChanged<String> onPick) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label,
              style: const TextStyle(
                  color: MmColors.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final o in options)
              ChoiceChip(
                label: Text(o.$2),
                selected: value == o.$1,
                showCheckmark: false,
                selectedColor: MmColors.forest,
                backgroundColor: MmColors.paper,
                side: BorderSide(
                    color: value == o.$1 ? MmColors.forest : MmColors.line),
                labelStyle: TextStyle(
                    color: value == o.$1 ? Colors.white : MmColors.ink,
                    fontWeight: FontWeight.w700),
                onSelected:
                    _locked || _busy ? null : (_) => onPick(o.$1),
              ),
          ]),
        ]),
      );

  List<Widget> _controls() => [
        _section('Copy', [
          _field('title', _title, 'Campaign title', PosterLimits.title,
              hint: 'Internal name reviewers see'),
          _field('headline', _headline, 'Headline', PosterLimits.headline,
              lines: 3),
          _field('message', _message, 'Marketing message', PosterLimits.message,
              lines: 6),
          _field('cta', _cta, 'Call to action', PosterLimits.cta,
              lines: 2, hint: 'For example: Visit any ServicePay agent'),
          _field('contact', _contact, 'Contact line', PosterLimits.contact,
              lines: 2, hint: 'Phone, WhatsApp or website shown on the poster'),
          _choice('Language', const [('English', 'English'), ('Hausa', 'Hausa')],
              _design.language, (v) => _set(_design.copyWith(language: v))),
          if (_design.hausa)
            const Text(
                'Write the Hausa copy yourself; fixed poster labels switch to Hausa. Nothing is machine translated.',
                style: TextStyle(color: MmColors.muted, fontSize: 12)),
        ]),
        _section('Layout', [
          _choice('Template', posterTemplates, _design.template,
              (v) => _set(_design.copyWith(template: v))),
          _choice(
              'Size',
              [for (final s in posterSizes) (s.$1, '${s.$2} ${s.$3}x${s.$4}')],
              _design.size,
              (v) => _set(_design.copyWith(size: v))),
          _choice('Background', posterBackgrounds, _design.background,
              (v) => _set(_design.copyWith(background: v))),
          _choice('Logo placement', posterLogoPlacements, _design.logo,
              (v) => _set(_design.copyWith(logo: v))),
        ]),
        _section('Image', [
          const Text(
              'Optional private PNG, JPG or WEBP up to 8 MB and 4096 px per side. It stays private and is downloaded with your session.',
              style: TextStyle(color: MmColors.muted, fontSize: 12, height: 1.4)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: _locked || _busy ? null : _pickImage,
              icon: _imageBusy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.upload_outlined, size: 18),
              label: Text(_imageBusy
                  ? 'Working...'
                  : _design.assetId == null
                      ? 'Upload image'
                      : 'Replace image'),
            ),
            if (_design.assetId != null)
              TextButton.icon(
                onPressed: _locked || _busy ? null : _removeImage,
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('Remove image'),
              ),
          ]),
          if (_imageProblem != null) ...[
            const SizedBox(height: 8),
            MmNotice(_imageProblem!,
                error: true,
                action: _design.assetId != null && _image == null
                    ? OutlinedButton(
                        onPressed: () => _downloadImage(_design.assetId!),
                        child: const Text('Retry download'))
                    : null),
          ],
          if (_design.assetId != null) ...[
            const SizedBox(height: 10),
            _choice('Image position', posterImagePositions,
                _design.imagePosition,
                (v) => _set(_design.copyWith(imagePosition: v))),
          ],
        ]),
      ];
}
