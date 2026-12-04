import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:servicepay_app/admin/marketing_poster_export.dart';

void main() {
  test('exports a branded SVG layout with a visible draft warning', () {
    final svg = utf8.decode(marketingPosterSvg(
      headline: 'Barka da Sallah',
      body: 'ServicePay airtime and data.',
      cta: 'Open ServicePay',
      approved: false,
    ));
    expect(svg, contains('<svg xmlns="http://www.w3.org/2000/svg"'));
    expect(svg, contains('width="1080" height="1350"'));
    expect(svg, contains('#123D32'));
    expect(svg, contains('#39E58C'));
    expect(svg, contains('Barka da Sallah'));
    expect(svg, contains('DRAFT · NOT APPROVED FOR PUBLICATION'));
    expect(svg, isNot(contains('<script')));
  });

  test('escapes record text and strips invalid XML controls', () {
    final svg = utf8.decode(marketingPosterSvg(
      headline: '<script>alert(1)</script>',
      body: 'A & B\u0000',
      cta: '<image href="https://example.com">',
      approved: false,
    ));
    expect(svg, contains('&lt;script&gt;'));
    expect(svg, contains('A &amp; B'));
    expect(svg, isNot(contains('\u0000')));
    expect(svg, isNot(contains('<script')));
    expect(svg, isNot(contains('<image')));
  });

  test('approved layout remains manual publication only', () {
    final svg = utf8.decode(marketingPosterSvg(
      headline: 'Approved',
      body: 'Copy',
      cta: 'Read more',
      approved: true,
    ));
    expect(svg, contains('Approved content · Manual publication only'));
    expect(svg, isNot(contains('NOT APPROVED')));
  });

  test('bounds very long lines without dropping the draft warning', () {
    final svg = utf8.decode(marketingPosterSvg(
      headline: 'x' * 10000,
      body: 'word ' * 10000,
      cta: 'x' * 1000,
      approved: false,
    ));
    expect(svg.length, lessThan(5000));
    expect(svg, contains('…'));
    expect(svg, contains('NOT APPROVED FOR PUBLICATION'));
  });
}
