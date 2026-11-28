import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Maximum UTF-8 byte length accepted by `CompanionCommand::TypeText`,
/// mirroring `MAX_TYPE_TEXT_BYTES` in `rust/src/text_entry.rs`.
const int maxTypeTextLength = 512;

/// Normalised pad and shell actions sent to a connected Caskade instance.
///
/// Action names mirror `crates/caskade-input` so the desktop/console shell can
/// feed them straight into its `InputService` action dispatcher.
enum PadAction {
  navUp('nav.up', 'Up'),
  navDown('nav.down', 'Down'),
  navLeft('nav.left', 'Left'),
  navRight('nav.right', 'Right'),
  confirm('confirm', 'Select (A)'),
  back('back', 'Back (B)'),
  quickLook('details', 'Quick look (X)'),
  search('search', 'Search (Y)'),
  menu('menu', 'Menu (Start)'),
  view('view', 'View (Select)'),
  tabPrev('tab.prev', 'Previous tab (LB)'),
  tabNext('tab.next', 'Next tab (RB)'),
  pagePrev('page.prev', 'Page up (LT)'),
  pageNext('page.next', 'Page down (RT)'),
  guide('guide', 'Guide');

  const PadAction(this.wireName, this.label);

  /// Identifier on the `caskade/sync/1` companion control wire protocol.
  final String wireName;
  final String label;
}

/// Top-level views the companion can jump the connected Caskade window to.
enum RemoteView {
  home('/', 'Home'),
  library('/library', 'Library'),
  collections('/collections', 'Collections'),
  store('/store', 'Store'),
  settings('/settings', 'Settings');

  const RemoteView(this.route, this.label);
  final String route;
  final String label;
}

/// Safe, UTF-8 bounded text-entry payload sent via `CompanionCommand::TypeText`.
@immutable
class TextEntryPayload {
  const TextEntryPayload({required this.text, this.submit = false});

  /// Constructs a safe [TextEntryPayload] by stripping unsafe control
  /// characters and capping the UTF-8 encoding to [maxBytes] bytes.
  factory TextEntryPayload.sanitised(
    String raw, {
    bool submit = false,
    int maxBytes = maxTypeTextLength,
  }) {
    return TextEntryPayload(
      text: clampToMaxBytes(raw, maxBytes: maxBytes),
      submit: submit,
    );
  }

  /// Hard UTF-8 byte cap shared with the Rust wire validator.
  static const int maxBytes = maxTypeTextLength;

  final String text;
  final bool submit;

  /// Returns `true` when [rune] is safe for desktop search / console-mode text
  /// entry (printable characters and normal spaces `0x20`).
  static bool isAllowedRune(int rune) {
    if (rune <= 0x1F) return false;
    if (rune >= 0x7F && rune <= 0x9F) return false;
    if (rune == 0x2028 || rune == 0x2029) return false;
    return true;
  }

  /// Returns the exact UTF-8 byte length of [value].
  static int utf8ByteLength(String value) => utf8.encode(value).length;

  /// Strips unsafe control characters while preserving normal spaces and
  /// printable Unicode characters.
  static String sanitise(String raw) {
    final buffer = StringBuffer();
    for (final rune in raw.runes) {
      if (isAllowedRune(rune)) {
        buffer.writeCharCode(rune);
      }
    }
    return buffer.toString();
  }

  /// Strips unsafe control characters and clamps the resulting string on a
  /// Unicode scalar boundary so its UTF-8 byte length never exceeds [maxBytes].
  static String clampToMaxBytes(
    String raw, {
    int maxBytes = maxTypeTextLength,
  }) {
    if (maxBytes <= 0) return '';
    final buffer = StringBuffer();
    var bytes = 0;
    for (final rune in raw.runes) {
      if (!isAllowedRune(rune)) continue;
      final runeBytes = _utf8BytesForRune(rune);
      if (bytes + runeBytes > maxBytes) break;
      buffer.writeCharCode(rune);
      bytes += runeBytes;
    }
    return buffer.toString();
  }

  static int _utf8BytesForRune(int rune) {
    if (rune <= 0x7F) return 1;
    if (rune <= 0x7FF) return 2;
    if (rune <= 0xFFFF) return 3;
    return 4;
  }

  /// Wire JSON map matching `CompanionCommand::TypeText { text, submit }`.
  Map<String, Object> toWireJson() => <String, Object>{
    'type': 'typeText',
    'text': text,
    'submit': submit,
  };

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is TextEntryPayload &&
            other.text == text &&
            other.submit == submit);
  }

  @override
  int get hashCode => Object.hash(text, submit);

  @override
  String toString() => 'TextEntryPayload(text: "$text", submit: $submit)';
}
