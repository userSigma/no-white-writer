import 'package:fluent_ui/fluent_ui.dart';

import '../breakpoints.dart';
import '../theme/tokens.dart';

/// 分区共用的响应式设置行：宽屏左右对齐、窄屏或显式堆叠时纵向排列，底部分割以发丝线。
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.label,
    required this.child,
    this.subtitle,
    this.showDivider = true,
    this.stacked = false,
  });

  final String label;
  final String? subtitle;
  final Widget child;
  final bool showDivider;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final labelBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label,
          style: TextStyle(fontSize: 13, color: bodyTextColor(context)),
        ),
        if (subtitle != null) ...<Widget>[
          const SizedBox(height: 3),
          Text(
            subtitle!,
            style: TextStyle(fontSize: 11.5, color: mutedTextColor(context)),
          ),
        ],
      ],
    );
    final rowBody = stacked || Breakpoints.isCompact(context)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[labelBlock, const SizedBox(height: 10), child],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(child: labelBlock),
              const SizedBox(width: 16),
              child,
            ],
          );
    return DecoratedBox(
      decoration: showDivider
          ? BoxDecoration(
              border: Border(bottom: BorderSide(color: hairlineColor(context))),
            )
          : const BoxDecoration(),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: rowBody,
      ),
    );
  }
}
