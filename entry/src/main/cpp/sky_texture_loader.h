#ifndef STARFINDING_SKY_TEXTURE_LOADER_H
#define STARFINDING_SKY_TEXTURE_LOADER_H

#include <GLES3/gl3.h>

#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

namespace starfinding {

/** 在原生渲染线程解码并上传全天纹理，避免 UI 线程接触解码后的 6000×3000 像素。 */
class SkyTextureLoader {
public:
    SkyTextureLoader() = default;
    ~SkyTextureLoader();

    SkyTextureLoader(const SkyTextureLoader&) = delete;
    SkyTextureLoader& operator=(const SkyTextureLoader&) = delete;

    bool DecodeAndUpload(const std::vector<uint8_t>& encodedBytes, std::string& error);
    void Bind(GLenum textureUnit = GL_TEXTURE0) const;
    void Destroy();

    bool Ready() const;
    GLuint TextureId() const;
    uint32_t Width() const;
    uint32_t Height() const;
    uint64_t EstimatedMemoryBytes() const;

private:
    GLuint textureId_ = 0;
    uint32_t width_ = 0;
    uint32_t height_ = 0;
    uint64_t estimatedMemoryBytes_ = 0;
};

} // namespace starfinding

#endif
