#include "sky_shader_program.h"

#include <cmath>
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

uniform vec2 uViewport;
uniform vec4 uViewQuaternion;
uniform float uFieldOfViewDegrees;
uniform int uTextureReady;
uniform sampler2D uSkyTexture;
uniform int uHorizonOverlay;
uniform int uHorizonEnabled;
uniform vec3 uObserverZenithIcrs;

const float PI = 3.14159265358979323846;

vec3 rotateByQuaternion(vec3 value, vec4 quaternion)
{
    vec3 twiceCross = 2.0 * cross(quaternion.xyz, value);
    return value + quaternion.w * twiceCross + cross(quaternion.xyz, twiceCross);
}

void main()
{
    vec2 centered = vUv - vec2(0.5);
    float vignette = smoothstep(0.92, 0.18, length(centered));
    vec3 horizon = vec3(0.018, 0.055, 0.078);
    vec3 zenith = vec3(0.004, 0.012, 0.023);
    vec3 navigationColor = mix(horizon, zenith, clamp(vUv.y, 0.0, 1.0)) *
        (0.68 + 0.32 * vignette);
    float halfFieldRadians = radians(clamp(uFieldOfViewDegrees, 8.0, 160.0)) * 0.5;
    float planeHalfWidth = 2.0 * tan(halfFieldRadians * 0.5);
    float pixelScale = uViewport.x / max(0.000001, 2.0 * planeHalfWidth);
    float planeEast = -(gl_FragCoord.x - uViewport.x * 0.5) / pixelScale;
    // gl_FragCoord 的原点在左下；正值恰好对应普通星图屏幕向上的 local north。
    float planeNorth = (gl_FragCoord.y - uViewport.y * 0.5) / pixelScale;
    float radiusSquared = planeEast * planeEast + planeNorth * planeNorth;
    float denominator = 1.0 + radiusSquared * 0.25;
    vec3 localDirection = normalize(vec3(
        (1.0 - radiusSquared * 0.25) / denominator,
        planeEast / denominator,
        planeNorth / denominator));
    vec3 equatorial = normalize(rotateByQuaternion(localDirection, normalize(uViewQuaternion)));

    /*
     * 地平线必须在目录之后作最终叠加：若仅在银河底图 pass 中压暗，随后绘制的星点和
     * 深空图符会重新变亮，交互时就会像“地平线把星点裁漏了”。高度的正负可由天体
     * 方向与本地天顶 ICRS 方向的点积直接判定，完全不依赖二维屏幕近似。
     */
    if (uHorizonOverlay == 1) {
        if (uHorizonEnabled == 0) {
            discard;
        }
        float altitudeSine = dot(equatorial, normalize(uObserverZenithIcrs));
        // 约 1.1° 的柔和过渡抗锯齿；地平以下保持半透明，仍保留环境与目标上下文。
        float belowHorizon = 1.0 - smoothstep(-0.0192, 0.0192, altitudeSine);
        // 约 0.8° 宽的青绿色地平线，拖动时仍能辨认天空与地面的分界。
        float horizonLine = 1.0 - smoothstep(0.0, 0.0140, abs(altitudeSine));
        float alpha = max(belowHorizon * 0.68, horizonLine * 0.82);
        vec3 darkGround = vec3(0.002, 0.010, 0.016);
        vec3 horizonColor = vec3(0.235, 0.690, 0.640);
        outColor = vec4(mix(darkGround, horizonColor, horizonLine * 0.72), alpha);
        return;
    }
    if (uTextureReady == 1) {
        // IAU J2000 Equatorial -> Galactic，必须与 ArkTS SkySurveyBackdropMath 完全一致。
        vec3 galactic = normalize(vec3(
            -0.0548755604 * equatorial.x - 0.8734370902 * equatorial.y - 0.4838350155 * equatorial.z,
             0.4941094279 * equatorial.x - 0.4448296300 * equatorial.y + 0.7469822445 * equatorial.z,
            -0.8676661490 * equatorial.x - 0.1980763734 * equatorial.y + 0.4559837762 * equatorial.z));
        float longitude = atan(galactic.y, galactic.x);
        float latitude = asin(clamp(galactic.z, -1.0, 1.0));
        vec2 textureUv = vec2(fract(0.5 - longitude / (2.0 * PI)),
            clamp(0.5 - latitude / PI, 0.0, 1.0));
        vec3 skyColor = texture(uSkyTexture, textureUv).rgb;
        /*
         * 摄影模式必须保留原始全天纹理的银河与暗云层次。前景降噪完全由星座线和标签的
         * 中央观察区完成，背景既不压暗，也不做二维校正或异步重投影。
         */
        // 6000×3000 全天纹理在小视场缺少真实细节；55°–70°平滑过渡，避免突然跳变。
        float photographyWeight = smoothstep(55.0, 70.0,
            clamp(uFieldOfViewDegrees, 8.0, 160.0));
        outColor = vec4(mix(navigationColor, skyColor, photographyWeight), 1.0);
        return;
    }

    outColor = vec4(navigationColor, 1.0);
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

bool HorizonEnabled(const SkyFrameSnapshot& frame)
{
    return (frame.layerMask & SKY_LAYER_HORIZON) != 0U && frame.observerAvailable &&
        std::isfinite(frame.timestampMs) && std::isfinite(frame.observerLatitudeDegrees) &&
        std::isfinite(frame.observerLongitudeDegrees) &&
        std::abs(frame.observerLatitudeDegrees) <= 90.0;
}

/**
 * 使用与 ArkTS AstronomyService.greenwichSiderealDegrees 相同的 GMST 多项式得到本地
 * 天顶 ICRS 方向。必须在 C++ double 精度中计算：把 Unix 毫秒时间戳传入 GLSL float
 * 会丢失分钟级精度，从而使地平线在静止与拖动之间出现可见跳位。
 */
void ObserverZenithIcrs(const SkyFrameSnapshot& frame, GLfloat& x, GLfloat& y, GLfloat& z)
{
    constexpr double kDegreesToRadians = 3.14159265358979323846 / 180.0;
    const double julianDay = frame.timestampMs / 86400000.0 + 2440587.5;
    const double centuries = (julianDay - 2451545.0) / 36525.0;
    double siderealDegrees = 280.46061837 + 360.98564736629 * (julianDay - 2451545.0) +
        0.000387933 * centuries * centuries - centuries * centuries * centuries / 38710000.0 +
        frame.observerLongitudeDegrees;
    siderealDegrees = std::fmod(siderealDegrees, 360.0);
    if (siderealDegrees < 0.0) siderealDegrees += 360.0;
    const double rightAscension = siderealDegrees * kDegreesToRadians;
    const double declination = frame.observerLatitudeDegrees * kDegreesToRadians;
    const double cosineDeclination = std::cos(declination);
    x = static_cast<GLfloat>(cosineDeclination * std::cos(rightAscension));
    y = static_cast<GLfloat>(cosineDeclination * std::sin(rightAscension));
    z = static_cast<GLfloat>(std::sin(declination));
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
        viewportLocation_ = glGetUniformLocation(program_, "uViewport");
        quaternionLocation_ = glGetUniformLocation(program_, "uViewQuaternion");
        fieldOfViewLocation_ = glGetUniformLocation(program_, "uFieldOfViewDegrees");
        textureReadyLocation_ = glGetUniformLocation(program_, "uTextureReady");
        textureLocation_ = glGetUniformLocation(program_, "uSkyTexture");
        horizonOverlayLocation_ = glGetUniformLocation(program_, "uHorizonOverlay");
        horizonEnabledLocation_ = glGetUniformLocation(program_, "uHorizonEnabled");
        observerZenithLocation_ = glGetUniformLocation(program_, "uObserverZenithIcrs");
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

void SkyShaderProgram::Bind(const SkyFrameSnapshot& frame, uint64_t surfaceWidth, uint64_t surfaceHeight,
    bool textureReady) const
{
    glUseProgram(program_);
    glUniform2f(viewportLocation_, static_cast<GLfloat>(surfaceWidth), static_cast<GLfloat>(surfaceHeight));
    glUniform4f(quaternionLocation_, static_cast<GLfloat>(frame.quaternionX),
        static_cast<GLfloat>(frame.quaternionY), static_cast<GLfloat>(frame.quaternionZ),
        static_cast<GLfloat>(frame.quaternionW));
    glUniform1f(fieldOfViewLocation_, static_cast<GLfloat>(frame.fieldOfViewDegrees));
    glUniform1i(textureReadyLocation_, textureReady ? 1 : 0);
    glUniform1i(textureLocation_, 0);
    glUniform1i(horizonOverlayLocation_, 0);
    glUniform1i(horizonEnabledLocation_, HorizonEnabled(frame) ? 1 : 0);
    GLfloat zenithX = 1.0F;
    GLfloat zenithY = 0.0F;
    GLfloat zenithZ = 0.0F;
    if (HorizonEnabled(frame)) {
        ObserverZenithIcrs(frame, zenithX, zenithY, zenithZ);
    }
    glUniform3f(observerZenithLocation_, zenithX, zenithY, zenithZ);
}

void SkyShaderProgram::DrawHorizonOverlay(const SkyFrameSnapshot& frame, uint64_t surfaceWidth,
    uint64_t surfaceHeight) const
{
    if (!HorizonEnabled(frame)) return;
    glUseProgram(program_);
    glUniform2f(viewportLocation_, static_cast<GLfloat>(surfaceWidth), static_cast<GLfloat>(surfaceHeight));
    glUniform4f(quaternionLocation_, static_cast<GLfloat>(frame.quaternionX),
        static_cast<GLfloat>(frame.quaternionY), static_cast<GLfloat>(frame.quaternionZ),
        static_cast<GLfloat>(frame.quaternionW));
    glUniform1f(fieldOfViewLocation_, static_cast<GLfloat>(frame.fieldOfViewDegrees));
    glUniform1i(textureReadyLocation_, 0);
    glUniform1i(textureLocation_, 0);
    glUniform1i(horizonOverlayLocation_, 1);
    glUniform1i(horizonEnabledLocation_, 1);
    GLfloat zenithX = 1.0F;
    GLfloat zenithY = 0.0F;
    GLfloat zenithZ = 0.0F;
    ObserverZenithIcrs(frame, zenithX, zenithY, zenithZ);
    glUniform3f(observerZenithLocation_, zenithX, zenithY, zenithZ);
    glEnable(GL_BLEND);
    glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
    glDrawArrays(GL_TRIANGLES, 0, 3);
    glDisable(GL_BLEND);
}

void SkyShaderProgram::Destroy()
{
    if (program_ != 0) {
        glDeleteProgram(program_);
        program_ = 0;
    }
    viewportLocation_ = -1;
    quaternionLocation_ = -1;
    fieldOfViewLocation_ = -1;
    textureReadyLocation_ = -1;
    textureLocation_ = -1;
    horizonOverlayLocation_ = -1;
    horizonEnabledLocation_ = -1;
    observerZenithLocation_ = -1;
}

} // namespace starfinding
