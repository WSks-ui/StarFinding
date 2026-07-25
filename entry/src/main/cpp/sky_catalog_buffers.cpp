#include "sky_catalog_buffers.h"

#include <algorithm>
#include <cmath>
#include <vector>

namespace starfinding {
namespace {

constexpr size_t STAR_STRIDE = 6;
constexpr size_t LINE_VERTEX_STRIDE = 6;
constexpr size_t DYNAMIC_OBJECT_STRIDE = 7;

const char* STAR_VERTEX_SHADER = R"(#version 300 es
precision highp float;
layout(location = 0) in vec3 aDirection;
layout(location = 1) in float aMagnitude;
layout(location = 2) in float aColorIndex;

uniform vec2 uViewport;
uniform vec4 uViewQuaternion;
uniform float uFieldOfViewDegrees;

flat out int vColorIndex;
out float vBrightness;

vec3 rotateByQuaternion(vec3 value, vec4 quaternion)
{
    vec3 twiceCross = 2.0 * cross(quaternion.xyz, value);
    return value + quaternion.w * twiceCross + cross(quaternion.xyz, twiceCross);
}

void main()
{
    vec4 inverseView = vec4(-normalize(uViewQuaternion).xyz, normalize(uViewQuaternion).w);
    vec3 local = normalize(rotateByQuaternion(aDirection, inverseView));
    float halfFieldRadians = radians(clamp(uFieldOfViewDegrees, 8.0, 160.0)) * 0.5;
    float planeHalfWidth = 2.0 * tan(halfFieldRadians * 0.5);
    float denominator = max(0.000001, 1.0 + local.x);
    float planeEast = 2.0 * local.y / denominator;
    float planeNorth = 2.0 * local.z / denominator;
    vec2 ndc = vec2(-planeEast / planeHalfWidth,
        planeNorth * uViewport.x / max(1.0, uViewport.y) / planeHalfWidth);
    bool visible = local.x > 0.0 && abs(ndc.x) <= 1.04 && abs(ndc.y) <= 1.04;
    gl_Position = visible ? vec4(ndc, 0.0, 1.0) : vec4(2.0, 2.0, 0.0, 1.0);

    float zoomGain = clamp(sqrt(100.0 / max(8.0, uFieldOfViewDegrees)), 0.8, 2.4);
    gl_PointSize = visible ? clamp((6.8 - aMagnitude) * 0.58 * zoomGain + 0.9, 1.0, 8.0) : 0.0;
    vColorIndex = int(clamp(floor(aColorIndex + 0.5), 0.0, 7.0));
    vBrightness = clamp((6.8 - aMagnitude) / 7.5, 0.16, 1.0);
}
)";

const char* STAR_FRAGMENT_SHADER = R"(#version 300 es
precision highp float;
flat in int vColorIndex;
in float vBrightness;
out vec4 outColor;

vec3 starColor(int index)
{
    if (index == 0) return vec3(0.63, 0.77, 1.00);
    if (index == 1) return vec3(0.73, 0.84, 1.00);
    if (index == 2) return vec3(0.86, 0.92, 1.00);
    if (index == 3) return vec3(1.00, 0.97, 0.88);
    if (index == 4) return vec3(1.00, 0.90, 0.66);
    if (index == 5) return vec3(1.00, 0.76, 0.50);
    if (index == 6) return vec3(1.00, 0.57, 0.43);
    return vec3(0.92, 0.95, 1.00);
}

void main()
{
    vec2 centered = gl_PointCoord - vec2(0.5);
    float radius = length(centered) * 2.0;
    if (radius > 1.0) discard;
    float alpha = smoothstep(1.0, 0.28, radius) * mix(0.42, 0.96, vBrightness);
    outColor = vec4(starColor(vColorIndex), alpha);
}
)";

const char* LINE_VERTEX_SHADER = R"(#version 300 es
precision highp float;
layout(location = 0) in vec3 aDirection;
layout(location = 1) in vec3 aOtherDirection;

