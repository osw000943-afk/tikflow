import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Shown instead of Flutter's grey/red error screen when startup fails.
class StartupErrorScreen extends StatelessWidget {
  const StartupErrorScreen({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TikFlowColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: TikFlowColors.danger.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.error_outline_rounded,
                      color: TikFlowColors.danger,
                      size: 34,
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Ứng dụng gặp lỗi khi khởi động',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Chi tiết lỗi đã được ghi vào Xcode Console với tiền tố '
                    '[TikFlow][Startup]. Nhấn "Thử lại" để khởi động lại luồng '
                    'cấu hình mà không cần tắt ứng dụng.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: TikFlowColors.textSecondary,
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: TikFlowColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: TikFlowColors.danger.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      message,
                      style: const TextStyle(
                        color: TikFlowColors.danger,
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                    label: const Text('Thử lại'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
