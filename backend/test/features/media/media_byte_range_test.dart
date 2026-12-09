import 'package:backend/src/features/media/application/media_byte_range.dart';
import 'package:test/test.dart';

void main() {
  group('MediaByteRange.parse', () {
    const totalSize = 1000;

    test('returns null when range header is absent', () {
      expect(MediaByteRange.parse(null, totalSize), isNull);
    });

    test('parses a bounded range', () {
      final range = MediaByteRange.parse('bytes=100-199', totalSize);

      expect(range, isNotNull);
      expect(range!.start, 100);
      expect(range.endExclusive, 200);
    });

    test('parses an open-ended range', () {
      final range = MediaByteRange.parse('bytes=500-', totalSize);

      expect(range, isNotNull);
      expect(range!.start, 500);
      expect(range.endExclusive, 1000);
    });

    test('parses a suffix range', () {
      final range = MediaByteRange.parse('bytes=-200', totalSize);

      expect(range, isNotNull);
      expect(range!.start, 800);
      expect(range.endExclusive, 1000);
    });

    test('suffix longer than file returns the entire file', () {
      final range = MediaByteRange.parse('bytes=-2000', totalSize);

      expect(range, isNotNull);
      expect(range!.start, 0);
      expect(range.endExclusive, totalSize);
    });

    test('clamps end offset beyond file size', () {
      final range = MediaByteRange.parse('bytes=900-1500', totalSize);

      expect(range, isNotNull);
      expect(range!.start, 900);
      expect(range.endExclusive, totalSize);
    });

    test('accepts whitespace around header', () {
      final range = MediaByteRange.parse('  bytes=10-19  ', totalSize);

      expect(range, isNotNull);
      expect(range!.start, 10);
      expect(range.endExclusive, 20);
    });

    test('accepts case-insensitive bytes unit', () {
      final range = MediaByteRange.parse('BYTES=10-19', totalSize);

      expect(range, isNotNull);
      expect(range!.start, 10);
      expect(range.endExclusive, 20);
    });

    test('rejects a start offset beyond file size', () {
      expect(
        MediaByteRange.parse('bytes=1000-1200', totalSize),
        isNull,
      );
    });

    test('rejects an end offset smaller than start', () {
      expect(
        MediaByteRange.parse('bytes=200-100', totalSize),
        isNull,
      );
    });

    test('rejects zero-length suffix', () {
      expect(MediaByteRange.parse('bytes=-0', totalSize), isNull);
    });

    test('rejects an empty range', () {
      expect(MediaByteRange.parse('bytes=-', totalSize), isNull);
    });

    test('rejects multiple ranges', () {
      expect(
        MediaByteRange.parse('bytes=0-99,200-299', totalSize),
        isNull,
      );
    });

    test('rejects unsupported range units', () {
      expect(
        MediaByteRange.parse('items=0-99', totalSize),
        isNull,
      );
    });

    test('rejects non-numeric offsets', () {
      expect(
        MediaByteRange.parse('bytes=abc-def', totalSize),
        isNull,
      );
    });

    test('rejects ranges for an empty file', () {
      expect(MediaByteRange.parse('bytes=0-10', 0), isNull);
    });
  });
}
