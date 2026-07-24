#include "sky_shader_program.h"

#include <vector>

namespace starfinding {
namespace {

const char* VERTEX_SHADER = R"(#version 300 es
precision highp float;
out vec2 vUv;
void main()
{
    vec2 position;
    if (gl_VertexID == 0) {
        position = vec2(-1.0, -1.0);
    } else if (gl_VertexID == 1) {
        position = vec2(3.0, -1.0);
    } else {
        position = vec2(-1.0, 3.0);
    }
    vUv = position * 0.5 + 0.5;
    gl_Position = vec4(position, 0.0, 1.0);
}
)";

const char* FRAGMENT_SHADER = R"(#version 300 es
precision highp float;
in vec2 vUv;
out vec4 outColor;
void main()
{
    vec2 centered = vUv - vec2(0.5);
    float vignette = smoothstep(0.92, 0.18, length(centered));
    vec3 horizon = vec3(0.018, 0.055, 0.078);
    vec3 zenith = vec3(0.004, 0.012, 0.023);
    vec3 color = mix(horizon, zenith, clamp(vUv.y, 0.0, 1.0));
    outColor = vec4(color * (0.68 + 0.32 * vignette), 1.0);
}
)";

GLuint CompileShader(GLenum type, const char* source, std::string& error)
{
    const GLuint shader = glCreateShader(type);
    if (shader == 0) {
        error = "glCreateShader failed";
        return 0;
    }
    glShaderSource(shader, 1, &source, nullptr);
    glCompileShader(shader);
    GLint compiled = GL_FALSE;
    glGetShaderiv(shader, GL_COMPILE_STATUS, &compiled);
    if (compiled == GL_TRUE) {
        return shader;
    }
    GLint logLength = 0;
    glGetShaderiv(shader, GL_INFO_LOG_LENGTH, &logLength);
    std::vector<char> log(static_cast<size_t>(logLength > 1 ? logLength : 1));
    glGetShaderInfoLog(shader, logLength, nullptr, log.data());
    error.assign(log.data());
    glDeleteShader(shader);
    return 0;
}

} // namespace

SkyShaderProgram::~SkyShaderProgram()
{
    Destroy();
}

bool SkyShaderProgram::Create(std::string& error)
{
    const GLuint vertexShader = CompileShader(GL_VERTEX_SHADER, VERTEX_SHADER, error);
    if (vertexShader == 0) {
        return false;
    }
    const GLuint fragmentShader = CompileShader(GL_FRAGMENT_SHADER, FRAGMENT_SHADER, error);
    if (fragmentShader == 0) {
        glDeleteShader(vertexShader);
        return false;
    }

    program_ = glCreateProgram();
    glAttachShader(program_, vertexShader);
    glAttachShader(program_, fragmentShader);
    glLinkProgram(program_);
    glDeleteShader(vertexShader);
    glDeleteShader(fragmentShader);

    GLint linked = GL_FALSE;
    glGetProgramiv(program_, GL_LINK_STATUS, &linked);
    if (linked == GL_TRUE) {
        return true;
    }
    GLint logLength = 0;
    glGetProgramiv(program_, GL_INFO_LOG_LENGTH, &logLength);
    std::vector<char> log(static_cast<size_t>(logLength > 1 ? logLength : 1));
    glGetProgramInfoLog(program_, logLength, nullptr, log.data());
    error.assign(log.data());
    Destroy();
    return false;
}

void SkyShaderProgram::Bind() const
{
    glUseProgram(program_);
}

void SkyShaderProgram::Destroy()
{
    if (program_ != 0) {
        glDeleteProgram(program_);
        program_ = 0;
    }
}

} // namespace starfinding
