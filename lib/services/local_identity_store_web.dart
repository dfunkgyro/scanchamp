import 'dart:html' as html;
import 'local_identity_store.dart';

class LocalIdentityStoreImpl implements LocalIdentityStore {
  static const _storageKey = 'scanner_champ_identity';

  @override
  Future<String?> read() async {
    return html.window.localStorage[_storageKey];
  }

  @override
  Future<void> write(String value) async {
    html.window.localStorage[_storageKey] = value;
  }
}
