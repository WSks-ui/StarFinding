#ifndef STARFINDING_SKY_SHADER_PROGRAM_H
#define STARFINDING_SKY_SHADER_PROGRAM_H

#include <GLES3/gl3.h>

#include "sky_render_types.h"

#include <string>

namespace starfinding {

class SkyShaderProgram {
public:
    SkyShaderProgram() = default;
    ~SkyShaderProgram();

    SkyShaderProgram(const SkyShaderProgram&) = delete;
    SkyShaderProgram& operator=(const SkyShaderProgram&) = delete;

    bool Create(std::string& error);
    void Bind(const SkyFrameSnapshot& frame, uint64_t surfaceWidth, uint64_t surfaceHeight,
        bool textureReady) const;
    void Destroy();

private:
    GLuint program_ = 0;
    GLint viewportLocation_ = -1;
    GLint quaternionLocation_ = -1;
    GLint fieldOfViewLocation_ = -1;
    GLint textureReadyLocation_ = -1;
    GLint textureLocation_ = -1;
};

} // namespace starfinding

#endif
