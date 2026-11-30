import 'package:flutter/material.dart';

/// Compact skip control shared by the mobile and web layouts.
///
/// Place it at the top-right of the scrolling page content. Do not put it in
/// the app bar, navigation bar, or footer, and do not pin it to the viewport.
class CircularSkipButton extends StatelessWidget {
  const CircularSkipButton({required this.onPressed, super.key});

  final VoidCallback? onPressed;

  static const Color background = Color(0xFF0866FF);
  static const double buttonWidth = 76;
  static const double buttonHeight = 44;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final size = buttonWidth;
    return Semantics(
      button: true,
      enabled: enabled,
      label: 'Skip',
      child: Material(
        color: enabled ? background : background.withValues(alpha: 0.45),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          hoverColor: Colors.white.withValues(alpha: 0.14),
          highlightColor: Colors.white.withValues(alpha: 0.18),
          splashColor: Colors.white.withValues(alpha: 0.24),
          child: SizedBox(
            width: size,
            height: buttonHeight,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.keyboard_double_arrow_right_rounded,
                  color: Colors.white,
                  size: 16,
                ),
                const SizedBox(width: 4),
                Text(
                  'Skip',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
