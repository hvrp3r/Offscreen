import 'dart:io';

import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';

String pairingFailureMessage(
  OffscreenLocalizations l10n,
  PairingFailure failure,
) => switch (failure) {
  PairingFailure.wrongCode => l10n.pairingWrongCode,
  PairingFailure.noCode => l10n.pairingNoCode,
  PairingFailure.unreachable => l10n.pairingUnreachable,
  PairingFailure.unknown => l10n.pairingFailed,
};

String defaultDeviceName(OffscreenLocalizations l10n) =>
    hostDeviceName() ?? l10n.deviceDefaultName;

/// Asks for the code of a server this device is not paired with.
class PairingScreen extends StatefulWidget {
  const PairingScreen({
    required this.controller,
    required this.onChangeServer,
    super.key,
  });

  final CoreController controller;
  final VoidCallback onChangeServer;

  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  final _code = TextEditingController();
  final _name = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_name.text.isEmpty) {
      _name.text = defaultDeviceName(OffscreenLocalizations.of(context));
    }
  }

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final failure = await widget.controller.pair(
      code: _code.text.replaceAll(' ', ''),
      deviceName: _name.text,
      platform: Platform.operatingSystem,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = failure == null
          ? null
          : pairingFailureMessage(OffscreenLocalizations.of(context), failure);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final theme = Theme.of(context);
    final request = widget.controller.pairingRequest!;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.pairingTitle(request.serverName),
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 16),
              if (request.identityChanged) ...[
                Text(
                  l10n.pairingIdentityChanged,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
                const SizedBox(height: 16),
              ],
              Text(l10n.pairingCompare),
              const SizedBox(height: 16),
              Text(
                l10n.securityCode(request.certificate.securityCode),
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(l10n.pairingWhere, style: theme.textTheme.bodySmall),
              const SizedBox(height: 24),
              TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                maxLength: 6,
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: l10n.pairingCode,
                  errorText: _error,
                  errorMaxLines: 3,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _name,
                maxLength: 64,
                decoration: InputDecoration(
                  labelText: l10n.pairingDeviceName,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.pairingSubmit),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: widget.onChangeServer,
                child: Text(l10n.serverChange),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
