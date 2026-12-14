import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

String sourceFailureMessage(
  OffscreenLocalizations l10n,
  SourceFailure failure,
) => switch (failure) {
  SourceFailure.invalidAddress => l10n.sourceErrorAddress,
  SourceFailure.unreachable => l10n.sourceErrorUnreachable,
  SourceFailure.accessDenied => l10n.sourceErrorDenied,
  SourceFailure.notFound => l10n.sourceErrorNotFound,
  SourceFailure.duplicate => l10n.sourceErrorDuplicate,
  SourceFailure.forbidden => l10n.sourcesLocalOnly,
  SourceFailure.coreUnreachable => l10n.sourceErrorCore,
  SourceFailure.unknown => l10n.sourceErrorUnknown,
};

/// The outcome of the last action, announced to screen readers.
class SourceStatus extends StatelessWidget {
  const SourceStatus(
    this.message, {
    this.isError = false,
    this.busy = false,
    super.key,
  });

  final String message;
  final bool isError;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final color = isError
        ? Theme.of(context).colorScheme.error
        : Colors.white.withAlpha(200);

    return Semantics(
      liveRegion: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (busy) ...[
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 10),
          ],
          Flexible(
            child: Text(message, style: TextStyle(color: color, fontSize: 15)),
          ),
        ],
      ),
    );
  }
}

/// Full-screen step of the add source flow.
class SourceFormPage extends StatelessWidget {
  const SourceFormPage({
    required this.title,
    required this.children,
    this.subtitle,
    super.key,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: TvBackScope(
        child: FocusTraversalGroup(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(48),
            child: Center(
              child: SizedBox(
                width: 560,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: textTheme.headlineMedium),
                    if (subtitle != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        subtitle!,
                        style: textTheme.bodyLarge?.copyWith(
                          color: Colors.white.withAlpha(160),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    ...children,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
