import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_player/offscreen_player.dart';

/// What the player needs to read the files of the core.
MediaAccess? mediaAccessOf(OffscreenApiClient client) {
  final certificate = client.certificate;
  return certificate == null
      ? null
      : MediaAccess(
          headers: client.authorizationHeaders,
          certificate: certificate.pem,
          certificateName: ServerCertificate.name,
        );
}
