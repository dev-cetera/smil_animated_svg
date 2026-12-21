import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smil_animated_svg/smil_animated_svg.dart';
import 'package:smil_animated_svg/src/render/evaluator.dart';
import 'package:smil_animated_svg/src/render/svg_painter.dart';

const _red = Color(0xffff0000);
const _transparent = Color(0x00000000);

/// Paints [svg] at [position] into a 1:1 image of its viewBox and returns a
/// pixel reader.
Future<Color Function(int x, int y)> _render(
  String svg, {
  double position = 0.0,
}) async {
  final root = parseSvg(svg);
  final size = root.viewBox.size;
  final recorder = ui.PictureRecorder();
  AnimatedSvgPainter(
    root: root,
    cyclePeriodSeconds: root.naturalCyclePeriod.inMicroseconds / 1e6,
    position: position,
  ).paint(ui.Canvas(recorder), size);
  final image = await recorder
      .endRecording()
      .toImage(size.width.toInt(), size.height.toInt());
  final bytes = (await image.toByteData())!;
  final width = image.width;
  return (int x, int y) {
    final i = (y * width + x) * 4;
    return Color.fromARGB(
      bytes.getUint8(i + 3),
      bytes.getUint8(i),
      bytes.getUint8(i + 1),
      bytes.getUint8(i + 2),
    );
  };
}

String _svg(String body, {String rootAttributes = ''}) =>
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 20" '
    'width="20" height="20" $rootAttributes>$body</svg>';

