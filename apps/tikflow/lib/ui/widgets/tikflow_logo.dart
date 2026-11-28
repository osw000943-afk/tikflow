import 'package:flutter/material.dart';

import '../../core/theme.dart';

class TikFlowLogo extends StatelessWidget {
  const TikFlowLogo({super.key, this.size = 56, this.showWordmark = false});

  final double size;
  final bool showWordmark;

  @override
  Widget build(BuildContext context) {
    final mark = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [TikFlowColors.primary, TikFlowColors.accent],
        ),
        boxShadow: [
          BoxShadow(
            color: TikFlowColors.primary.withValues(alpha: 0.35),
            blurRadius: size * 0.35,
            offset: Offset(0, size * 0.12),
          ),
        ],
      ),
      child: Icon(
        Icons.bolt_rounded,
        color: const Color(0xFF04140D),
        size: size * 0.62,
      ),
    );

    if (!showWordmark) return mark;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        SizedBox(width: size * 0.22),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'TikFlow',
              style: TextStyle(
                fontSize: size * 0.42,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: TikFlowColors.textPrimary,
              ),
            ),
            Text(
              'PRIVATE VPN',
              style: TextStyle(
                fontSize: size * 0.16,
                fontWeight: FontWeight.w600,
                letterSpacing: 2.4,
                color: TikFlowColors.textSecondary,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
