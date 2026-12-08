import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/routing/app_router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/circular_skip_button.dart';
import '../../../core/widgets/language_selector.dart';
import '../../../core/widgets/theme_toggle.dart';
import '../voter_support/voter_support_booking.dart';
import '../voter_support/voter_support_booking_service.dart';

class VoterSupportAssistantScreen extends StatefulWidget {
  const VoterSupportAssistantScreen({this.bookingService, super.key});

  final VoterSupportBookingService? bookingService;

  @override
  State<VoterSupportAssistantScreen> createState() =>
      _VoterSupportAssistantScreenState();
}

String _newIdempotencyKey() {
  final random = math.Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex =
      bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
      '${hex.substring(20)}';
}

class _VoterSupportAssistantScreenState
    extends State<VoterSupportAssistantScreen> {
  late final String _idempotencyKey = _newIdempotencyKey();
  var _bookingInProgress = false;
  String? _bookingError;
  VoterSupportBooking? _createdBooking;
  var _navigatedAfterConfirmation = false;

  VoterSupportBookingService get _bookingService =>
      widget.bookingService ?? VoterSupportBookingService.instance;

  void _back(BuildContext context) {
    AppRouter.backTo(context, AppRoutes.campaignTemplates);
  }

  Future<void> _bookNow() async {
    if (_bookingInProgress) return;
    final existingBooking = _createdBooking;
    if (existingBooking != null) {
      await _showBookingConfirmation(existingBooking);
      return;
    }

    setState(() {
      _bookingInProgress = true;
      _bookingError = null;
    });

    try {
      final booking = await _bookingService.createBooking(
        idempotencyKey: _idempotencyKey,
      );
      if (!mounted) return;
      setState(() {
        _createdBooking = booking;
        _bookingInProgress = false;
      });
      await _showBookingConfirmation(booking);
    } on VoterSupportBookingException catch (error) {
      if (!mounted) return;
      setState(() => _bookingError = _bookingErrorMessage(error.code));
    } finally {
      if (mounted && _bookingInProgress) {
        setState(() => _bookingInProgress = false);
      }
    }
  }

  Future<void> _showBookingConfirmation(VoterSupportBooking booking) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            key: const Key('voter-support-booking-confirmation'),
            icon: const Icon(
              Icons.check_circle,
              key: Key('voter-support-booking-success-icon'),
              color: Colors.green,
              size: 56,
            ),
            title: const Text(
              'Booking Confirmed!',
              textAlign: TextAlign.center,
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Your Personal Vote Banker booking has been successfully confirmed.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                SelectableText(
                  'Booking ID: ${booking.bookingId}',
                  key: const Key('voter-support-booking-id'),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
            actions: [
              TextButton(
                key: const Key('voter-support-booking-confirmation-ok'),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('OK'),
              ),
            ],
          ),
    );
    if (confirmed != true || !mounted || _navigatedAfterConfirmation) return;

    _navigatedAfterConfirmation = true;
    AppRouter.replace(context, AppRoutes.ready);
  }

  String _bookingErrorMessage(String code) {
    return switch (code) {
      'unauthorized' => 'Please sign in to create a booking.',
      'profile_details_required' =>
        'Add your name to your profile before booking this service.',
      'timeout' => 'The booking request timed out. Please try again.',
      'unreachable' || 'endpoint_unavailable' =>
        'Bookings are temporarily unavailable. Please try again later.',
      'booking_schema_unavailable' =>
        'Bookings are not available yet. Please contact support.',
      'booking_unavailable' =>
        'Bookings are temporarily unavailable. Please try again later.',
      'booking_save_failed' =>
        'The booking could not be saved. Please try again.',
      'booking_conflict' =>
        'A booking request is already being processed. Please try again.',
      'bad_response' => 'The booking could not be confirmed. Please try again.',
      _ => 'The booking could not be saved. Please try again.',
    };
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Scaffold(
          backgroundColor: context.palette.background,
          body: AppBackground(
            child: SafeArea(
              child: Column(
                children: [
                  _Header(
                    compact: constraints.maxWidth < AppBreakpoints.tablet,
                    onBack: () => _back(context),
                    onSkip: () => AppRouter.open(context, AppRoutes.ready),
                  ),
                  Expanded(
                    child: _Content(
                      onBookNow: _bookNow,
                      bookingInProgress: _bookingInProgress,
                      bookingError: _bookingError,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.compact,
    required this.onBack,
    required this.onSkip,
  });

  final bool compact;
  final VoidCallback onBack;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final narrowPhone = MediaQuery.sizeOf(context).width < 360;
    final controlGap = compact ? 4.0 : 6.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        narrowPhone ? 6 : 8,
        6,
        narrowPhone ? 6 : (compact ? 8 : 12),
        0,
      ),
      child: Row(
        children: [
          IconButton(
            key: const Key('voter-support-header-back'),
            tooltip: 'Back',
            onPressed: onBack,
            padding: EdgeInsets.zero,
            constraints: BoxConstraints.tightFor(
              width: narrowPhone ? 36 : 48,
              height: 48,
            ),
            icon: const Icon(Icons.arrow_back),
          ),
          const Spacer(),
          ThemeToggle(
            key: const Key('voter-support-header-theme'),
            diameter: narrowPhone ? 32 : (compact ? 36 : 48),
          ),
          SizedBox(width: controlGap),
          LanguageSelector(
            key: const Key('voter-support-header-language'),
            maxWidth: compact ? 112 : 168,
            compact: compact,
            horizontalPadding: compact ? 8 : null,
          ),
          SizedBox(width: controlGap),
          CircularSkipButton(
            key: const Key('voter-support-header-skip'),
            onPressed: onSkip,
          ),
        ],
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({
    required this.onBookNow,
    required this.bookingInProgress,
    required this.bookingError,
  });

  final VoidCallback onBookNow;
  final bool bookingInProgress;
  final String? bookingError;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final desktop = width >= AppBreakpoints.desktop;
        final tablet = width >= AppBreakpoints.tablet;
        final horizontalPadding = desktop ? 30.0 : (tablet ? 28.0 : 18.0);
        final robotSize = desktop ? 264.0 : (tablet ? 220.0 : 186.0);

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            14,
            horizontalPadding,
            28,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Hero(desktop: desktop, tablet: tablet, robotSize: robotSize),
                  const SizedBox(height: 14),
                  _Benefits(tablet: tablet),
                  const SizedBox(height: 14),
                  _PricePanel(),
                  const SizedBox(height: 18),
                  _BookNowButton(
                    onPressed: onBookNow,
                    bookingInProgress: bookingInProgress,
                  ),
                  if (bookingError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      bookingError!,
                      key: const Key('voter-support-booking-error'),
                      textAlign: TextAlign.center,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: palette.danger),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.desktop,
    required this.tablet,
    required this.robotSize,
  });

  final bool desktop;
  final bool tablet;
  final double robotSize;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final title = Text(
      'Personal Vote Banker',
      textAlign: desktop ? TextAlign.left : TextAlign.center,
      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
        color: palette.accent,
        fontWeight: FontWeight.w800,
        height: 1.08,
        fontSize: desktop ? 44 : (tablet ? 36 : 30),
      ),
    );
    final description = Text(
      'Your dedicated assistant to handle voter-related service requests, '
      'follow-ups and support.',
      textAlign: desktop ? TextAlign.left : TextAlign.center,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        color: palette.text,
        height: 1.35,
        fontSize: desktop ? 19 : (tablet ? 17 : 15),
      ),
    );
    final robot = SizedBox(
      width: robotSize,
      height: robotSize * 0.9,
      child: const _SupportRobotIllustration(),
    );

    if (desktop) {
      return Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [title, const SizedBox(height: 12), description],
            ),
          ),
          const SizedBox(width: 24),
          robot,
        ],
      );
    }

    if (tablet) {
      return Column(
        children: [
          title,
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 570),
            child: description,
          ),
          robot,
        ],
      );
    }

    return Column(
      children: [title, const SizedBox(height: 8), description, robot],
    );
  }
}

