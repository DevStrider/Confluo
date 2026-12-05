import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config/api_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/shuriken_loader.dart';
import '../../models/social_platform.dart';
import '../../services/sources/social_source.dart';
import '../../state/accounts_controller.dart';
import '../widgets/common.dart';

Future<void> showConnectSheet(BuildContext context, SocialPlatform platform) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => ConnectSheet(platform: platform),
  );
}

/// Log in with OAuth, or paste a token / app password.
class ConnectSheet extends StatefulWidget {
  const ConnectSheet({super.key, required this.platform});

  final SocialPlatform platform;

  @override
  State<ConnectSheet> createState() => _ConnectSheetState();
}

class _ConnectSheetState extends State<ConnectSheet> {
  final _form = GlobalKey<FormState>();
  final _token = TextEditingController();
  final _instance = TextEditingController(text: ApiConfig.defaultMastodonInstance);
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_token, _instance, _identifier, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<Object?> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (!mounted) return;
      Navigator.pop(context);
      showSnack(context, '${widget.platform.label} connected');
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = context.read<AccountsController>();
    final source = accounts.registry[widget.platform];
    final fields = source.manualFields;
    final p = widget.platform;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  PlatformBadge(p, showLabel: true),
                  const SizedBox(width: 10),
                  Text(
                    'Connect ${p.label}',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (p == SocialPlatform.mastodon) ...[
                TextFormField(
                  controller: _instance,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Instance',
                    hintText: 'https://mastodon.social',
                    prefixIcon: Icon(Icons.dns_outlined),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (p != SocialPlatform.bluesky) ...[
                FilledButton.icon(
                  icon: const Icon(Icons.login_rounded),
                  label: Text('Log in with ${p.label}'),
                  onPressed:
                      _busy || !source.oauthAvailable
                          ? null
                          : () => _run(() => accounts.connectWithOAuth(p, instanceUrl: _instance.text)),
                ),
                if (!source.oauthAvailable)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      source.oauthHint,
                      style: const TextStyle(color: AppColors.slate, fontSize: 12.5),
                    ),
                  ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Row(
                    children: [
                      Expanded(child: Divider()),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: Text('or connect manually', style: TextStyle(color: AppColors.slate)),
                      ),
                      Expanded(child: Divider()),
                    ],
                  ),
                ),
              ],
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AppColors.foam, borderRadius: BorderRadius.circular(12)),
                child: Text(source.manualHelp, style: const TextStyle(fontSize: 13, color: AppColors.abyss)),
              ),
              const SizedBox(height: 12),
              if (fields.contains(CredentialField.identifier)) ...[
                TextFormField(
                  controller: _identifier,
                  decoration: const InputDecoration(
                    labelText: 'Handle',
                    hintText: 'name.bsky.social',
                    prefixIcon: Icon(Icons.alternate_email_rounded),
                  ),
                  validator: _required,
                ),
                const SizedBox(height: 12),
              ],
              if (fields.contains(CredentialField.appPassword)) ...[
                TextFormField(
                  controller: _password,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'App password',
                    hintText: 'xxxx-xxxx-xxxx-xxxx',
                    prefixIcon: Icon(Icons.key_rounded),
                  ),
                  validator: _required,
                ),
                const SizedBox(height: 12),
              ],
              if (fields.contains(CredentialField.accessToken)) ...[
                TextFormField(
                  controller: _token,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Access token',
                    prefixIcon: Icon(Icons.vpn_key_outlined),
                  ),
                  validator: _required,
                ),
                const SizedBox(height: 12),
              ],
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(_error!, style: const TextStyle(color: AppColors.hatBand)),
                ),
              OutlinedButton(
                onPressed:
                    _busy
                        ? null
                        : () {
                          if (!_form.currentState!.validate()) return;
                          _run(
                            () => accounts.connectManually(
                              p,
                              ManualCredentials(
                                accessToken: _token.text,
                                instanceUrl: _instance.text,
                                identifier: _identifier.text,
                                password: _password.text,
                              ),
                            ),
                          );
                        },
                child: _busy ? const ShurikenLoader(size: 20) : const Text('Connect'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;
}
