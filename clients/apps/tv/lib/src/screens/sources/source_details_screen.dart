import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import 'source_widgets.dart';

/// Last step before a source is saved: a local folder, or a picked share.
class SourceDetailsScreen extends StatefulWidget {
  const SourceDetailsScreen.folder({required this.apiClient, super.key})
    : address = null,
      share = null,
      credentials = null;

  const SourceDetailsScreen.share({
    required this.apiClient,
    required String this.address,
    required String this.share,
    required this.credentials,
    super.key,
  });

  final OffscreenApiClient apiClient;
  final String? address;
  final String? share;
  final SourceCredentials? credentials;

  @override
  State<SourceDetailsScreen> createState() => _SourceDetailsScreenState();
}

class _SourceDetailsScreenState extends State<SourceDetailsScreen> {
  late final _name = TextEditingController(text: widget.share);
  final _folder = TextEditingController();
  bool _busy = false;
  bool _saving = false;
  bool _tested = false;
  String? _error;

  bool get _isShare => widget.share != null;

  @override
  void dispose() {
    _name.dispose();
    _folder.dispose();
    super.dispose();
  }

  List<String> _segments(String path) =>
      path.split(RegExp(r'[/\\]')).where((s) => s.isNotEmpty).toList();

  String? _uri() {
    final folder = _folder.text.trim();
    if (!_isShare) return folder.isEmpty ? null : folder;
    return [widget.address, widget.share, ..._segments(folder)].join('/');
  }

  String _sourceName(String uri) {
    final name = _name.text.trim();
    if (name.isNotEmpty) return name;
    return widget.share ?? _segments(uri).lastOrNull ?? uri;
  }

  Future<void> _submit({required bool save}) async {
    if (_busy) return;
    final l10n = OffscreenLocalizations.of(context);
    final uri = _uri();
    if (uri == null) {
      setState(() => _error = l10n.sourceFolderRequired);
      return;
    }

    setState(() {
      _busy = true;
      _saving = save;
      _tested = false;
      _error = null;
    });

    final kind = _isShare ? 'smb' : 'local';
    try {
      if (save) {
        await widget.apiClient.addSource(
          name: _sourceName(uri),
          kind: kind,
          uri: uri,
          credentials: widget.credentials,
        );
      } else {
        await widget.apiClient.testSource(
          kind: kind,
          uri: uri,
          credentials: widget.credentials,
        );
      }
    } on SourceException catch (exception) {
      if (mounted) {
        setState(() {
          _busy = false;
          _saving = false;
          _error = sourceFailureMessage(l10n, exception.failure);
        });
      }
      return;
    }
    if (!mounted) return;

    setState(() {
      _busy = false;
      _saving = false;
      _tested = !save;
    });
    if (save) {
      // Lets PopScope see that saving is over.
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final error = _error;
    final nameField = TvTextField(controller: _name, label: l10n.sourceName);

    // Leaving while the source is being saved would hide whether it was.
    return PopScope(
      canPop: !_saving,
      child: SourceFormPage(
        title: _isShare ? l10n.sourcesAddShare : l10n.sourcesAddFolder,
        subtitle: _isShare ? '${widget.address}/${widget.share}' : null,
        children: [
          if (_isShare) ...[
            nameField,
            const SizedBox(height: 16),
            TvTextField(controller: _folder, label: l10n.shareFolder),
          ] else ...[
            TvTextField(
              controller: _folder,
              label: l10n.sourceFolderPath,
              autofocus: true,
            ),
            const SizedBox(height: 16),
            nameField,
          ],
          const SizedBox(height: 24),
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              TvButton(
                label: l10n.sourceTest,
                onSelect: () => _submit(save: false),
              ),
              TvButton(
                label: l10n.sourceAdd,
                autofocus: _isShare,
                onSelect: () => _submit(save: true),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_busy)
            SourceStatus(l10n.sourceConnecting, busy: true)
          else if (error != null)
            SourceStatus(error, isError: true)
          else if (_tested)
            SourceStatus(l10n.sourceTestSuccess),
        ],
      ),
    );
  }
}
