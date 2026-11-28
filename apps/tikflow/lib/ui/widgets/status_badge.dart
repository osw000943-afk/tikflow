import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../vpn/vless_engine.dart';

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.phase, this.labelOverride});

  final VpnPhase phase;
  final String? labelOverride;

  static String labelFor(VpnPhase phase) {
    switch (phase) {
      case VpnPhase.disconnected:
        return 'Disconnected';
      case VpnPhase.connecting:
        return 'Connecting';
      case VpnPhase.connected:
        return 'Connected';
      case VpnPhase.reconnecting:
        return 'Reconnecting';
      case VpnPhase.disconnecting:
        return 'Disconnecting';
      case VpnPhase.error:
        return 'Error';
    }
  }

  static Color colorFor(VpnPhase phase) {
    switch (phase) {
      case VpnPhase.connected:
        return TikFlowColors.primary;
      case VpnPhase.connecting:
      case VpnPhase.reconnecting:
      case VpnPhase.disconnecting:
        return TikFlowColors.warning;
      case VpnPhase.error:
        return TikFlowColors.danger;
      case VpnPhase.disconnected:
        return TikFlowColors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = colorFor(phase);
    final label = labelOverride ?? labelFor(phase);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 13,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}
