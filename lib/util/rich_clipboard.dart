import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:win32/win32.dart' as win32;

/// Handled by MainActivity.kt on Android, and by rich_clipboard.cc on Linux
const richClipboardChannel = MethodChannel(
  'org.clintonveterinaryclinic.transcription.frontend/rich_clipboard',
);

/// Copies [html] for rich text editors, and [text] for everything else.
/// Only copies [text] on platforms that don't have this.
///
/// Throws a PlatformException if that doesn't work, for example because another
/// program is using the clipboard.
Future<void> copyRich({required String text, required String html}) async {
  switch (defaultTargetPlatform) {
    case TargetPlatform.windows:
      _copyOnWindows(text, html);
    case TargetPlatform.android || TargetPlatform.linux:
      await richClipboardChannel.invokeMethod<void>('copy', {
        'text': text,
        'html': html,
      });
    default:
      await Clipboard.setData(ClipboardData(text: text));
  }
}

/// [html] with the header that Windows needs, which says at which bytes it is.
/// See https://learn.microsoft.com/en-us/windows/win32/dataxchg/html-clipboard-format
@visibleForTesting
Uint8List toWindowsHtml(String html) {
  const before = '<html><body><!--StartFragment-->';
  const after = '<!--EndFragment--></body></html>';
  String header(int startHtml, int endHtml, int start, int end) {
    // Always the same length, so the header doesn't move what it's about
    String pad(int offset) => '$offset'.padLeft(10, '0');
    return 'Version:0.9\r\n'
        'StartHTML:${pad(startHtml)}\r\n'
        'EndHTML:${pad(endHtml)}\r\n'
        'StartFragment:${pad(start)}\r\n'
        'EndFragment:${pad(end)}\r\n';
  }

  final startHtml = header(0, 0, 0, 0).length;
  final start = startHtml + before.length;
  // In bytes, not characters
  final end = start + utf8.encode(html).length;
  final endHtml = end + after.length;
  return utf8.encode(
    '${header(startHtml, endHtml, start, end)}$before$html$after',
  );
}

void _copyOnWindows(String text, String html) {
  Never fail(String action, win32.WIN32_ERROR error) => throw PlatformException(
    code: 'clipboard',
    message: 'Unable to $action the clipboard: $error',
  );

  void set(int format, Uint8List bytes) {
    // With zeros at the end, which Windows needs for text
    final allocated = win32.GlobalAlloc(
      win32.GMEM_MOVEABLE | win32.GMEM_ZEROINIT,
      bytes.length + 2,
    );
    final memory = allocated.value;
    if (memory.address == 0) fail('get memory for', allocated.error);
    final locked = win32.GlobalLock(memory);
    if (locked.value == nullptr) {
      win32.GlobalFree(memory);
      fail('write to', locked.error);
    }
    locked.value.cast<Uint8>().asTypedList(bytes.length).setAll(0, bytes);
    win32.GlobalUnlock(memory);
    final result = win32.SetClipboardData(format, win32.HANDLE(memory));
    if (result.value.address == 0) {
      // Otherwise it belongs to Windows
      win32.GlobalFree(memory);
      fail('write to', result.error);
    }
  }

  final htmlFormat = using(
    (arena) => win32.RegisterClipboardFormat(
      win32.PCWSTR('HTML Format'.toNativeUtf16(allocator: arena)),
    ),
  );
  if (htmlFormat.value == 0) fail('use HTML in', htmlFormat.error);
  final opened = win32.OpenClipboard(win32.GetActiveWindow());
  if (!opened.value) fail('open', opened.error);
  try {
    final emptied = win32.EmptyClipboard();
    if (!emptied.value) fail('empty', emptied.error);
    set(htmlFormat.value, toWindowsHtml(html));
    // Windows programs expect these line endings
    final units = Uint16List.fromList(text.replaceAll('\n', '\r\n').codeUnits);
    set(win32.CF_UNICODETEXT, units.buffer.asUint8List());
  } finally {
    win32.CloseClipboard();
  }
}
