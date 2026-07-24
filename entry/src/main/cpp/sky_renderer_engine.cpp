#include "sky_renderer_engine.h"

#include "sky_egl_context.h"
#include "sky_shader_program.h"

#include <GLES3/gl3.h>
#include <hilog/log.h>

#include <algorithm>

namespace starfinding {
namespace {

constexpr unsigned int SKY_LOG_DOMAIN = 0x3900;
constexpr const char* SKY_LOG_TAG = "StarFindingSky";

const char* GlText(GLenum name)
{
    const GLubyte* value = glGetString(name);
    return value == nullptr ? "unavailable" : reinterpret_cast<const char*>(value);
}

} // namespace

SkyRendererEngine::SkyRendererEngine(std::string surfaceId) : surfaceId_(std::move(surfaceId))
{
}

SkyRendererEngine::~SkyRendererEngine()
{
    Stop();
}

void SkyRendererEngine::Start(void* nativeWindow, uint64_t width, uint64_t height)
{
    Stop();
    {
        std::lock_guard<std::mutex> lock(mutex_);
        nativeWindow_ = nativeWindow;
        width_ = std::max<uint64_t>(1, width);
        height_ = std::max<uint64_t>(1, height);
        running_ = true;
        renderRequested_ = true;
        status_ = {};
        status_.phase = SkyRendererPhase::SurfaceWaiting;
        status_.message = "native surface is waiting for EGL";
    }
    renderThread_ = std::thread(&SkyRendererEngine::RenderLoop, this);
}

void SkyRendererEngine::Resize(uint64_t width, uint64_t height)
{
    {
        std::lock_guard<std::mutex> lock(mutex_);
        width_ = std::max<uint64_t>(1, width);
        height_ = std::max<uint64_t>(1, height);
        renderRequested_ = true;
    }
    condition_.notify_one();
}

void SkyRendererEngine::Stop()
{
    {
        std::lock_guard<std::mutex> lock(mutex_);
        running_ = false;
        renderRequested_ = true;
    }
    condition_.notify_one();
    if (renderThread_.joinable()) {
        renderThread_.join();
    }
    std::lock_guard<std::mutex> lock(mutex_);
    nativeWindow_ = nullptr;
    status_.phase = SkyRendererPhase::Paused;
    status_.message = "native surface is paused";
}

SkyRendererStatus SkyRendererEngine::GetStatus()
{
    std::lock_guard<std::mutex> lock(mutex_);
    return status_;
}

void SkyRendererEngine::UpdatePhase(SkyRendererPhase phase, const std::string& message)
{
    std::lock_guard<std::mutex> lock(mutex_);
    status_.phase = phase;
    status_.message = message;
}

void SkyRendererEngine::RenderLoop()
{
    void* window = nullptr;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        window = nativeWindow_;
    }

    SkyEglContext egl;
    std::string error;
    if (!egl.Initialize(window, error)) {
        UpdatePhase(SkyRendererPhase::Failed, error);
        OH_LOG_Print(LOG_APP, LOG_ERROR, SKY_LOG_DOMAIN, SKY_LOG_TAG,
            "surface %{public}s EGL init failed: %{public}s", surfaceId_.c_str(), error.c_str());
        return;
    }
    UpdatePhase(SkyRendererPhase::ContextReady, "EGL context is ready");

    SkyShaderProgram shader;
    if (!shader.Create(error)) {
        UpdatePhase(SkyRendererPhase::Failed, error);
        OH_LOG_Print(LOG_APP, LOG_ERROR, SKY_LOG_DOMAIN, SKY_LOG_TAG,
            "surface %{public}s shader failed: %{public}s", surfaceId_.c_str(), error.c_str());
        return;
    }

    GLint maxTextureSize = 0;
    glGetIntegerv(GL_MAX_TEXTURE_SIZE, &maxTextureSize);
    {
        std::lock_guard<std::mutex> lock(mutex_);
        status_.phase = SkyRendererPhase::AssetsLoading;
        status_.message = "shader is ready; waiting for the first frame";
        status_.eglVendor = egl.EglVendor();
        status_.eglVersion = egl.EglVersion();
        status_.glVersion = GlText(GL_VERSION);
        status_.glRenderer = GlText(GL_RENDERER);
        status_.maxTextureSize = maxTextureSize;
    }
    OH_LOG_Print(LOG_APP, LOG_INFO, SKY_LOG_DOMAIN, SKY_LOG_TAG,
        "surface %{public}s ready; EGL=%{public}s %{public}s; GL=%{public}s; renderer=%{public}s; maxTexture=%{public}d",
        surfaceId_.c_str(), egl.EglVendor().c_str(), egl.EglVersion().c_str(), GlText(GL_VERSION),
        GlText(GL_RENDERER), maxTextureSize);

    while (true) {
        uint64_t width = 1;
        uint64_t height = 1;
        {
            std::unique_lock<std::mutex> lock(mutex_);
            condition_.wait(lock, [this]() { return !running_ || renderRequested_; });
            if (!running_) {
                break;
            }
            width = width_;
            height = height_;
            renderRequested_ = false;
        }

        glViewport(0, 0, static_cast<GLsizei>(width), static_cast<GLsizei>(height));
        glDisable(GL_DEPTH_TEST);
        glDisable(GL_BLEND);
        shader.Bind();
        glDrawArrays(GL_TRIANGLES, 0, 3);
        if (!egl.SwapBuffers(error)) {
            const SkyRendererStatus status = GetStatus();
            UpdatePhase(status.renderedFrames == 0 ? SkyRendererPhase::Failed : SkyRendererPhase::ContextLost,
                error);
            OH_LOG_Print(LOG_APP, LOG_ERROR, SKY_LOG_DOMAIN, SKY_LOG_TAG,
                "surface %{public}s swap failed: %{public}s", surfaceId_.c_str(), error.c_str());
            break;
        }
        {
            std::lock_guard<std::mutex> lock(mutex_);
            ++status_.renderedFrames;
            if (status_.phase != SkyRendererPhase::Ready) {
                // READY 的唯一依据是第一帧已经成功交换到 Surface，不能由 XComponent onLoad 代替。
                status_.phase = SkyRendererPhase::Ready;
                status_.message = "first GPU frame presented";
            }
        }
    }

    shader.Destroy();
    egl.Destroy();
    OH_LOG_Print(LOG_APP, LOG_INFO, SKY_LOG_DOMAIN, SKY_LOG_TAG,
        "surface %{public}s stopped", surfaceId_.c_str());
}

} // namespace starfinding
