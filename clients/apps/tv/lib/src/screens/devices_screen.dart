import 'dart:async';

import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import '../widgets/qr_code.dart';
import 'sources/source_widgets.dart';

/// Lets other devices connect to the core of this machine, and revokes them.
class DevicesScreen extends StatefulWidget {
  const DevicesScreen({required this.controller, super.key});

  /// How often a shown code is checked, to tell when a device used it.
  static const refreshInterval = Duration(seconds: 2);

  final CoreController controller;

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  final _pairFocus = FocusNode(debugLabel: 'pair');
  PairingStatus? _status;
  List<PairedDevice> _devices = const [];
  Timer? _timer;
  bool _busy = true;
  bool _failed = false;
  String? _justPaired;
  String? _revoking;

  OffscreenApiClient get _client => widget.controller.client!;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pairFocus.dispose();
    // A code nobody looks at has no reason to stay valid.
    if (_status?.code != null) unawaited(_client.cancelPairingCode());
    super.dispose();
  }

  Future<void> _load() async {
    PairingStatus? status;
    List<PairedDevice>? devices;
    try {
      status = await _client.getPairingStatus();
      devices = await _client.getDevices();
    } on CoreUnavailableException {
      // Shown below.
    }
    if (!mounted) return;
    _show(status, devices);
  }

  void _show(PairingStatus? status, List<PairedDevice>? devices) {
    setState(() {
      _busy = false;
      _failed = status == null || devices == null;
      if (status == null || devices == null) return;

      final known = {for (final device in _devices) device.id};
      final added = devices.where((device) => !known.contains(device.id));
      if (_status?.code != null && status.code == null && added.isNotEmpty) {
        _justPaired = added.last.name;
      }
      _status = status;
      _devices = devices;
    });
    _timer?.cancel();
    if (_status?.code != null) {
      _timer = Timer(DevicesScreen.refreshInterval, _load);
    }
  }

  Future<void> _setSharing(bool shared) async {
    setState(() {
      _busy = true;
      _justPaired = null;
    });
    await widget.controller.setSharing(shared);
    if (!mounted) return;
    await _load();
  }

  Future<void> _togglePairing() async {
    if (_status?.code != null) {
      await _client.cancelPairingCode();
    } else {
      setState(() => _justPaired = null);
      try {
        await _client.newPairingCode();
      } on CoreUnavailableException {
        if (mounted) setState(() => _failed = true);
        return;
      }
    }
    if (mounted) await _load();
  }

  // Revoking takes a second press, as it cannot be undone.
  Future<void> _revoke(PairedDevice device) async {
    if (_revoking != device.id) {
      setState(() => _revoking = device.id);
      return;
    }
    setState(() {
      _revoking = null;
      _justPaired = null;
    });
    _pairFocus.requestFocus();
    try {
      await _client.removeDevice(device.id);
    } on CoreUnavailableException {
      if (mounted) setState(() => _failed = true);
      return;
    }
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final hint = TextStyle(color: Colors.white.withAlpha(140), fontSize: 15);
    final controller = widget.controller;
    final ownCore = controller.choice?.isThisComputer ?? false;
    final status = _status;
    final code = status?.code;
    final shared = status?.shared ?? false;

    return SourceFormPage(
      title: l10n.devicesTitle,
      children: [
        if (ownCore) ...[
          TvButton(
            label: controller.sharing
                ? l10n.devicesDisable
                : l10n.devicesEnable,
            autofocus: true,
            onSelect: () => _setSharing(!controller.sharing),
          ),
          const SizedBox(height: 8),
          Text(l10n.devicesAllowHint, style: hint),
          const SizedBox(height: 24),
        ],
        if (_busy) SourceStatus(l10n.sourceConnecting, busy: true),
        if (_failed) SourceStatus(l10n.devicesError, isError: true),
        if (!_busy &&
            status != null &&
            !shared &&
            (!ownCore || controller.sharing))
          SourceStatus(l10n.devicesNotShared),
        if (!_busy && shared) ...[
          TvButton(
            label: code == null ? l10n.devicesPair : l10n.sourceCancel,
            focusNode: _pairFocus,
            autofocus: !ownCore,
            onSelect: _togglePairing,
          ),
          if (code != null) ...[
            const SizedBox(height: 20),
            Text(l10n.devicesScan, style: hint),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                QrCode(rows: code.qr),
                const SizedBox(width: 24),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        code.value,
                        style: textTheme.displayMedium?.copyWith(
                          letterSpacing: 6,
                        ),
                      ),
                      const SizedBox(height: 12),
                      for (final address in status!.addresses)
                        Text(
                          l10n.devicesAddress('$address:${status.port}'),
                          style: textTheme.titleMedium,
                        ),
                      const SizedBox(height: 8),
                      Text(
                        l10n.securityCode(status.securityCode ?? ''),
                        style: textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
          if (_justPaired case final name?) ...[
            const SizedBox(height: 16),
            SourceStatus(l10n.devicesJustPaired(name)),
          ],
        ],
        if (!_busy && status != null) ...[
          const SizedBox(height: 32),
          Text(l10n.devicesPaired, style: textTheme.titleLarge),
          const SizedBox(height: 12),
          if (_devices.isEmpty) Text(l10n.devicesNone, style: hint),
          for (final device in _devices)
            Padding(
              key: ValueKey(device.id),
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${device.name}  ·  ${device.platform}',
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: 16),
                  TvButton(
                    label: _revoking == device.id
                        ? l10n.devicesRevokeAgain
                        : l10n.devicesRevoke,
                    onSelect: () => _revoke(device),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}
