import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import 'share_picker_screen.dart';
import 'source_widgets.dart';

/// Server address and credentials of an SMB share.
class AddShareScreen extends StatefulWidget {
  const AddShareScreen({required this.apiClient, super.key});

  final OffscreenApiClient apiClient;

  @override
  State<AddShareScreen> createState() => _AddShareScreenState();
}

class _AddShareScreenState extends State<AddShareScreen> {
  final _server = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _domain = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _server.dispose();
    _username.dispose();
    _password.dispose();
    _domain.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final l10n = OffscreenLocalizations.of(context);
    final server = _server.text.trim();
    if (server.isEmpty) {
      setState(() => _error = l10n.sourceServerRequired);
      return;
    }

    final username = _username.text.trim();
    final credentials = username.isEmpty
        ? null
        : SourceCredentials(
            username: username,
            password: _password.text,
            domain: _domain.text.trim(),
          );
    _password.clear();
    setState(() {
      _busy = true;
      _error = null;
    });

    final ShareList shares;
    try {
      shares = await widget.apiClient.listShares(
        server,
        credentials: credentials,
      );
    } on SourceException catch (exception) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = sourceFailureMessage(l10n, exception.failure);
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);

    final added = await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => SharePickerScreen(
          apiClient: widget.apiClient,
          shares: shares,
          credentials: credentials,
        ),
      ),
    );
    if (added == true && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final error = _error;

    return SourceFormPage(
      title: l10n.sourcesAddShare,
      children: [
        TvTextField(
          controller: _server,
          label: l10n.shareServer,
          autofocus: true,
        ),
        const SizedBox(height: 16),
        TvTextField(controller: _username, label: l10n.shareUsername),
        const SizedBox(height: 16),
        TvTextField(
          controller: _password,
          label: l10n.sharePassword,
          obscureText: true,
        ),
        const SizedBox(height: 16),
        TvTextField(
          controller: _domain,
          label: l10n.shareDomain,
          onSubmitted: _submit,
        ),
        const SizedBox(height: 24),
        TvButton(label: l10n.shareList, onSelect: _submit),
        const SizedBox(height: 16),
        if (_busy)
          SourceStatus(l10n.sourceConnecting, busy: true)
        else if (error != null)
          SourceStatus(error, isError: true),
      ],
    );
  }
}