class _Benefits extends StatelessWidget {
  const _Benefits({required this.tablet});

  final bool tablet;

  static const _benefits = <({IconData icon, String title, String detail})>[
    (
      icon: Icons.headset_mic_outlined,
      title: 'Manage follow-ups',
      detail: 'Track and manage voter requests easily.',
    ),
    (
      icon: Icons.sync_rounded,
      title: 'Get regular updates',
      detail: 'Stay informed with the latest updates.',
    ),
    (
      icon: Icons.verified_user_outlined,
      title: 'Dedicated voter support',
      detail: 'Get expert assistance whenever you need.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final horizontal = tablet || MediaQuery.sizeOf(context).width >= 1100;
    return Container(
      padding: EdgeInsets.fromLTRB(
        horizontal ? 22 : 16,
        16,
        horizontal ? 22 : 16,
        18,
      ),
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: palette.border.withValues(alpha: 0.75)),
        boxShadow: [
          BoxShadow(
            color: palette.cardShadow.withValues(alpha: 0.18),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            'What You’ll Get?',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: palette.accent,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 14),
          if (horizontal)
            Row(
              children: [
                for (var index = 0; index < _benefits.length; index++) ...[
                  if (index > 0)
                    Container(
                      width: 1,
                      height: 96,
                      color: palette.border.withValues(alpha: 0.75),
                    ),
                  Expanded(child: _BenefitItem(benefit: _benefits[index])),
                ],
              ],
            )
          else
            Column(
              children: [
                for (final benefit in _benefits)
                  _BenefitItem(benefit: benefit, compact: true),
              ],
            ),
        ],
      ),
    );
  }
}

