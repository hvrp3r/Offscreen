import 'dart:io';

/// Returns the media to open from the command line, ignoring runner flags
/// such as `--windowed`.
Uri? mediaFromArguments(List<String> arguments) {
  final argument = arguments.where((a) => !a.startsWith('--')).firstOrNull;
  if (argument == null) {
    return null;
  }
  final uri = Uri.tryParse(argument);
  if (uri != null && uri.scheme.length > 1 && argument.contains('://')) {
    return uri;
  }
  return Uri.file(File(argument).absolute.path);
}
