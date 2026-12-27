/// HID keyboard usages for a US layout.
library;

abstract final class HidKey {
  static const enter = 0x28, escape = 0x29, backspace = 0x2A, tab = 0x2B, space = 0x2C;
  static const capsLock = 0x39, delete = 0x4C;
  static const right = 0x4F, left = 0x50, down = 0x51, up = 0x52;
}

abstract final class Mod {
  static const ctrl = 0x01, shift = 0x02, alt = 0x04, gui = 0x08;
}

/// Key names accepted from AI agents.
final namedKeys = <String, int>{
  'enter': HidKey.enter, 'escape': HidKey.escape, 'backspace': HidKey.backspace, 'tab': HidKey.tab,
  'space': HidKey.space, 'capslock': HidKey.capsLock, 'insert': 0x49, 'home': 0x4A, 'pageup': 0x4B,
  'delete': HidKey.delete, 'end': 0x4D, 'pagedown': 0x4E,
  'right': HidKey.right, 'left': HidKey.left, 'down': HidKey.down, 'up': HidKey.up,
  for (var i = 0; i < 12; i++) 'f${i + 1}': 0x3A + i,
};

const _plain = "-=[]\\#;'`,./", _shifted = '_+{}|~:"~<>?';

/// Returns (modifier, usage), or null when a US keyboard cannot type [char].
(int, int)? keyFor(String char) {
  if (char.length != 1) return null;
  final c = char.codeUnitAt(0);
  if (c >= 0x61 && c <= 0x7A) return (0, 0x04 + c - 0x61);
  if (c >= 0x41 && c <= 0x5A) return (Mod.shift, 0x04 + c - 0x41);
  final digit = '1234567890'.indexOf(char);
  if (digit >= 0) return (0, 0x1E + digit);
  final symbol = '!@#\$%^&*()'.indexOf(char);
  if (symbol >= 0) return (Mod.shift, 0x1E + symbol);
  switch (char) {
    case ' ':
      return (0, HidKey.space);
    case '\n':
      return (0, HidKey.enter);
    case '\t':
      return (0, HidKey.tab);
    case '~':
      return (Mod.shift, 0x35);
  }
  // Usage 0x32 is the non-US key, so it never matches: '#' is handled above.
  final p = _plain.indexOf(char);
  if (p >= 0) return (0, 0x2D + p);
  final s = _shifted.indexOf(char);
  return s >= 0 ? (Mod.shift, 0x2D + s) : null;
}

List<int> keyboardReport([int modifiers = 0, Iterable<int> keys = const []]) {
  final k = keys.take(6).toList();
  return [modifiers, 0, ...k, ...List.filled(6 - k.length, 0)];
}
