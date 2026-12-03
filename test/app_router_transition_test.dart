import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votebanker/app/routing/app_router.dart';

void main() {
  testWidgets('named routes render without fading through the app surface', (
    tester,
  ) async {
    late BuildContext routeContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            routeContext = context;
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    final route =
        AppRouter.onGenerateRoute(const RouteSettings(name: AppRoutes.about))
            as PageRouteBuilder<void>;
    const child = SizedBox.shrink();

    expect(route.transitionDuration, Duration.zero);
    expect(route.reverseTransitionDuration, Duration.zero);
    expect(
      route.transitionsBuilder(
        routeContext,
        const AlwaysStoppedAnimation<double>(0),
        const AlwaysStoppedAnimation<double>(0),
        child,
      ),
      same(child),
    );
  });
}
