import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';

import '../../core/app_version.dart';
import '../../core/i18n/i18n.dart';
import '../../core/platform/platform_services.dart';
import '../../core/update_checker.dart';
import '../theme/tokens.dart';

enum _UpdateState { idle, checking, current, available, failed, versionFailed }

class AboutSection extends StatefulWidget {
  const AboutSection({
    super.key,
    required this.platform,
    this.loadVersion,
    this.checkForUpdate,
  });

  final PlatformServices platform;
  final Future<String> Function()? loadVersion;
  final Future<UpdateRelease?> Function(String)? checkForUpdate;

  @override
  State<AboutSection> createState() => _AboutSectionState();
}

class _AboutSectionState extends State<AboutSection> {
  String? _version;
  UpdateRelease? _release;
  _UpdateState _state = _UpdateState.idle;
  bool _opening = false;
  bool _openFailed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_readVersion());
  }

  Future<void> _readVersion() async {
    try {
      final version = await (widget.loadVersion ?? loadAppVersion)();
      if (mounted) setState(() => _version = version);
    } catch (_) {
      if (mounted) setState(() => _state = _UpdateState.versionFailed);
    }
  }

  Future<void> _check() async {
    if (_state == _UpdateState.checking) return;
    setState(() {
      _state = _UpdateState.checking;
      _release = null;
      _openFailed = false;
    });
    if (_version == null) await _readVersion();
    final version = _version;
    if (!mounted || version == null) return;
    try {
      final release =
          await (widget.checkForUpdate ?? GithubUpdateChecker().check)(version);
      if (!mounted) return;
      setState(() {
        _release = release;
        _state = release == null
            ? _UpdateState.current
            : _UpdateState.available;
      });
    } catch (_) {
      if (mounted) setState(() => _state = _UpdateState.failed);
    }
  }

  Future<void> _openRelease() async {
    if (_opening) return;
    setState(() {
      _opening = true;
      _openFailed = false;
    });
    var opened = false;
    try {
      opened = await widget.platform.openExternalUrl(
        GithubUpdateChecker.releasesPage,
      );
    } catch (_) {
      // A failed platform launch remains visible and retryable in the dialog.
    }
    if (!mounted) return;
    setState(() {
      _opening = false;
      _openFailed = !opened;
    });
  }

  @override
  Widget build(BuildContext context) {
    final status = switch (_state) {
      _UpdateState.idle => null,
      _UpdateState.checking => 'settings.update.checking',
      _UpdateState.current => 'settings.update.current',
      _UpdateState.available => 'settings.update.available',
      _UpdateState.failed => 'settings.update.failed',
      _UpdateState.versionFailed => 'settings.update.versionFailed',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t(context, 'settings.about.version', {'version': _version ?? '…'}),
            key: const ValueKey('settings-app-version'),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 2),
          Text(
            t(context, 'settings.about.desc'),
            style: TextStyle(fontSize: 12, color: mutedTextColor(context)),
          ),
          const SizedBox(height: 20),
          Button(
            key: const ValueKey('settings-check-update'),
            onPressed:
                _state == _UpdateState.checking ||
                    (_version == null && _state == _UpdateState.idle)
                ? null
                : _check,
            child: Text(
              t(
                context,
                _state == _UpdateState.checking
                    ? 'settings.update.checking'
                    : 'settings.update.check',
              ),
            ),
          ),
          if (status != null) ...[
            const SizedBox(height: 12),
            Text(
              t(context, status, {'version': '${_release?.version ?? ''}'}),
              key: const ValueKey('settings-update-status'),
              style: TextStyle(fontSize: 12, color: mutedTextColor(context)),
            ),
          ],
          if (_release != null) ...[
            const SizedBox(height: 8),
            Button(
              key: const ValueKey('settings-open-release'),
              onPressed: _opening ? null : _openRelease,
              child: Text(t(context, 'settings.update.openRelease')),
            ),
          ],
          if (_openFailed) ...[
            const SizedBox(height: 8),
            Text(
              t(context, 'settings.update.openFailed'),
              key: const ValueKey('settings-open-release-error'),
            ),
          ],
        ],
      ),
    );
  }
}