uniform vec2 uViewport;
uniform vec4 uViewQuaternion;
uniform float uFieldOfViewDegrees;

vec3 rotateByQuaternion(vec3 value, vec4 quaternion)
{
    vec3 twiceCross = 2.0 * cross(quaternion.xyz, value);
    return value + quaternion.w * twiceCross + cross(quaternion.xyz, twiceCross);
}

vec2 projectDirection(vec3 local, float planeHalfWidth)
{
    float denominator = max(0.000001, 1.0 + local.x);
    float planeEast = 2.0 * local.y / denominator;
    float planeNorth = 2.0 * local.z / denominator;
    return vec2(-planeEast / planeHalfWidth,
        planeNorth * uViewport.x / max(1.0, uViewport.y) / planeHalfWidth);
}

void main()
{
    vec4 normalizedView = normalize(uViewQuaternion);
    vec4 inverseView = vec4(-normalizedView.xyz, normalizedView.w);
    vec3 local = normalize(rotateByQuaternion(aDirection, inverseView));
    vec3 otherLocal = normalize(rotateByQuaternion(aOtherDirection, inverseView));
    float halfFieldRadians = radians(clamp(uFieldOfViewDegrees, 8.0, 160.0)) * 0.5;
    float planeHalfWidth = 2.0 * tan(halfFieldRadians * 0.5);
    vec2 ndc = projectDirection(local, planeHalfWidth);
    vec2 otherNdc = projectDirection(otherLocal, planeHalfWidth);
    bool segmentValid = local.x > 0.0 && otherLocal.x > 0.0 &&
        max(abs(ndc.x), abs(ndc.y)) < 3.0 && max(abs(otherNdc.x), abs(otherNdc.y)) < 3.0;
    gl_Position = segmentValid ? vec4(ndc, 0.0, 1.0) : vec4(2.0, 2.0, 0.0, 1.0);
}
)";

const char* LINE_FRAGMENT_SHADER = R"(#version 300 es
precision highp float;
uniform float uLineOpacity;
out vec4 outColor;
void main()
{
    outColor = vec4(0.259, 0.420, 0.510, uLineOpacity);
}
)";

const char* DYNAMIC_OBJECT_VERTEX_SHADER = R"(#version 300 es
precision highp float;
layout(location = 0) in vec3 aDirection;
layout(location = 1) in float aGlyphKind;
layout(location = 2) in float aBaseSizePixels;
layout(location = 3) in float aSelected;
layout(location = 4) in float aBrightness;

uniform vec2 uViewport;
uniform vec4 uViewQuaternion;
uniform float uFieldOfViewDegrees;

flat out int vGlyphKind;
out float vSelected;
out float vBrightness;

vec3 rotateByQuaternion(vec3 value, vec4 quaternion)
{
    vec3 twiceCross = 2.0 * cross(quaternion.xyz, value);
    return value + quaternion.w * twiceCross + cross(quaternion.xyz, twiceCross);
}

void main()
{
    vec4 normalizedView = normalize(uViewQuaternion);
    vec4 inverseView = vec4(-normalizedView.xyz, normalizedView.w);
    vec3 local = normalize(rotateByQuaternion(aDirection, inverseView));
    float halfFieldRadians = radians(clamp(uFieldOfViewDegrees, 8.0, 160.0)) * 0.5;
    float planeHalfWidth = 2.0 * tan(halfFieldRadians * 0.5);
    float denominator = max(0.000001, 1.0 + local.x);
    float planeEast = 2.0 * local.y / denominator;
    float planeNorth = 2.0 * local.z / denominator;
    vec2 ndc = vec2(-planeEast / planeHalfWidth,
        planeNorth * uViewport.x / max(1.0, uViewport.y) / planeHalfWidth);
    bool visible = local.x > 0.0 && abs(ndc.x) <= 1.08 && abs(ndc.y) <= 1.08;
    gl_Position = visible ? vec4(ndc, 0.0, 1.0) : vec4(2.0, 2.0, 0.0, 1.0);
    float zoomGain = clamp(sqrt(90.0 / max(8.0, uFieldOfViewDegrees)), 0.86, 1.8);
    gl_PointSize = visible ? clamp(aBaseSizePixels * zoomGain + aSelected * 8.0, 9.0, 30.0) : 0.0;
    vGlyphKind = int(clamp(floor(aGlyphKind + 0.5), 0.0, 15.0));
    vSelected = clamp(aSelected, 0.0, 1.0);
    vBrightness = clamp(1.2 - max(-2.0, aBrightness) * 0.035, 0.72, 1.0);
}
)";

