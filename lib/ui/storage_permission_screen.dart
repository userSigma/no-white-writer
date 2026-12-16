import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import '../core/i18n/i18n.dart';
import '../core/platform/platform_services.dart';
import 'spacing.dart';
import 'theme/app_font.dart';
import 'theme/live_theme_scope.dart';
import 'theme/tokens.dart';

/// 移动端首次启动外置存储权限引导页。
///
/// 在 Android 未获得公共目录读写权限前拦截主启动流程，避免提前落盘到应用私有目录造成数据分裂；
/// 用户授权或从系统设置返回前台后自动复检并无缝交回主启动流程。
class StoragePermissionScreen extends StatefulWidget {
  const StoragePermissionScreen({
    super.key,
    required this.platform,
    required this.onGranted,
    this.locale,
  });

  final PlatformServices platform;
  final VoidCallback onGranted;
  final Locale? locale;

  @override
  State<StoragePermissionScreen> createState() =>
      _StoragePermissionScreenState();
}

class _StoragePermissionScreenState extends State<StoragePermissionScreen> {
  late final AppLifecycleListener _lifecycle;
  late final I18nController _i18n;
  bool _checking = false;
  bool _recheckQueued = false;
  bool _grantedCalled = false;
  bool _showDeniedHint = false;

  @override
  void initState() {
    super.initState();
    _i18n = I18nController()..setLanguage(_resolveLanguageCode());
    _lifecycle = AppLifecycleListener(onResume: _onAppResumed);
  }

  @override
  void didUpdateWidget(covariant StoragePermissionScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.locale != widget.locale) {
      _i18n.setLanguage(_resolveLanguageCode());
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _i18n.dispose();
    super.dispose();
  }

  String _resolveLanguageCode() {
    final Locale effectiveLocale =
        widget.locale ?? WidgetsBinding.instance.platformDispatcher.locale;
    return effectiveLocale.languageCode.toLowerCase() == 'zh' ? 'zh-CN' : 'en';
  }

  void _triggerGranted() {
    if (_grantedCalled) return;
    _grantedCalled = true;
    widget.onGranted();
  }

  void _onAppResumed() {
    unawaited(_recheck());
  }

  Future<void> _recheck({bool showDeniedIfMissing = false}) async {
    if (_grantedCalled) return;
    if (_checking) {
      _recheckQueued = true;
      return;
    }
    _checking = true;
    try {
      final bool granted = await widget.platform.hasStoragePermission();
      if (!mounted || _grantedCalled) return;
      if (granted) {
        _triggerGranted();
        return;
      }
      if (showDeniedIfMissing && !_showDeniedHint) {
        setState(() => _showDeniedHint = true);
      }
    } finally {
      _checking = false;
    }
    if (_recheckQueued && mounted && !_grantedCalled) {
      _recheckQueued = false;
      await _recheck();
    }
  }

  Future<void> _handleGrant() async {
    if (_checking || _grantedCalled) return;
    _checking = true;
    try {
      await widget.platform.requestStoragePermission();
      if (!mounted || _grantedCalled) return;
      final bool granted = await widget.platform.hasStoragePermission();
      if (!mounted || _grantedCalled) return;
      if (granted) {
        _triggerGranted();
        return;
      }
      if (!_showDeniedHint) {
        setState(() => _showDeniedHint = true);
      }
    } finally {
      _checking = false;
    }
    if (_recheckQueued && mounted && !_grantedCalled) {
      _recheckQueued = false;
      await _recheck();
    }
  }

