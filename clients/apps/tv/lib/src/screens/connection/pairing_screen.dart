import 'dart:io';

import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import '../sources/source_widgets.dart';

/// Asks for the code of a server this client is not paired with.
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
      _name.text =
          hostDeviceName() ??
          OffscreenLocalizations.of(context).deviceDefaultName;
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
    final l10n = OffscreenLocalizations.of(context);
    setState(() {
      _busy = false;
      _error = switch (failure) {
        null => null,
        PairingFailure.wrongCode => l10n.pairingWrongCode,
        PairingFailure.noCode => l10n.pairingNoCode,
        PairingFailure.unreachable => l10n.pairingUnreachable,
        PairingFailure.unknown => l10n.pairingFailed,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final request = widget.controller.pairingRequest!;
    final hint = TextStyle(color: Colors.white.withAlpha(140), fontSize: 15);
    final error = _error;

    return SourceFormPage(
      title: l10n.pairingTitle(request.serverName),
      subtitle: l10n.pairingCompare,
      children: [
        if (request.identityChanged) ...[
          SourceStatus(l10n.pairingIdentityChanged, isError: true),
          const SizedBox(height: 16),
        ],
        Text(
          l10n.securityCode(request.certificate.securityCode),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(l10n.pairingWhere, style: hint),
        const SizedBox(height: 24),
        TvTextField(
          controller: _code,
          label: l10n.pairingCode,
          autofocus: true,
          onSubmitted: _submit,
        ),
        const SizedBox(height: 16),
        TvTextField(controller: _name, label: l10n.pairingDeviceName),
        const SizedBox(height: 24),
        Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            TvButton(label: l10n.pairingSubmit, onSelect: _submit),
            TvButton(label: l10n.serverChange, onSelect: widget.onChangeServer),
          ],
        ),
        const SizedBox(height: 16),
        if (_busy)
          SourceStatus(l10n.sourceConnecting, busy: true)
        else if (error != null)
          SourceStatus(error, isError: true),
      ],
    );
  }
}
