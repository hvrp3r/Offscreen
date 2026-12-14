import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';

/// Asks for the address of a server, and hands it over once it answers.
class ServerAddressScreen extends StatefulWidget {
  const ServerAddressScreen({
    required this.controller,
    required this.onChosen,
    super.key,
  });

  final CoreController controller;
  final ValueChanged<Uri> onChosen;

  /// Opens the screen over the app, then connects to the new server.
  static Future<void> change(
    BuildContext context,
    CoreController controller,
  ) async {
    final navigator = Navigator.of(context);
    final address = await navigator.push(
      MaterialPageRoute<Uri>(
        builder: (context) => ServerAddressScreen(
          controller: controller,
          onChosen: (address) => Navigator.of(context).pop(address),
        ),
      ),
    );
    if (address == null) return;
    navigator.popUntil((route) => route.isFirst);
    await controller.choose(CoreChoice.network(address));
  }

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
    setState(() {
      _busy = false;
      _error = address == null
          ? OffscreenLocalizations.of(context).serverNoAnswer
          : null;
    });
    if (address != null) widget.onChosen(address);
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
    setState(() {
      _busy = false;
      _error = answers ? null : l10n.serverNoAnswer;
    });
    if (answers) widget.onChosen(address);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final found = _found;

    return Scaffold(
      appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.connectionNetwork,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 16),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.serversFound),
                subtitle: found == null
                    ? Text(l10n.serversSearching)
                    : found.isEmpty
                    ? Text(l10n.serversNone)
                    : null,
                trailing: found == null
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : IconButton(
                        tooltip: l10n.serversSearchAgain,
                        onPressed: _search,
                        icon: const Icon(Icons.refresh),
                      ),
              ),
              for (final server in found ?? const <DiscoveredServer>[])
                Card(
                  key: ValueKey(server.id),
                  child: ListTile(
                    leading: const Icon(Icons.dns_outlined),
                    title: Text(server.name),
                    subtitle: Text(server.hosts.first),
                    onTap: () => _choose(server),
                  ),
                ),
              const SizedBox(height: 16),
              TextField(
                controller: _address,
                keyboardType: TextInputType.url,
                autocorrect: false,
                enableSuggestions: false,
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: l10n.serverAddress,
                  helperText: l10n.serverAddressExample,
                  errorText: _error,
                  errorMaxLines: 3,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.serverConnect),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
