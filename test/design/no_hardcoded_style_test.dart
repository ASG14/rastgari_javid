import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// گارد طراحی: جلوگیری از برگشت مقادیر ثابت به ویجت‌ها.
///
/// این تست در پوشه‌های features و app و فایل main.dart دنبال موارد زیر می‌گردد:
/// - رنگ ثابت: Colors.xxx و Color(0x...)
/// - نوشته‌ی ثابت: TextStyle(...)  (باید از AppTypography استفاده شود)
/// - شعاع ثابت بین ۱ تا ۴۰ در BorderRadius.circular
/// - فاصله‌ی ثابت بین ۲ تا ۴۰ در EdgeInsets و SizedBox
///
/// مقادیر بزرگ‌تر از ۴۰ (اندازه‌ی آواتار، دکمه و ...) مجازند.
/// برای استثنای موردی، کنار همان خط عبارت design-allow بنویسید.
const _scanRoots = ['lib/features', 'lib/app', 'lib/main.dart'];

final _colorPattern = RegExp(r'\bColors\.\w+|\bColor\(0x');
final _textStylePattern = RegExp(r'\bTextStyle\(');
final _radiusPattern = RegExp(r'BorderRadius\.circular\((\d+(?:\.\d+)?)\)');
final _edgePattern = RegExp(r'EdgeInsets(?:Directional)?\.\w+\(');
final _sizedBoxPattern = RegExp(r'SizedBox\(');
final _numberPattern = RegExp(r'(?<![\w.])(\d+(?:\.\d+)?)(?![\w.])');
final _sizedDimensionPattern = RegExp(r'(?:height|width):\s*(\d+(?:\.\d+)?)');

bool _inRange(double value, double min, double max) =>
    value >= min && value <= max;

/// متن داخل پرانتز بازی که در [openIndex] شروع شده را برمی‌گرداند.
String _argsFrom(String source, int openIndex) {
  var depth = 0;

  for (var i = openIndex; i < source.length; i++) {
    final char = source[i];

    if (char == '(') depth++;

    if (char == ')') {
      depth--;
      if (depth == 0) return source.substring(openIndex + 1, i);
    }
  }

  return '';
}

/// جایگزین کردن کامنت‌ها با فاصله، تا شماره‌ی خط‌ها حفظ شود.
String _blank(String text) => text.replaceAll(RegExp(r'[^\n]'), ' ');

String _stripComments(String source) {
  return source
      .replaceAllMapped(
        RegExp(r'/\*[\s\S]*?\*/'),
        (match) => _blank(match.group(0)!),
      )
      .replaceAllMapped(
        RegExp(r'//[^\n]*'),
        (match) => _blank(match.group(0)!),
      );
}

int _lineOf(String source, int offset) {
  return '\n'.allMatches(source.substring(0, offset)).length + 1;
}

List<File> _dartFiles() {
  final files = <File>[];

  for (final root in _scanRoots) {
    final type = FileSystemEntity.typeSync(root);

    if (type == FileSystemEntityType.file) {
      files.add(File(root));
    } else if (type == FileSystemEntityType.directory) {
      files.addAll(
        Directory(root)
            .listSync(recursive: true)
            .whereType<File>()
            .where((file) => file.path.endsWith('.dart')),
      );
    }
  }

  return files;
}

void main() {
  test('features and app use design tokens instead of literal styles', () {
    final violations = <String>[];

    for (final file in _dartFiles()) {
      final original = file.readAsStringSync();
      final source = _stripComments(original);
      final lines = original.split('\n');

      void report(int offset, String message) {
        final line = _lineOf(source, offset);
        final text = lines[line - 1];

        if (text.contains('design-allow')) return;

        violations.add('${file.path}:$line  $message');
      }

      for (final match in _colorPattern.allMatches(source)) {
        report(match.start, 'رنگ ثابت؛ از context.colors استفاده کنید.');
      }

      for (final match in _textStylePattern.allMatches(source)) {
        report(match.start, 'TextStyle ثابت؛ از AppTypography استفاده کنید.');
      }

      for (final match in _radiusPattern.allMatches(source)) {
        final value = double.parse(match.group(1)!);

        if (_inRange(value, 1, 40)) {
          report(match.start, 'شعاع ثابت؛ از AppRadius استفاده کنید.');
        }
      }

      for (final match in _edgePattern.allMatches(source)) {
        final args = _argsFrom(source, match.end - 1);

        for (final number in _numberPattern.allMatches(args)) {
          final value = double.parse(number.group(1)!);

          if (_inRange(value, 2, 40)) {
            report(match.start, 'فاصله‌ی ثابت؛ از AppSpacing استفاده کنید.');
            break;
          }
        }
      }

      for (final match in _sizedBoxPattern.allMatches(source)) {
        final args = _argsFrom(source, match.end - 1);

        for (final dimension in _sizedDimensionPattern.allMatches(args)) {
          final value = double.parse(dimension.group(1)!);

          if (_inRange(value, 2, 40)) {
            report(
              match.start,
              'فاصله‌ی ثابت در SizedBox؛ از AppSpacing استفاده کنید.',
            );
            break;
          }
        }
      }
    }

    expect(violations, isEmpty, reason: violations.join('\n'));
  });
}
