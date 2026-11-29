import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../auth/session_manager.dart';
import '../../core/app_config.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../models/metrics_models.dart';
import '../../networking/server_settings_controller.dart';
import '../../services/friend_service.dart';
import '../../vpn/vpn_manager.dart';
import '../widgets/metric_card.dart';
import 'server_settings_screen.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  FriendAccount? _account;
  bool _loading = true;
  String? _error;
  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final account = await context.read<FriendService>().refresh();
      if (!mounted) return;
      setState(() {
        _account = account;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Không tải được thông tin tài khoản.';
      });
    }
  }

  void _openServerSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ServerSettingsScreen()),
    );
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: TikFlowColors.surface,
        title: const Text('Đăng xuất'),
        content: const Text(
          'VPN sẽ được ngắt và phiên đăng nhập bị xoá khỏi thiết bị.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Huỷ'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _loggingOut = true);
    final vpn = context.read<VpnManager>();
    final friend = context.read<FriendService>();
    final session = context.read<SessionManager>();
    await vpn.teardown();
    friend.clear();
    await session.logout();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<SessionManager>().session?.user;
    final settings = context.watch<ServerSettingsController>();
    final account = _account;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tài khoản'),
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
        ),
        actions: [
          IconButton(
            onPressed: _openServerSettings,
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Cấu hình máy chủ',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        color: TikFlowColors.primary,
        backgroundColor: TikFlowColors.surface,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              _ErrorCard(message: _error!, onRetry: _load)
            else ...[
              _ProfileCard(
                displayName: account?.displayName.isNotEmpty == true
                    ? account!.displayName
                    : (user?.displayName ?? 'TikFlow'),
                username: account?.username.isNotEmpty == true
                    ? account!.username
                    : (user?.username ?? ''),
                enabled: account?.enabled ?? true,
                exhausted: account?.exhausted ?? false,
                expiresAt: account?.expiresAt,
              ),
              const SizedBox(height: 18),
              const Text(
                'Dung lượng',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: MetricCard(
                      label: 'Đã dùng',
                      value: formatBytes(account?.usedBytes),
                      icon: Icons.data_usage_rounded,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: MetricCard(
                      label: 'Còn lại',
                      value: formatBytes(account?.remainingBytes),
                      icon: Icons.battery_charging_full_rounded,
                      accent: TikFlowColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: MetricCard(
                      label: 'Quota',
                      value: formatBytes(account?.quotaBytes),
                      icon: Icons.storage_rounded,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _InfoCard(
                rows: [
                  ('Username', account?.username ?? user?.username ?? '—'),
                  ('Display name',
                      account?.displayName ?? user?.displayName ?? '—'),
                  ('Hạn tài khoản', formatDate(account?.expiresAt)),
                  ('Kết nối gần nhất',
                      formatTimestamp(account?.lastConnection)),
                  ('Phiên bản', AppConfig.clientVersion),
                  ('Giao thức', settings.protocolLabel),
                  ('API', settings.baseUrl),
                ],
              ),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: _loggingOut ? null : _logout,
                style: OutlinedButton.styleFrom(
                  foregroundColor: TikFlowColors.danger,
                  side: BorderSide(
                    color: TikFlowColors.danger.withValues(alpha: 0.5),
                  ),
                ),
                icon: _loggingOut
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.logout_rounded, size: 20),
                label: Text(_loggingOut ? 'Đang đăng xuất…' : 'Đăng xuất'),
              ),
              const SizedBox(height: 14),
              const Text(
                'TikFlow không cho phép sửa cấu hình VPN, UUID, server, DNS '
                'hay import profile bên ngoài. Cấu hình do backend cấp.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: TikFlowColors.textSecondary,
                  fontSize: 11.5,
                  height: 1.5,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.displayName,
    required this.username,
    required this.enabled,
    required this.exhausted,
    required this.expiresAt,
  });

  final String displayName;
  final String username;
  final bool enabled;
  final bool exhausted;
  final String? expiresAt;

  @override
  Widget build(BuildContext context) {
    final expired = expiresAt != null &&
        DateTime.tryParse(expiresAt!)?.isBefore(DateTime.now()) == true;
    final usable = enabled && !exhausted && !expired;
    final statusLabel = !enabled
        ? 'Bị vô hiệu hoá'
        : exhausted
            ? 'Hết dung lượng'
            : expired
                ? 'Hết hạn'
                : 'Đang hoạt động';
    final color = usable ? TikFlowColors.primary : TikFlowColors.danger;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [TikFlowColors.surface, TikFlowColors.surfaceAlt],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: TikFlowColors.outline),
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: TikFlowColors.primary.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.person_rounded,
                color: TikFlowColors.primary, size: 30),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '@$username',
                  style: const TextStyle(
                    color: TikFlowColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: color.withValues(alpha: 0.4)),
            ),
            child: Text(
              statusLabel,
              style: TextStyle(
                color: color,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.rows});

  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: TikFlowColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: TikFlowColors.outline),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Text(
                    rows[i].$1,
                    style: const TextStyle(
                      color: TikFlowColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                  const Spacer(),
                  Flexible(
                    child: Text(
                      rows[i].$2,
                      textAlign: TextAlign.right,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (i != rows.length - 1) const Divider(height: 1),
          ],
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: TikFlowColors.danger.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: TikFlowColors.danger.withValues(alpha: 0.4)),
      ),
      child: Column(
        children: [
          Text(
            message,
            style: const TextStyle(color: TikFlowColors.danger),
          ),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: onRetry, child: const Text('Thử lại')),
        ],
      ),
    );
  }
}
