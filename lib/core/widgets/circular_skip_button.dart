import 'package:flutter/material.dart';

/// Pill-shaped Skip control shared by the mobile and web layouts.
///
/// The visual design (dark grey pill, white bold label, white skip icon on the
/// right) is fixed here so every screen stays consistent. Positioning is the
/// responsibility of the caller — prefer [SkipButtonOverlay] for card/form
/// screens so the button lands on the right side of the content on mobile and
/// next to the card on web.
class CircularSkipButton extends StatelessWidget {
  const CircularSkipButton({required this.onPressed, super.key});

  final VoidCallback? onPressed;

  /// Dark grey pill that stays clearly visible on light and dark backgrounds.
  static const Color background = Color(0xFF2B2F36);
  static const double buttonHeight = 44;
  static const double horizontalPadding = 20;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: 'Skip',
      child: Material(
        color: enabled ? background : background.withValues(alpha: 0.45),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(buttonHeight / 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonHeight / 2),
          ),
          hoverColor: Colors.white.withValues(alpha: 0.14),
          highlightColor: Colors.white.withValues(alpha: 0.18),
          splashColor: Colors.white.withValues(alpha: 0.24),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: horizontalPadding,
            ),
            child: SizedBox(
              height: buttonHeight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Skip',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.skip_next_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}