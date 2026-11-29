import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../auth/session_manager.dart';
import '../../core/theme.dart';
import '../../networking/server_settings_controller.dart';
import '../../services/server_status_service.dart';
import '../widgets/tikflow_logo.dart';
import 'server_settings_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<ServerStatusService>().check();
    });
  }

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;
    FocusScope.of(context).unfocus();
    await context.read<SessionManager>().login(
          _username.text,
          _password.text,
        );
  }

  void _openServerSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ServerSettingsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionManager>();
    final server = context.watch<ServerStatusService>();
    final settings = context.watch<ServerSettingsController>();

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.topCenter,
            radius: 1.2,
            colors: [Color(0xFF13233A), TikFlowColors.background],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(
                        child: TikFlowLogo(size: 76, showWordmark: true),
                      ),
                      const SizedBox(height: 36),
                      const Text(
                        'Đăng nhập nội bộ',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'TikFlow chỉ dành cho tài khoản được hệ thống cấp. '
                        'Không có đăng ký công khai.',
                        style: TextStyle(
                          color: TikFlowColors.textSecondary,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 20),
                      _ServerStatusRow(
                        checking: server.checking,
                        health: server.health,
                        error: server.error,
                        protocolLabel: settings.protocolLabel,
                        isHttp: settings.isHttp,
                        onRefresh: server.check,
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: _openServerSettings,
                          icon: const Icon(Icons.settings_outlined, size: 18),
                          label: const Text('Cấu hình máy chủ'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _username,
                        autofillHints: const [AutofillHints.username],
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: const InputDecoration(
                          labelText: 'Username',
                          prefixIcon: Icon(Icons.person_outline_rounded),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Nhập username.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _password,
                        obscureText: _obscure,
                        autofillHints: const [AutofillHints.password],
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: 'Password',
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: IconButton(
                            tooltip: _obscure ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                            icon: Icon(
                              _obscure
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () =>
                                setState(() => _obscure = !_obscure),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Nhập password.';
                          }
                          return null;
                        },
                      ),
                      if (session.errorMessage != null) ...[
                        const SizedBox(height: 14),
                        _ErrorBox(message: session.errorMessage!),
                      ],
                      const SizedBox(height: 22),
                      FilledButton(
                        onPressed: session.busy ? null : _submit,
                        child: session.busy
                            ? const SizedBox(
                                height: 22,
                                width: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.4,
                                  color: Color(0xFF04140D),
                                ),
                              )
                            : const Text('Đăng nhập'),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Phiên đăng nhập được lưu an toàn trong iOS Keychain. '
                        'Mật khẩu không bao giờ được lưu lại.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: TikFlowColors.textSecondary,
                          fontSize: 12,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ServerStatusRow extends StatelessWidget {
  const _ServerStatusRow({
    required this.checking,
    required this.health,
    required this.error,
    required this.protocolLabel,
    required this.isHttp,
    required this.onRefresh,
  });

  final bool checking;
  final BackendHealth? health;
  final String? error;
  final String protocolLabel;
  final bool isHttp;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final online = health != null;
    final color = online
        ? TikFlowColors.primary
        : (error == null ? TikFlowColors.textSecondary : TikFlowColors.danger);
    final label = checking
        ? 'Đang kiểm tra máy chủ qua $protocolLabel…'
        : online
            ? '$protocolLabel hợp lệ · ${health?.latencyMs ?? '—'} ms'
            : (error ?? 'Chưa kiểm tra máy chủ');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: TikFlowColors.surface.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: TikFlowColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (checking)
                const SizedBox(
                  height: 14,
                  width: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Container(
                  width: 9,
                  height: 9,
                  decoration:
                      BoxDecoration(color: color, shape: BoxShape.circle),
                ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(color: color, fontSize: 12.5),
                ),
              ),
              if (!checking && error != null)
                TextButton(
                  onPressed: onRefresh,
                  child: const Text('Thử lại'),
                ),
              IconButton(
                onPressed: checking ? null : onRefresh,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                visualDensity: VisualDensity.compact,
                tooltip: 'Kiểm tra lại',
              ),
            ],
          ),
          if (isHttp)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Cảnh báo: HTTP không mã hóa; dữ liệu có thể bị nghe lén.',
                style: TextStyle(
                  color: TikFlowColors.danger,
                  fontSize: 11.5,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: TikFlowColors.danger.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: TikFlowColors.danger.withValues(alpha: 0.4)),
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
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
