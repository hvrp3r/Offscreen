import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';

String contentFailureMessage(
  OffscreenLocalizations l10n,
  ContentFailure failure,
) => switch (failure) {
  ContentFailure.unavailable => l10n.contentErrorUnavailable,
  ContentFailure.stopped => l10n.contentErrorStopped,
  ContentFailure.coreUnreachable => l10n.sourceErrorCore,
  ContentFailure.unknown => l10n.sourceErrorUnknown,
};
