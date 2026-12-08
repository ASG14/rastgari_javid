import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// A single generated media variant.
class ProcessedMediaVariant {
  const ProcessedMediaVariant({
    required this.key,
    required this.bytes,
    required this.mimeType,
    required this.width,
    required this.height,
  });

  final String key;
  final Uint8List bytes;
  final String mimeType;
  final int width;
  final int height;
}

/// Result of processing an image.
class ProcessedMedia {
  const ProcessedMedia({
    required this.canonicalBytes,
    required this.mimeType,
    required this.width,
    required this.height,
    required this.variants,
  });

  final Uint8List canonicalBytes;
  final String mimeType;
  final int? width;
  final int? height;
  final List<ProcessedMediaVariant> variants;
}

/// Decodes and optimizes uploaded images.
class ImageMediaProcessor {
  const ImageMediaProcessor();

  static const int maxMasterDimension = 2048;
  static const int maxThumbnailDimension = 320;

  static const int maxDecodedPixels = 32 * 1024 * 1024;

  static const int masterQuality = 82;
  static const int thumbnailQuality = 76;

  /// Processes an image in a separate isolate.
  Future<ProcessedMedia> process({
    required Uint8List sourceBytes,
    required String originalMimeType,
  }) {
    return Isolate.run(
      () => _processImageBytes(
        sourceBytes,
        originalMimeType,
      ),
    );
  }
}

/// Runs inside the processing isolate.
ProcessedMedia _processImageBytes(
  Uint8List sourceBytes,
  String originalMimeType,
) {
  if (sourceBytes.isEmpty) {
    throw const FormatException('The uploaded image is empty.');
  }

  img.Decoder.defaultMaxPixels = ImageMediaProcessor.maxDecodedPixels;

  final decoder = img.findDecoderForData(sourceBytes);

  if (decoder == null) {
    throw const FormatException(
      'The uploaded file is not a supported image.',
    );
  }

  final info = decoder.startDecode(sourceBytes);

  if (info == null) {
    throw const FormatException(
      'The uploaded image could not be decoded.',
    );
  }

  if (info.width <= 0 || info.height <= 0) {
    throw const FormatException(
      'The uploaded image has invalid dimensions.',
    );
  }

  // Preserve animated images until animation-aware processing exists.
  if (info.numFrames > 1) {
    return ProcessedMedia(
      canonicalBytes: sourceBytes,
      mimeType: originalMimeType,
      width: info.width,
      height: info.height,
      variants: const [],
    );
  }

  final decoded = decoder.decode(
    sourceBytes,
    frame: 0,
  );

  if (decoded == null) {
    throw const FormatException(
      'The uploaded image could not be decoded.',
    );
  }

  final masterImage = _resizeToFit(
    decoded,
    ImageMediaProcessor.maxMasterDimension,
  );

  final masterBytes = Uint8List.fromList(
    img.encodeWebP(
      masterImage,
      lossless: false,
      quality: ImageMediaProcessor.masterQuality,
      method: 6,
    ),
  );

  if (masterBytes.isEmpty) {
    throw const FormatException(
      'The optimized image could not be encoded.',
    );
  }

  final thumbnailImage = _resizeToFit(
    masterImage,
    ImageMediaProcessor.maxThumbnailDimension,
  );

  final thumbnailBytes = Uint8List.fromList(
    img.encodeWebP(
      thumbnailImage,
      lossless: false,
      quality: ImageMediaProcessor.thumbnailQuality,
      method: 5,
    ),
  );

  if (thumbnailBytes.isEmpty) {
    throw const FormatException(
      'The image thumbnail could not be encoded.',
    );
  }

  return ProcessedMedia(
    canonicalBytes: masterBytes,
    mimeType: 'image/webp',
    width: masterImage.width,
    height: masterImage.height,
    variants: [
      ProcessedMediaVariant(
        key: 'thumbnail',
        bytes: thumbnailBytes,
        mimeType: 'image/webp',
        width: thumbnailImage.width,
        height: thumbnailImage.height,
      ),
    ],
  );
}

/// Resizes an image without enlarging it.
img.Image _resizeToFit(
  img.Image source,
  int maximumDimension,
) {
  final largestSide = source.width > source.height
      ? source.width
      : source.height;

  if (largestSide <= maximumDimension) {
    return source;
  }

  final scale = maximumDimension / largestSide;

  final targetWidth = (source.width * scale)
      .round()
      .clamp(1, maximumDimension)
      .toInt();

  final targetHeight = (source.height * scale)
      .round()
      .clamp(1, maximumDimension)
      .toInt();

  return img.copyResize(
    source,
    width: targetWidth,
    height: targetHeight,
  );
}
