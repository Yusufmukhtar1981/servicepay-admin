import 'dart:typed_data';

import 'marketing_manager_shared.dart';

/// Option sets accepted by the backend for the native Poster Designer.
const posterTemplates = <(String, String)>[
  ('spotlight', 'Spotlight'),
  ('editorial', 'Editorial'),
  ('split', 'Split'),
];
const posterSizes = <(String, String, int, int)>[
  ('square', 'Square', 1080, 1080),
  ('portrait', 'Portrait', 1080, 1350),
  ('story', 'Story', 1080, 1920),
];
const posterBackgrounds = <(String, String)>[
  ('forest', 'Forest'),
  ('bright', 'Bright'),
  ('deep', 'Deep'),
];
const posterLogoPlacements = <(String, String)>[
  ('left', 'Left'),
  ('center', 'Center'),
  ('right', 'Right'),
  ('hidden', 'Hidden'),
];
const posterImagePositions = <(String, String)>[
  ('top', 'Top band'),
  ('right', 'Right half'),
  ('background', 'Background'),
];

/// Text bounds chosen so exported artwork stays legible at every size.
abstract final class PosterLimits {
  static const title = 160;
  static const headline = 180;
  static const cta = 100;
  static const message = 900;
  static const contact = 240;
  static const imageBytes = 8 * 1024 * 1024;
  static const imageMaxSide = 4096;
  static const imageMinSide = 200;
}

String _pick(dynamic v, List<String> allowed, String fallback) {
  final s = mmText(v).toLowerCase();
  return allowed.contains(s) ? s : fallback;
}

/// Immutable description of a poster's design. Rendering is a pure function
/// of this value plus the optional private image bytes.
class PosterDesign {
  const PosterDesign({
    this.title = '',
    this.headline = '',
    this.message = '',
    this.cta = '',
    this.contact = '',
    this.language = 'English',
    this.template = 'spotlight',
    this.size = 'portrait',
    this.background = 'forest',
    this.logo = 'left',
    this.imagePosition = 'top',
    this.assetId,
  });

  final String title;
  final String headline;
  final String message;
  final String cta;
  final String contact;
  final String language;
  final String template;
  final String size;
  final String background;
  final String logo;
  final String imagePosition;
  final String? assetId;

  bool get hausa => language == 'Hausa';

  (int, int) get pixels {
    for (final s in posterSizes) {
      if (s.$1 == size) return (s.$3, s.$4);
    }
    return (1080, 1350);
  }

  /// True when the stored record carries the native designer fields.
  static bool isDesigned(Map<String, dynamic> record) =>
      mmText(mmMap(record['data'])['posterTemplate']).isNotEmpty;

  factory PosterDesign.fromRecord(Map<String, dynamic> record) {
    final d = mmMap(record['data']);
    final lang = mmText(d['language'], 'English');
    return PosterDesign(
      title: mmText(record['title']),
      headline: mmText(d['headline']),
      message: mmText(record['description']),
      cta: mmText(d['cta']),
      contact: mmText(d['posterContact']),
      language: lang.toLowerCase() == 'hausa' ? 'Hausa' : 'English',
      template: _pick(d['posterTemplate'],
          posterTemplates.map((e) => e.$1).toList(), 'spotlight'),
      size: _pick(
          d['posterSize'], posterSizes.map((e) => e.$1).toList(), 'portrait'),
      background: _pick(d['posterBackground'],
          posterBackgrounds.map((e) => e.$1).toList(), 'forest'),
      logo: _pick(d['logoPlacement'],
          posterLogoPlacements.map((e) => e.$1).toList(), 'left'),
      imagePosition: _pick(d['posterImagePosition'],
          posterImagePositions.map((e) => e.$1).toList(), 'top'),
      assetId: mmText(d['assetId']).isEmpty ? null : mmText(d['assetId']),
    );
  }

