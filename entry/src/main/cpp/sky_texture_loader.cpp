#include "sky_texture_loader.h"

#include <multimedia/image_framework/image/image_source_native.h>
#include <multimedia/image_framework/image/pixelmap_native.h>

#include <algorithm>
#include <sstream>

namespace starfinding {
namespace {

std::string ImageError(const char* operation, Image_ErrorCode code)
{
    std::ostringstream stream;
    stream << operation << " failed, ImageKit code=" << static_cast<int32_t>(code);
    return stream.str();
}

std::string GlError(const char* operation, GLenum code)
{
    std::ostringstream stream;
    stream << operation << " failed, GL error=0x" << std::hex << code;
    return stream.str();
}

} // namespace

SkyTextureLoader::~SkyTextureLoader()
{
    Destroy();
}

bool SkyTextureLoader::DecodeAndUpload(const std::vector<uint8_t>& encodedBytes, std::string& error)
{
    if (encodedBytes.empty()) {
        error = "encoded sky texture is empty";
        return false;
    }

    OH_ImageSourceNative* imageSource = nullptr;
    OH_DecodingOptions* decodingOptions = nullptr;
    OH_PixelmapNative* pixelMap = nullptr;
    OH_Pixelmap_ImageInfo* imageInfo = nullptr;
    void* pixelAddress = nullptr;
    bool pixelsAccessed = false;

    auto cleanup = [&]() {
        if (pixelsAccessed && pixelMap != nullptr) {
            OH_PixelmapNative_UnaccessPixels(pixelMap);
        }
        if (imageInfo != nullptr) {
            OH_PixelmapImageInfo_Release(imageInfo);
        }
        if (pixelMap != nullptr) {
            OH_PixelmapNative_Destroy(&pixelMap);
        }
        if (decodingOptions != nullptr) {
            OH_DecodingOptions_Release(decodingOptions);
        }
        if (imageSource != nullptr) {
            OH_ImageSourceNative_Release(imageSource);
        }
    };

    Image_ErrorCode imageResult = OH_ImageSourceNative_CreateFromData(
        const_cast<uint8_t*>(encodedBytes.data()), encodedBytes.size(), &imageSource);
    if (imageResult != IMAGE_SUCCESS || imageSource == nullptr) {
        error = ImageError("OH_ImageSourceNative_CreateFromData", imageResult);
        cleanup();
        return false;
    }
    imageResult = OH_DecodingOptions_Create(&decodingOptions);
    if (imageResult != IMAGE_SUCCESS || decodingOptions == nullptr) {
        error = ImageError("OH_DecodingOptions_Create", imageResult);
        cleanup();
        return false;
    }
    // RGBA_8888 是 API 23 大尺寸 PNG 最稳定的输出格式，也能直接上传为 GLES3 纹理。
    imageResult = OH_DecodingOptions_SetPixelFormat(decodingOptions, PIXEL_FORMAT_RGBA_8888);
    if (imageResult != IMAGE_SUCCESS) {
        error = ImageError("OH_DecodingOptions_SetPixelFormat", imageResult);
        cleanup();
        return false;
    }
    imageResult = OH_ImageSourceNative_CreatePixelmap(imageSource, decodingOptions, &pixelMap);
    if (imageResult != IMAGE_SUCCESS || pixelMap == nullptr) {
        error = ImageError("OH_ImageSourceNative_CreatePixelmap", imageResult);
        cleanup();
        return false;
    }
    imageResult = OH_PixelmapImageInfo_Create(&imageInfo);
    if (imageResult != IMAGE_SUCCESS || imageInfo == nullptr ||
        OH_PixelmapNative_GetImageInfo(pixelMap, imageInfo) != IMAGE_SUCCESS) {
        error = ImageError("OH_PixelmapNative_GetImageInfo", imageResult);
        cleanup();
        return false;
    }

    uint32_t width = 0;
    uint32_t height = 0;
    uint32_t rowStride = 0;
    int32_t pixelFormat = PIXEL_FORMAT_UNKNOWN;
    OH_PixelmapImageInfo_GetWidth(imageInfo, &width);
    OH_PixelmapImageInfo_GetHeight(imageInfo, &height);
    OH_PixelmapImageInfo_GetRowStride(imageInfo, &rowStride);
    OH_PixelmapImageInfo_GetPixelFormat(imageInfo, &pixelFormat);
    if (width == 0 || height == 0 || pixelFormat != PIXEL_FORMAT_RGBA_8888 || rowStride < width * 4) {
        std::ostringstream stream;
        stream << "unexpected decoded texture: " << width << 'x' << height << ", stride=" << rowStride
               << ", format=" << pixelFormat;
        error = stream.str();
        cleanup();
        return false;
    }
    imageResult = OH_PixelmapNative_AccessPixels(pixelMap, &pixelAddress);
    if (imageResult != IMAGE_SUCCESS || pixelAddress == nullptr) {
        error = ImageError("OH_PixelmapNative_AccessPixels", imageResult);
        cleanup();
        return false;
    }
    pixelsAccessed = true;

    Destroy();
    glGenTextures(1, &textureId_);
    glBindTexture(GL_TEXTURE_2D, textureId_);
    glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
    glPixelStorei(GL_UNPACK_ROW_LENGTH, static_cast<GLint>(rowStride / 4));
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_REPEAT);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR_MIPMAP_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, static_cast<GLsizei>(width), static_cast<GLsizei>(height),
        0, GL_RGBA, GL_UNSIGNED_BYTE, pixelAddress);
    glGenerateMipmap(GL_TEXTURE_2D);
    glPixelStorei(GL_UNPACK_ROW_LENGTH, 0);
    glBindTexture(GL_TEXTURE_2D, 0);
    const GLenum glResult = glGetError();
    if (glResult != GL_NO_ERROR) {
        error = GlError("upload sky texture", glResult);
        Destroy();
        cleanup();
        return false;
    }

    width_ = width;
    height_ = height;
    // 完整 mip chain 约为基准层的 4/3；这里用于诊断显示，不参与内存分配。
    estimatedMemoryBytes_ = static_cast<uint64_t>(width) * height * 4 * 4 / 3;
    cleanup();
    return true;
}

void SkyTextureLoader::Bind(GLenum textureUnit) const
{
    glActiveTexture(textureUnit);
    glBindTexture(GL_TEXTURE_2D, textureId_);
}

void SkyTextureLoader::Destroy()
{
    if (textureId_ != 0) {
        glDeleteTextures(1, &textureId_);
    }
    textureId_ = 0;
    width_ = 0;
    height_ = 0;
    estimatedMemoryBytes_ = 0;
}

bool SkyTextureLoader::Ready() const
{
    return textureId_ != 0;
}

GLuint SkyTextureLoader::TextureId() const
{
    return textureId_;
}

uint32_t SkyTextureLoader::Width() const
{
    return width_;
}

uint32_t SkyTextureLoader::Height() const
{
    return height_;
}

uint64_t SkyTextureLoader::EstimatedMemoryBytes() const
{
    return estimatedMemoryBytes_;
}

} // namespace starfinding
