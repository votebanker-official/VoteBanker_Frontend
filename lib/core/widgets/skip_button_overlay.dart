import 'package:flutter/material.dart';

import '../utils/responsive.dart';
import 'circular_skip_button.dart';

/// Positions a [CircularSkipButton] relative to the page content.
///
/// * Mobile (narrow): the button sits at the BOTTOM-RIGHT of the actual page
///   content, near the bottom edge and slightly inset from the right edge. It
///   floats above the scrolling content and respects the SafeArea applied by
///   the caller.
/// * Web / desktop (wide): the button sits just to the RIGHT of the centered
///   card (with a small, balanced gap) and is vertically aligned with the
///   card's content area — never pinned to the far edge of the browser.
///
/// Wrap the page/card content with this widget at a bounded level (for example
/// around the scroll view inside an [Expanded]). [contentMaxWidth] must match
/// the max width used to constrain the centered card so the button can be
/// placed right next to it on web.
class SkipButtonOverlay extends StatelessWidget {
  const SkipButtonOverlay({
    required this.child,
    required this.onPressed,
    this.contentMaxWidth = AppBreakpoints.onboardingMaxWidth,
    this.mobileEdgeInset = 12,
    this.mobileBottomInset = 56,
    this.cardGap = 12,
    this.buttonKey,
    super.key,
  });

  final Widget child;
  final VoidCallback? onPressed;

  /// Optional key applied to the rendered [CircularSkipButton].
  final Key? buttonKey;

  /// Max width of the centered card content (web only).
  final double contentMaxWidth;

  /// Distance kept from the right screen edge on mobile.
  final double mobileEdgeInset;

  /// Distance kept from the bottom edge of the content on mobile. Larger
  /// values lift the button higher (e.g. roughly level with the Sign Up row).
  final double mobileBottomInset;

  /// Gap between the card and the button on web.
  final double cardGap;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    if (!enabled) return child;

    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.wide;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;

        if (constraints.hasBoundedHeight) {
          return _overlay(context, maxWidth, wide);
        }

        // Unbounded height (e.g. directly inside a scroll view): fall back to a
        // row layout so the button still lands on the right without needing a
        // bounded Stack. The content keeps the remaining width.
        return _rowFallback(wide);
      },
    );
  }

  Widget _overlay(BuildContext context, double maxWidth, bool wide) {
    if (!wide) {
      // Mobile: right side of the page content, lifted slightly up from
      // the bottom edge (roughly level with the Sign Up row) and inset from
      // the right edge. The button floats above the scrolling content and
      // stays fully on-screen.
      return Stack(
        children: [
          Positioned.fill(child: child),
          Positioned(
            right: mobileEdgeInset,
            bottom: mobileBottomInset,
            child: CircularSkipButton(
              key: buttonKey,
              onPressed: onPressed,
            ),
          ),
        ],
      );
    }

    // Web: place the button just to the right of the centered card.
    final cardWidth = maxWidth.clamp(0.0, contentMaxWidth);
    final cardRight = (maxWidth + cardWidth) / 2;
    final buttonWidth = CircularSkipButton.horizontalPadding * 2 + 96;
    final maxLeft = (maxWidth - mobileEdgeInset - buttonWidth)
        .clamp(0.0, double.infinity);
    final desiredLeft = cardRight + cardGap;
    // Keep the button on screen; fall back to the right edge if the card
    // already fills the viewport.
    final left = desiredLeft <= maxLeft ? desiredLeft : maxLeft;

    return Stack(
      children: [
        Positioned.fill(child: child),
        Positioned(
          top: 0,
          bottom: 0,
          left: left,
          child: Center(
            child: CircularSkipButton(
              key: buttonKey,
              onPressed: onPressed,
            ),
          ),
        ),
      ],
    );
  }

  Widget _rowFallback(bool wide) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(child: child),
          SizedBox(width: cardGap),
          Padding(
            padding: EdgeInsets.only(right: mobileEdgeInset),
            child: CircularSkipButton(
              key: buttonKey,
              onPressed: onPressed,
            ),
          ),
        ],
      ),
    );
  }
}