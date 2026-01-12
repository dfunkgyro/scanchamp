#include "zxing_bridge.h"

#include <cstring>
#include <string>

#include "ReadBarcode.h"
#include "ReaderOptions.h"
#include "Result.h"
#include "ImageView.h"

int decode_barcode(
    const unsigned char* data,
    int width,
    int height,
    int stride,
    unsigned char* out,
    int out_len)
{
    if (!data || width <= 0 || height <= 0 || stride <= 0 || !out || out_len <= 0) {
        return 0;
    }

    ZXing::ImageView image(
        data,
        width,
        height,
        ZXing::ImageFormat::BGRX,
        stride);

    ZXing::ReaderOptions options;
    options.setFormats(ZXing::BarcodeFormat::Any);
    options.setTryHarder(true);

    auto result = ZXing::ReadBarcode(image, options);
    if (!result.isValid()) {
        return 0;
    }

    const auto text = result.text();
    if (text.empty()) {
        return 0;
    }

    const int copy_len = static_cast<int>(text.size());
    if (copy_len >= out_len) {
        return 0;
    }

    std::memcpy(out, text.data(), copy_len);
    return copy_len;
}
