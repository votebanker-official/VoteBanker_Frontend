import 'package:flutter/material.dart';

import '../../../app/routing/app_routes.dart';
import '../../features/dashboard/widgets/dashboard_colors.dart';

class MobileBottomNav extends StatelessWidget {
  const MobileBottomNav({
    super.key,
    required this.colors,
    required this.onOpen,
    required this.currentRoute,
  });

  final DashboardColors colors;
  final ValueChanged<String> onOpen;
  final String? currentRoute;

  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.home, 'Home', AppRoutes.dashboard),
      (Icons.people_outline, 'Voters', AppRoutes.vrmRecords),
      (Icons.web_outlined, 'Website', AppRoutes.website),
      (Icons.campaign_outlined, 'Campaign', AppRoutes.campaignTemplates),
      (Icons.person_outline, 'Profile', AppRoutes.myPortfolio),
    ];
    final bar = colors.isDark ? const Color(0xFF0E1520) : Colors.white;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bar,
        boxShadow: [
          BoxShadow(
            color: colors.isDark
                ? const Color(0x66000000)
                : const Color(0x140F2744),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 68,
          child: Row(
            children: [
              for (var index = 0; index < items.length; index++)
                Expanded(
                  child: InkWell(
                    onTap: () => onOpen(items[index].$3),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          items[index].$1,
                          size: 22,
                          color: currentRoute == items[index].$3
                              ? colors.accent
                              : colors.muted,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          items[index].$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: currentRoute == items[index].$3
                                ? colors.accent
                                : colors.muted,
                            fontSize: 11,
                            fontWeight: currentRoute == items[index].$3
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Container(
                          width: currentRoute == items[index].$3 ? 18 : 0,
                          height: 2,
                          decoration: BoxDecoration(
                            color: colors.accent,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
