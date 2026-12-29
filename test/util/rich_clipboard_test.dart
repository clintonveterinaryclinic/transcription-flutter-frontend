import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/util/rich_clipboard.dart';

void main() {
  test('says at which bytes the HTML is on Windows', () {
    for (final html in [
      '<b>120</b>',
      // More bytes than characters
      '<b>39 °C – é 🐌</b>',
      '<b>${'long' * 5000}</b>',
    ]) {
      final bytes = toWindowsHtml(html);
      final header = latin1.decode(bytes);
      String between(String from, String to) {
        int offset(String name) =>
            int.parse(RegExp('$name:(\\d+)').firstMatch(header)![1]!);
        return utf8.decode(bytes.sublist(offset(from), offset(to)));
      }

      expect(between('StartFragment', 'EndFragment'), html);
      expect(
        between('StartHTML', 'EndHTML'),
        '<html><body><!--StartFragment-->$html<!--EndFragment--></body></html>',
      );
      expect(
        bytes.length,
        int.parse(header.split('EndHTML:')[1].split('\r')[0]),
      );
    }
  });

  testWidgets('only copies the text where HTML isn\'t supported', (
    tester,
  ) async {
    Object? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') copied = call.arguments;
        return null;
      },
    );
    await copyRich(text: 'Rate: 120', html: '<b>120</b>');
    expect(copied, {'text': 'Rate: 120'});
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
}
