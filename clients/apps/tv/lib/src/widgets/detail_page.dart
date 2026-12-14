import 'package:flutter/material.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import '../screens/sources/source_widgets.dart';

/// A screen about one thing of the library, fetched when it opens.
class DetailPage<T> extends StatefulWidget {
  const DetailPage({required this.load, required this.builder, super.key});

  final Future<T> Function() load;

  /// What it builds has to take the focus.
  final Widget Function(BuildContext context, T data) builder;

  @override
  State<DetailPage<T>> createState() => _DetailPageState<T>();
}

class _DetailPageState<T> extends State<DetailPage<T>> {
  late Future<T> _future = widget.load();

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return TvBackScope(
      child: Scaffold(
        body: FutureBuilder<T>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              // Holds the focus, so that Back works meanwhile.
              return const Focus(
                autofocus: true,
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              );
            }
            if (snapshot.data case final data?) {
              return widget.builder(context, data);
            }
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SourceStatus(l10n.pageLoadError, isError: true),
                  const SizedBox(height: 20),
                  TvButton(
                    label: l10n.sourceRetry,
                    autofocus: true,
                    onSelect: () => setState(() {
                      _future = widget.load();
                    }),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