void main() {
  group('parseSvg — root attributes and references', () {
    test('root presentation attributes are kept, viewport ones dropped', () {
      final root = parseSvg(_svg('', rootAttributes: 'fill="none"'));
      expect(root.attributes, {'fill': 'none'});
    });

    test('clipPath and mask are collected by id wherever they sit', () {
      final root = parseSvg(
        _svg('''
        <defs><clipPath id="c" clipPathUnits="userSpaceOnUse">
          <rect width="5" height="5"/></clipPath></defs>
        <mask id="m" maskUnits="userSpaceOnUse" x="1" y="2" width="3" height="4">
          <clipPath id="nested"><circle r="1"/></clipPath>
          <rect width="20" height="20" fill="#fff"/>
        </mask>
      '''),
      );
      expect(root.references.keys, containsAll(['c', 'm', 'nested']));
      expect(root.references['c'], isA<SvgClipPath>());
      final mask = root.references['m']! as SvgMask;
      expect(mask.region, const Rect.fromLTWH(1, 2, 3, 4));
      // The nested clipPath is a definition, not mask content.
      expect(mask.children, hasLength(1));
      // Region attributes describe the mask, they must not cascade.
      expect(mask.attributes.containsKey('width'), isFalse);
    });

    test('definition content inherits from the definition ancestors', () {
      final root = parseSvg(
        _svg(
          '<mask id="m"><path stroke="#fff" d="M0 0h1"/></mask>',
          rootAttributes: 'fill="none"',
        ),
      );
      expect(root.references['m']!.attributes['fill'], 'none');
    });
  });

  group('evaluateNode — discrete and number lists', () {
    test('discrete switches exactly on the key time', () {
      final shape = parseSvg(
        _svg('''
        <rect width="1" height="1"><animate attributeName="visibility"
          calcMode="discrete" dur="4s" keyTimes="0;.5;.75"
          values="visible;hidden;visible" repeatCount="indefinite"/></rect>
      '''),
      ).children.single;
      String at(double t) => evaluateNode(
            timeSeconds: t,
            baseTransform: shape.baseTransform,
            baseAttributes: shape.attributes,
            animations: shape.animations,
          ).attributes['visibility']!;
      expect(at(1.99), 'visible');
      expect(at(2.0), 'hidden');
      expect(at(2.99), 'hidden');
      expect(at(3.0), 'visible');
    });

    test('path data morphs number by number', () {
      final shape = parseSvg(
        _svg('''
        <path d="M0 0L10 0"><animate attributeName="d" dur="1s"
          values="M0 0L10 0;M0 10L10-10" repeatCount="indefinite"/></path>
      '''),
      ).children.single;
      final d = evaluateNode(
        timeSeconds: 0.5,
        baseTransform: shape.baseTransform,
        baseAttributes: shape.attributes,
        animations: shape.animations,
      ).attributes['d'];
      expect(d, 'M0 5L10 -5');
    });

    test('mismatched path skeletons step instead of morphing', () {
      final shape = parseSvg(
        _svg('''
        <path d="M0 0L10 0"><animate attributeName="d" dur="1s"
          values="M0 0L10 0;M0 0H10" repeatCount="indefinite"/></path>
      '''),
      ).children.single;
      final d = evaluateNode(
        timeSeconds: 0.5,
        baseTransform: shape.baseTransform,
        baseAttributes: shape.attributes,
        animations: shape.animations,
      ).attributes['d'];
      expect(d, 'M0 0H10');
    });
  });

  group('AnimatedSvgPainter — references and visibility', () {
    test('root fill="none" leaves stroke-only paths unfilled', () async {
      final pixel = await _render(
        _svg(
          '<path stroke="#f00" d="M2 2H18V18H2Z"/>',
          rootAttributes: 'fill="none"',
        ),
      );
      expect(pixel(10, 10), _transparent);
    });

    test('clip-path bounds the painted area', () async {
      final pixel = await _render(
        _svg('''
        <clipPath id="c"><rect width="10" height="20"/></clipPath>
        <rect width="20" height="20" fill="#f00" clip-path="url(#c)"/>
      '''),
      );
      expect(pixel(5, 10), _red);
      expect(pixel(15, 10), _transparent);
    });

    test('clip-rule="evenodd" cuts a hole', () async {
      final pixel = await _render(
        _svg('''
        <clipPath id="c"><path clip-rule="evenodd"
          d="M0 0H20V20H0Z M5 5H15V15H5Z"/></clipPath>
        <rect width="20" height="20" fill="#f00" clip-path="url(#c)"/>
      '''),
      );
      expect(pixel(2, 2), _red);
      expect(pixel(10, 10), _transparent);
    });

    test('fill-rule="evenodd" cuts a hole', () async {
      final pixel = await _render(
        _svg(
          '<path fill="#f00" fill-rule="evenodd" '
          'd="M0 0H20V20H0Z M5 5H15V15H5Z"/>',
        ),
      );
      expect(pixel(2, 2), _red);
      expect(pixel(10, 10), _transparent);
    });

    test('luminance mask: white keeps, black removes', () async {
      final pixel = await _render(
        _svg('''
        <mask id="m" maskUnits="userSpaceOnUse" x="0" y="0" width="20" height="20">
          <rect width="10" height="20" fill="#fff"/>
          <rect x="10" width="10" height="20" fill="#000"/>
        </mask>
        <g mask="url(#m)"><rect width="20" height="20" fill="#f00"/></g>
      '''),
      );
      expect(pixel(5, 10), _red);
      expect(pixel(15, 10), _transparent);
    });

    test('mask region clips the mask content', () async {
      final pixel = await _render(
        _svg('''
        <mask id="m" maskUnits="userSpaceOnUse" x="0" y="0" width="10" height="20">
          <rect width="20" height="20" fill="#fff"/>
        </mask>
        <rect width="20" height="20" fill="#f00" mask="url(#m)"/>
      '''),
      );
      expect(pixel(5, 10), _red);
      expect(pixel(15, 10), _transparent);
    });

    test('visibility is inherited and can be overridden', () async {
      final pixel = await _render(
        _svg('''
        <g visibility="hidden">
          <rect width="10" height="20" fill="#f00"/>
          <rect x="10" width="10" height="20" fill="#f00" visibility="visible"/>
        </g>
      '''),
      );
      expect(pixel(5, 10), _transparent);
      expect(pixel(15, 10), _red);
    });

    test('display="none" removes the whole subtree', () async {
      final pixel = await _render(
        _svg('''
        <g display="none">
          <rect width="20" height="20" fill="#f00" display="inline"/>
        </g>
      '''),
      );
      expect(pixel(10, 10), _transparent);
    });

    test('animated visibility follows the discrete timeline', () async {
      final svg = _svg('''
        <rect width="20" height="20" fill="#f00">
          <animate attributeName="visibility" calcMode="discrete" dur="1s"
            keyTimes="0;.5" values="visible;hidden" repeatCount="indefinite"/>
        </rect>
      ''');
      expect((await _render(svg, position: 0.25))(10, 10), _red);
      expect((await _render(svg, position: 0.75))(10, 10), _transparent);
    });
  });
}
