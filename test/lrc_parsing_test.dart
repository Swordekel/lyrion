import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LRC Paste Parsing Tests', () {
    final regex = RegExp(r'^\s*\[(\d{1,2}):(\d{2})(?:\.(\d{2,3}))?\](.*)');

    test('Parses line with standard 2-digit millisecond timestamp', () {
      final line = '[00:18.38] Throwin\' petals like, "Do you love me or not?"';
      final match = regex.firstMatch(line.trim());
      
      expect(match, isNotNull);
      expect(match!.group(1), '00');
      expect(match.group(2), '18');
      expect(match.group(3), '38');
      expect(match.group(4)!.trim(), 'Throwin\' petals like, "Do you love me or not?"');
    });

    test('Parses line with 3-digit millisecond timestamp', () {
      final line = '[02:05.123] Hold on, hold on';
      final match = regex.firstMatch(line.trim());
      
      expect(match, isNotNull);
      expect(match!.group(1), '02');
      expect(match.group(2), '05');
      expect(match.group(3), '123');
      expect(match.group(4)!.trim(), 'Hold on, hold on');
    });

    test('Parses line with no milliseconds', () {
      final line = '[01:23] No milliseconds here';
      final match = regex.firstMatch(line.trim());
      
      expect(match, isNotNull);
      expect(match!.group(1), '01');
      expect(match.group(2), '23');
      expect(match.group(3), isNull);
      expect(match.group(4)!.trim(), 'No milliseconds here');
    });

    test('Parses single digit minute', () {
      final line = '[2:34.56] Single digit minute';
      final match = regex.firstMatch(line.trim());
      
      expect(match, isNotNull);
      expect(match!.group(1), '2');
      expect(match.group(2), '34');
      expect(match.group(3), '56');
      expect(match.group(4)!.trim(), 'Single digit minute');
    });

    test('Does not match normal text lines', () {
      final line = 'This is a normal lyric line without timestamp';
      final match = regex.firstMatch(line.trim());
      
      expect(match, isNull);
    });
  });
}
