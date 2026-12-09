import 'dart:typed_data';

import 'package:backend/src/features/media/application/image_media_processor.dart';
import 'package:image/image.dart' as img;
import 'package:test/test.dart';

void main() {
  const processor = ImageMediaProcessor();

  group('ImageMediaProcessor', () {
    test(
      'converts a static PNG to WebP and generates a thumbnail',
      () async {
        final sourceBytes = _createPng(
          width: 800,
          height: 400,
        );

        final result = await processor.process(
          sourceBytes: sourceBytes,
          originalMimeType: 'image/png',
        );

        expect(result.mimeType, 'image/webp');
        expect(result.canonicalBytes, isNotEmpty);
        expect(result.width, 800);
        expect(result.height, 400);

        final decodedMaster = img.decodeImage(result.canonicalBytes);

        expect(decodedMaster, isNotNull);
        expect(decodedMaster!.width, 800);
        expect(decodedMaster.height, 400);

        expect(result.variants, hasLength(1));

        final thumbnail = result.variants.single;

        expect(thumbnail.key, 'thumbnail');
        expect(thumbnail.mimeType, 'image/webp');
        expect(thumbnail.bytes, isNotEmpty);
        expect(thumbnail.width, 320);
        expect(thumbnail.height, 160);

        final decodedThumbnail = img.decodeImage(thumbnail.bytes);

        expect(decodedThumbnail, isNotNull);
        expect(decodedThumbnail!.width, 320);
        expect(decodedThumbnail.height, 160);
      },
    );

    test(
      'limits the master image to 2048 pixels and thumbnail to 320 pixels',
      () async {
        final sourceBytes = _createPng(
          width: 3000,
          height: 1500,
        );

        final result = await processor.process(
          sourceBytes: sourceBytes,
          originalMimeType: 'image/png',
        );

        expect(result.mimeType, 'image/webp');
        expect(result.width, 2048);
        expect(result.height, 1024);

        final decodedMaster = img.decodeImage(result.canonicalBytes);

        expect(decodedMaster, isNotNull);
        expect(decodedMaster!.width, lessThanOrEqualTo(2048));
        expect(decodedMaster.height, lessThanOrEqualTo(2048));

        final thumbnail = result.variants.single;

        expect(thumbnail.width, 320);
        expect(thumbnail.height, 160);
        expect(thumbnail.width, lessThanOrEqualTo(320));
        expect(thumbnail.height, lessThanOrEqualTo(320));
      },
    );

    test(
      'does not enlarge images smaller than the master limit',
      () async {
        final sourceBytes = _createPng(
          width: 160,
          height: 80,
        );

        final result = await processor.process(
          sourceBytes: sourceBytes,
          originalMimeType: 'image/png',
        );

        expect(result.width, 160);
        expect(result.height, 80);

        final decodedMaster = img.decodeImage(result.canonicalBytes);

        expect(decodedMaster, isNotNull);
        expect(decodedMaster!.width, 160);
        expect(decodedMaster.height, 80);

        final thumbnail = result.variants.single;

        expect(thumbnail.width, 160);
        expect(thumbnail.height, 80);
      },
    );

    test(
      'preserves animated GIF bytes and does not generate variants',
      () async {
        final sourceBytes = _createAnimatedGif();

        final decoder = img.findDecoderForData(sourceBytes);

        expect(decoder, isNotNull);

        final info = decoder!.startDecode(sourceBytes);

        expect(info, isNotNull);
        expect(info!.numFrames, greaterThan(1));

        final result = await processor.process(
          sourceBytes: sourceBytes,
          originalMimeType: 'image/gif',
        );

        expect(result.mimeType, 'image/gif');
        expect(result.width, 16);
        expect(result.height, 16);
        expect(result.canonicalBytes, orderedEquals(sourceBytes));
        expect(result.variants, isEmpty);
      },
    );

    test('throws FormatException for empty input', () async {
      await expectLater(
        processor.process(
          sourceBytes: Uint8List(0),
          originalMimeType: 'image/png',
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('throws FormatException for unsupported image data', () async {
      await expectLater(
        processor.process(
          sourceBytes: Uint8List.fromList([1, 2, 3, 4, 5]),
          originalMimeType: 'image/png',
        ),
        throwsA(isA<FormatException>()),
      );
    });
  });
}

Uint8List _createPng({
  required int width,
  required int height,
}) {
  final image = img.Image(
    width: width,
    height: height,
  );

  return Uint8List.fromList(
    img.encodePng(image),
  );
}

Uint8List _createAnimatedGif() {
  final firstFrame = img.Image(
    width: 16,
    height: 16,
  );

  final secondFrame = img.Image(
    width: 16,
    height: 16,
  );

  for (final pixel in secondFrame) {
    pixel
      ..r = 255
      ..g = 0
      ..b = 0;
  }

  final encoder = img.GifEncoder(
    repeat: 0,
  );

  encoder
    ..addFrame(firstFrame, duration: 10)
    ..addFrame(secondFrame, duration: 10);

  final bytes = encoder.finish();

  if (bytes == null || bytes.isEmpty) {
    throw StateError('Could not generate animated GIF test data.');
  }

  return Uint8List.fromList(bytes);
}
