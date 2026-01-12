import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'local_identity_store.dart';

class LocalIdentityStoreImpl implements LocalIdentityStore {
  static const _fileName = 'scanner_champ_identity.json';

  @override
  Future<String?> read() async {
    final file = await _identityFile();
    if (await file.exists()) {
      return file.readAsString();
    }
    return null;
  }

  @override
  Future<void> write(String value) async {
    final file = await _identityFile();
    await file.writeAsString(value);
  }

  Future<File> _identityFile() async {
    final directory = await getApplicationDocumentsDirectory();
    return File('${directory.path}${Platform.pathSeparator}$_fileName');
  }
}