  @override
  Widget build(BuildContext context) {
    final String languageCode = _i18n.currentCode;
    return FluentApp(
      title: _i18n.translate('permission.storage.title'),
      debugShowCheckedModeBanner: false,
      theme: buildFluentTheme(AppThemeData.light),
      darkTheme: buildFluentTheme(AppThemeData.dark),
      themeMode: ThemeMode.system,
      locale: localeOfLanguageCode(languageCode),
      localizationsDelegates: FluentLocalizations.localizationsDelegates,
      supportedLocales: FluentLocalizations.supportedLocales,
      builder: (BuildContext context, Widget? child) {
        final AppThemeData effective = AppThemeData.builtinFor(
          MediaQuery.platformBrightnessOf(context),
        );
        final bool lightSurface = effective.background.computeLuminance() > 0.5;
        final SystemUiOverlayStyle overlayStyle = SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: lightSurface
              ? Brightness.dark
              : Brightness.light,
          statusBarBrightness: lightSurface
              ? Brightness.light
              : Brightness.dark,
          systemNavigationBarColor: effective.background,
          systemNavigationBarIconBrightness: lightSurface
              ? Brightness.dark
              : Brightness.light,
        );
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayStyle,
          child: DefaultTextStyle.merge(
            style: kSystemUiTextStyle,
            child: LiveFluentThemeScope(
              themeData: buildFluentTheme(effective),
              appTheme: effective,
              child: I18nScope(
                controller: _i18n,
                languageCode: languageCode,
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        );
      },
      home: _StoragePermissionBody(
        showDeniedHint: _showDeniedHint,
        onGrant: () => unawaited(_handleGrant()),
        onRecheck: () => unawaited(_recheck(showDeniedIfMissing: true)),
        onExit: () => unawaited(widget.platform.quit()),
      ),
    );
  }
}

class _StoragePermissionBody extends StatelessWidget {
  const _StoragePermissionBody({
    required this.showDeniedHint,
    required this.onGrant,
    required this.onRecheck,
    required this.onExit,
  });

  final bool showDeniedHint;
  final VoidCallback onGrant;
  final VoidCallback onRecheck;
  final VoidCallback onExit;

  static const ButtonStyle _actionButtonStyle = ButtonStyle(
    padding: WidgetStatePropertyAll<EdgeInsets>(
      EdgeInsets.symmetric(horizontal: Spacing.lg, vertical: Spacing.md),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      key: const ValueKey('storage-permission-screen'),
      color: paperOrInk(context),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: Spacing.xl,
                vertical: Spacing.xxl,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - Spacing.xxl * 2).clamp(
                    0.0,
                    double.infinity,
                  ),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Center(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.asset(
                              'assets/branding/app_icon.png',
                              width: 56,
                              height: 56,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                        gapV(Spacing.xl),
                        Text(
                          t(context, 'permission.storage.title'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w600,
                            color: bodyTextColor(context),
                          ),
                        ),
                        gapV(Spacing.md),
                        Text(
                          t(context, 'permission.storage.body'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.6,
                            color: mutedTextColor(context),
                          ),
                        ),
                        gapV(Spacing.lg),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: cardSurfaceColor(context),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: hairlineColor(context)),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: Spacing.lg,
                              vertical: Spacing.md,
                            ),
                            child: Row(
                              children: <Widget>[
                                Icon(
                                  FluentIcons.folder_open,
                                  size: 16,
                                  color: accentTextColor(context),
                                ),
                                gapH(Spacing.sm),
                                Expanded(
                                  child: Text(
                                    t(context, 'permission.storage.pathHint'),
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: bodyTextColor(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (showDeniedHint) ...<Widget>[
                          gapV(Spacing.md),
                          Row(
                            key: const ValueKey('storage-permission-denied'),
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Icon(
                                  FluentIcons.warning,
                                  size: 14,
                                  color: dangerColor(context),
                                ),
                              ),
                              gapH(Spacing.sm),
                              Expanded(
                                child: Text(
                                  t(context, 'permission.storage.deniedHint'),
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.5,
                                    color: dangerColor(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        gapV(Spacing.xl),
                        FilledButton(
                          key: const ValueKey('storage-permission-grant'),
                          style: _actionButtonStyle,
                          onPressed: onGrant,
                          child: Text(t(context, 'permission.storage.grant')),
                        ),
                        gapV(Spacing.sm),
                        Button(
                          key: const ValueKey('storage-permission-recheck'),
                          style: _actionButtonStyle,
                          onPressed: onRecheck,
                          child: Text(t(context, 'permission.storage.recheck')),
                        ),
                        gapV(Spacing.sm),
                        Button(
                          key: const ValueKey('storage-permission-exit'),
                          style: _actionButtonStyle,
                          onPressed: onExit,
                          child: Text(t(context, 'permission.storage.exit')),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
