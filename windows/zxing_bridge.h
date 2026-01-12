#pragma once

#ifdef _WIN32
#  define ZXING_BRIDGE_EXPORT __declspec(dllexport)
#else
#  define ZXING_BRIDGE_EXPORT
#endif

extern "C" {
ZXING_BRIDGE_EXPORT int decode_barcode(
    const unsigned char* data,
    int width,
    int height,
    int stride,
    unsigned char* out,
    int out_len);
}
