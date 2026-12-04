import 'dart:convert';
import 'dart:typed_data';

/// A portable, branded text layout, not an AI-generated image. Draft exports
/// remain visibly marked so downloading cannot be mistaken for approval.
Uint8List marketingPosterSvg({
  required String headline,
  required String body,
  required String cta,
  required bool approved,
}) {
  String xml(String text) => const HtmlEscape(HtmlEscapeMode.element)
      .convert(text.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), ''));
  List<String> lines(String text, int width, int maximum) {
    final result = <String>[];
    var line = '';
    for (final word in text.trim().split(RegExp(r'\s+'))) {
      for (var offset = 0; offset < word.length; offset += width) {
        final part = word.substring(offset,
            offset + width < word.length ? offset + width : word.length);
        if (line.isNotEmpty && line.length + part.length + 1 > width) {
          result.add(line);
          line = '';
        }
        line = line.isEmpty ? part : '$line $part';
      }
    }
    if (line.isNotEmpty) result.add(line);
    if (result.length > maximum) {
      return [...result.take(maximum - 1), '${result[maximum - 1]}…'];
    }
    return result;
  }

  String textBlock(
          String text, int width, int count, int y, int size, String color) =>
      '<text x="72" y="$y" fill="$color" font-family="sans-serif" font-size="$size">'
      '${lines(text, width, count).asMap().entries.map((e) => '<tspan x="72" dy="${e.key == 0 ? 0 : size * 1.4}">${xml(e.value)}</tspan>').join()}'
      '</text>';
  return Uint8List.fromList(utf8.encode('''
<svg xmlns="http://www.w3.org/2000/svg" width="1080" height="1350" viewBox="0 0 1080 1350">
<rect width="1080" height="1350" fill="#123D32"/>
<rect x="72" y="152" width="120" height="8" fill="#39E58C"/>
<text x="72" y="112" fill="#39E58C" font-family="sans-serif" font-size="38" font-weight="bold">SERVICEPAY</text>
${textBlock(headline.isEmpty ? 'ServicePay' : headline, 27, 4, 310, 60, '#FFFFFF')}
${textBlock(body, 58, 6, 710, 28, '#BFE3D5')}
<rect x="72" y="1080" width="936" height="100" rx="24" fill="#39E58C"/>
${textBlock(cta, 47, 1, 1143, 32, '#123D32')}
<text x="72" y="1270" fill="#BFE3D5" font-family="sans-serif" font-size="24">${approved ? 'Approved content · Manual publication only' : 'DRAFT · NOT APPROVED FOR PUBLICATION'}</text>
</svg>'''));
}
