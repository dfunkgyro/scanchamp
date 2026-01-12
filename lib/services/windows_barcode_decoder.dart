import 'windows_barcode_decoder_stub.dart'
    if (dart.library.ffi) 'windows_barcode_decoder_ffi.dart';

abstract class WindowsBarcodeDecoder {
  String? decode(
    List<int> bytes,
    int width,
    int height,
    int stride,
  );
}

WindowsBarcodeDecoder createWindowsBarcodeDecoder() {
  return WindowsBarcodeDecoderImpl();
}
