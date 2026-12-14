import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import '../sources/source_widgets.dart';

/// Asks for the address of a server, and returns it once it answers.
class ServerAddressScreen extends StatefulWidget {
  const ServerAddressScreen({required this.controller, super.key});

  final CoreController controller;

  @override
  State<ServerAddressScreen> createState() => _ServerAddressScreenState();
}

class _ServerAddressScreenState extends State<ServerAddressScreen> {
  late final _address = TextEditingController(
    text: widget.controller.choice?.address?.toString(),
  );
  bool _busy = false;
  String? _error;
  List<DiscoveredServer>? _found;

  @override
  void initState() {
    super.initState();
    _search();
  }

  Future<void> _search() async {
    setState(() => _found = null);
    final found = await widget.controller.discover();
    if (mounted) setState(() => _found = found);
  }

  Future<void> _choose(DiscoveredServer server) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final address = await widget.controller.locate(server);
    if (!mounted) return;
    if (address != null) {
      Navigator.of(context).pop(address);
      return;
    }
    setState(() {
      _busy = false;
      _error = OffscreenLocalizations.of(context).serverNoAnswer;
    });
  }

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final l10n = OffscreenLocalizations.of(context);
    final address = parseServerAddress(_address.text);
    if (address == null) {
      setState(() => _error = l10n.sourceErrorAddress);
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    final answers = await widget.controller.answers(address);
    if (!mounted) return;
    if (answers) {
      Navigator.of(context).pop(address);
      return;
    }
    setState(() {
      _busy = false;
      _error = l10n.serverNoAnswer;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final error = _error;
    final found = _found;

    return SourceFormPage(
      title: l10n.connectionNetwork,
      subtitle: l10n.serverAddressExample,
      children: [
        Text(l10n.serversFound, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        if (found == null)
          SourceStatus(l10n.serversSearching, busy: true)
        else ...[
          if (found.isEmpty) SourceStatus(l10n.serversNone),
          for (final server in found)
            Padding(
              key: ValueKey(server.id),
              padding: const EdgeInsets.only(bottom: 10),
              child: TvButton(
                label: '${server.name}  ·  ${server.hosts.first}',
                icon: Icons.dns_rounded,
                onSelect: () => _choose(server),
              ),
            ),
          const SizedBox(height: 4),
          TvButton(label: l10n.serversSearchAgain, onSelect: _search),
        ],
        const SizedBox(height: 28),
        TvTextField(
          controller: _address,
          label: l10n.serverAddress,
          autofocus: true,
          onSubmitted: _submit,
        ),
        const SizedBox(height: 24),
        TvButton(label: l10n.serverConnect, onSelect: _submit),
        const SizedBox(height: 16),
        if (_busy)
          SourceStatus(l10n.sourceConnecting, busy: true)
        else if (error != null)
          SourceStatus(error, isError: true),
      ],
    );
  }
}
