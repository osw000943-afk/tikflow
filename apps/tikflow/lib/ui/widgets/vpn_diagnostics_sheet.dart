import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../vpn/vpn_diagnostics.dart';

Future<void> showVpnDiagnosticsSheet(
  BuildContext context,
  VpnDiagnostics diagnostics,
) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: TikFlowColors.surface,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => VpnDiagnosticsSheet(diagnostics: diagnostics),
  );
}

/// Read-only, redacted lifecycle log. It never renders credentials, UUIDs or
/// configuration bodies — only stages, statuses, codes and native codes.
class VpnDiagnosticsSheet extends StatelessWidget {
  const VpnDiagnosticsSheet({super.key, required this.diagnostics});

  final VpnDiagnostics diagnostics;

  @override
  Widget build(BuildContext context) {
    final events = diagnostics.events.reversed.toList(growable: false);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Nhật ký chẩn đoán VPN',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  onPressed: diagnostics.clear,
                  icon: const Icon(Icons.delete_outline_rounded),
                  tooltip: 'Xoá nhật ký',
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Chỉ ghi giai đoạn, mã lỗi và số đếm. Không ghi mật khẩu, token, '
              'UUID hay cấu hình VPN.',
              style: TextStyle(
                color: TikFlowColors.textSecondary,
                fontSize: 12,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            if (events.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    'Chưa có sự kiện VPN.',
                    style: TextStyle(color: TikFlowColors.textSecondary),
                  ),
                ),
              )
            else
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.6,
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: events.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: SelectableText(
                      events[index].line,
                      style: TextStyle(
                        fontSize: 12,
                        color: events[index].level == VpnDiagnosticLevel.error
                            ? TikFlowColors.danger
                            : TikFlowColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
