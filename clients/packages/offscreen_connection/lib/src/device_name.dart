import 'dart:io';

/// The name of this machine, or null where the system does not give one.
String? hostDeviceName() {
  final name = Platform.localHostname;
  return name.isEmpty || name == 'localhost' ? null : name;
}
