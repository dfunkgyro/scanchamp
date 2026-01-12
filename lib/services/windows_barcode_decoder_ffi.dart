import 'dart:ffi' as ffi;
import 'dart:io';
import 'package:ffi/ffi.dart';
import 'windows_barcode_decoder.dart';

typedef _DecodeNative = ffi.Int32 Function(
  ffi.Pointer<ffi.Uint8> data,
  ffi.Int32 width,
  ffi.Int32 height,
  ffi.Int32 stride,
  ffi.Pointer<ffi.Uint8> out,
  ffi.Int32 outLen,
);

typedef _DecodeDart = int Function(
  ffi.Pointer<ffi.Uint8> data,
  int width,
  int height,
  int stride,
  ffi.Pointer<ffi.Uint8> out,
  int outLen,
);

class WindowsBarcodeDecoderImpl implements WindowsBarcodeDecoder {
  WindowsBarcodeDecoderImpl() {
    if (!Platform.isWindows) return;
    final candidates = [
      'zxing_bridge.dll',
      'zxing_bridge_v2_2_1.dll',
    ];
    for (final name in candidates) {
      try {
        _lib = ffi.DynamicLibrary.open(name);
        _decode = _lib
            ?.lookup<ffi.NativeFunction<_DecodeNative>>('decode_barcode')
            .asFunction<_DecodeDart>();
        if (_decode != null) {
          break;
        }
      } catch (_) {
        _decode = null;
      }
    }
  }

  ffi.DynamicLibrary? _lib;
  _DecodeDart? _decode;

  @override
  String? decode(List<int> bytes, int width, int height, int stride) {
    final decodeFn = _decode;
    if (decodeFn == null || bytes.isEmpty) return null;

    final dataPtr = calloc<ffi.Uint8>(bytes.length);
    final outPtr = calloc<ffi.Uint8>(512);
    try {
      dataPtr.asTypedList(bytes.length).setAll(0, bytes);
      final len = decodeFn(
        dataPtr,
        width,
        height,
        stride,
        outPtr,
        512,
      );
      if (len <= 0) return null;
      final resultBytes = outPtr.asTypedList(len);
      return String.fromCharCodes(resultBytes);
    } finally {
      calloc.free(dataPtr);
      calloc.free(outPtr);
    }
  }
}