  PosterDesign copyWith({
    String? title,
    String? headline,
    String? message,
    String? cta,
    String? contact,
    String? language,
    String? template,
    String? size,
    String? background,
    String? logo,
    String? imagePosition,
    String? assetId,
    bool clearAsset = false,
  }) =>
      PosterDesign(
        title: title ?? this.title,
        headline: headline ?? this.headline,
        message: message ?? this.message,
        cta: cta ?? this.cta,
        contact: contact ?? this.contact,
        language: language ?? this.language,
        template: template ?? this.template,
        size: size ?? this.size,
        background: background ?? this.background,
        logo: logo ?? this.logo,
        imagePosition: imagePosition ?? this.imagePosition,
        assetId: clearAsset ? null : (assetId ?? this.assetId),
      );

  /// Stable fingerprint used for unsaved-change detection.
  String get fingerprint => [
        title.trim(),
        headline.trim(),
        message.trim(),
        cta.trim(),
        contact.trim(),
        language,
        template,
        size,
        background,
        logo,
        imagePosition,
        assetId ?? '',
      ].join('\u0001');

  List<String> validate() => [
        if (title.trim().isEmpty) 'Add a campaign title.',
        if (title.trim().length > PosterLimits.title)
          'Campaign title must be ${PosterLimits.title} characters or fewer.',
        if (headline.trim().isEmpty) 'Add a headline for the poster.',
        if (headline.trim().length > PosterLimits.headline)
          'Headline must be ${PosterLimits.headline} characters or fewer.',
        if (message.trim().length > PosterLimits.message)
          'Message must be ${PosterLimits.message} characters or fewer so it stays legible.',
        if (cta.trim().length > PosterLimits.cta)
          'Call to action must be ${PosterLimits.cta} characters or fewer.',
        if (contact.trim().length > PosterLimits.contact)
          'Contact must be ${PosterLimits.contact} characters or fewer.',
      ];

  /// Request body for managerCreateRecord / managerUpdateRecord.
  Map<String, dynamic> payload({Map<String, dynamic>? existing}) {
    final prior = existing == null ? const <String, dynamic>{} : mmMap(existing['data']);
    return {
      if (existing != null) 'revision': mmInt(existing['revision']),
      'title': title.trim(),
      'description': message.trim(),
      'data': {
        'category': 'poster',
        'language': language,
        'headline': headline.trim(),
        'cta': cta.trim(),
        if (mmText(prior['channel']).isNotEmpty) 'channel': prior['channel'],
        if (mmText(prior['scheduledAt']).isNotEmpty)
          'scheduledAt': prior['scheduledAt'],
        'posterTemplate': template,
        'posterSize': size,
        'posterBackground': background,
        'logoPlacement': logo,
        'posterContact': contact.trim(),
        'posterImagePosition': imagePosition,
        if (assetId != null)
          'assetId': assetId
        else if (mmText(prior['assetId']).isNotEmpty)
          'assetId': null,
      },
    };
  }
}

/// Detects the actual encoded format from magic bytes; extensions are not
/// trusted. Returns the MIME type or null when unsupported.
String? posterImageMime(Uint8List b) {
  if (b.length >= 8 &&
      b[0] == 0x89 &&
      b[1] == 0x50 &&
      b[2] == 0x4e &&
      b[3] == 0x47) {
    return 'image/png';
  }
  if (b.length >= 3 && b[0] == 0xff && b[1] == 0xd8 && b[2] == 0xff) {
    return 'image/jpeg';
  }
  if (b.length >= 12 &&
      String.fromCharCodes(b.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(b.sublist(8, 12)) == 'WEBP') {
    return 'image/webp';
  }
  return null;
}

/// Returns an explicit reason the image cannot be used, or null if valid.
String? posterImageProblem(Uint8List bytes, int width, int height) {
  if (bytes.isEmpty) return 'The selected file is empty.';
  if (bytes.length > PosterLimits.imageBytes) {
    return 'Image is larger than 8 MB. Choose a smaller file.';
  }
  if (posterImageMime(bytes) == null) {
    return 'Only PNG, JPG or WEBP images can be used.';
  }
  if (width > PosterLimits.imageMaxSide || height > PosterLimits.imageMaxSide) {
    return 'Image is $width x $height px. The maximum is ${PosterLimits.imageMaxSide} px on each side.';
  }
  if (width < PosterLimits.imageMinSide || height < PosterLimits.imageMinSide) {
    return 'Image is $width x $height px. Use at least ${PosterLimits.imageMinSide} px on each side so it prints sharply.';
  }
  return null;
}