const char* DYNAMIC_OBJECT_FRAGMENT_SHADER = R"(#version 300 es
precision highp float;
flat in int vGlyphKind;
in float vSelected;
in float vBrightness;
out vec4 outColor;

vec3 glyphColor(int kind)
{
    if (kind == 0) return vec3(1.00, 0.78, 0.20);
    if (kind == 1) return vec3(0.88, 0.91, 0.96);
    if (kind == 2) return vec3(0.74, 0.70, 0.65);
    if (kind == 3) return vec3(1.00, 0.86, 0.55);
    if (kind == 4) return vec3(1.00, 0.38, 0.22);
    if (kind == 5) return vec3(0.92, 0.70, 0.48);
    if (kind == 6) return vec3(0.92, 0.78, 0.48);
    if (kind == 7) return vec3(0.50, 0.88, 0.92);
    if (kind == 8) return vec3(0.40, 0.56, 1.00);
    if (kind == 9) return vec3(0.36, 0.93, 0.78);
    if (kind == 10) return vec3(0.38, 0.95, 0.72);
    if (kind == 11) return vec3(0.55, 0.94, 0.82);
    if (kind == 12) return vec3(0.32, 0.90, 0.95);
    if (kind == 13) return vec3(0.73, 0.67, 1.00);
    if (kind == 14) return vec3(0.36, 0.88, 0.82);
    return vec3(0.48, 0.88, 0.86);
}

void main()
{
    vec2 centered = gl_PointCoord - vec2(0.5);
    float radius = length(centered) * 2.0;
    if (radius > 1.0) discard;
    vec3 color = glyphColor(vGlyphKind);
    float core = smoothstep(0.66, 0.22, radius);
    float halo = smoothstep(1.0, 0.30, radius) * 0.30;
    if (vGlyphKind >= 9) {
        float shape = 0.0;
        if (vGlyphKind == 9) {
            float ellipse = length(vec2(centered.x, centered.y * 2.2)) * 2.0;
            shape = smoothstep(1.0, 0.82, ellipse) * (1.0 - smoothstep(0.74, 0.56, ellipse));
            shape = max(shape, smoothstep(0.30, 0.0, radius));
        } else if (vGlyphKind == 10) {
            float dots = smoothstep(0.16, 0.03, length(centered - vec2(0.16, 0.12)));
            dots = max(dots, smoothstep(0.16, 0.03, length(centered + vec2(0.14, 0.15))));
            dots = max(dots, smoothstep(0.14, 0.02, length(centered - vec2(-0.18, 0.10))));
            dots = max(dots, smoothstep(0.14, 0.02, length(centered - vec2(0.03, -0.18))));
            float ring = smoothstep(1.0, 0.84, radius) * (1.0 - smoothstep(0.78, 0.64, radius));
            shape = max(dots, ring * 0.72);
        } else if (vGlyphKind == 11) {
            float ring = smoothstep(0.94, 0.78, radius) * (1.0 - smoothstep(0.70, 0.54, radius));
            float crossLine = max(smoothstep(0.09, 0.0, abs(centered.x)),
                smoothstep(0.09, 0.0, abs(centered.y))) * smoothstep(0.88, 0.68, radius);
            shape = max(ring, crossLine);
        } else if (vGlyphKind == 12) {
            shape = smoothstep(0.92, 0.78, radius) * (1.0 - smoothstep(0.55, 0.40, radius));
        } else if (vGlyphKind == 13) {
            float diamond = (abs(centered.x) + abs(centered.y)) * 2.0;
            shape = smoothstep(1.0, 0.82, diamond) * (1.0 - smoothstep(0.70, 0.54, diamond));
        } else {
            float diamond = (abs(centered.x) + abs(centered.y)) * 2.0;
            shape = smoothstep(1.0, 0.76, diamond) * (1.0 - smoothstep(0.64, 0.42, diamond));
        }
        core = shape;
        halo = shape * 0.18;
    }
    vec3 rgb = color * vBrightness;
    float alpha = max(core, halo);
    if (vSelected > 0.5) {
        float selectionRing = smoothstep(0.98, 0.86, radius) *
            (1.0 - smoothstep(0.82, 0.72, radius));
        rgb = mix(rgb, vec3(0.22, 0.94, 1.00), selectionRing);
        alpha = max(alpha, selectionRing);
    }
    outColor = vec4(rgb, alpha);
}
)";

