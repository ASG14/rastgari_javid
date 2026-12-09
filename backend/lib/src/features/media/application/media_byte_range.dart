/// Represents a valid HTTP byte range.
///
/// The end offset is exclusive, matching MediaStorage.read().
class MediaByteRange {
  const MediaByteRange({
    required this.start,
    required this.endExclusive,
  });

  final int start;
  final int endExclusive;

  /// Parses a single HTTP byte range.
  ///
  /// Returns null when the header is absent or invalid.
  /// Multiple ranges are intentionally unsupported.
  static MediaByteRange? parse(String? header, int totalSize) {
    if (header == null) return null;

    if (totalSize <= 0) return null;

    final match = RegExp(
      r'^bytes=(\d*)-(\d*)$',
      caseSensitive: false,
    ).firstMatch(header.trim());

    if (match == null) return null;

    final startText = match.group(1)!;
    final endText = match.group(2)!;

    if (startText.isEmpty && endText.isEmpty) {
      return null;
    }

    // Suffix range: bytes=-500
    if (startText.isEmpty) {
      final suffixLength = int.tryParse(endText);

      if (suffixLength == null || suffixLength <= 0) {
        return null;
      }

      final start = suffixLength >= totalSize ? 0 : totalSize - suffixLength;

      return MediaByteRange(
        start: start,
        endExclusive: totalSize,
      );
    }

    final start = int.tryParse(startText);

    if (start == null || start < 0 || start >= totalSize) {
      return null;
    }

    final endInclusive = endText.isEmpty
        ? totalSize - 1
        : int.tryParse(endText);

    if (endInclusive == null || endInclusive < start) {
      return null;
    }

    final boundedEnd = endInclusive >= totalSize ? totalSize - 1 : endInclusive;

    return MediaByteRange(
      start: start,
      endExclusive: boundedEnd + 1,
    );
  }
}
