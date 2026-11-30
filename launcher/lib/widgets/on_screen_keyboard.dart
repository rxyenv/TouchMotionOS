import 'package:flutter/material.dart';

import 'focusable_tap.dart';

/// Text entry with a controller, including ASCII punctuation.
class OnScreenKeyboard extends StatefulWidget {
  const OnScreenKeyboard({
    super.key,
    required this.onCharacter,
    required this.onBackspace,
    this.enabled = true,
    this.firstKeyFocus,
    this.autofocus = false,
  });

  final ValueChanged<String> onCharacter;
  final VoidCallback onBackspace;
  final bool enabled;
  final FocusNode? firstKeyFocus;
  final bool autofocus;

  @override
  State<OnScreenKeyboard> createState() => _OnScreenKeyboardState();
}

class _OnScreenKeyboardState extends State<OnScreenKeyboard> {
  bool _uppercase = false;
  bool _symbols = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final keyWidth = constraints.maxWidth / 10;
      final rows = _symbols
          ? ['!@#\$%^&*()', '-_=+[]{}', ''';:,.?/'"''', r'\|<>`~']
          : ['1234567890', 'QWERTYUIOP', 'ASDFGHJKL', 'ZXCVBNM'];
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final character in row.characters)
                    SizedBox(
                      width: keyWidth,
                      child: _key(
                        _uppercase || _symbols
                            ? character
                            : character.toLowerCase(),
                        () => widget.onCharacter(
                          _uppercase || _symbols
                              ? character
                              : character.toLowerCase(),
                        ),
                        first: character == rows.first[0],
                      ),
                    ),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: _key(
                  _uppercase ? 'abc' : 'ABC',
                  () => setState(() => _uppercase = !_uppercase),
                ),
              ),
              Expanded(
                child: _key(
                  _symbols ? 'Letters' : '!@#',
                  () => setState(() => _symbols = !_symbols),
                ),
              ),
              Expanded(
                flex: 3,
                child: _key('Space', () => widget.onCharacter(' ')),
              ),
              Expanded(child: _key('⌫', widget.onBackspace)),
            ],
          ),
        ],
      );
    },
  );

  Widget _key(String label, VoidCallback action, {bool first = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: FocusableTap(
          focusNode: first ? widget.firstKeyFocus : null,
          autofocus: first && widget.autofocus,
          borderRadius: BorderRadius.circular(10),
          onTap: widget.enabled ? action : null,
          child: Container(
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFF2E7FA),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.black.withValues(alpha: 0.12)),
            ),
            child: Text(
              label,
              style: const TextStyle(
                color: Color(0xFF1C1C1E),
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      );
}
