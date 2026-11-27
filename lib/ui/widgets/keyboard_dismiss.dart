import 'package:flutter/material.dart';

/// Rende la tastiera gestibile in tutta l'app:
/// - toccando fuori dai campi di testo la tastiera si chiude;
/// - sopra la tastiera compare un pulsante "Fine", perche' la tastiera
///   numerica dell'iPhone non ha il tasto invio.
///
/// Si applica una volta sola, in MaterialApp.builder.
class KeyboardDismiss extends StatelessWidget {
  final Widget child;

  const KeyboardDismiss({super.key, required this.child});

  void _close() => FocusManager.instance.primaryFocus?.unfocus();

  @override
  Widget build(BuildContext context) {
    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: _close,
      child: Stack(
        fit: StackFit.expand,
        children: [
          child,
          if (keyboardHeight > 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: keyboardHeight,
              child: Material(
                color: const Color(0xFFF3F4F6),
                elevation: 4,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _close,
                    child: const Text(
                      'Fine',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