GLuint CompileShader(GLenum type, const char* source, std::string& error)
{
    const GLuint shader = glCreateShader(type);
    if (shader == 0) {
        error = "catalog glCreateShader failed";
        return 0;
    }
    glShaderSource(shader, 1, &source, nullptr);
    glCompileShader(shader);
    GLint compiled = GL_FALSE;
    glGetShaderiv(shader, GL_COMPILE_STATUS, &compiled);
    if (compiled == GL_TRUE) return shader;
    GLint logLength = 0;
    glGetShaderiv(shader, GL_INFO_LOG_LENGTH, &logLength);
    std::vector<char> log(static_cast<size_t>(std::max(1, logLength)));
    glGetShaderInfoLog(shader, logLength, nullptr, log.data());
    error.assign(log.data());
    glDeleteShader(shader);
    return 0;
}

GLuint CreateProgram(const char* vertexSource, const char* fragmentSource, std::string& error)
{
    const GLuint vertex = CompileShader(GL_VERTEX_SHADER, vertexSource, error);
    if (vertex == 0) return 0;
    const GLuint fragment = CompileShader(GL_FRAGMENT_SHADER, fragmentSource, error);
    if (fragment == 0) {
        glDeleteShader(vertex);
        return 0;
    }
    const GLuint program = glCreateProgram();
    glAttachShader(program, vertex);
    glAttachShader(program, fragment);
    glLinkProgram(program);
    glDeleteShader(vertex);
    glDeleteShader(fragment);
    GLint linked = GL_FALSE;
    glGetProgramiv(program, GL_LINK_STATUS, &linked);
    if (linked == GL_TRUE) return program;
    GLint logLength = 0;
    glGetProgramiv(program, GL_INFO_LOG_LENGTH, &logLength);
    std::vector<char> log(static_cast<size_t>(std::max(1, logLength)));
    glGetProgramInfoLog(program, logLength, nullptr, log.data());
    error.assign(log.data());
    glDeleteProgram(program);
    return 0;
}

void BindProjectionUniforms(GLuint program, const SkyFrameSnapshot& frame,
    uint64_t surfaceWidth, uint64_t surfaceHeight)
{
    glUniform2f(glGetUniformLocation(program, "uViewport"), static_cast<GLfloat>(surfaceWidth),
        static_cast<GLfloat>(surfaceHeight));
    glUniform4f(glGetUniformLocation(program, "uViewQuaternion"),
        static_cast<GLfloat>(frame.quaternionX), static_cast<GLfloat>(frame.quaternionY),
        static_cast<GLfloat>(frame.quaternionZ), static_cast<GLfloat>(frame.quaternionW));
    glUniform1f(glGetUniformLocation(program, "uFieldOfViewDegrees"),
        static_cast<GLfloat>(frame.fieldOfViewDegrees));
}

} // namespace

