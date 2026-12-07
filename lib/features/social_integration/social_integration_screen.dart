import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/routing/app_router.dart';
import '../../core/config/app_config.dart';
import '../../core/services/auth_browser.dart' as auth_browser;
import '../../core/services/auth_service.dart';
import '../../core/utils/person_name.dart';
import '../../features/onboarding/state/onboarding_controller.dart';
import '../dashboard/widgets/dashboard_colors.dart';
import '../dashboard/widgets/dashboard_sidebar.dart';
import 'social_integration_service.dart';
import 'social_platform_mark.dart';
import 'social_post_media.dart';

class SocialIntegrationScreen extends StatefulWidget {
  const SocialIntegrationScreen({
    super.key,
    this.service,
    this.picker,
    this.client,
  });

  final SocialIntegrationService? service;
  final ImagePicker? picker;
  final http.Client? client;

  @override
  State<SocialIntegrationScreen> createState() =>
      _SocialIntegrationScreenState();
}

class _SocialIntegrationScreenState extends State<SocialIntegrationScreen>
    with WidgetsBindingObserver {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  late final SocialIntegrationService _service =
      widget.service ?? SocialIntegrationService();
  late final http.Client _client = widget.client ?? http.Client();
  final _caption = TextEditingController();
  final _hashtag = TextEditingController();
  final _link = TextEditingController();
  final _whatsappRecipients = TextEditingController();

  SocialIntegrationStatus? _status;
  String? _error;
  String? _queryError; // Stores error from URL query params
  String? _queryErrorMsg; // Stores error message from URL query params
  bool _loading = true;
  bool _busy = false;
  bool _publishing = false;
  Set<String> _selectedPlatforms = {'facebook'};
  final List<String> _hashtags = [];
  SocialPostMedia? _media;
  Uint8List? _mediaPreviewBytes;
  bool _uploading = false;
  bool _advanced = false;
  bool _allowComments = true;
  final Map<String, String> _connectedAccounts = {};
  final Map<String, Map<String, String>> _connectedAccountDetails = {};
  ({String url, String mediaType})? _uploadedMedia;

  static const _captionLimit = 500;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _caption.addListener(() => setState(() {}));

    // Check query params for error/msg BEFORE clearing them
    if (kIsWeb) {
      final params = Uri.base.queryParameters;
      final error = params['error'];
      final msg = params['msg'];
      if (error != null) {
        _queryError = error;
        _queryErrorMsg = msg;
      }
    }

    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Handle initial route arguments (e.g., from pushNamed with arguments)
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map<String, dynamic>) {
      final status = args['status'] as String?;
      final socialStatus = args['social_status'] as String?;
      final error = args['error'] as String?;
      if (status != null || socialStatus != null || error != null) {
        _handleQueryParams(status, socialStatus, error);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _caption.dispose();
    _hashtag.dispose();
    _link.dispose();
    if (widget.client == null) _client.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _handleReturn();
    }
  }

  Future<void> _handleReturn() async {
    if (!kIsWeb) return;
    final params = Uri.base.queryParameters;
    final status = params['status'];
    final socialStatus = params['social_status'];
    final error = params['error'];
    await _handleQueryParams(status, socialStatus, error, params);
  }

  Future<void> _handleQueryParams(
    String? status,
    String? socialStatus,
    String? error, [
    Map<String, String>? queryParams,
  ]) async {
    final effectiveStatus = status ?? socialStatus;
    if (effectiveStatus == 'connected' ||
        effectiveStatus == 'cancelled' ||
        effectiveStatus == 'error' ||
        error != null) {
      if (!mounted) return;
      clearAuthQuery();

      // Clear query error when handling a status
      if (effectiveStatus != null || error != null) {
        setState(() {
          _queryError = null;
          _queryErrorMsg = null;
        });
      }

      await _loadConnectedAccounts();
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      if (effectiveStatus == 'connected') {
        // After loading accounts, verify we actually have connected accounts
        if (_connectedAccounts.isEmpty) {
          // Show persistent banner instead of just SnackBar
          setState(() {
            _queryError = 'no_account_found';
            _queryErrorMsg =
                'OAuth succeeded, but no account row was returned for userId=${AuthService.instance.session?.userId ?? 'unknown'}';
          });
          _notice(l10n.line('smiConnectedButNoAccount'));
        } else {
          _notice(l10n.line('smiConnected'));
        }
      } else if (effectiveStatus == 'cancelled') {
        _notice(l10n.line('socialCancelled'));
      } else if (effectiveStatus == 'error' || error == 'oauth_failed') {
        _notice(l10n.line('socialFailedConnect'));
      } else if (error == 'no_page_found') {
        _showNoPageFoundDialog(l10n);
      } else if (error == 'db_save_failed' || error == 'db_error') {
        final detail = queryParams?['detail'] ?? queryParams?['msg'] ?? '';
        _notice('${l10n.line('socialFailedConnect')}: $detail');
      }
    }
  }

  void _showNoPageFoundDialog(AppLocalizations l10n) {
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder:
          (context) => AlertDialog(
            title: Text(l10n.line('smiNoPageFoundTitle')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.line('smiNoPageFoundBody')),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.add),
                          label: Text(l10n.line('smiCreatePage')),
                          onPressed: () async {
                            final errorMessage = l10n.line('smiUnreachable');
                            Navigator.of(context).pop();
                            final opened = await launchUrl(
                              Uri.parse(
                                'https://www.facebook.com/pages/create',
                              ),
                              webOnlyWindowName: '_blank',
                            );
                            if (!opened && mounted) _notice(errorMessage);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          icon: const Icon(Icons.refresh),
                          label: Text(l10n.line('smiReconnectSelectPage')),
                          onPressed: () {
                            Navigator.of(context).pop();
                            _launchMetaConnect();
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = DashboardColors.of(context);
    final modules = dashboardSidebarItems(l10n);

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(child: Text(_error!));
    }

    final connectedFacebook = _connectedAccounts.containsKey('facebook');
    final connectedInstagram = _connectedAccounts.containsKey('instagram');
    final connectedWhatsapp =
        _status?.whatsapp.connected == true &&
        _status?.whatsapp.businessReady == true;

    Widget sidebar({VoidCallback? onNavigate}) {
      return DashboardSidebar(
        colors: colors,
        items: modules,
        selectedRoute: AppRoutes.socialIntegration,
        onNavigate: onNavigate,
      );
    }

    Widget pageContent(BuildContext context) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Hero(colors: colors, l10n: l10n, status: _status),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.line('smiConnectedAccounts'),
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.line('smiCreatePostHint'),
                  style: TextStyle(color: colors.muted),
                ),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final facebook = _AccountCard(
                      colors: colors,
                      title: 'Facebook',
                      connected: connectedFacebook,
                      accountName: _connectedAccounts['facebook'],
                      accountDetail: _connectedAccountDetails['facebook'],
                      detail: l10n
                          .line('smiFacebookPages')
                          .replaceAll('{count}', connectedFacebook ? '1' : '0')
                          .replaceAll(
                            'Pages',
                            connectedFacebook ? 'Page' : 'Pages',
                          ),
                      leading: Icon(Icons.facebook, color: colors.accent),
                      onOpen: () => _openAccount(l10n, 'facebook'),
                    );
                    final instagram = _AccountCard(
                      colors: colors,
                      title: 'Instagram',
                      connected: connectedInstagram,
                      accountName: _connectedAccounts['instagram'],
                      accountDetail: _connectedAccountDetails['instagram'],
                      detail: l10n
                          .line('smiInstagramAccounts')
                          .replaceAll(
                            '{count}',
                            connectedInstagram ? '1' : '0',
                          ),
                      leading: const SocialPlatformMark(platform: 'instagram'),
                      onOpen: () => _openAccount(l10n, 'instagram'),
                    );
                    final whatsapp = _AccountCard(
                      colors: colors,
                      title: 'WhatsApp',
                      connected: connectedWhatsapp,
                      detail: l10n.line(
                        connectedWhatsapp
                            ? 'smiWhatsappBusiness'
                            : 'smiWhatsappNotReady',
                      ),
                      leading: const SocialPlatformMark(platform: 'whatsapp'),
                      onOpen: () => AppNav.open(context, AppRoutes.social),
                    );
                    final columns =
                        constraints.maxWidth >= 900
                            ? 3
                            : constraints.maxWidth >= 600
                            ? 2
                            : 1;
                    final cardWidth =
                        (constraints.maxWidth - 12 * (columns - 1)) / columns;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final card in [facebook, instagram, whatsapp])
                          SizedBox(width: cardWidth, child: card),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 24),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 980;
                    final composer = _composer(l10n, colors);
                    final preview = _Preview(
                      colors: colors,
                      l10n: l10n,
                      platform: _selectedPlatforms.first,
                      caption: _caption.text,
                      hashtags: _hashtags,
                      mediaName: _media?.name,
                      mediaKind: _media?.kind,
                      mediaBytes: _mediaPreviewBytes,
                      name: _getPreviewName(_selectedPlatforms.first),
                      photo: _getPreviewPhoto(_selectedPlatforms.first),
                      onPlatform:
                          (value) => setState(() {
                            _selectedPlatforms = {value};
                          }),
                    );
                    if (!wide) {
                      return Column(
                        children: [
                          composer,
                          const SizedBox(height: 12),
                          preview,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: composer),
                        const SizedBox(width: 12),
                        Expanded(flex: 2, child: preview),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 980;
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
                if (wide) SizedBox(width: 248, child: sidebar()),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppBar(
                        automaticallyImplyLeading: false,
                        leading: IconButton(
                          tooltip: 'Back',
                          icon: const Icon(Icons.arrow_back),
                          onPressed: _navigateBack,
                        ),
                        title: Text(l10n.line('smiTitle')),
                        centerTitle: !wide,
                        actions: [
                          if (wide) ...[
                            IconButton(
                              icon: const Icon(Icons.refresh),
                              onPressed: _loadConnectedAccounts,
                              tooltip: l10n.line('smiRefresh'),
                            ),
                          ] else ...[
                            IconButton(
                              icon: const Icon(Icons.menu),
                              onPressed:
                                  () => _scaffoldKey.currentState?.openDrawer(),
                              tooltip: l10n.line('smiNav'),
                            ),
                          ],
                        ],
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          child: pageContent(context),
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

  Future<void> _navigateBack() async {
    final navigator = Navigator.of(context);
    if (!await navigator.maybePop() && mounted) {
      navigator.pushReplacementNamed(AppRoutes.dashboard);
    }
  }

  Future<void> _load() async {
    try {
      final hasOAuthReturn =
          kIsWeb &&
          (Uri.base.queryParameters.containsKey('status') ||
              Uri.base.queryParameters.containsKey('social_status') ||
              Uri.base.queryParameters.containsKey('error'));
      await _handleReturn();
      if (!hasOAuthReturn) await _loadConnectedAccounts();
    } catch (_) {
      if (mounted) {
        _notice(AppLocalizations.of(context).line('smiUnreachable'));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void clearAuthQuery() {
    if (kIsWeb) {
      auth_browser.clearAuthQuery();
    }
  }

  Future<void> _loadConnectedAccounts() async {
    final initialSession = AuthService.instance.session;
    if (initialSession == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final response = await _requestAccounts(initialSession);
      if (!mounted) return;
      if (response.statusCode == 401) {
        await AuthService.instance.clearSession();
        if (!mounted) return;
        _connectedAccounts.clear();
        _connectedAccountDetails.clear();
        _notice(AppLocalizations.of(context).line('smiSignIn'));
        return;
      }
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        if (body['success'] == true) {
          final rawAccounts = body['accounts'];
          final accounts = rawAccounts is List ? rawAccounts : const [];
          if (mounted) {
            setState(() {
              _connectedAccounts.clear();
              _connectedAccountDetails.clear();
              for (final acc in accounts) {
                if (acc is Map) {
                  final platform = acc['platform'] as String? ?? '';
                  final accountName = acc['account_name'] as String? ?? '';
                  final accountUsername =
                      acc['account_username'] as String? ?? '';
                  final hasToken = acc['has_token'] as bool? ?? false;
                  final connected = acc['connected'] as bool? ?? false;
                  if (platform.isNotEmpty && connected && hasToken) {
                    _connectedAccounts[platform] = accountName;
                    _connectedAccountDetails[platform] = {
                      'name': accountName,
                      'username': accountUsername,
                      'accountId': acc['account_id'] as String? ?? '',
                    };
                  }
                }
              }
            });
          }
        }
      }
    } catch (_) {
      if (mounted) {
        _notice(AppLocalizations.of(context).line('smiUnreachable'));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<http.Response> _requestAccounts(AuthSession session) async {
    Future<http.Response> request(AuthSession current) {
      return _client
          .get(
            Uri.parse(
              '${AppConfig.apiBaseUrl}/api/social/accounts/${Uri.encodeComponent(current.userId)}',
            ),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${current.accessToken}',
            },
          )
          .timeout(const Duration(seconds: 10));
    }

    var response = await request(session);
    if (response.statusCode != 401) return response;

    final refreshed = await AuthService.instance.refreshSession();
    final current = AuthService.instance.session;
    if (!refreshed || current == null || current.userId != session.userId) {
      return response;
    }
    response = await request(current);
    return response;
  }

  void _notice(String message) {
    void show() {
      if (!mounted || _scaffoldKey.currentState == null) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }

    if (_scaffoldKey.currentState == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => show());
    } else {
      show();
    }
  }

  String _failure(AppLocalizations l10n, String code) {
    switch (code) {
      case 'unauthorized':
        return l10n.line('smiSignIn');
      case 'unreachable':
        return l10n.line('smiUnreachable');
      case 'scheduling':
      case 'scheduling_not_configured':
        return l10n.line('smiScheduleUnsupported');
      case 'caption_ai_not_configured':
        return l10n.line('smiAiBody');
      default:
        return l10n.line('smiNotConfigured');
    }
  }

  Future<void> _save(String action, {DateTime? when}) async {
    final l10n = AppLocalizations.of(context);
    if (action == 'publish') {
      await _publishPost();
      return;
    }
    setState(() => _busy = true);
    try {
      await _service.savePost(
        action: action,
        platform: _selectedPlatforms.first,
        caption: _caption.text.trim(),
        hashtags: List<String>.from(_hashtags),
        mediaName: _media?.name,
        scheduledFor: when,
        allowComments: _allowComments,
        link: _link.text.trim(),
      );
      if (!mounted) return;
      _notice(
        action == 'schedule'
            ? l10n.line('smiScheduled')
            : l10n.line('smiDraftSaved'),
      );
    } on SocialIntegrationException catch (error) {
      if (!mounted) return;
      final code =
          action == 'schedule' && error.code == 'publishing_not_configured'
              ? 'scheduling'
              : error.code;
      _notice(_failure(l10n, code));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _publishPost() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _publishing = true);
    try {
      if (AuthService.instance.session == null) {
        _notice(l10n.line('smiSignIn'));
        return;
      }
      final userId = AuthService.instance.session!.userId;
      final token = AuthService.instance.session?.accessToken ?? '';

      final platforms = _selectedPublishPlatforms();
      if (platforms.isEmpty) {
        _notice(l10n.line('smiSelectPlatform'));
        return;
      }

      if (platforms.contains('instagram') &&
          (_media == null ||
              (_media!.kind != SocialMediaKind.image &&
                  _media!.kind != SocialMediaKind.video))) {
        _notice(l10n.line('smiInstagramNeedsImage'));
        return;
      }

      String? mediaUrl;
      String? mediaType;
      if (_media != null) {
        final bytes = _mediaPreviewBytes;
        if (bytes == null) {
          _notice(l10n.line('smiUploadFailed'));
          return;
        }
        try {
          final uploaded =
              _uploadedMedia ??
              await _uploadMedia(_media!, bytes, userId, token);
          mediaUrl = uploaded.url;
          mediaType = uploaded.mediaType;
        } catch (_) {
          if (!mounted) return;
          _notice(l10n.line('smiUploadFailed'));
          return;
        }
      }

      final response = await _client
          .post(
            Uri.parse('${AppConfig.apiBaseUrl}/api/social/publish'),
            headers: {
              'Content-Type': 'application/json',
              if (token.isNotEmpty) 'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'userId': userId,
              'platforms': platforms,
              'platform': platforms.isNotEmpty ? platforms.first : 'facebook',
              'caption': _caption.text.trim(),
              'hashtags': _hashtags,
              'mediaUrl': mediaUrl,
              'mediaType': mediaType,
              'whatsappRecipients': _whatsappRecipients.text.trim(),
            }),
          )
          .timeout(const Duration(seconds: 30));

      if (!mounted) return;

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final body = jsonDecode(response.body);
        if (body['success'] == true) {
          final results = body['results'] as Map<String, dynamic>? ?? {};
          final messages = <String>[];
          results.forEach((platform, result) {
            if (result is Map && result['success'] == true) {
              messages.add('$platform: Published');
            }
          });
          _notice(
            messages.isNotEmpty
                ? messages.join(' | ')
                : l10n.line('smiPublished'),
          );
          _caption.clear();
          _hashtags.clear();
          setState(() {
            _media = null;
            _mediaPreviewBytes = null;
            _uploadedMedia = null;
          });
        } else if (body['partial'] == true) {
          final results = body['results'] as Map<String, dynamic>? ?? {};
          final messages = <String>[];
          results.forEach((platform, result) {
            if (result is Map && result['success'] == true) {
              messages.add('$platform: Published (${result['id']})');
            } else if (result is Map) {
              messages.add('$platform: ${result['error'] ?? 'Failed'}');
            }
          });
          _notice(messages.join('\n'));
          _caption.clear();
          _hashtags.clear();
          setState(() {
            _media = null;
            _mediaPreviewBytes = null;
            _uploadedMedia = null;
          });
        } else {
          final error = body['error'] as String?;
          _notice(
            error == null
                ? l10n.line('smiPublishFailed')
                : _failure(l10n, error),
          );
        }
      } else {
        final decoded = jsonDecode(response.body);
        final error =
            decoded is Map<String, dynamic>
                ? decoded['error'] as String?
                : null;
        _notice(
          error == null ? l10n.line('smiPublishFailed') : _failure(l10n, error),
        );
      }
    } catch (_) {
      if (!mounted) return;
      _notice(l10n.line('smiPublishFailed'));
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  Future<({String url, String mediaType})> _uploadMedia(
    SocialPostMedia media,
    Uint8List bytes,
    String userId,
    String token,
  ) async {
    final request =
        http.MultipartRequest(
            'POST',
            Uri.parse('${AppConfig.apiBaseUrl}/api/social/upload'),
          )
          ..fields['userId'] = userId
          ..files.add(
            http.MultipartFile.fromBytes('file', bytes, filename: media.name),
          );
    if (token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }

    final streamedResponse = await _client
        .send(request)
        .timeout(const Duration(seconds: 60));
    final responseBody = await streamedResponse.stream.bytesToString();
    if (streamedResponse.statusCode < 200 ||
        streamedResponse.statusCode >= 300) {
      throw const SocialIntegrationException('upload_failed');
    }
    final decoded = jsonDecode(responseBody);
    if (decoded is! Map<String, dynamic> || decoded['success'] != true) {
      throw const SocialIntegrationException('upload_failed');
    }
    final url = decoded['url'];
    final mediaType = decoded['mediaType'];
    if (url is! String ||
        url.isEmpty ||
        mediaType is! String ||
        (mediaType != 'image' && mediaType != 'video')) {
      throw const SocialIntegrationException('upload_failed');
    }
    return (url: url, mediaType: mediaType);
  }

  List<String> _selectedPublishPlatforms() {
    return _selectedPlatforms.toList();
  }

  String _getPreviewName(String platform) {
    final draft = OnboardingScope.maybeOf(context)?.draft;
    final detail = _connectedAccountDetails[platform];
    if (detail != null) {
      if (platform == 'instagram' && detail['username']?.isNotEmpty == true) {
        return '@${detail['username']}';
      }
      return detail['name'] ?? formatPersonName(draft?.fullName ?? '');
    }
    return formatPersonName(draft?.fullName ?? '');
  }

  Uint8List? _getPreviewPhoto(String platform) {
    final draft = OnboardingScope.maybeOf(context)?.draft;
    return draft?.photoBytes;
  }

  Future<void> _schedule() async {
    final l10n = AppLocalizations.of(context);
    _notice(l10n.line('smiPickSchedule'));
    final date = await showDatePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDate: DateTime.now(),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (time == null) return;
    final when = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    await _save('schedule', when: when);
  }

  void _addHashtag() {
    final clean = _hashtag.text.replaceAll('#', '').trim();
    if (clean.isEmpty || _hashtags.contains(clean)) return;
    setState(() {
      _hashtags.add(clean);
      _hashtag.clear();
    });
  }

  Future<void> _launchMetaConnect() async {
    final session = AuthService.instance.session;
    if (session == null) {
      _notice(AppLocalizations.of(context).line('smiSignIn'));
      return;
    }
    final userId = session.userId;
    final connectUrl =
        '${AppConfig.apiBaseUrl}/api/social/meta/connect?userId=${Uri.encodeComponent(userId)}';
    try {
      final opened = await launchUrl(
        Uri.parse(connectUrl),
        webOnlyWindowName: '_blank',
      );
      if (!opened && mounted) {
        _notice(AppLocalizations.of(context).line('socialFailedConnect'));
      }
    } catch (_) {
      if (mounted) {
        _notice(AppLocalizations.of(context).line('socialFailedConnect'));
      }
    }
  }

  Future<void> _disconnectAccount(String platform) async {
    final l10n = AppLocalizations.of(context);
    if (AuthService.instance.session == null) {
      _notice(l10n.line('smiSignIn'));
      return;
    }
    final userId = AuthService.instance.session!.userId;
    final token = AuthService.instance.session?.accessToken ?? '';
    try {
      final response = await http
          .delete(
            Uri.parse(
              '${AppConfig.apiBaseUrl}/api/social/accounts/$userId/$platform',
            ),
            headers: {
              'Content-Type': 'application/json',
              if (token.isNotEmpty) 'Authorization': 'Bearer $token',
            },
          )
          .timeout(const Duration(seconds: 30));
      if (!mounted) return;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        await _loadConnectedAccounts();
        _notice(l10n.line('smiDisconnected'));
      } else {
        _notice(l10n.line('smiDisconnectFailed'));
      }
    } catch (_) {
      if (!mounted) return;
      _notice(l10n.line('smiDisconnectFailed'));
    }
  }

  void _openAccount(AppLocalizations l10n, String platform) {
    final isConnected = _connectedAccounts.containsKey(platform);
    final accountDetail = _connectedAccountDetails[platform];

    if (isConnected && accountDetail != null) {
      // Capture outer screen context before showing modal
      final screenContext = context;
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (bottomSheetContext) {
          final colors = DashboardColors.of(bottomSheetContext);
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      platform == 'facebook'
                          ? Icons.facebook
                          : Icons.camera_alt,
                      color: colors.accent,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            platform[0].toUpperCase() + platform.substring(1),
                            style:
                                Theme.of(
                                  bottomSheetContext,
                                ).textTheme.titleLarge,
                          ),
                          Text(
                            platform == 'instagram'
                                ? '@${accountDetail['username'] ?? ''}'
                                : accountDetail['name'] ?? '',
                            style: TextStyle(color: colors.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(l10n.line('smiAccountConnected')),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.refresh),
                        label: Text(l10n.line('smiReconnectSelectPage')),
                        onPressed: () async {
                          Navigator.of(bottomSheetContext).pop();
                          await _showPagePicker(screenContext, l10n);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.link_off),
                        label: Text(l10n.line('smiDisconnect')),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.red,
                        ),
                        onPressed: () async {
                          Navigator.of(bottomSheetContext).pop();
                          await _disconnectFacebook(screenContext, l10n);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      );
    } else {
      AppNav.open(context, AppRoutes.social);
    }
  }

  Future<void> _showPagePicker(
    BuildContext screenContext,
    AppLocalizations l10n,
  ) async {
    if (AuthService.instance.session == null) {
      _notice(l10n.line('smiSignIn'));
      return;
    }
    final userId = AuthService.instance.session!.userId;
    final token = AuthService.instance.session?.accessToken ?? '';

    // Show loading indicator
    if (mounted) setState(() => _busy = true);
    try {
      final response = await http
          .get(
            Uri.parse('${AppConfig.apiBaseUrl}/api/social/meta/pages/$userId'),
            headers: {
              'Content-Type': 'application/json',
              if (token.isNotEmpty) 'Authorization': 'Bearer $token',
            },
          )
          .timeout(const Duration(seconds: 10));

      if (!mounted) return;

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        if (body['success'] == true) {
          final pages = body['pages'] as List? ?? [];
          if (pages.isEmpty) {
            _notice(l10n.line('smiNoPageFoundTitle'));
            return;
          }
          // Show page picker dialog
          await showDialog<void>(
            context: screenContext,
            builder: (dialogContext) {
              final colors = DashboardColors.of(dialogContext);
              return AlertDialog(
                title: Text(l10n.line('smiReconnectSelectPage')),
                content: SizedBox(
                  width: 400,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final page in pages) ...[
                          ListTile(
                            leading: Icon(Icons.facebook, color: colors.accent),
                            title: Text(page['name'] as String? ?? 'Page'),
                            subtitle: Text(
                              page['instagram_business_account'] != null
                                  ? '@${page['instagram_business_account']['username'] ?? ''}'
                                  : 'No Instagram linked',
                              style: TextStyle(
                                color: colors.muted,
                                fontSize: 12,
                              ),
                            ),
                            trailing:
                                page['id'] == _connectedAccounts['facebook']
                                    ? Icon(
                                      Icons.check_circle,
                                      color: colors.accent,
                                    )
                                    : null,
                            onTap: () async {
                              Navigator.of(dialogContext).pop();
                              await _selectPage(
                                screenContext,
                                l10n,
                                page['id'] as String,
                              );
                            },
                          ),
                          const Divider(),
                        ],
                        ListTile(
                          leading: Icon(Icons.refresh, color: colors.accent),
                          title: Text(l10n.line('smiReconnectSelectPage')),
                          subtitle: Text(
                            'Grant access to new Pages',
                            style: TextStyle(color: colors.muted, fontSize: 12),
                          ),
                          onTap: () {
                            Navigator.of(dialogContext).pop();
                            AppNav.open(screenContext, AppRoutes.social);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: Text(l10n.line('smiCancel') ?? 'Cancel'),
                  ),
                ],
              );
            },
          );
        } else if (body['needsReconnect'] == true) {
          _notice(l10n.line('smiReconnectSelectPage'));
          AppNav.open(screenContext, AppRoutes.social);
        } else {
          _notice(body['error'] as String? ?? l10n.line('smiUnreachable'));
        }
      } else if (response.statusCode == 401) {
        await AuthService.instance.clearSession();
        if (mounted)
          Navigator.of(screenContext).pushReplacementNamed(AppRoutes.login);
      } else {
        _notice(l10n.line('smiUnreachable'));
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      _notice(msg.isNotEmpty ? msg : l10n.line('smiUnreachable'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _selectPage(
    BuildContext screenContext,
    AppLocalizations l10n,
    String pageId,
  ) async {
    if (AuthService.instance.session == null) return;
    final userId = AuthService.instance.session!.userId;
    final token = AuthService.instance.session?.accessToken ?? '';
    if (mounted) setState(() => _busy = true);
    try {
      final response = await http
          .post(
            Uri.parse('${AppConfig.apiBaseUrl}/api/social/meta/select-page'),
            headers: {
              'Content-Type': 'application/json',
              if (token.isNotEmpty) 'Authorization': 'Bearer $token',
            },
            body: jsonEncode({'userId': userId, 'pageId': pageId}),
          )
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        if (body['success'] == true) {
          await _loadConnectedAccounts();
          if (mounted) _notice(l10n.line('smiAccountConnected'));
        } else {
          _notice(body['error'] as String? ?? l10n.line('smiUnreachable'));
        }
      } else {
        _notice(l10n.line('smiUnreachable'));
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      _notice(msg.isNotEmpty ? msg : l10n.line('smiUnreachable'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disconnectFacebook(
    BuildContext screenContext,
    AppLocalizations l10n,
  ) async {
    if (AuthService.instance.session == null) {
      _notice(l10n.line('smiSignIn'));
      return;
    }
    final userId = AuthService.instance.session!.userId;
    final token = AuthService.instance.session?.accessToken ?? '';
    if (mounted) setState(() => _busy = true);
    try {
      final response = await http
          .post(
            Uri.parse('${AppConfig.apiBaseUrl}/api/social/disconnect'),
            headers: {
              'Content-Type': 'application/json',
              if (token.isNotEmpty) 'Authorization': 'Bearer $token',
            },
            body: jsonEncode({'userId': userId, 'platform': 'facebook'}),
          )
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        await _loadConnectedAccounts();
        _notice(l10n.line('smiDisconnected'));
      } else {
        _notice(l10n.line('smiDisconnectFailed'));
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      _notice(msg.isNotEmpty ? msg : l10n.line('smiDisconnectFailed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick(SocialMediaKind kind) async {
    final l10n = AppLocalizations.of(context);
    if (kind == SocialMediaKind.document) {
      _notice(l10n.line('smiMediaStorage'));
      return;
    }
    final picker = widget.picker ?? ImagePicker();
    final XFile? file;
    try {
      file =
          kind == SocialMediaKind.image
              ? await picker.pickImage(source: ImageSource.gallery)
              : await picker.pickVideo(source: ImageSource.gallery);
    } catch (_) {
      if (mounted) _notice(l10n.line('smiUploadFailed'));
      return;
    }
    if (file == null) return;
    final Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (_) {
      if (mounted) _notice(l10n.line('smiUploadFailed'));
      return;
    }
    final media = SocialPostMedia.validate(
      name: file.name,
      bytes: bytes.length,
      kind: kind,
    );
    if (!mounted) return;
    if (media == null) {
      final limit = switch (kind) {
        SocialMediaKind.image => SocialPostMedia.imageLimit,
        SocialMediaKind.video => SocialPostMedia.videoLimit,
        SocialMediaKind.document => SocialPostMedia.documentLimit,
      };
      _notice(
        bytes.length > limit
            ? l10n.line('smiFileTooLarge')
            : l10n.line('smiFileType'),
      );
      return;
    }
    setState(() {
      _media = media;
      _mediaPreviewBytes = bytes;
      _uploadedMedia = null;
    });
    _notice(l10n.line('smiMediaReady'));
    if (AuthService.instance.session != null) {
      setState(() => _uploading = true);
      try {
        final userId = AuthService.instance.session!.userId;
        final token = AuthService.instance.session?.accessToken ?? '';
        final uploaded = await _uploadMedia(media, bytes, userId, token);
        if (!mounted) return;
        setState(() => _uploadedMedia = uploaded);
        if (uploaded.url.isNotEmpty) {
          _notice(l10n.line('smiImageUploaded'));
        }
      } catch (_) {
        if (!mounted) return;
        _notice(l10n.line('smiUploadFailed'));
      } finally {
        if (mounted) setState(() => _uploading = false);
      }
    }
  }

  Future<void> _generate() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      final result = await _service.generateCaption(
        platform: _selectedPlatforms.first,
        caption: _caption.text.trim(),
      );
      if (!mounted) return;
      _caption.text = result.caption;
      _hashtags.clear();
      _hashtags.addAll(result.hashtags);
      _notice(l10n.line('smiCaptionReady'));
    } on SocialIntegrationException catch (error) {
      if (!mounted) return;
      _notice(_failure(l10n, error.code));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _composer(AppLocalizations l10n, DashboardColors colors) {
    return _Panel(
      colors: colors,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.line('smiCreatePost'),
            style: TextStyle(
              color: colors.text,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.line('smiCreatePostHint'),
            style: TextStyle(color: colors.muted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final platform in const [
                'facebook',
                'instagram',
                'whatsapp',
              ])
                ChoiceChip(
                  showCheckmark: true,
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SocialPlatformMark(
                        platform: platform,
                        size: 18,
                        facebookColor:
                            _selectedPlatforms.contains(platform)
                                ? Colors.white
                                : colors.accent,
                      ),
                      const SizedBox(width: 6),
                      Text(platform[0].toUpperCase() + platform.substring(1)),
                    ],
                  ),
                  selected: _selectedPlatforms.contains(platform),
                  onSelected: (selected) {
                    setState(() {
                      if (selected) {
                        _selectedPlatforms.add(platform);
                      } else if (_selectedPlatforms.length > 1) {
                        _selectedPlatforms.remove(platform);
                      }
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            l10n.line('smiCaption'),
            style: TextStyle(color: colors.text, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          TextField(
            key: const Key('smi-caption'),
            controller: _caption,
            maxLength: _captionLimit,
            minLines: 3,
            maxLines: 6,
            decoration: InputDecoration(hintText: l10n.line('smiCaptionHint')),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed:
                    _uploading ? null : () => _pick(SocialMediaKind.image),
                icon: const Icon(Icons.image_outlined),
                label: Text(l10n.line('smiAddImage')),
              ),
              OutlinedButton.icon(
                onPressed:
                    _uploading ? null : () => _pick(SocialMediaKind.video),
                icon: const Icon(Icons.videocam_outlined),
                label: Text(l10n.line('smiAddVideo')),
              ),
              OutlinedButton.icon(
                onPressed:
                    _uploading ? null : () => _pick(SocialMediaKind.document),
                icon: const Icon(Icons.attach_file),
                label: Text(l10n.line('smiAddDocument')),
              ),
            ],
          ),
          if (_selectedPlatforms.contains('instagram') && _media == null) ...[
            const SizedBox(height: 8),
            Text(
              'Instagram requires an image (JPEG) or video (MP4/Reels) before publishing.',
              style: TextStyle(color: Colors.orange, fontSize: 12),
            ),
          ],
          if (_selectedPlatforms.contains('whatsapp')) ...[
            const SizedBox(height: 12),
            Text(
              'WhatsApp Recipients',
              style: TextStyle(color: colors.text, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            TextField(
              key: const Key('smi-whatsapp-recipients'),
              controller: _whatsappRecipients,
              maxLines: 2,
              decoration: InputDecoration(
                hintText:
                    'Enter phone numbers separated by commas (e.g., +1234567890, +0987654321)',
              ),
            ),
          ],
          const SizedBox(height: 12),
          _Panel(
            colors: colors,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.line('smiAiTitle'),
                  style: TextStyle(
                    color: colors.text,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.line('smiAiBody'),
                  style: TextStyle(color: colors.muted),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _busy ? null : _generate,
                  icon: const Icon(Icons.auto_awesome),
                  label: Text(l10n.line('smiGenerate')),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            l10n.line('smiHashtags'),
            style: TextStyle(color: colors.text, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('smi-hashtag'),
                  controller: _hashtag,
                  decoration: InputDecoration(
                    hintText: l10n.line('smiHashtagHint'),
                  ),
                  onSubmitted: (_) => _addHashtag(),
                ),
              ),
              IconButton(
                tooltip: l10n.line('smiAddHashtag'),
                onPressed: _addHashtag,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            children: [
              for (final tag in _hashtags)
                InputChip(
                  label: Text('#$tag'),
                  onDeleted: () => setState(() => _hashtags.remove(tag)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => setState(() => _advanced = !_advanced),
            child: Text(l10n.line('smiAdvanced')),
          ),
          if (_advanced) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.line('smiAllowComments')),
              value: _allowComments,
              onChanged: (value) => setState(() => _allowComments = value),
            ),
            TextField(
              controller: _link,
              decoration: InputDecoration(labelText: l10n.line('smiLink')),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : _schedule,
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(l10n.line('smiSchedule')),
              ),
              OutlinedButton(
                key: const Key('smi-save-draft'),
                onPressed: _busy ? null : () => _save('draft'),
                child: Text(l10n.line('smiSaveDraft')),
              ),
              FilledButton.icon(
                key: const Key('smi-post-now'),
                onPressed: _publishing ? null : () => _save('publish'),
                icon:
                    _publishing
                        ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                        : const Icon(Icons.send),
                label: Text(
                  _publishing
                      ? l10n.line('smiPublishing')
                      : l10n.line('smiPostNow'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.colors, required this.l10n, required this.status});

  final DashboardColors colors;
  final AppLocalizations l10n;
  final SocialIntegrationStatus? status;

  @override
  Widget build(BuildContext context) {
    final any =
        status?.facebook.connected == true ||
        status?.instagram.connected == true ||
        (status?.whatsapp.connected == true &&
            status?.whatsapp.businessReady == true);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          colors: [colors.card, colors.accent.withValues(alpha: 0.35)],
        ),
        border: Border.all(color: colors.accent.withValues(alpha: 0.7)),
      ),
      child: Row(
        children: [
          Icon(Icons.share, color: colors.accent, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.line('smiTitle'),
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  l10n.line('smiSubtitle'),
                  style: TextStyle(color: colors.muted),
                ),
              ],
            ),
          ),
          _StatusPill(
            connected: any,
            label:
                any ? l10n.line('smiConnected') : l10n.line('smiNotConnected'),
          ),
        ],
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.colors,
    required this.title,
    required this.connected,
    this.accountName,
    this.accountDetail,
    required this.detail,
    required this.leading,
    required this.onOpen,
  });

  final DashboardColors colors;
  final String title;
  final bool connected;
  final String? accountName;
  final Map<String, String>? accountDetail;
  final String detail;
  final Widget leading;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final accDetail = accountDetail;
    final displayName =
        connected && accDetail != null
            ? (accDetail['username']?.isNotEmpty == true
                ? '@${accDetail['username']}'
                : accDetail['name'] ?? accountName ?? l10n.line('smiConnected'))
            : _accountDisplayText(connected, accountName, l10n);
    return Material(
      color: colors.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onOpen,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            children: [
              leading,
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
                    Text(
                      displayName,
                      style: TextStyle(
                        color:
                            connected ? const Color(0xFF12C47A) : colors.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      detail,
                      style: TextStyle(color: colors.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: colors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({
    required this.colors,
    required this.l10n,
    required this.platform,
    required this.caption,
    required this.hashtags,
    required this.mediaName,
    required this.mediaKind,
    required this.mediaBytes,
    required this.name,
    required this.photo,
    required this.onPlatform,
  });

  final DashboardColors colors;
  final AppLocalizations l10n;
  final String platform;
  final String caption;
  final List<String> hashtags;
  final String? mediaName;
  final SocialMediaKind? mediaKind;
  final Uint8List? mediaBytes;
  final String name;
  final Uint8List? photo;
  final ValueChanged<String> onPlatform;

  @override
  Widget build(BuildContext context) {
    final tags = hashtags.map((tag) => '#$tag').join(' ');
    return _Panel(
      colors: colors,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.line('smiPreview'),
            style: TextStyle(color: colors.text, fontWeight: FontWeight.w800),
          ),
          Text(
            l10n.line('smiPreviewNote'),
            style: TextStyle(color: colors.muted, fontSize: 12),
          ),
          const SizedBox(height: 8),
          DropdownButton<String>(
            value: platform,
            items: [
              for (final item in const [
                ('facebook', 'Facebook'),
                ('instagram', 'Instagram'),
                ('whatsapp', 'WhatsApp'),
              ])
                DropdownMenuItem(
                  value: item.$1,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SocialPlatformMark(
                        platform: item.$1,
                        size: 18,
                        facebookColor: colors.accent,
                      ),
                      const SizedBox(width: 8),
                      Text(item.$2),
                    ],
                  ),
                ),
            ],
            onChanged: (value) {
              if (value != null) onPlatform(value);
            },
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              CircleAvatar(
                backgroundImage: photo == null ? null : MemoryImage(photo!),
                child: photo == null ? const Icon(Icons.person) : null,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  name.isEmpty ? l10n.line('smiNameMissing') : name,
                  key: const Key('smi-preview-name'),
                  style: TextStyle(
                    color: colors.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            caption.isEmpty ? l10n.line('smiCaptionHint') : caption,
            key: const Key('smi-preview-caption'),
            style: TextStyle(color: colors.text),
          ),
          if (tags.isNotEmpty)
            Text(
              tags,
              key: const Key('smi-preview-tags'),
              style: TextStyle(color: colors.accent),
            ),
          const SizedBox(height: 8),
          if (mediaKind == SocialMediaKind.image && mediaBytes != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: double.infinity,
                  height: 180,
                  child: Image.memory(
                    mediaBytes!,
                    fit: BoxFit.cover,
                    errorBuilder:
                        (context, error, stackTrace) => Container(
                          color: colors.cardAlt,
                          alignment: Alignment.center,
                          child: Icon(Icons.broken_image, color: colors.muted),
                        ),
                  ),
                ),
              ),
            ),
          if (mediaName != null)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: (mediaKind == SocialMediaKind.video
                            ? Colors.red
                            : colors.accent)
                        .withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Icon(
                    mediaKind == SocialMediaKind.video
                        ? Icons.videocam
                        : Icons.image,
                    color:
                        mediaKind == SocialMediaKind.video
                            ? Colors.red
                            : colors.accent,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  mediaName!,
                  key: const Key('smi-preview-media'),
                  style: TextStyle(color: colors.muted, fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            )
          else
            Text(
              l10n.line('smiNoMedia'),
              key: const Key('smi-preview-media'),
              style: TextStyle(color: colors.muted, fontSize: 12),
            ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.connected, required this.label});

  final bool connected;
  final String label;

  @override
  Widget build(BuildContext context) {
    final color = connected ? const Color(0xFF12C47A) : const Color(0xFF93A6BD);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.colors, required this.child});

  final DashboardColors colors;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: child,
    );
  }
}

String _accountDisplayText(
  bool connected,
  String? accountName,
  AppLocalizations l10n,
) {
  if (!connected) return l10n.line('smiSetupRequired');
  if (accountName != null && accountName.isNotEmpty) return accountName;
  return l10n.line('smiConnected');
}
