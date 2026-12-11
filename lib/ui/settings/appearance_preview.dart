import 'package:fluent_ui/fluent_ui.dart';

import '../../core/i18n/i18n.dart';
import '../theme/app_font.dart';
import '../theme/tokens.dart';

/// Uses the same derived colors and typography as the live writing surface.
class WritingThemePreview extends StatelessWidget {
  const WritingThemePreview({
    super.key,
    required this.fontSize,
    required this.lineHeight,
  });

  final double fontSize;
  final double lineHeight;

  @override
  Widget build(BuildContext context) {
    final theme = appThemeOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          t(context, 'settings.preview.title'),
          style: TextStyle(color: mutedTextColor(context)),
        ),
        const SizedBox(height: 8),
        Container(
          key: const ValueKey('settings-theme-preview'),
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.background,
            border: Border.all(color: hairlineColor(context)),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                t(context, 'settings.preview.chapter'),
                style: kLiteraryTextStyle.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: theme.accentText,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                t(context, 'settings.preview.body'),
                key: const ValueKey('settings-theme-preview-body'),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: kLiteraryTextStyle.copyWith(
                  fontSize: fontSize,
                  height: lineHeight,
                  letterSpacing: 0.2,
                  color: theme.bodyText,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    color: theme.selectionColor,
                    child: Text(
                      t(context, 'settings.preview.selection'),
                      style: TextStyle(color: theme.bodyText, fontSize: 12),
                    ),
                  ),
                  Text(
                    t(context, 'settings.theme.preview.muted'),
                    style: TextStyle(color: theme.mutedText, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