SkyCatalogBuffers::~SkyCatalogBuffers()
{
    Destroy();
}

bool SkyCatalogBuffers::Create(std::string& error)
{
    Destroy();
    starProgram_ = CreateProgram(STAR_VERTEX_SHADER, STAR_FRAGMENT_SHADER, error);
    if (starProgram_ == 0) return false;
    lineProgram_ = CreateProgram(LINE_VERTEX_SHADER, LINE_FRAGMENT_SHADER, error);
    if (lineProgram_ == 0) {
        Destroy();
        return false;
    }
    dynamicObjectProgram_ = CreateProgram(
        DYNAMIC_OBJECT_VERTEX_SHADER, DYNAMIC_OBJECT_FRAGMENT_SHADER, error);
    if (dynamicObjectProgram_ == 0) {
        Destroy();
        return false;
    }
    glGenVertexArrays(1, &starVao_);
    glGenBuffers(1, &starVbo_);
    glGenVertexArrays(1, &lineVao_);
    glGenBuffers(1, &lineVbo_);
    glGenVertexArrays(1, &dynamicObjectVao_);
    glGenBuffers(1, &dynamicObjectVbo_);
    glGenVertexArrays(1, &deepSkyObjectVao_);
    glGenBuffers(1, &deepSkyObjectVbo_);
    if (starVao_ == 0 || starVbo_ == 0 || lineVao_ == 0 || lineVbo_ == 0 ||
        dynamicObjectVao_ == 0 || dynamicObjectVbo_ == 0 ||
        deepSkyObjectVao_ == 0 || deepSkyObjectVbo_ == 0) {
        error = "catalog GPU buffer allocation failed";
        Destroy();
        return false;
    }
    return true;
}

bool SkyCatalogBuffers::UploadStars(const std::vector<float>& values, std::string& error)
{
    if (values.empty() || values.size() % STAR_STRIDE != 0) {
        error = "star catalog stride is invalid";
        return false;
    }
    glBindVertexArray(starVao_);
    glBindBuffer(GL_ARRAY_BUFFER, starVbo_);
    glBufferData(GL_ARRAY_BUFFER, static_cast<GLsizeiptr>(values.size() * sizeof(float)),
        values.data(), GL_STATIC_DRAW);
    const GLsizei strideBytes = static_cast<GLsizei>(STAR_STRIDE * sizeof(float));
    glEnableVertexAttribArray(0);
    glVertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, strideBytes, reinterpret_cast<void*>(0));
    glEnableVertexAttribArray(1);
    glVertexAttribPointer(1, 1, GL_FLOAT, GL_FALSE, strideBytes,
        reinterpret_cast<void*>(3 * sizeof(float)));
    glEnableVertexAttribArray(2);
    glVertexAttribPointer(2, 1, GL_FLOAT, GL_FALSE, strideBytes,
        reinterpret_cast<void*>(4 * sizeof(float)));
    glBindVertexArray(0);
    if (glGetError() != GL_NO_ERROR) {
        error = "star catalog upload failed";
        return false;
    }
    starCount_ = static_cast<GLsizei>(values.size() / STAR_STRIDE);
    bufferMemoryBytes_ = static_cast<uint64_t>(values.size() * sizeof(float)) +
        static_cast<uint64_t>(lineVertexCount_) * LINE_VERTEX_STRIDE * sizeof(float) +
        static_cast<uint64_t>(dynamicObjectCount_) * DYNAMIC_OBJECT_STRIDE * sizeof(float) +
        static_cast<uint64_t>(deepSkyObjectCount_) * DYNAMIC_OBJECT_STRIDE * sizeof(float);
    return true;
}

