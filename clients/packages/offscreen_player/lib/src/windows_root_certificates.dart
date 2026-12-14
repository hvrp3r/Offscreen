import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

final class _CertContext extends Struct {
  @Uint32()
  external int encodingType;
  external Pointer<Uint8> encoded;
  @Uint32()
  external int encodedLength;
  external Pointer<Void> info;
  external Pointer<Void> store;
}

/// The trusted root certificates of Windows, for this user, in DER.
List<Uint8List> windowsRootCertificates() {
  final crypt32 = DynamicLibrary.open('crypt32.dll');
  final openStore = crypt32
      .lookupFunction<
        Pointer<Void> Function(IntPtr, Pointer<Utf16>),
        Pointer<Void> Function(int, Pointer<Utf16>)
      >('CertOpenSystemStoreW');
  // Also frees the context it is given.
  final nextCertificate = crypt32
      .lookupFunction<
        Pointer<_CertContext> Function(Pointer<Void>, Pointer<_CertContext>),
        Pointer<_CertContext> Function(Pointer<Void>, Pointer<_CertContext>)
      >('CertEnumCertificatesInStore');
  final closeStore = crypt32
      .lookupFunction<
        Int32 Function(Pointer<Void>, Uint32),
        int Function(Pointer<Void>, int)
      >('CertCloseStore');

  final name = 'ROOT'.toNativeUtf16();
  final store = openStore(0, name);
  malloc.free(name);
  if (store == nullptr) return const [];

  final certificates = <Uint8List>[];
  var context = nextCertificate(store, nullptr);
  while (context != nullptr) {
    final encoded = context.ref.encoded.asTypedList(context.ref.encodedLength);
    certificates.add(Uint8List.fromList(encoded));
    context = nextCertificate(store, context);
  }
  closeStore(store, 0);
  return certificates;
}
