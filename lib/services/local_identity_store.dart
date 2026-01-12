import 'local_identity_store_io.dart'
    if (dart.library.html) 'local_identity_store_web.dart';

abstract class LocalIdentityStore {
  Future<String?> read();
  Future<void> write(String value);
}

LocalIdentityStore createLocalIdentityStore() {
  return LocalIdentityStoreImpl();
}