bool SkyCatalogBuffers::UploadLines(const std::vector<float>& values, std::string& error)
{
    if (values.empty() || values.size() % LINE_VERTEX_STRIDE != 0 ||
        (values.size() / LINE_VERTEX_STRIDE) % 2 != 0) {
        error = "constellation line catalog stride is invalid";
        return false;
    }
    glBindVertexArray(lineVao_);
    glBindBuffer(GL_ARRAY_BUFFER, lineVbo_);
    glBufferData(GL_ARRAY_BUFFER, static_cast<GLsizeiptr>(values.size() * sizeof(float)),
        values.data(), GL_STATIC_DRAW);
    const GLsizei strideBytes = static_cast<GLsizei>(LINE_VERTEX_STRIDE * sizeof(float));
    glEnableVertexAttribArray(0);
    glVertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, strideBytes, reinterpret_cast<void*>(0));
    glEnableVertexAttribArray(1);
    glVertexAttribPointer(1, 3, GL_FLOAT, GL_FALSE, strideBytes,
        reinterpret_cast<void*>(3 * sizeof(float)));
    glBindVertexArray(0);
    if (glGetError() != GL_NO_ERROR) {
        error = "constellation line catalog upload failed";
        return false;
    }
    lineVertexCount_ = static_cast<GLsizei>(values.size() / LINE_VERTEX_STRIDE);
    bufferMemoryBytes_ = static_cast<uint64_t>(starCount_) * STAR_STRIDE * sizeof(float) +
        static_cast<uint64_t>(values.size() * sizeof(float)) +
        static_cast<uint64_t>(dynamicObjectCount_) * DYNAMIC_OBJECT_STRIDE * sizeof(float) +
        static_cast<uint64_t>(deepSkyObjectCount_) * DYNAMIC_OBJECT_STRIDE * sizeof(float);
    return true;
}

bool SkyCatalogBuffers::UploadDynamicObjects(const std::vector<float>& values, std::string& error)
{
    if (values.empty() || values.size() % DYNAMIC_OBJECT_STRIDE != 0) {
        error = "dynamic object catalog stride is invalid";
        return false;
    }
    glBindVertexArray(dynamicObjectVao_);
    glBindBuffer(GL_ARRAY_BUFFER, dynamicObjectVbo_);
    glBufferData(GL_ARRAY_BUFFER, static_cast<GLsizeiptr>(values.size() * sizeof(float)),
        values.data(), GL_DYNAMIC_DRAW);
    const GLsizei strideBytes = static_cast<GLsizei>(DYNAMIC_OBJECT_STRIDE * sizeof(float));
    glEnableVertexAttribArray(0);
    glVertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, strideBytes, reinterpret_cast<void*>(0));
    glEnableVertexAttribArray(1);
    glVertexAttribPointer(1, 1, GL_FLOAT, GL_FALSE, strideBytes,
        reinterpret_cast<void*>(3 * sizeof(float)));
    glEnableVertexAttribArray(2);
    glVertexAttribPointer(2, 1, GL_FLOAT, GL_FALSE, strideBytes,
        reinterpret_cast<void*>(4 * sizeof(float)));
    glEnableVertexAttribArray(3);
    glVertexAttribPointer(3, 1, GL_FLOAT, GL_FALSE, strideBytes,
        reinterpret_cast<void*>(5 * sizeof(float)));
    glEnableVertexAttribArray(4);
    glVertexAttribPointer(4, 1, GL_FLOAT, GL_FALSE, strideBytes,
        reinterpret_cast<void*>(6 * sizeof(float)));
    glBindVertexArray(0);
    if (glGetError() != GL_NO_ERROR) {
        error = "dynamic object catalog upload failed";
        return false;
    }
    dynamicObjectCount_ = static_cast<GLsizei>(values.size() / DYNAMIC_OBJECT_STRIDE);
    bufferMemoryBytes_ = static_cast<uint64_t>(starCount_) * STAR_STRIDE * sizeof(float) +
        static_cast<uint64_t>(lineVertexCount_) * LINE_VERTEX_STRIDE * sizeof(float) +
        static_cast<uint64_t>(values.size() * sizeof(float)) +
        static_cast<uint64_t>(deepSkyObjectCount_) * DYNAMIC_OBJECT_STRIDE * sizeof(float);
    return true;
}

