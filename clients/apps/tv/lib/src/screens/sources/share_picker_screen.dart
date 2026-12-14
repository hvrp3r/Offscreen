import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import 'source_details_screen.dart';
import 'source_widgets.dart';

class SharePickerScreen extends StatelessWidget {
  const SharePickerScreen({
    required this.apiClient,
    required this.shares,
    required this.credentials,
    super.key,
  });

  final OffscreenApiClient apiClient;
  final ShareList shares;
  final SourceCredentials? credentials;

  Future<void> _pick(BuildContext context, String share) async {
    final added = await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => SourceDetailsScreen.share(
          apiClient: apiClient,
          address: shares.address,
          share: share,
          credentials: credentials,
        ),
      ),
    );
    if (added == true && context.mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return SourceFormPage(
      title: l10n.shareChoose,
      subtitle: shares.address,
      children: [
        if (shares.shares.isEmpty) ...[
          SourceStatus(l10n.shareNone),
          const SizedBox(height: 24),
          TvButton(
            label: l10n.sourceBack,
            autofocus: true,
            onSelect: () => Navigator.of(context).pop(),
          ),
        ],
        for (final (index, share) in shares.shares.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SizedBox(
              width: double.infinity,
              child: TvButton(
                label: share,
                icon: Icons.folder_shared_rounded,
                autofocus: index == 0,
                onSelect: () => _pick(context, share),
              ),
            ),
          ),
      ],
    );
  }
}
