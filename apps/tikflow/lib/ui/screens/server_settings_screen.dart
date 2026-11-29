import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../auth/session_manager.dart';
import '../../core/theme.dart';
import '../../networking/api_exception.dart';
import '../../networking/server_config.dart';
import '../../networking/server_settings_controller.dart';
import '../../vpn/vpn_manager.dart';

class ServerSettingsScreen extends StatefulWidget {
  const ServerSettingsScreen({super.key});

  @override
  State<ServerSettingsScreen> createState() => _ServerSettingsScreenState();
}

class _ServerSettingsScreenState extends State<ServerSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _host;
  late final TextEditingController _port;
  late final TextEditingController _basePath;
  late ApiScheme _scheme;
  late bool _riskAccepted;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final config = context.read<ServerSettingsController>().config;
    _scheme = config.scheme;
    _host = TextEditingController(text: config.host);
    _port = TextEditingController(
      text: config.port == null ? '' : config.port.toString(),
    );
    _basePath = TextEditingController(text: config.basePath);
    _riskAccepted = config.httpRiskAccepted;
  }

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    _basePath.dispose();
    super.dispose();
  }

  ServerConfig? _buildConfig() {
    final portText = _port.text.trim();
    final port = portText.isEmpty ? null : int.tryParse(portText);
    if (portText.isNotEmpty && port == null) return null;
    return ServerConfig(
      scheme: _scheme,
      host: _host.text.trim(),
      port: port,
      basePath: _basePath.text.trim(),
      httpRiskAccepted: _riskAccepted,
    );
  }

  Future<bool> _confirmHttpRisk() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: TikFlowColors.surface,
        title: const Text('Xác nhận rủi ro HTTP'),
        content: const Text(
          'HTTP không mã hóa dữ liệu. Mật khẩu và token có thể bị nghe lén '
          'hoặc sửa đổi trên mạng công cộng. Chỉ dùng HTTP trên mạng tin cậy '
          'và khi server không hỗ trợ HTTPS.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Huỷ'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Tôi hiểu, dùng HTTP'),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _error = null);

    ServerConfig next;
    try {
      final built = _buildConfig();
      if (built == null) {
        throw const ApiException(
            code: 'invalid_server_url', detail: 'invalid_port');
      }
      next = built;
    } on ApiException catch (error) {
      setState(() => _error = error.userMessage);
      return;
    }

    if (next.isHttp) {
      if (!_riskAccepted) {
        setState(() {
          _error =
              'Bạn phải xác nhận rủi ro trước khi lưu cấu hình HTTP.';
        });
        return;
      }
      if (!(await _confirmHttpRisk())) return;
      if (!mounted) return;
    }

    final settings = context.read<ServerSettingsController>();
    setState(() => _saving = true);
    try {
      final requiresReauth = await settings.apply(next);
      if (!mounted) return;

      if (requiresReauth) {
        await context.read<VpnManager>().teardown();
        if (!mounted) return;
        await context.read<SessionManager>().logout(callServer: false);
        if (!mounted) return;
        Navigator.of(context).popUntil((route) => route.isFirst);
        return;
      }
      Navigator.of(context).maybePop();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.userMessage);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<ServerSettingsController>();
    ServerConfig? preview;
    try {
      preview = _buildConfig();
    } catch (_) {
      preview = null;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cấu hình máy chủ'),
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            _CurrentTransportCard(
              protocolLabel: settings.protocolLabel,
              baseUrl: settings.baseUrl,
              webSocketUrl: settings.webSocketUrl,
              isHttp: settings.isHttp,
            ),
            const SizedBox(height: 18),
            const Text(
              'Giao thức',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            SegmentedButton<ApiScheme>(
              segments: const [
                ButtonSegment<ApiScheme>(
                  value: ApiScheme.http,
                  label: Text('HTTP'),
                  icon: Icon(Icons.http_rounded, size: 18),
                ),
                ButtonSegment<ApiScheme>(
                  value: ApiScheme.https,
                  label: Text('HTTPS'),
                  icon: Icon(Icons.https_rounded, size: 18),
                ),
              ],
              selected: <ApiScheme>{_scheme},
              onSelectionChanged: (selection) {
                setState(() => _scheme = selection.first);
              },
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: _host,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'Hostname',
                prefixIcon: Icon(Icons.dns_outlined),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Nhập hostname của máy chủ.';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _port,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Port (để trống = 80/443)',
                prefixIcon: Icon(Icons.numbers_rounded),
              ),
              validator: (value) {
                final text = value?.trim() ?? '';
                if (text.isEmpty) return null;
                final port = int.tryParse(text);
                if (port == null || port < 1 || port > 65535) {
                  return 'Port phải nằm trong khoảng 1–65535.';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _basePath,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'Base path (tuỳ chọn)',
                prefixIcon: Icon(Icons.folder_outlined),
              ),
            ),
            const SizedBox(height: 16),
            _PreviewCard(
              apiUrl: preview?.baseUrl ?? '—',
              socketUrl: preview == null
                  ? '—'
                  : preview.webSocketUri('/ws').toString(),
              valid: preview != null,
            ),
            if (_scheme == ApiScheme.http) ...[
              const SizedBox(height: 16),
              _HttpWarningCard(
                domains: settings.atsHttpDomains,
                riskAccepted: _riskAccepted,
                onChanged: (value) =>
                    setState(() => _riskAccepted = value ?? false),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 16),
              _ErrorCard(message: _error!),
            ],
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Color(0xFF04140D),
                      ),
                    )
                  : const Icon(Icons.save_outlined, size: 20),
              label: Text(_saving ? 'Đang lưu…' : 'Lưu cấu hình'),
            ),
            const SizedBox(height: 14),
            const Text(
              'Thay đổi hostname, port, base path hoặc giao thức sẽ đăng xuất '
              'để tránh gửi token của máy chủ cũ tới máy chủ mới. Cấu hình '
              'được lưu lại sau khi khởi động lại ứng dụng.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: TikFlowColors.textSecondary,
                fontSize: 11.5,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CurrentTransportCard extends StatelessWidget {
  const _CurrentTransportCard({
    required this.protocolLabel,
    required this.baseUrl,
    required this.webSocketUrl,
    required this.isHttp,
  });

  final String protocolLabel;
  final String baseUrl;
  final String webSocketUrl;
  final bool isHttp;

  @override
  Widget build(BuildContext context) {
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
          Row(
            children: [
              const Text(
                'Đang sử dụng',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: (isHttp ? TikFlowColors.danger : TikFlowColors.primary)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  protocolLabel,
                  style: TextStyle(
                    color: isHttp
                        ? TikFlowColors.danger
                        : TikFlowColors.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _Line(label: 'API', value: baseUrl),
          const SizedBox(height: 6),
          _Line(label: 'WebSocket', value: webSocketUrl),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 84,
          child: Text(
            label,
            style: const TextStyle(
              color: TikFlowColors.textSecondary,
              fontSize: 12.5,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({
    required this.apiUrl,
    required this.socketUrl,
    required this.valid,
  });

  final String apiUrl;
  final String socketUrl;
  final bool valid;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: TikFlowColors.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: TikFlowColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            valid ? 'URL sau khi lưu' : 'URL không hợp lệ',
            style: TextStyle(
              color: valid ? TikFlowColors.primary : TikFlowColors.danger,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 8),
          SelectableText(
            'REST: $apiUrl',
            style: const TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 4),
          SelectableText(
            'WS: $socketUrl',
            style: const TextStyle(fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _HttpWarningCard extends StatelessWidget {
  const _HttpWarningCard({
    required this.domains,
    required this.riskAccepted,
    required this.onChanged,
  });

  final List<String> domains;
  final bool riskAccepted;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: TikFlowColors.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border:
            Border.all(color: TikFlowColors.danger.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.warning_amber_rounded,
                  color: TikFlowColors.danger, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'HTTP không mã hóa',
                  style: TextStyle(
                    color: TikFlowColors.danger,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Dữ liệu có thể bị nghe lén hoặc sửa đổi. Không dùng HTTP trên '
            'mạng công cộng; mật khẩu và token sẽ được gửi dưới dạng rõ.',
            style: TextStyle(
              color: TikFlowColors.textSecondary,
              fontSize: 12.5,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'iOS ATS chỉ cho phép HTTP cho: ${domains.join(', ')}. '
            'Với hostname khác, hãy dùng HTTPS hoặc thêm domain vào '
            'NSExceptionDomains lúc build.',
            style: const TextStyle(
              color: TikFlowColors.textSecondary,
              fontSize: 11.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 6),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: riskAccepted,
            onChanged: onChanged,
            title: const Text(
              'Tôi hiểu rủi ro và vẫn muốn dùng HTTP.',
              style: TextStyle(fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});

  final String message;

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
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded,
              color: TikFlowColors.danger, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: TikFlowColors.danger,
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
