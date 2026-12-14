import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import 'add_share_screen.dart';
import 'source_details_screen.dart';
import 'source_widgets.dart';

class SourcesScreen extends StatefulWidget {
  const SourcesScreen({
    required this.apiClient,
    required this.onLibraryChanged,
    super.key,
  });

  final OffscreenApiClient apiClient;
  final VoidCallback onLibraryChanged;

  @override
  State<SourcesScreen> createState() => _SourcesScreenState();
}

class _SourcesScreenState extends State<SourcesScreen> {
  final _addShareNode = FocusNode(debugLabel: 'add-share');
  final _scanning = <int>{};
  final _scans = <int, ScanSummary>{};
  final _failures = <int, SourceFailure>{};
  List<MediaSource>? _sources;
  SourceFailure? _loadFailure;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _addShareNode.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final sources = await widget.apiClient.getSources();
      if (!mounted) return;
      setState(() {
        _sources = sources;
        _loadFailure = null;
      });
    } on SourceException catch (exception) {
      if (mounted) setState(() => _loadFailure = exception.failure);
    }
  }

  Future<void> _retry() async {
    // The retry button goes away once the list loads.
    _addShareNode.requestFocus();
    await _load();
  }

  Future<void> _add(Widget screen) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<bool>(builder: (_) => screen));
    if (mounted) await _load();
  }

  Future<void> _scan(MediaSource source) async {
    if (!_scanning.add(source.id)) return;
    setState(() {
      _scans.remove(source.id);
      _failures.remove(source.id);
    });

    try {
      final summary = await widget.apiClient.scanSource(source.id);
      _scans[source.id] = summary;
      widget.onLibraryChanged();
    } on SourceException catch (exception) {
      _failures[source.id] = exception.failure;
    }
    _scanning.remove(source.id);
    if (mounted) setState(() {});
  }

  Future<void> _remove(MediaSource source) async {
    if (_scanning.contains(source.id)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => _ConfirmRemoveDialog(name: source.name),
    );
    if (confirmed != true || !mounted) return;

    try {
      await widget.apiClient.removeSource(source.id);
    } on SourceException catch (exception) {
      if (mounted) setState(() => _failures[source.id] = exception.failure);
      return;
    }
    if (!mounted) return;

    // The core may give a new source the id of the removed one.
    _scans.remove(source.id);
    _failures.remove(source.id);
    widget.onLibraryChanged();
    _addShareNode.requestFocus();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final local = ConnectionScope.localAccessOf(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 28, 40, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.navSources,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 20),
          if (!local)
            SourceStatus(l10n.sourcesLocalOnly)
          else
            Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                TvButton(
                  label: l10n.sourcesAddShare,
                  icon: Icons.lan_rounded,
                  focusNode: _addShareNode,
                  onSelect: () =>
                      _add(AddShareScreen(apiClient: widget.apiClient)),
                ),
                TvButton(
                  label: l10n.sourcesAddFolder,
                  icon: Icons.create_new_folder_rounded,
                  onSelect: () => _add(
                    SourceDetailsScreen.folder(apiClient: widget.apiClient),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 24),
          Expanded(child: _buildList(l10n, local)),
        ],
      ),
    );
  }

  Widget _buildList(OffscreenLocalizations l10n, bool local) {
    final failure = _loadFailure;
    if (failure != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SourceStatus(sourceFailureMessage(l10n, failure), isError: true),
          const SizedBox(height: 14),
          TvButton(label: l10n.sourceRetry, onSelect: _retry),
        ],
      );
    }

    final sources = _sources;
    if (sources == null) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (sources.isEmpty) {
      return Text(
        l10n.sourcesEmpty,
        style: TextStyle(color: Colors.white.withAlpha(120), fontSize: 16),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 40),
      child: Column(
        children: [
          for (final source in sources)
            Padding(
              key: ValueKey(source.id),
              padding: const EdgeInsets.only(bottom: 14),
              child: _buildRow(l10n, source, local),
            ),
        ],
      ),
    );
  }

  Widget _buildRow(
    OffscreenLocalizations l10n,
    MediaSource source,
    bool local,
  ) {
    final scanning = _scanning.contains(source.id);
    final scan = _scans[source.id];
    final failure = _failures[source.id];

    return _SourceRow(
      source: source,
      status: scanning
          ? SourceStatus(l10n.sourceScanning, busy: true)
          : failure != null
          ? SourceStatus(sourceFailureMessage(l10n, failure), isError: true)
          : scan != null
          ? SourceStatus(
              l10n.sourceScanResult(
                scan.added,
                scan.removed,
                scan.moved,
                scan.modified,
              ),
            )
          : null,
      actions: [
        if (local) ...[
          TvButton(
            label: l10n.sourceScan,
            icon: Icons.refresh_rounded,
            onSelect: () => _scan(source),
          ),
          TvButton(
            label: l10n.sourceRemove,
            icon: Icons.delete_outline_rounded,
            onSelect: () => _remove(source),
          ),
        ],
      ],
    );
  }
}

class _SourceRow extends StatelessWidget {
  const _SourceRow({
    required this.source,
    required this.status,
    required this.actions,
  });

  final MediaSource source;
  final Widget? status;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            source.kind == 'local' ? Icons.folder_rounded : Icons.lan_rounded,
            size: 32,
            color: Colors.white.withAlpha(120),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  source.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  source.uri,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white.withAlpha(140)),
                ),
                const SizedBox(height: 14),
                // Under the text, so that the down arrow reaches them from the
                // buttons above instead of going to the navigation rail.
                Wrap(spacing: 14, runSpacing: 14, children: actions),
                if (status != null) ...[const SizedBox(height: 10), status!],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfirmRemoveDialog extends StatelessWidget {
  const _ConfirmRemoveDialog({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return TvBackScope(
      child: AlertDialog(
        title: Text(l10n.sourceRemoveTitle(name)),
        content: Text(l10n.sourceRemoveMessage),
        actions: [
          TvButton(
            label: l10n.sourceCancel,
            autofocus: true,
            onSelect: () => Navigator.of(context).pop(false),
          ),
          TvButton(
            label: l10n.sourceRemove,
            onSelect: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
  }
}