class _BenefitItem extends StatelessWidget {
  const _BenefitItem({required this.benefit, this.compact = false});

  final ({IconData icon, String title, String detail}) benefit;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final icon = Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: palette.accent.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: Icon(benefit.icon, color: palette.accent, size: 25),
    );
    final title = Text(
      benefit.title,
      textAlign: compact ? TextAlign.left : TextAlign.center,
      style: TextStyle(
        color: palette.text,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    );
    final detail = Text(
      benefit.detail,
      textAlign: compact ? TextAlign.left : TextAlign.center,
      style: TextStyle(color: palette.textMuted, fontSize: 12, height: 1.3),
    );

    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            icon,
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [title, const SizedBox(height: 3), detail],
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          icon,
          const SizedBox(height: 9),
          title,
          const SizedBox(height: 4),
          detail,
        ],
      ),
    );
  }
}

class _PricePanel extends StatelessWidget {
  const _PricePanel();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.border.withValues(alpha: 0.75)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Personal Vote Banker',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: palette.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Service price',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: palette.textMuted),
                ),
              ],
            ),
          ),
          Text(
            '₹15,000',
            key: const Key('voter-support-price'),
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: palette.accent,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _BookNowButton extends StatelessWidget {
  const _BookNowButton({
    required this.onPressed,
    required this.bookingInProgress,
  });

  final VoidCallback onPressed;
  final bool bookingInProgress;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SizedBox(
      height: 52,
      child: FilledButton.icon(
        key: const Key('voter-support-book-now'),
        onPressed: bookingInProgress ? null : onPressed,
        icon:
            bookingInProgress
                ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                : const Icon(Icons.event_available_outlined),
        label: Text(bookingInProgress ? 'Booking...' : 'Book Now'),
        style: FilledButton.styleFrom(
          backgroundColor: palette.accent,
          foregroundColor: Colors.white,
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
        ),
      ),
    );
  }
}

class _SupportRobotIllustration extends StatelessWidget {
  const _SupportRobotIllustration();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _RobotPainter(context.palette.accent));
  }
}