bool SkyCatalogBuffers::UploadDeepSkyObjects(const std::vector<float>& values, std::string& error)
{
    if (values.empty() || values.size() % DYNAMIC_OBJECT_STRIDE != 0) {
        error = "deep sky object catalog stride is invalid";
        return false;
    }
    glBindVertexArray(deepSkyObjectVao_);
    glBindBuffer(GL_ARRAY_BUFFER, deepSkyObjectVbo_);
    glBufferData(GL_ARRAY_BUFFER, static_cast<GLsizeiptr>(values.size() * sizeof(float)),
        values.data(), GL_STATIC_DRAW);
    const GLsizei strideBytes = static_cast<GLsizei>(DYNAMIC_OBJECT_STRIDE * sizeof(float));
    glEnableVertexAttribArray(0);
    glVertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, strideBytes, reinterpret_cast<void*>(0));
    glEnableVertexAttribArray(1);
    glVertexAttribPointer(1, 1, GL_FLOAT, GL_FALSE, strideBytes,
        reinterpret_cast<void*>(3 * sizeof(float)));
    glEnableVertexAttribArray(2);
    glVertexAttribPointer(2, 1, GL_FLOAT, GL_FALSE, strideBytes,
        reinterpret_cast<void*>(4 * sizeof(float)));
    glEnableVertexAttribArray(3);
    glVertexAttribPointer(3, 1, GL_FLOAT, GL_FALSE, strideBytes,
        reinterpret_cast<void*>(5 * sizeof(float)));
    glEnableVertexAttribArray(4);
    glVertexAttribPointer(4, 1, GL_FLOAT, GL_FALSE, strideBytes,
        reinterpret_cast<void*>(6 * sizeof(float)));
    glBindVertexArray(0);
    if (glGetError() != GL_NO_ERROR) {
        error = "deep sky object catalog upload failed";
        return false;
    }
    deepSkyObjectCount_ = static_cast<GLsizei>(values.size() / DYNAMIC_OBJECT_STRIDE);
    bufferMemoryBytes_ = static_cast<uint64_t>(starCount_) * STAR_STRIDE * sizeof(float) +
        static_cast<uint64_t>(lineVertexCount_) * LINE_VERTEX_STRIDE * sizeof(float) +
        static_cast<uint64_t>(dynamicObjectCount_) * DYNAMIC_OBJECT_STRIDE * sizeof(float) +
        static_cast<uint64_t>(values.size() * sizeof(float));
    return true;
}

