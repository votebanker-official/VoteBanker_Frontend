import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../app/localization/app_localizations.dart';
import '../../../app/routing/app_router.dart';
import '../../../core/constants/app_assets.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/profile_service.dart';
import '../../../core/widgets/language_selector.dart';
import '../../../core/widgets/mobile_bottom_nav.dart';
import '../../../core/widgets/theme_toggle.dart';
import '../../../core/utils/person_name.dart';
import '../../admin/admin_access.dart';
import '../../onboarding/state/onboarding_controller.dart';
import '../widgets/dashboard_colors.dart';
import '../widgets/dashboard_sidebar.dart';

class DashboardPlaceholderScreen extends StatefulWidget {
  const DashboardPlaceholderScreen({this.profileService, super.key});

  final ProfileService? profileService;

  @override
  State<DashboardPlaceholderScreen> createState() =>
      _DashboardPlaceholderScreenState();
}

class _DashboardPlaceholderScreenState
    extends State<DashboardPlaceholderScreen> {
  final _search = TextEditingController();
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  ProfileService get _profileService =>
      widget.profileService ?? ProfileService.instance;

  @override
  void initState() {
    super.initState();
    AdminAccess.instance.addListener(_onAdmin);
    ProfileService.instance.addProfilePhotoListener(_onProfilePhotoChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      AdminAccess.instance.reload();
      unawaited(_loadProfile());
    });
  }

  @override
  void dispose() {
    AdminAccess.instance.removeListener(_onAdmin);
    ProfileService.instance.removeProfilePhotoListener(_onProfilePhotoChanged);
    _search.dispose();
    super.dispose();
  }

  void _onAdmin() {
    if (mounted) setState(() {});
  }

  void _onProfilePhotoChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadProfile() async {
    final session = AuthService.instance.session;
    if (session == null || session.accessToken.isEmpty) return;

    Map<String, dynamic>? profile;
    try {
      profile = await _profileService.fetchProfileForPortfolio();
    } on ProfileServiceException catch (error) {
      debugPrint('Dashboard profile refresh failed: ${error.code}');
      return;
    }
    if (!mounted) return;
    final draft = OnboardingScope.of(context).draft;
    if (profile == null) {
      if (AuthService.instance.session != null &&
          !draft.photoPendingUpload &&
          !draft.photoRemoved) {
        draft
          ..photoBytes = null
          ..profilePhotoUrl = '';
        setState(() {});
      }
      return;
    }
    ProfileService.applyProfile(draft, profile);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = DashboardColors.of(context);
    final draft = OnboardingScope.of(context).draft;
    final savedPhotoUrl = draft.profilePhotoUrl.trim();
    final photoUrl =
        draft.photoPendingUpload || draft.photoRemoved
            ? ''
            : savedPhotoUrl.isNotEmpty
            ? savedPhotoUrl
            : AuthService.instance.session?.avatarUrl.trim() ?? '';
    final name = formatPersonName(draft.fullName);
    final greeting = name.isEmpty ? l10n.welcomeTitle : l10n.welcomeBack(name);
    final modules = _modules(l10n);
    final query = _search.text.trim().toLowerCase();
    final visible =
        query.isEmpty
            ? modules
            : modules
                .where(
                  (module) =>
                      module.title.toLowerCase().contains(query) ||
                      (module.subtitle ?? '').toLowerCase().contains(query),
                )
                .toList();

    Widget sidebar({VoidCallback? onNavigate}) {
      return DashboardSidebar(
        colors: colors,
        items: [
          for (final module in modules)
            if (module.route != AppRoutes.campaignTemplates) ...[
              if (module.icon == Icons.settings_outlined &&
                  AdminAccess.instance.showInSidebar)
                DashboardNavEntry(
                  icon: Icons.shield_outlined,
                  label: l10n.line('adminPanel'),
                  route: AppRoutes.admin,
                ),
              DashboardNavEntry(
                icon: module.icon,
                label: module.title,
                route: module.route,
              ),
            ],
        ],
        selectedRoute: AppRoutes.dashboard,
        onNavigate: onNavigate,
        footer: _SidebarFooter(
          colors: colors,
          name: name,
          role: draft.designation.trim(),
          photo: draft.photoBytes,
          onStart: () => AppRouter.open(context, AppRoutes.merchandise),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 960;
        if (!wide) {
          return _MobileDashboard(
            scaffoldKey: _scaffoldKey,
            colors: colors,
            greeting: name.isEmpty ? l10n.welcomeTitle : l10n.welcomeBack(name),
            subtitle: l10n.dashboardSubtitle,
            status: l10n.line('dashCampaignActive'),
            photo: draft.photoBytes,
            photoUrl: photoUrl,
            modules: modules,
            sidebar: sidebar,
            l10n: l10n,
          );
        }
        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: colors.page,
          drawer:
              wide
                  ? null
                  : Drawer(
                    backgroundColor: colors.sidebar,
                    child: SafeArea(
                      child: sidebar(
                        onNavigate: () => Navigator.of(context).pop(),
                      ),
                    ),
                  ),
          body: SafeArea(
            child: Row(
              children: [
                if (wide) SizedBox(width: 232, child: sidebar()),
                Expanded(
                  child: Column(
                    children: [
                      _TopBar(
                        colors: colors,
                        wide: wide,
                        photo: draft.photoBytes,
                        photoUrl: photoUrl,
                        search: _search,
                        onSearch: () => setState(() {}),
                        onMenu: () => _scaffoldKey.currentState?.openDrawer(),
                      ),
                      Expanded(
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1160),
                            child: ListView(
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              padding: EdgeInsets.fromLTRB(
                                wide ? 24 : 16,
                                16,
                                wide ? 24 : 16,
                                24,
                              ),
                              children: [
                                _WelcomeBanner(
                                  colors: colors,
                                  greeting: greeting,
                                  subtitle: l10n.dashboardSubtitle,
                                  status: l10n.line('dashCampaignActive'),
                                  photo: draft.photoBytes,
                                  photoUrl: photoUrl,
                                ),
                                const SizedBox(height: 16),
                                if (visible.isEmpty)
                                  Text(
                                    l10n.line('socialNoMatches'),
                                    style: TextStyle(color: colors.muted),
                                  )
                                else
                                  LayoutBuilder(
                                    builder: (context, grid) {
                                      final columns =
                                          grid.maxWidth >= 740
                                              ? 3
                                              : grid.maxWidth >= 520
                                              ? 2
                                              : 1;
                                      return GridView.builder(
                                        shrinkWrap: true,
                                        physics:
                                            const NeverScrollableScrollPhysics(),
                                        itemCount: visible.length,
                                        gridDelegate:
                                            SliverGridDelegateWithFixedCrossAxisCount(
                                              crossAxisCount: columns,
                                              mainAxisSpacing: 12,
                                              crossAxisSpacing: 12,
                                              mainAxisExtent: 92,
                                            ),
                                        itemBuilder: (context, index) {
                                          return _ModuleCard(
                                            colors: colors,
                                            module: visible[index],
                                          );
                                        },
                                      );
                                    },
                                  ),
                                const SizedBox(height: 16),
                                _Overview(colors: colors, l10n: l10n),
                                const SizedBox(height: 14),
                                _PromoBanner(
                                  colors: colors,
                                  narrow: constraints.maxWidth < 720,
                                  title: l10n.line('dashPromoTitle'),
                                  body: l10n.line('dashPromoBody'),
                                  action: l10n.line('dashStartCampaign'),
                                  onStart:
                                      () => AppRouter.open(
                                        context,
                                        AppRoutes.merchandise,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  List<_Module> _modules(AppLocalizations l10n) {
    return [
      _Module(
        Icons.person_outline,
        l10n.cardProfile,
        subtitle: l10n.line('dashPortfolioBody'),
        color: const Color(0xFF2563EB),
      ),
      _Module(
        Icons.share_outlined,
        l10n.line('smiNav'),
        subtitle: l10n.line('dashSocialBody'),
        color: const Color(0xFF2563EB),
        route: AppRoutes.socialIntegration,
      ),
      _Module(
        Icons.auto_awesome_outlined,
        l10n.cardContent,
        subtitle: l10n.line('dashContentBody'),
        color: const Color(0xFF7C3AED),
      ),
      _Module(
        Icons.groups_outlined,
        l10n.cardVrm,
        subtitle: l10n.line('dashVotersBody'),
        color: const Color(0xFF2563EB),
        route: AppRoutes.vrmRecords,
      ),
      _Module(
        Icons.group_outlined,
        l10n.cardTeam,
        subtitle: l10n.line('dashTeamBody'),
        color: const Color(0xFF3B82F6),
        route: AppRoutes.team,
      ),
      _Module(
        Icons.calendar_month_outlined,
        l10n.cardMarketplace,
        subtitle: l10n.line('dashCampaignBody'),
        color: const Color(0xFF10B981),
        route: AppRoutes.merchandise,
      ),
      _Module(
        Icons.account_balance_outlined,
        l10n.line('cardAdministrations'),
        subtitle: l10n.line('dashAdminBody'),
        color: const Color(0xFF2563EB),
        route: AppRoutes.administrations,
      ),
      _Module(
        Icons.settings_outlined,
        l10n.cardSettings,
        subtitle: l10n.line('dashSettingsBody'),
        color: const Color(0xFF64748B),
        route: AppRoutes.settings,
      ),
    ];
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.colors,
    required this.wide,
    required this.photo,
    required this.photoUrl,
    required this.search,
    required this.onSearch,
    required this.onMenu,
  });

  final DashboardColors colors;
  final bool wide;
  final Uint8List? photo;
  final String photoUrl;
  final TextEditingController search;
  final VoidCallback onSearch;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final searchField = TextField(
      controller: search,
      onChanged: (_) => onSearch(),
      style: TextStyle(color: colors.text, fontSize: 14),
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: colors.field,
        hintText: l10n.line('socialSearchHint'),
        hintStyle: TextStyle(color: colors.muted, fontSize: 14),
        prefixIcon: Icon(Icons.search, color: colors.accent, size: 20),
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: BorderSide(color: colors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: BorderSide(color: colors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: BorderSide(color: colors.accent, width: 1.4),
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.topBar,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(wide ? 16 : 8, 8, wide ? 16 : 8, 8),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 720;
            final brand = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipOval(
                  child: Image.asset(
                    AppAssets.logo,
                    width: 32,
                    height: 32,
                    fit: BoxFit.cover,
                    semanticLabel: l10n.appName,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    l10n.appName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.text,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            );
            if (wide) {
              return Row(
                children: [
                  Expanded(child: searchField),
                  const ThemeToggle(),
                  const SizedBox(width: 8),
                  const LanguageSelector(),
                  const SizedBox(width: 8),
                  Icon(Icons.notifications_none, color: colors.accent),
                  const SizedBox(width: 10),
                  _ProfileMenuButton(
                    colors: colors,
                    photo: photo,
                    photoUrl: photoUrl,
                  ),
                ],
              );
            }
            if (!compact) {
              return Row(
                children: [
                  IconButton(
                    tooltip: l10n.dashboard,
                    onPressed: onMenu,
                    icon: Icon(Icons.menu, color: colors.accent),
                  ),
                  Expanded(child: brand),
                  const SizedBox(width: 8),
                  SizedBox(width: 220, child: searchField),
                  const ThemeToggle(),
                  const SizedBox(width: 8),
                  const LanguageSelector(),
                  const SizedBox(width: 8),
                  _ProfileMenuButton(
                    colors: colors,
                    photo: photo,
                    photoUrl: photoUrl,
                  ),
                ],
              );
            }
            return Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: l10n.dashboard,
                      onPressed: onMenu,
                      icon: Icon(Icons.menu, color: colors.accent),
                    ),
                    Expanded(child: brand),
                    Icon(Icons.notifications_none, color: colors.accent),
                    const SizedBox(width: 8),
                    _ProfileMenuButton(
                      colors: colors,
                      photo: photo,
                      photoUrl: photoUrl,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: searchField),
                    const SizedBox(width: 8),
                    const ThemeToggle(),
                    const SizedBox(width: 8),
                    const LanguageSelector(),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

enum _ProfileMenuAction { profile, settings, logout }

class _ProfileMenuButton extends StatelessWidget {
  const _ProfileMenuButton({
    required this.colors,
    required this.photo,
    required this.photoUrl,
    this.outlined = false,
  });

  final DashboardColors colors;
  final Uint8List? photo;
  final String photoUrl;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final fallbackIcon = Icon(
      Icons.person,
      key: const Key('dashboard-profile-photo-fallback'),
      size: 18,
      color: colors.accent,
    );
    final imageProvider =
        photo == null ? _networkPhotoProvider(photoUrl) : MemoryImage(photo!);
    final avatar = CircleAvatar(
      radius: 16,
      backgroundColor: colors.accentSoft,
      child:
          imageProvider == null
              ? fallbackIcon
              : ClipOval(
                child: Image(
                  image: imageProvider,
                  key: const Key('dashboard-profile-photo'),
                  width: 32,
                  height: 32,
                  fit: BoxFit.cover,
                  frameBuilder: (
                    context,
                    child,
                    frame,
                    wasSynchronouslyLoaded,
                  ) {
                    if (wasSynchronouslyLoaded || frame != null) return child;
                    return fallbackIcon;
                  },
                  errorBuilder: (context, error, stackTrace) => fallbackIcon,
                ),
              ),
    );

    return PopupMenuButton<_ProfileMenuAction>(
      key: const Key('dashboard-profile-menu'),
      tooltip: 'Profile menu',
      onSelected: (action) => _selectProfileMenuAction(context, action),
      itemBuilder:
          (context) => [
            PopupMenuItem(
              value: _ProfileMenuAction.profile,
              child: _ProfileMenuItem(
                icon: Icons.person_outline,
                label: l10n.line('profileMenuTitle'),
              ),
            ),
            PopupMenuItem(
              value: _ProfileMenuAction.settings,
              child: _ProfileMenuItem(
                icon: Icons.settings_outlined,
                label: l10n.cardSettings,
              ),
            ),
            const PopupMenuDivider(),
            PopupMenuItem(
              value: _ProfileMenuAction.logout,
              child: _ProfileMenuItem(
                icon: Icons.logout,
                label: l10n.line('logout'),
                isDestructive: true,
              ),
            ),
          ],
      child:
          outlined
              ? Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color:
                        colors.isDark
                            ? const Color(0xFF334155)
                            : const Color(0xFFD6E2F0),
                  ),
                ),
                child: avatar,
              )
              : avatar,
    );
  }
}

ImageProvider<Object>? _networkPhotoProvider(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null ||
      uri.host.isEmpty ||
      (uri.scheme != 'https' && uri.scheme != 'http')) {
    return null;
  }
  return NetworkImage(uri.toString());
}

class _ProfileMenuItem extends StatelessWidget {
  const _ProfileMenuItem({
    required this.icon,
    required this.label,
    this.isDestructive = false,
  });

  final IconData icon;
  final String label;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final color = isDestructive ? const Color(0xFFDC2626) : null;
    return Row(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 12),
        Text(label, style: TextStyle(color: color)),
      ],
    );
  }
}

Future<void> _selectProfileMenuAction(
  BuildContext context,
  _ProfileMenuAction action,
) async {
  switch (action) {
    case _ProfileMenuAction.profile:
      AppRouter.open(context, AppRoutes.myPortfolio);
    case _ProfileMenuAction.settings:
      AppRouter.open(context, AppRoutes.settings);
    case _ProfileMenuAction.logout:
      final confirmed = await showDialog<bool>(
        context: context,
        builder:
            (dialogContext) => AlertDialog(
              content: Text(
                AppLocalizations.of(dialogContext).line('logoutConfirmation'),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(
                    AppLocalizations.of(dialogContext).line('cancelAction'),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFDC2626),
                  ),
                  child: Text(
                    AppLocalizations.of(dialogContext).line('logout'),
                  ),
                ),
              ],
            ),
      );
      if (confirmed != true) return;
      await AuthService.instance.signOut();
      if (!context.mounted) return;
      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil(AppRoutes.login, (route) => false);
  }
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({required this.colors, required this.module});

  final DashboardColors colors;
  final _Module module;

  @override
  Widget build(BuildContext context) {
    final iconColor =
        colors.isDark
            ? Color.lerp(module.color, Colors.white, 0.35)!
            : module.color;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        hoverColor: colors.accent.withValues(alpha: 0.07),
        onTap:
            module.route == null
                ? null
                : () => AppRouter.open(context, module.route!),
        child: Ink(
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.border),
            boxShadow: [
              BoxShadow(
                color: colors.shadow,
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(module.icon, color: iconColor, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        module.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.text,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        module.subtitle ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.muted,
                          fontSize: 12,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: colors.muted, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Module {
  const _Module(
    this.icon,
    this.title, {
    required this.color,
    this.subtitle,
    this.route,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? route;
  final Color color;
}

class _WelcomeBanner extends StatelessWidget {
  const _WelcomeBanner({
    required this.colors,
    required this.greeting,
    required this.subtitle,
    required this.status,
    required this.photo,
    required this.photoUrl,
  });

  final DashboardColors colors;
  final String greeting;
  final String subtitle;
  final String status;
  final Uint8List? photo;
  final String photoUrl;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors:
                colors.isDark
                    ? [const Color(0xFF12345A), const Color(0xFF0E7490)]
                    : const [
                      Color(0xFFEFF6FF),
                      Color(0xFFE0F2FE),
                      Color(0xFFFFF7ED),
                    ],
          ),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 18, wide ? 12 : 16, 18),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _WelcomeBackButton(colors: colors, compact: !wide),
                        SizedBox(width: wide ? 12 : 10),
                        Expanded(
                          child: Text(
                            greeting,
                            style: TextStyle(
                              color: colors.text,
                              fontSize: wide ? 28 : 22,
                              fontWeight: FontWeight.w800,
                              height: 1.15,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: colors.muted,
                        fontSize: 14,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        child: Text(
                          status,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (photo != null || photoUrl.trim().isNotEmpty) ...[
                const SizedBox(width: 12),
                _DashboardWelcomeAvatar(
                  colors: colors,
                  photo: photo,
                  photoUrl: photoUrl,
                  size: wide ? 120 : 72,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DashboardWelcomeAvatar extends StatelessWidget {
  const _DashboardWelcomeAvatar({
    required this.colors,
    required this.photo,
    required this.photoUrl,
    required this.size,
  });

  final DashboardColors colors;
  final Uint8List? photo;
  final String photoUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final provider =
        photo == null ? _networkPhotoProvider(photoUrl) : MemoryImage(photo!);
    final placeholder = Icon(
      Icons.person,
      key: const Key('dashboard-welcome-profile-photo-fallback'),
      size: size * 0.47,
      color: colors.accent,
    );

    return SizedBox(
      width: size,
      height: size,
      child: ClipOval(
        child: ColoredBox(
          color: colors.isDark ? const Color(0xFF1E293B) : Colors.white,
          child:
              provider == null
                  ? Center(child: placeholder)
                  : Image(
                    key: const Key('dashboard-welcome-profile-photo'),
                    image: provider,
                    width: size,
                    height: size,
                    fit: BoxFit.cover,
                    frameBuilder: (
                      context,
                      child,
                      frame,
                      wasSynchronouslyLoaded,
                    ) {
                      if (wasSynchronouslyLoaded || frame != null) {
                        return child;
                      }
                      return Center(child: placeholder);
                    },
                    errorBuilder: (context, error, stackTrace) {
                      return Center(child: placeholder);
                    },
                  ),
        ),
      ),
    );
  }
}

class _WelcomeBackButton extends StatelessWidget {
  const _WelcomeBackButton({required this.colors, required this.compact});

  final DashboardColors colors;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final size = compact ? 36.0 : 40.0;
    return IconButton(
      key: const Key('dashboard-welcome-back'),
      tooltip: l10n.back,
      onPressed: () => AppRouter.backFromDashboard(context),
      style: IconButton.styleFrom(
        backgroundColor: colors.accentSoft,
        foregroundColor: colors.accent,
        hoverColor: colors.accent.withValues(alpha: 0.16),
        highlightColor: colors.accent.withValues(alpha: 0.12),
        fixedSize: Size(size, size),
        minimumSize: Size(size, size),
        maximumSize: Size(size, size),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const CircleBorder(),
      ),
      icon: Icon(
        Icons.arrow_back,
        size: compact ? 18 : 20,
        color: colors.accent,
      ),
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.colors, required this.l10n});

  final DashboardColors colors;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final chartHeight = MediaQuery.sizeOf(context).width < 560 ? 108.0 : 144.0;
    final stats = [
      _Stat(
        l10n.line('dashTotalVoters'),
        '12,500',
        '12%',
        const Color(0xFF2563EB),
        Icons.groups,
      ),
      _Stat(
        l10n.line('dashEngaged'),
        '8,200',
        '15%',
        const Color(0xFF7C3AED),
        Icons.trending_up,
      ),
      _Stat(
        l10n.line('dashReach'),
        '2.5M',
        '20%',
        const Color(0xFF10B981),
        Icons.campaign,
      ),
      _Stat(
        l10n.line('dashEngagementRate'),
        '95%',
        '5%',
        const Color(0xFFF97316),
        Icons.emoji_events,
      ),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.insights_outlined, color: colors.accent, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.line('dashOverview'),
                    style: TextStyle(
                      color: colors.text,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.field,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: colors.border),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Text(
                      l10n.line('dashLast30'),
                      style: TextStyle(color: colors.muted, fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 720 ? 4 : 2;
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: stats.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    mainAxisExtent: constraints.maxWidth < 280 ? 104 : 88,
                  ),
                  itemBuilder:
                      (context, index) =>
                          _StatTile(colors: colors, stat: stats[index]),
                );
              },
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: chartHeight,
              child:
                  MediaQuery.sizeOf(context).width < 960
                      ? Stack(
                        fit: StackFit.expand,
                        children: [
                          CustomPaint(
                            painter: _ChartGridPainter(
                              colors.isDark
                                  ? colors.border
                                  : const Color(0xFFD7E3F0),
                              colors.muted,
                            ),
                          ),
                          CustomPaint(
                            painter: _ReachPainter(colors.accent, inset: 28),
                          ),
                        ],
                      )
                      : CustomPaint(painter: _ReachPainter(colors.accent)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat {
  const _Stat(this.label, this.value, this.change, this.color, this.icon);

  final String label;
  final String value;
  final String change;
  final Color color;
  final IconData icon;
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.colors, required this.stat});

  final DashboardColors colors;
  final _Stat stat;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: stat.color.withValues(alpha: colors.isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              stat.value,
              style: TextStyle(
                color: colors.text,
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
            ),
            Text(
              stat.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colors.muted, fontSize: 12),
            ),
            Text(
              '↑ ${stat.change}',
              style: TextStyle(
                color:
                    colors.isDark
                        ? const Color(0xFF4ADE80)
                        : const Color(0xFF10B981),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChartGridPainter extends CustomPainter {
  const _ChartGridPainter(this.grid, this.label);

  final Color grid;
  final Color label;

  @override
  void paint(Canvas canvas, Size size) {
    final paint =
        Paint()
          ..color = grid
          ..strokeWidth = 1;
    const marks = ['15K', '10K', '5K', '0'];
    for (var i = 0; i < marks.length; i++) {
      final y = size.height * (i / (marks.length - 1));
      canvas.drawLine(Offset(28, y), Offset(size.width, y), paint);
      final painter = TextPainter(
        text: TextSpan(
          text: marks[i],
          style: TextStyle(color: label, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 26);
      painter.paint(
        canvas,
        Offset(
          0,
          (y - painter.height / 2).clamp(0, size.height - painter.height),
        ),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ChartGridPainter oldDelegate) {
    return oldDelegate.grid != grid || oldDelegate.label != label;
  }
}

class _ReachPainter extends CustomPainter {
  const _ReachPainter(this.color, {this.inset = 0});

  final Color color;
  final double inset;

  @override
  void paint(Canvas canvas, Size size) {
    final line =
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round;
    final fill =
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0.2), color.withValues(alpha: 0)],
          ).createShader(Offset.zero & size);
    const points = [0.72, 0.64, 0.68, 0.52, 0.58, 0.4, 0.46, 0.28];
    final path = Path();
    final shape = Path();
    for (var i = 0; i < points.length; i++) {
      final x = inset + (size.width - inset) * (i / (points.length - 1));
      final y = size.height * points[i];
      if (i == 0) {
        path.moveTo(x, y);
        shape.moveTo(x, size.height);
        shape.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        shape.lineTo(x, y);
      }
    }
    shape.lineTo(size.width, size.height);
    shape.lineTo(inset, size.height);
    shape.close();
    canvas.drawPath(shape, fill);
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return oldDelegate is! _ReachPainter ||
        oldDelegate.color != color ||
        oldDelegate.inset != inset;
  }
}

class _PromoBanner extends StatelessWidget {
  const _PromoBanner({
    required this.colors,
    required this.narrow,
    required this.title,
    required this.body,
    required this.action,
    required this.onStart,
  });

  final DashboardColors colors;
  final bool narrow;
  final String title;
  final String body;
  final String action;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final announcementColor =
        colors.isDark ? colors.accent : const Color(0xFF2563EB);
    final copy = Row(
      children: [
        Icon(Icons.campaign_outlined, color: announcementColor),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: colors.text,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                body,
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 13,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final button = FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xFF2563EB),
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: const StadiumBorder(),
      ),
      onPressed: onStart,
      child: Text(action),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.isDark ? colors.cardAlt : const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(16),
        border: colors.isDark ? Border.all(color: colors.border) : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child:
            narrow
                ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    copy,
                    const SizedBox(height: 10),
                    Align(alignment: Alignment.centerRight, child: button),
                  ],
                )
                : Row(
                  children: [
                    Expanded(child: copy),
                    const SizedBox(width: 12),
                    button,
                  ],
                ),
      ),
    );
  }
}

class _SidebarFooter extends StatelessWidget {
  const _SidebarFooter({
    required this.colors,
    required this.name,
    required this.role,
    required this.photo,
    required this.onStart,
  });

  final DashboardColors colors;
  final String name;
  final String role;
  final Uint8List? photo;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Column(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.isDark ? colors.cardAlt : const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(16),
              border: colors.isDark ? Border.all(color: colors.border) : null,
            ),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.campaign,
                    color:
                        colors.isDark ? colors.accent : const Color(0xFF2563EB),
                    size: 20,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.line('dashGrowTitle'),
                    style: TextStyle(
                      color: colors.text,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.line('dashGrowBody'),
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: 12,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: onStart,
                    child: Text(l10n.line('dashGetStarted')),
                  ),
                ],
              ),
            ),
          ),
          if (name.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: colors.accentSoft,
                  backgroundImage: photo == null ? null : MemoryImage(photo!),
                  child:
                      photo == null
                          ? Icon(Icons.person, size: 16, color: colors.accent)
                          : null,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.text,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      if (role.isNotEmpty)
                        Text(
                          role,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: colors.muted, fontSize: 11),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MobileDashboard extends StatefulWidget {
  const _MobileDashboard({
    required this.scaffoldKey,
    required this.colors,
    required this.greeting,
    required this.subtitle,
    required this.status,
    required this.photo,
    required this.photoUrl,
    required this.modules,
    required this.sidebar,
    required this.l10n,
  });

  final GlobalKey<ScaffoldState> scaffoldKey;
  final DashboardColors colors;
  final String greeting;
  final String subtitle;
  final String status;
  final Uint8List? photo;
  final String photoUrl;
  final List<_Module> modules;
  final Widget Function({VoidCallback? onNavigate}) sidebar;
  final AppLocalizations l10n;

  @override
  State<_MobileDashboard> createState() => _MobileDashboardState();
}

class _MobileDashboardState extends State<_MobileDashboard> {
  String? _currentRoute = AppRoutes.dashboard;

  void _open(BuildContext context, String? route) {
    if (route == null || route == AppRoutes.dashboard) return;
    final current = ModalRoute.of(context)?.settings.name;
    if (current == route) return;
    if (mounted) setState(() => _currentRoute = route);
    AppRouter.open(context, route);
  }

  String? _routeFor(_Module module) {
    if (module.route != null) return module.route;
    if (module.icon == Icons.person_outline) return AppRoutes.myPortfolio;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: widget.scaffoldKey,
      backgroundColor: widget.colors.page,
      drawer: Drawer(
        backgroundColor: widget.colors.sidebar,
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close, color: widget.colors.text),
                ),
              ),
              Expanded(
                child: widget.sidebar(
                  onNavigate: () => Navigator.of(context).pop(),
                ),
              ),
              const Divider(height: 1),
              const Padding(
                padding: EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Row(
                  children: [
                    ThemeToggle(diameter: 40),
                    SizedBox(width: 8),
                    Flexible(child: LanguageSelector(compact: true)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  _MobileHeader(
                    colors: widget.colors,
                    photo: widget.photo,
                    photoUrl: widget.photoUrl,
                    onMenu: () => widget.scaffoldKey.currentState?.openDrawer(),
                    onBack: () => AppRouter.backFromDashboard(context),
                  ),
                  Expanded(
                    child: ListView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                      children: [
                        _MobileWelcome(
                          colors: widget.colors,
                          greeting: widget.greeting,
                          subtitle: widget.subtitle,
                          status: widget.status,
                          photo: widget.photo,
                          photoUrl: widget.photoUrl,
                        ),
                        const SizedBox(height: 22),
                        _SectionLabel(
                          colors: widget.colors,
                          title: 'Your Workspace',
                        ),
                        const SizedBox(height: 12),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: widget.modules.length,
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                mainAxisSpacing: 12,
                                crossAxisSpacing: 12,
                                mainAxisExtent: 76,
                              ),
                          itemBuilder: (context, index) {
                            final module = widget.modules[index];
                            return _MobileWorkspaceCard(
                              colors: widget.colors,
                              module: module,
                              tone:
                                  _workspaceTones[index %
                                      _workspaceTones.length],
                              onTap: () => _open(context, _routeFor(module)),
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                        _MobileEngageBanner(
                          colors: widget.colors,
                          message:
                              'Your campaign is active — keep your community engaged',
                          action: widget.l10n.line('dashStartCampaign'),
                          onStart: () => _open(context, AppRoutes.merchandise),
                        ),
                        const SizedBox(height: 22),
                        _MobileCampaignSection(
                          colors: widget.colors,
                          l10n: widget.l10n,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          MobileBottomNav(
            colors: widget.colors,
            onOpen: (route) => _open(context, route),
            currentRoute: _currentRoute,
          ),
        ],
      ),
    );
  }
}

const _workspaceTones = <Color>[
  Color(0xFF2563EB),
  Color(0xFF16A34A),
  Color(0xFF7C3AED),
  Color(0xFF7C3AED),
  Color(0xFF0D9488),
  Color(0xFF2563EB),
  Color(0xFF4F46E5),
  Color(0xFF64748B),
];

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.colors, required this.title});

  final DashboardColors colors;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: colors.accent,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.text,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
        ),
      ],
    );
  }
}

class _MobileHeader extends StatelessWidget {
  const _MobileHeader({
    required this.colors,
    required this.photo,
    required this.photoUrl,
    required this.onMenu,
    required this.onBack,
  });

  final DashboardColors colors;
  final Uint8List? photo;
  final String photoUrl;
  final VoidCallback onMenu;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  key: const Key('dashboard-menu-trigger'),
                  onTap: onMenu,
                  borderRadius: BorderRadius.circular(12),
                  child: Row(
                    children: [
                      ClipOval(
                        child: Image.asset(
                          AppAssets.logo,
                          width: 34,
                          height: 34,
                          fit: BoxFit.cover,
                          semanticLabel: l10n.appName,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.appName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.text,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    Icons.notifications_none,
                    color: colors.isDark ? Colors.white : colors.text,
                    size: 26,
                  ),
                  Positioned(
                    right: -1,
                    top: -1,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444),
                        shape: BoxShape.circle,
                        border: Border.all(color: colors.page, width: 1.4),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              _ProfileMenuButton(
                colors: colors,
                photo: photo,
                photoUrl: photoUrl,
                outlined: true,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              InkWell(
                key: const Key('dashboard-mobile-back'),
                onTap: onBack,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: colors.accentSoft,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color:
                          colors.isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFD6E2F0),
                      width: 1,
                    ),
                  ),
                  child: Icon(Icons.arrow_back, color: colors.accent, size: 20),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MobileWelcome extends StatelessWidget {
  const _MobileWelcome({
    required this.colors,
    required this.greeting,
    required this.subtitle,
    required this.status,
    required this.photo,
    required this.photoUrl,
  });

  final DashboardColors colors;
  final String greeting;
  final String subtitle;
  final String status;
  final Uint8List? photo;
  final String photoUrl;

  @override
  Widget build(BuildContext context) {
    final dark = colors.isDark;
    final heading = dark ? Colors.white : const Color(0xFF0E1726);
    final sub = dark ? const Color(0xFFE2E8F0) : const Color(0xFF3E5168);
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors:
                dark
                    ? const [
                      Color(0xFF1D4ED8),
                      Color(0xFF1E40AF),
                      Color(0xFF0B1F3A),
                    ]
                    : const [
                      Color(0xFFDCEBFF),
                      Color(0xFFEAF3FF),
                      Color(0xFFF7FBFF),
                    ],
          ),
        ),
        child: SizedBox(
          height: 158,
          child: Stack(
            children: [
              const Positioned.fill(
                child: CustomPaint(painter: _BannerArtPainter()),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 96, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      greeting,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: heading,
                        fontWeight: FontWeight.w800,
                        fontSize: 22,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: sub, fontSize: 13, height: 1.3),
                    ),
                    const Spacer(),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xFF16A34A),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.check_circle,
                              color: Colors.white,
                              size: 14,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                status,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                right: 18,
                top: 36,
                child: _DashboardWelcomeAvatar(
                  colors: colors,
                  photo: photo,
                  photoUrl: photoUrl,
                  size: 68,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BannerArtPainter extends CustomPainter {
  const _BannerArtPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final saffron =
        Paint()
          ..color = const Color(0xFFFF8A1E).withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 18
          ..strokeCap = StrokeCap.round;
    final white =
        Paint()
          ..color = Colors.white.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10
          ..strokeCap = StrokeCap.round;
    final green =
        Paint()
          ..color = const Color(0xFF1F9D55).withValues(alpha: 0.8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 16
          ..strokeCap = StrokeCap.round;
    final right = size.width - 8;
    canvas.drawLine(
      Offset(right - 70, 18),
      Offset(right + 10, size.height * 0.42),
      saffron,
    );
    canvas.drawLine(
      Offset(right - 54, 28),
      Offset(right + 16, size.height * 0.55),
      white,
    );
    canvas.drawLine(
      Offset(right - 40, 40),
      Offset(right + 8, size.height * 0.7),
      green,
    );
    final skyline =
        Paint()..color = const Color(0xFF1E3A8A).withValues(alpha: 0.18);
    final base = size.height - 8;
    for (final building in const [
      [0.46, 18.0, 10.0],
      [0.52, 28.0, 8.0],
      [0.58, 16.0, 14.0],
      [0.66, 34.0, 12.0],
      [0.74, 22.0, 16.0],
      [0.84, 40.0, 18.0],
    ]) {
      final x = size.width * building[0];
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, base - building[1], building[2], building[1]),
          const Radius.circular(2),
        ),
        skyline,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MobileWorkspaceCard extends StatelessWidget {
  const _MobileWorkspaceCard({
    required this.colors,
    required this.module,
    required this.tone,
    required this.onTap,
  });

  final DashboardColors colors;
  final _Module module;
  final Color tone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = module.route != null || module.icon == Icons.person_outline;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          decoration: BoxDecoration(
            color: colors.isDark ? const Color(0xFF121A27) : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color:
                  colors.isDark
                      ? const Color(0xFF243044)
                      : const Color(0xFFEDF2F7),
            ),
            boxShadow:
                colors.isDark
                    ? null
                    : const [
                      BoxShadow(
                        color: Color(0x120F2744),
                        blurRadius: 16,
                        offset: Offset(0, 6),
                      ),
                    ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: tone.withValues(alpha: colors.isDark ? 0.22 : 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox(
                    width: 36,
                    height: 36,
                    child: Icon(module.icon, size: 18, color: tone),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    module.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.text,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      height: 1.2,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right, size: 18, color: colors.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MobileEngageBanner extends StatelessWidget {
  const _MobileEngageBanner({
    required this.colors,
    required this.message,
    required this.action,
    required this.onStart,
  });

  final DashboardColors colors;
  final String message;
  final String action;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color:
            colors.isDark ? const Color(0xFF101826) : const Color(0xFFF3F8FF),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color:
              colors.isDark ? const Color(0xFF1F8A4C) : const Color(0xFFD7E7FA),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFFFFEDD5),
                shape: BoxShape.circle,
              ),
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Icon(Icons.campaign, color: Color(0xFFF97316), size: 22),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.text,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  height: 1.3,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: action,
              child: Material(
                color: colors.accent,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onStart,
                  child: const SizedBox(
                    width: 36,
                    height: 36,
                    child: Icon(
                      Icons.chevron_right,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MobileCampaignSection extends StatelessWidget {
  const _MobileCampaignSection({required this.colors, required this.l10n});

  final DashboardColors colors;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final stats = [
      _Stat(
        l10n.line('dashTotalVoters'),
        '12,500',
        '12%',
        const Color(0xFF3B82F6),
        Icons.groups,
      ),
      _Stat(
        l10n.line('dashEngaged'),
        '8,200',
        '15%',
        const Color(0xFF7C3AED),
        Icons.trending_up,
      ),
      _Stat(
        l10n.line('dashReach'),
        '2.5M',
        '20%',
        const Color(0xFF10B981),
        Icons.campaign,
      ),
      _Stat(
        l10n.line('dashEngagementRate'),
        '95%',
        '5%',
        const Color(0xFFF97316),
        Icons.emoji_events,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionLabel(colors: colors, title: l10n.line('dashOverview')),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: stats.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            mainAxisExtent: 112,
          ),
          itemBuilder:
              (context, index) =>
                  _MobileMetricCard(colors: colors, stat: stats[index]),
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: _SectionLabel(colors: colors, title: 'Campaign Activity'),
            ),
            const SizedBox(width: 8),
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.isDark ? const Color(0xFF172033) : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color:
                      colors.isDark
                          ? const Color(0xFF243044)
                          : const Color(0xFFE6EDF5),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.calendar_today, size: 12, color: colors.muted),
                    const SizedBox(width: 4),
                    Text(
                      l10n.line('dashLast30'),
                      style: TextStyle(color: colors.muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.isDark ? const Color(0xFF101826) : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color:
                  colors.isDark
                      ? const Color(0xFF243044)
                      : const Color(0xFFEDF2F7),
            ),
          ),
          child: const SizedBox(
            height: 168,
            child: Padding(
              padding: EdgeInsets.fromLTRB(8, 12, 12, 8),
              child: _MobileChart(),
            ),
          ),
        ),
      ],
    );
  }
}

class _MobileMetricCard extends StatelessWidget {
  const _MobileMetricCard({required this.colors, required this.stat});

  final DashboardColors colors;
  final _Stat stat;

  @override
  Widget build(BuildContext context) {
    final background =
        colors.isDark
            ? Color.alphaBlend(
              stat.color.withValues(alpha: 0.22),
              const Color(0xFF101826),
            )
            : Color.alphaBlend(
              stat.color.withValues(alpha: 0.14),
              Colors.white,
            );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(stat.icon, color: stat.color, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    stat.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.text,
                      fontWeight: FontWeight.w800,
                      fontSize: 20,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              stat.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colors.muted, fontSize: 12),
            ),
            const Spacer(),
            if (stat.change.isNotEmpty)
              Text(
                '↑ ${stat.change}',
                style: TextStyle(
                  color:
                      colors.isDark
                          ? const Color(0xFF4ADE80)
                          : const Color(0xFF16A34A),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MobileChart extends StatelessWidget {
  const _MobileChart();

  @override
  Widget build(BuildContext context) {
    final colors = DashboardColors.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(
          painter: _ChartGridPainter(
            colors.isDark ? const Color(0xFF243044) : const Color(0xFFE2E8F0),
            colors.muted,
          ),
        ),
        CustomPaint(painter: _ReachPainter(colors.accent, inset: 30)),
      ],
    );
  }
}
