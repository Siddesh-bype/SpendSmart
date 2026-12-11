import 'package:flutter/material.dart';

import '../../utils/design.dart';
import '../../utils/theme.dart';
import '../shrink_text.dart';

/// One label/value figure.
class AppStat {
  const AppStat({
    required this.label,
    required this.value,
    this.color,
    this.icon,
  });

  final String label;
  final String value;
  final Color? color;
  final IconData? icon;
}

/// Two or three figures on a shared baseline, separated by hairlines.
///
/// Boxed chips made unrelated figures look equally important; a strip reads
/// as one sentence of data. Values shrink rather than overflow at large text
/// scales.
class AppStatStrip extends StatelessWidget {
  const AppStatStrip({super.key, required this.stats, this.dividers = true});

  final List<AppStat> stats;
  final bool dividers;

  @override
  Widget build(BuildContext context) {
    final scheme = SchemeTheme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < stats.length; i++) ...[
          if (i > 0 && dividers)
            Container(
              width: AppStroke.hairline,
              height: 34,
              margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              color: scheme.border,
            ),
          Expanded(
            child: _Stat(
              stat: stats[i],
              padding: EdgeInsets.only(
                left: i == 0 ? 0 : AppSpacing.xs,
                right: i == stats.length - 1 ? 0 : AppSpacing.xs,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.stat, required this.padding});

  final AppStat stat;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = SchemeTheme.of(context);
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (stat.icon != null) ...[
                Icon(stat.icon, size: 13, color: scheme.muted),
                const SizedBox(width: AppSpacing.xs),
              ],
              Expanded(
                child: ShrinkText(
                  stat.label,
                  style: TextStyle(
                    fontSize: AppType.caption,
                    color: scheme.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          ShrinkText(
            stat.value,
            style: TextStyle(
              fontSize: AppType.headline,
              fontWeight: FontWeight.w700,
              color: stat.color ?? scheme.ink,
              fontFeatures: AppType.tabular,
            ),
          ),
        ],
      ),
    );
  }
}
