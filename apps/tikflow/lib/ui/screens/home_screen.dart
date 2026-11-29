import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../auth/session_manager.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../models/metrics_models.dart';
import '../../models/vpn_models.dart';
import '../../services/friend_service.dart';
import '../../services/speed_monitor.dart';
import '../../services/tunnel_metrics_service.dart';
import '../../vpn/vless_engine.dart';
import '../../vpn/vpn_diagnostics.dart';
import '../../vpn/vpn_manager.dart';
import '../widgets/metric_card.dart';
import '../widgets/vpn_diagnostics_sheet.dart';
import '../widgets/status_badge.dart';
import '../widgets/tikflow_logo.dart';
import 'account_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  FriendAccount? _account;
  bool _accountBlockedHandled = false;
  TunnelMetricsService? _metrics;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadAccount();
      _metrics = context.read<TunnelMetricsService>();
      _metrics!.addListener(_onMetricsChanged);
    });
  }

  @override
  void dispose() {
    _metrics?.removeListener(_onMetricsChanged);
    super.dispose();
  }

  void _onMetricsChanged() {
    if (!mounted) return;
    final status = _metrics?.status;
    final phase = context.read<VpnManager>().engine?.phase ?? VpnPhase.disconnected;
    if (status == null) return;
    if (phase == VpnPhase.connected && !status.accountReady) {
      if (_accountBlockedHandled) return;
      _accountBlockedHandled = true;
      _showMessage('Tài khoản không còn được phép dùng VPN. Đã ngắt kết nối.');
      context.read<VpnManager>().disconnect();
    }
  }

  Future<void> _loadAccount() async {
    try {
      final account = await context.read<FriendService>().refresh();
      if (mounted) setState(() => _account = account);
    } catch (_) {
      // Keep prior values; account screen will retry.
    }
  }

  Future<void> _toggleConnection() async {
    final manager = context.read<VpnManager>();
    final phase = manager.engine?.phase ?? VpnPhase.disconnected;
    if (phase == VpnPhase.connected ||
        phase == VpnPhase.connecting ||
        phase == VpnPhase.reconnecting) {
      await manager.disconnect();
      return;
    }

    _accountBlockedHandled = false;
    final started = await manager.connect();
    if (!mounted) return;
    if (!started) {
      _showMessage(manager.error ?? 'Không thể kết nối VPN.');
      return;
    }
    await _loadAccount();
  }

  Future<void> _reconnect() async {
    final manager = context.read<VpnManager>();
    _accountBlockedHandled = false;
    final ok = await manager.reconnect();
    if (!mounted) return;
    if (!ok) _showMessage(manager.error ?? 'Không thể kết nối lại VPN.');
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _openAccount() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const AccountScreen()),
    );
  }

  void _openDiagnostics() {
    showVpnDiagnosticsSheet(context, context.read<VpnDiagnostics>());
  }

  Future<void> _openSpeedTest() async {
    final monitor = context.read<SpeedMonitor>();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: TikFlowColors.surface,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _SpeedTestSheet(monitor: monitor),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionManager>();
    final manager = context.watch<VpnManager>();
    final engine = manager.engine;
    final phase = engine?.phase ?? VpnPhase.disconnected;
    final metrics = context.watch<TunnelMetricsService>();
    final user = session.session?.user;

    final deviceDown = engine?.downloadBps ?? 0;
    final deviceUp = engine?.uploadBps ?? 0;
    final serverDown = metrics.live?.downBps ?? metrics.metrics?.downBps;
    final serverUp = metrics.live?.upBps ?? metrics.metrics?.upBps;

    final used = metrics.metrics?.usedBytes ??
        metrics.live?.usedBytes ??
        _account?.usedBytes;
    final remaining = metrics.live?.remainingBytes ??
        metrics.metrics?.remainingBytes ??
        _account?.remainingBytes;
    final quota =
        metrics.metrics?.quotaBytes ?? metrics.live?.quotaBytes ?? _account?.quotaBytes;

    return Scaffold(
      appBar: AppBar(
        leadingWidth: 64,
        leading: const Padding(
          padding: EdgeInsets.only(left: 20),
          child: Center(child: TikFlowLogo(size: 32)),
        ),
        title: const Text(
          'TikFlow',
          style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.4),
        ),
        actions: [
          IconButton(
            onPressed: _openDiagnostics,
            icon: const Icon(Icons.bug_report_outlined),
            tooltip: 'Nhật ký chẩn đoán VPN',
          ),
          IconButton(
            onPressed: _openAccount,
            icon: const Icon(Icons.account_circle_outlined),
            tooltip: 'Tài khoản',
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadAccount,
        color: TikFlowColors.primary,
        backgroundColor: TikFlowColors.surface,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            _AccountHeader(
              displayName: user?.displayName ?? 'TikFlow',
              username: user?.username ?? '',
            ),
            const SizedBox(height: 18),
            _ConnectionCard(
              phase: phase,
              busy: manager.busy,
              durationSeconds: engine?.durationSeconds ?? 0,
              onToggle: _toggleConnection,
              onReconnect: _reconnect,
            ),
            if (manager.error != null) ...[
              const SizedBox(height: 12),
              _InlineError(
                message: manager.error!,
                detail: manager.errorDetail,
                permissionRequired: manager.needsVpnPermission,
                onDismiss: manager.clearError,
                onShowDetails: _openDiagnostics,
              ),
            ],
            const SizedBox(height: 22),
            _SectionTitle(
              title: 'Tốc độ thiết bị',
              subtitle: 'Đo bởi Network Extension trên iPhone',
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: MetricCard(
                    label: 'Download',
                    value: formatSpeed(deviceDown),
                    icon: Icons.south_rounded,
                    accent: TikFlowColors.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricCard(
                    label: 'Upload',
                    value: formatSpeed(deviceUp),
                    icon: Icons.north_rounded,
                    accent: TikFlowColors.accent,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricCard(
                    label: 'Tổng',
                    value: formatSpeed(deviceDown + deviceUp),
                    icon: Icons.swap_vert_rounded,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _SectionTitle(
              title: 'Server ghi nhận',
              subtitle: 'Số liệu thật từ control API',
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: MetricCard(
                    label: 'Down (server)',
                    value: formatSpeed(serverDown),
                    icon: Icons.cloud_download_outlined,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricCard(
                    label: 'Up (server)',
                    value: formatSpeed(serverUp),
                    icon: Icons.cloud_upload_outlined,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricCard(
                    label: 'Tổng (server)',
                    value: formatSpeed(metrics.live?.totalBps ??
                        metrics.metrics?.totalBps),
                    icon: Icons.dns_outlined,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _SectionTitle(
              title: 'Độ trễ',
              subtitle: 'Phân biệt API, VPN và server',
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: MetricCard(
                    label: 'Ping API',
                    value: formatLatency(metrics.apiLatencyMs),
                    icon: Icons.wifi_tethering,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricCard(
                    label: 'Độ trễ VPN',
                    value: formatLatency(metrics.tunnelLatencyMs),
                    icon: Icons.shield_outlined,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricCard(
                    label: 'Server API',
                    value: metrics.metrics?.server?.apiLatencyMs == null
                        ? '—'
                        : '${metrics.metrics!.server!.apiLatencyMs!.toStringAsFixed(1)} ms',
                    icon: Icons.timer_outlined,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _SectionTitle(
              title: 'Dung lượng',
              subtitle: 'Quota do backend quyết định',
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: MetricCard(
                    label: 'Đã dùng',
                    value: formatBytes(used),
                    icon: Icons.data_usage_rounded,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricCard(
                    label: 'Còn lại',
                    value: formatBytes(remaining),
                    icon: Icons.battery_charging_full_rounded,
                    accent: TikFlowColors.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricCard(
                    label: 'Quota',
                    value: formatBytes(quota),
                    icon: Icons.storage_rounded,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _ServerStatusPanel(status: metrics.status),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: _openSpeedTest,
              icon: const Icon(Icons.speed_rounded, size: 20),
              label: const Text('Kiểm tra tốc độ (thủ công)'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountHeader extends StatelessWidget {
  const _AccountHeader({required this.displayName, required this.username});

  final String displayName;
  final String username;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Xin chào, $displayName',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
              if (username.isNotEmpty)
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
      ],
    );
  }
}

class _ConnectionCard extends StatelessWidget {
  const _ConnectionCard({
    required this.phase,
    required this.busy,
    required this.durationSeconds,
    required this.onToggle,
    required this.onReconnect,
  });

  final VpnPhase phase;
  final bool busy;
  final int durationSeconds;
  final VoidCallback onToggle;
  final VoidCallback onReconnect;

  bool get _active =>
      phase == VpnPhase.connected ||
      phase == VpnPhase.connecting ||
      phase == VpnPhase.reconnecting;

  @override
  Widget build(BuildContext context) {
    final statusColor = StatusBadge.colorFor(phase);
    final showReconnect = phase == VpnPhase.connected;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [TikFlowColors.surface, TikFlowColors.surfaceAlt],
        ),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: TikFlowColors.outline),
      ),
      child: Column(
        children: [
          StatusBadge(phase: phase),
          const SizedBox(height: 22),
          _ConnectOrb(
            active: _active,
            busy: busy,
            color: statusColor,
            onTap: busy ? null : onToggle,
          ),
          const SizedBox(height: 18),
          Text(
            _hint(phase),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: TikFlowColors.textSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          if (phase == VpnPhase.connected) ...[
            const SizedBox(height: 10),
            Text(
              formatDuration(durationSeconds),
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.5,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
          if (showReconnect) ...[
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: busy ? null : onReconnect,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Kết nối lại'),
            ),
          ],
        ],
      ),
    );
  }

  String _hint(VpnPhase phase) {
    switch (phase) {
      case VpnPhase.disconnected:
        return 'Nhấn để kết nối toàn bộ lưu lượng qua TikFlow.';
      case VpnPhase.connecting:
        return 'Đang khởi động Network Extension…';
      case VpnPhase.connected:
        return 'VPN đang hoạt động. Toàn bộ lưu lượng IP đi qua tunnel.';
      case VpnPhase.reconnecting:
        return 'Đang khôi phục kết nối…';
      case VpnPhase.disconnecting:
        return 'Đang ngắt kết nối…';
      case VpnPhase.error:
        return 'Không thể kết nối. Kiểm tra quyền VPN và mạng.';
    }
  }
}

class _ConnectOrb extends StatelessWidget {
  const _ConnectOrb({
    required this.active,
    required this.busy,
    required this.color,
    required this.onTap,
  });

  final bool active;
  final bool busy;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        width: 168,
        height: 168,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: active
                ? [color.withValues(alpha: 0.28), color.withValues(alpha: 0.05)]
                : [
                    TikFlowColors.primary.withValues(alpha: 0.22),
                    TikFlowColors.accent.withValues(alpha: 0.05),
                  ],
          ),
          border: Border.all(
            color: color.withValues(alpha: active ? 0.8 : 0.4),
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.25),
              blurRadius: 40,
              spreadRadius: 4,
            ),
          ],
        ),
        child: Center(
          child: busy
              ? const SizedBox(
                  width: 42,
                  height: 42,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: TikFlowColors.primary,
                  ),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.power_settings_new_rounded,
                      size: 56,
                      color: active ? color : TikFlowColors.primary,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      active ? 'DISCONNECT' : 'CONNECT',
                      style: TextStyle(
                        color: active ? color : TikFlowColors.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.4,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _ServerStatusPanel extends StatelessWidget {
  const _ServerStatusPanel({required this.status});

  final VpnStatusResponse? status;

  @override
  Widget build(BuildContext context) {
    final serverReady = status?.serverReady == true;
    final accountReady = status?.accountReady == true;
    final transport = status?.transportObserved;
    final endpoint = status?.publicEndpoint;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: TikFlowColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: TikFlowColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Trạng thái server',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          _StatusLine(
            label: 'Server',
            value: status == null ? 'Chưa có dữ liệu' : (serverReady ? 'Ready' : 'Not ready'),
            ok: serverReady,
          ),
          _StatusLine(
            label: 'Tài khoản',
            value: status == null ? 'Chưa có dữ liệu' : (accountReady ? 'Ready' : 'Bị chặn'),
            ok: accountReady,
          ),
          _StatusLine(
            label: 'Transport',
            value: transport ?? '—',
            ok: transport != null,
          ),
          _StatusLine(
            label: 'Endpoint',
            value: endpoint ?? '—',
            ok: endpoint != null,
          ),
        ],
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({
    required this.label,
    required this.value,
    required this.ok,
  });

  final String label;
  final String value;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.remove_circle_outline,
            size: 16,
            color: ok ? TikFlowColors.primary : TikFlowColors.textSecondary,
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(
              color: TikFlowColors.textSecondary,
              fontSize: 13,
            ),
          ),
          const Spacer(),
          Text(
            value,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            subtitle,
            style: const TextStyle(
              color: TikFlowColors.textSecondary,
              fontSize: 11,
            ),
          ),
        ),
      ],
    );
  }
}
class _InlineError extends StatelessWidget {
  const _InlineError({
    required this.message,
    required this.onDismiss,
    this.detail,
    this.permissionRequired = false,
    required this.onShowDetails,
  });

  final String message;
  final String? detail;
  final bool permissionRequired;
  final VoidCallback onDismiss;
  final VoidCallback onShowDetails;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: TikFlowColors.danger.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border:
            Border.all(color: TikFlowColors.danger.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.error_outline_rounded,
                  color: TikFlowColors.danger, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: TikFlowColors.danger,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ),
              IconButton(
                onPressed: onDismiss,
                icon: const Icon(Icons.close_rounded, size: 18),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          if (permissionRequired)
            const Padding(
              padding: EdgeInsets.only(top: 4, left: 26),
              child: Text(
                'Trạng thái: Cần cấp quyền VPN',
                style: TextStyle(
                  color: TikFlowColors.danger,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          if (detail != null) ...[
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(left: 26),
              child: Text(
                'Giai đoạn / mã lỗi: $detail',
                style: const TextStyle(
                  color: TikFlowColors.danger,
                  fontSize: 11.5,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onShowDetails,
              icon: const Icon(Icons.bug_report_outlined, size: 16),
              label: const Text('Xem nhật ký chẩn đoán'),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpeedTestSheet extends StatefulWidget {
  const _SpeedTestSheet({required this.monitor});

  final SpeedMonitor monitor;

  @override
  State<_SpeedTestSheet> createState() => _SpeedTestSheetState();
}

class _SpeedTestSheetState extends State<_SpeedTestSheet> {
  SpeedTestResult? _result;
  bool _running = false;

  Future<void> _run() async {
    setState(() {
      _running = true;
      _result = null;
    });
    final result = await widget.monitor.run();
    if (!mounted) return;
    setState(() {
      _running = false;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Kiểm tra tốc độ',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          const Text(
            'Đo thật tới control API (tải/xuống tối đa 2 MB, tải lên 1 MB). '
            'Đây không phải băng thông tunnel VPN.',
            style: TextStyle(
              color: TikFlowColors.textSecondary,
              fontSize: 12.5,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 20),
          if (result != null) ...[
            Row(
              children: [
                Expanded(
                  child: MetricCard(
                    label: 'Download',
                    value: result.downloadMbps == null
                        ? '—'
                        : '${result.downloadMbps!.toStringAsFixed(2)} Mbps',
                    icon: Icons.south_rounded,
                    accent: TikFlowColors.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricCard(
                    label: 'Upload',
                    value: result.uploadMbps == null
                        ? '—'
                        : '${result.uploadMbps!.toStringAsFixed(2)} Mbps',
                    icon: Icons.north_rounded,
                    accent: TikFlowColors.accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Ping: ${formatLatency(result.pingMs)} · '
              'Dữ liệu: ${formatBytes(result.bytesUsed)} · '
              '${result.duration.inMilliseconds} ms',
              style: const TextStyle(
                color: TikFlowColors.textSecondary,
                fontSize: 12.5,
              ),
            ),
            const SizedBox(height: 16),
          ],
          FilledButton.icon(
            onPressed: _running ? null : _run,
            icon: _running
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Color(0xFF04140D),
                    ),
                  )
                : const Icon(Icons.speed_rounded),
            label: Text(_running ? 'Đang đo…' : 'Bắt đầu đo'),
          ),
        ],
      ),
    );
  }
}
