import 'package:shared_preferences/shared_preferences.dart';

/// Where the core used by a client runs.
class CoreChoice {
  const CoreChoice.thisComputer() : address = null;

  const CoreChoice.network(Uri this.address);

  /// Null for the core of this computer.
  final Uri? address;

  bool get isThisComputer => address == null;

  @override
  bool operator ==(Object other) =>
      other is CoreChoice && other.address == address;

  @override
  int get hashCode => address.hashCode;

  @override
  String toString() => address?.toString() ?? 'this computer';
}

abstract interface class CoreChoiceStore {
  Future<CoreChoice?> read();

  Future<void> write(CoreChoice choice);
}

class PreferencesCoreChoiceStore implements CoreChoiceStore {
  static const _key = 'core';
  static const _thisComputer = 'local';

  final _preferences = SharedPreferencesAsync();

  @override
  Future<CoreChoice?> read() async {
    final value = await _preferences.getString(_key);
    if (value == null) return null;
    if (value == _thisComputer) return const CoreChoice.thisComputer();
    final address = Uri.tryParse(value);
    return address == null || address.host.isEmpty
        ? null
        : CoreChoice.network(address);
  }

  @override
  Future<void> write(CoreChoice choice) =>
      _preferences.setString(_key, choice.address?.toString() ?? _thisComputer);
}
