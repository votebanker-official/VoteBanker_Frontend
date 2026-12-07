import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votebanker/app/theme/app_colors.dart';
import 'package:votebanker/app/theme/app_theme.dart';

void main() {
  testWidgets(
    'global tap feedback uses a bounded ripple without a screen highlight',
    (tester) async {
      final theme = AppTheme.light();

      expect(theme.splashFactory, InkRipple.splashFactory);
      expect(theme.splashColor, AppPalette.light.text.withValues(alpha: 0.1));
      expect(theme.highlightColor, Colors.transparent);
    },
  );
}