class _RobotPainter extends CustomPainter {
  const _RobotPainter(this.blue);

  final Color blue;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 240;
    canvas.save();
    canvas.scale(scale);
    final shadow = Paint()..color = blue.withValues(alpha: 0.10);
    canvas.drawOval(const Rect.fromLTWH(30, 204, 180, 22), shadow);

    final bodyPaint =
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFFFFFFFF), Color(0xFFDCEBFA)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ).createShader(const Rect.fromLTWH(50, 124, 140, 94));
    final body = RRect.fromRectAndRadius(
      const Rect.fromLTWH(50, 124, 140, 94),
      const Radius.circular(48),
    );
    canvas.drawRRect(body, bodyPaint);
    canvas.drawRRect(
      body,
      Paint()
        ..color = blue.withValues(alpha: 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(88, 123, 64, 18),
        const Radius.circular(9),
      ),
      Paint()..color = const Color(0xFFB8D5F2),
    );

    final head = RRect.fromRectAndRadius(
      const Rect.fromLTWH(42, 42, 156, 108),
      const Radius.circular(42),
    );
    canvas.drawRRect(head, bodyPaint);
    canvas.drawRRect(
      head,
      Paint()
        ..color = blue.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(58, 58, 124, 76),
        const Radius.circular(30),
      ),
      Paint()
        ..shader = LinearGradient(
          colors: [blue.withValues(alpha: 0.95), const Color(0xFF073F9F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(const Rect.fromLTWH(58, 58, 124, 76)),
    );

    final headset =
        Paint()
          ..color = const Color(0xFF7CCBFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8;
    canvas.drawArc(
      const Rect.fromLTWH(34, 24, 172, 142),
      math.pi * 1.08,
      math.pi * 0.84,
      false,
      headset,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(30, 77, 20, 42),
        const Radius.circular(10),
      ),
      Paint()..color = blue,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(190, 77, 20, 42),
        const Radius.circular(10),
      ),
      Paint()..color = blue,
    );

    final face =
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      const Rect.fromLTWH(82, 82, 18, 18),
      math.pi,
      math.pi,
      false,
      face,
    );
    canvas.drawArc(
      const Rect.fromLTWH(140, 82, 18, 18),
      math.pi,
      math.pi,
      false,
      face,
    );
    canvas.drawArc(
      const Rect.fromLTWH(96, 93, 48, 23),
      0.15,
      math.pi - 0.3,
      false,
      face,
    );

    canvas.drawCircle(
      const Offset(120, 171),
      21,
      Paint()..color = blue.withValues(alpha: 0.14),
    );
    canvas.drawCircle(
      const Offset(120, 171),
      17,
      Paint()..color = const Color(0xFF6AC6DE),
    );
    canvas.drawPath(
      Path()
        ..moveTo(108, 171)
        ..lineTo(116, 179)
        ..lineTo(132, 162),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final armPaint =
        Paint()
          ..color = const Color(0xFFB8D5F2)
          ..strokeWidth = 15
          ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(53, 155), const Offset(38, 187), armPaint);
    canvas.drawLine(const Offset(185, 153), const Offset(201, 178), armPaint);
    canvas.drawCircle(const Offset(38, 187), 9, Paint()..color = blue);
    canvas.drawCircle(const Offset(201, 178), 10, Paint()..color = blue);

    final antenna =
        Paint()
          ..color = const Color(0xFF64B8F4)
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(120, 43), const Offset(120, 24), antenna);
    canvas.drawCircle(const Offset(120, 19), 7, Paint()..color = blue);

    final spark =
        Paint()
          ..color = const Color(0xFF75C9F5)
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(218, 48), const Offset(225, 38), spark);
    canvas.drawLine(const Offset(226, 65), const Offset(237, 61), spark);
    canvas.drawLine(const Offset(216, 80), const Offset(225, 80), spark);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RobotPainter oldDelegate) =>
      oldDelegate.blue != blue;
}
