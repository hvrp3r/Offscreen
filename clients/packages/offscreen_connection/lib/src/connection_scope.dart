import 'package:flutter/widgets.dart';

import 'core_controller.dart';

/// Gives every screen the connection, and the way to change it.
class ConnectionScope extends InheritedNotifier<CoreController> {
  const ConnectionScope({
    required CoreController controller,
    required this.changeServer,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  /// Asks the user for another server, from the given context.
  final void Function(BuildContext context) changeServer;

  CoreController get controller => notifier!;

  static ConnectionScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ConnectionScope>();

  static bool localAccessOf(BuildContext context) =>
      maybeOf(context)?.controller.localAccess ?? true;
}
