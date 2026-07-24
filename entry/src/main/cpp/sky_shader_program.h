#ifndef STARFINDING_SKY_SHADER_PROGRAM_H
#define STARFINDING_SKY_SHADER_PROGRAM_H

#include <GLES3/gl3.h>

#include <string>

namespace starfinding {

class SkyShaderProgram {
public:
    SkyShaderProgram() = default;
    ~SkyShaderProgram();

    SkyShaderProgram(const SkyShaderProgram&) = delete;
    SkyShaderProgram& operator=(const SkyShaderProgram&) = delete;

    bool Create(std::string& error);
    void Bind() const;
    void Destroy();

private:
    GLuint program_ = 0;
};

} // namespace starfinding

#endif
