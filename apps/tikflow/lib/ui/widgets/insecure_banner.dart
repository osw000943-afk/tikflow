import 'package:flutter/material.dart';

import '../../core/theme.dart';

class InsecureBanner extends StatelessWidget {
  const InsecureBanner({super.key, required this.visible});

  final bool visible;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: TikFlowColors.warning.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: TikFlowColors.warning.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded,
              color: TikFlowColors.warning, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'API đang dùng HTTP không mã hoá. Chỉ dùng cho môi trường nội bộ; '
              'không phát hành production khi chưa bật HTTPS.',
              style: TextStyle(
                color: TikFlowColors.warning.withValues(alpha: 0.95),
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
