/// Represents a media attachment belonging to a post.
class PostMedia {
  const PostMedia({
    required this.mediaAssetId,
    required this.mediaType,
    required this.mimeType,
    required this.variants,
    this.width,
    this.height,
    this.sortOrder = 0,
    this.altText,
  });

  final int mediaAssetId;
  final String mediaType;
  final String mimeType;
  final int? width;
  final int? height;
  final int sortOrder;
  final String? altText;
  final List<PostMediaVariant> variants;

  /// Returns the best available image URL for feed display.
  String get displayUrl {
    final thumbnail = variants.where((variant) => variant.key == 'thumbnail');

    if (mediaType == 'image' && thumbnail.isNotEmpty) {
      return thumbnail.first.url;
    }

    final master = variants.where((variant) => variant.key == 'master');

    if (master.isNotEmpty) {
      return master.first.url;
    }

    return '/media/$mediaAssetId';
  }

  factory PostMedia.fromJson(Map<String, dynamic> json) {
    final rawId = json['media_asset_id'];
    final rawVariants = json['variants'];

    if (rawId is! num || rawId < 1) {
      throw const FormatException('شناسه رسانه معتبر نیست.');
    }

    if (rawVariants != null && rawVariants is! List) {
      throw const FormatException('فهرست نسخه‌های رسانه معتبر نیست.');
    }

    final variants = (rawVariants as List? ?? const []).map((item) {
      if (item is! Map) {
        throw const FormatException(
          'اطلاعات یکی از نسخه‌های رسانه معتبر نیست.',
        );
      }

      return PostMediaVariant.fromJson(Map<String, dynamic>.from(item));
    }).toList();

    final mediaType = json['media_type'];
    final mimeType = json['mime_type'];

    if (mediaType is! String || mimeType is! String) {
      throw const FormatException('نوع رسانه معتبر نیست.');
    }

    return PostMedia(
      mediaAssetId: rawId.toInt(),
      mediaType: mediaType,
      mimeType: mimeType,
      width: _readNullableInt(json['width']),
      height: _readNullableInt(json['height']),
      sortOrder: _readInt(json['sort_order']),
      altText: json['alt_text'] is String ? json['alt_text'] as String : null,
      variants: variants,
    );
  }

  static int _readInt(dynamic value) {
    return value is num ? value.toInt() : 0;
  }

  static int? _readNullableInt(dynamic value) {
    return value is num ? value.toInt() : null;
  }
}

/// Represents a processed variant of a media attachment.
class PostMediaVariant {
  const PostMediaVariant({
    required this.key,
    required this.mimeType,
    required this.url,
    this.sizeBytes,
    this.width,
    this.height,
  });

  final String key;
  final String mimeType;
  final String url;
  final int? sizeBytes;
  final int? width;
  final int? height;

  factory PostMediaVariant.fromJson(Map<String, dynamic> json) {
    final key = json['key'];
    final mimeType = json['mime_type'];
    final url = json['url'];

    if (key is! String || mimeType is! String || url is! String) {
      throw const FormatException('اطلاعات نسخه رسانه معتبر نیست.');
    }

    return PostMediaVariant(
      key: key,
      mimeType: mimeType,
      url: url,
      sizeBytes: json['size_bytes'] is num
          ? (json['size_bytes'] as num).toInt()
          : null,
      width: json['width'] is num ? (json['width'] as num).toInt() : null,
      height: json['height'] is num ? (json['height'] as num).toInt() : null,
    );
  }
}