void SkyCatalogBuffers::Draw(const SkyFrameSnapshot& frame, uint64_t surfaceWidth,
    uint64_t surfaceHeight) const
{
    if (!Ready()) return;
    glEnable(GL_BLEND);
    glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
    if ((frame.layerMask & SKY_LAYER_CONSTELLATION_LINES) != 0U && lineVertexCount_ > 0) {
        glUseProgram(lineProgram_);
        BindProjectionUniforms(lineProgram_, frame, surfaceWidth, surfaceHeight);
        const GLfloat opacity = frame.fieldOfViewDegrees >= 100.0 ? 0.52F : 0.70F;
        glUniform1f(glGetUniformLocation(lineProgram_, "uLineOpacity"), opacity);
        glBindVertexArray(lineVao_);
        glLineWidth(1.0F);
        glDrawArrays(GL_LINES, 0, lineVertexCount_);
    }
    if ((frame.layerMask & SKY_LAYER_STARS) != 0U && starCount_ > 0) {
        glUseProgram(starProgram_);
        BindProjectionUniforms(starProgram_, frame, surfaceWidth, surfaceHeight);
        glBindVertexArray(starVao_);
        glDrawArrays(GL_POINTS, 0, starCount_);
    }
    if ((frame.layerMask & SKY_LAYER_DEEP_SKY) != 0U && deepSkyObjectCount_ > 0) {
        glUseProgram(dynamicObjectProgram_);
        BindProjectionUniforms(dynamicObjectProgram_, frame, surfaceWidth, surfaceHeight);
        glBindVertexArray(deepSkyObjectVao_);
        glDrawArrays(GL_POINTS, 0, deepSkyObjectCount_);
    }
    if ((frame.layerMask & SKY_LAYER_SOLAR_SYSTEM) != 0U && dynamicObjectCount_ > 0) {
        glUseProgram(dynamicObjectProgram_);
        BindProjectionUniforms(dynamicObjectProgram_, frame, surfaceWidth, surfaceHeight);
        glBindVertexArray(dynamicObjectVao_);
        glDrawArrays(GL_POINTS, 0, dynamicObjectCount_);
    }
    glBindVertexArray(0);
    glDisable(GL_BLEND);
}

void SkyCatalogBuffers::Destroy()
{
    if (starVbo_ != 0) glDeleteBuffers(1, &starVbo_);
    if (lineVbo_ != 0) glDeleteBuffers(1, &lineVbo_);
    if (dynamicObjectVbo_ != 0) glDeleteBuffers(1, &dynamicObjectVbo_);
    if (deepSkyObjectVbo_ != 0) glDeleteBuffers(1, &deepSkyObjectVbo_);
    if (starVao_ != 0) glDeleteVertexArrays(1, &starVao_);
    if (lineVao_ != 0) glDeleteVertexArrays(1, &lineVao_);
    if (dynamicObjectVao_ != 0) glDeleteVertexArrays(1, &dynamicObjectVao_);
    if (deepSkyObjectVao_ != 0) glDeleteVertexArrays(1, &deepSkyObjectVao_);
    if (starProgram_ != 0) glDeleteProgram(starProgram_);
    if (lineProgram_ != 0) glDeleteProgram(lineProgram_);
    if (dynamicObjectProgram_ != 0) glDeleteProgram(dynamicObjectProgram_);
    starProgram_ = 0;
    lineProgram_ = 0;
    dynamicObjectProgram_ = 0;
    starVao_ = 0;
    starVbo_ = 0;
    lineVao_ = 0;
    lineVbo_ = 0;
    dynamicObjectVao_ = 0;
    dynamicObjectVbo_ = 0;
    deepSkyObjectVao_ = 0;
    deepSkyObjectVbo_ = 0;
    starCount_ = 0;
    lineVertexCount_ = 0;
    dynamicObjectCount_ = 0;
    deepSkyObjectCount_ = 0;
    bufferMemoryBytes_ = 0;
}

bool SkyCatalogBuffers::Ready() const
{
    return starCount_ > 0 && lineVertexCount_ > 0;
}

uint32_t SkyCatalogBuffers::StarCount() const
{
    return static_cast<uint32_t>(std::max<GLsizei>(0, starCount_));
}

uint32_t SkyCatalogBuffers::LineVertexCount() const
{
    return static_cast<uint32_t>(std::max<GLsizei>(0, lineVertexCount_));
}

uint32_t SkyCatalogBuffers::DynamicObjectCount() const
{
    return static_cast<uint32_t>(std::max<GLsizei>(0, dynamicObjectCount_));
}

uint32_t SkyCatalogBuffers::DeepSkyObjectCount() const
{
    return static_cast<uint32_t>(std::max<GLsizei>(0, deepSkyObjectCount_));
}

uint64_t SkyCatalogBuffers::BufferMemoryBytes() const
{
    return bufferMemoryBytes_;
}

} // namespace starfinding
