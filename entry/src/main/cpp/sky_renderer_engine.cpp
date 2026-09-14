#include "sky_renderer_engine.h"

#include "sky_egl_context.h"
#include "sky_catalog_buffers.h"
#include "sky_shader_program.h"
#include "sky_texture_loader.h"

#include <GLES3/gl3.h>
#include <hilog/log.h>

#include <algorithm>
#include <chrono>

namespace starfinding {
namespace {

constexpr unsigned int SKY_LOG_DOMAIN = 0x3900;
constexpr const char* SKY_LOG_TAG = "StarFindingSky";
// 触控事件在高刷设备上可达 90/120Hz；原生表面只需在显示节奏消费最后一个快照。
// 保持 60Hz 上限既能跟手，也避免每个输入事件都触发一次 eglSwapBuffers。
constexpr auto SKY_PRESENT_INTERVAL = std::chrono::microseconds(16667);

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

void SkyRendererEngine::SubmitFrame(const SkyFrameSnapshot& frame)
{
    {
        std::lock_guard<std::mutex> lock(mutex_);
        latestFrame_ = frame;
        renderRequested_ = true;
    }
    condition_.notify_one();
}

void SkyRendererEngine::SubmitTextureData(std::shared_ptr<const std::vector<uint8_t>> textureData)
{
    if (textureData == nullptr || textureData->empty()) {
        return;
    }
    {
        std::lock_guard<std::mutex> lock(mutex_);
        textureData_ = std::move(textureData);
        ++textureRevision_;
        renderRequested_ = true;
    }
    condition_.notify_one();
}

void SkyRendererEngine::SubmitStaticCatalog(std::shared_ptr<const std::vector<float>> catalogData)
{
    if (catalogData == nullptr || catalogData->empty()) return;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        staticCatalogData_ = std::move(catalogData);
        ++staticCatalogRevision_;
        renderRequested_ = true;
    }
    condition_.notify_one();
}

void SkyRendererEngine::SubmitLineCatalog(std::shared_ptr<const std::vector<float>> catalogData)
{
    if (catalogData == nullptr || catalogData->empty()) return;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        lineCatalogData_ = std::move(catalogData);
        ++lineCatalogRevision_;
        renderRequested_ = true;
    }
    condition_.notify_one();
}

void SkyRendererEngine::SubmitDynamicObjects(std::shared_ptr<const std::vector<float>> objectData)
{
    if (objectData == nullptr || objectData->empty()) return;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        dynamicObjectData_ = std::move(objectData);
        ++dynamicObjectRevision_;
        renderRequested_ = true;
    }
    condition_.notify_one();
}

void SkyRendererEngine::SubmitDeepSkyObjects(std::shared_ptr<const std::vector<float>> objectData)
{
    if (objectData == nullptr || objectData->empty()) return;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        deepSkyObjectData_ = std::move(objectData);
        ++deepSkyObjectRevision_;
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

    SkyCatalogBuffers catalogs;
    if (!catalogs.Create(error)) {
        UpdatePhase(SkyRendererPhase::Failed, error);
        OH_LOG_Print(LOG_APP, LOG_ERROR, SKY_LOG_DOMAIN, SKY_LOG_TAG,
            "surface %{public}s catalog shader failed: %{public}s", surfaceId_.c_str(), error.c_str());
        return;
    }

    GLint maxTextureSize = 0;
    glGetIntegerv(GL_MAX_TEXTURE_SIZE, &maxTextureSize);
    {
        std::lock_guard<std::mutex> lock(mutex_);
        status_.phase = SkyRendererPhase::AssetsLoading;
        status_.message = "shader is ready; waiting for sky texture";
        status_.eglVendor = egl.EglVendor();
        status_.eglVersion = egl.EglVersion();
        status_.glVersion = GlText(GL_VERSION);
        status_.glRenderer = GlText(GL_RENDERER);
        status_.maxTextureSize = maxTextureSize;
    }
    OH_LOG_Print(LOG_APP, LOG_INFO, SKY_LOG_DOMAIN, SKY_LOG_TAG,
        "surface %{public}s context ready; EGL=%{public}s %{public}s; GL=%{public}s; renderer=%{public}s; maxTexture=%{public}d",
        surfaceId_.c_str(), egl.EglVendor().c_str(), egl.EglVersion().c_str(), GlText(GL_VERSION),
        GlText(GL_RENDERER), maxTextureSize);

    SkyTextureLoader texture;
    uint64_t uploadedTextureRevision = 0;
    uint64_t uploadedStaticCatalogRevision = 0;
    uint64_t uploadedLineCatalogRevision = 0;
    uint64_t uploadedDynamicObjectRevision = 0;
    uint64_t uploadedDeepSkyObjectRevision = 0;
    bool catalogReadyLogged = false;
    bool dynamicCatalogReadyLogged = false;
    bool deepSkyCatalogReadyLogged = false;
    std::chrono::steady_clock::time_point nextPresentationAt = std::chrono::steady_clock::now();
    while (true) {
        uint64_t width = 1;
        uint64_t height = 1;
        SkyFrameSnapshot frame;
        std::shared_ptr<const std::vector<uint8_t>> pendingTextureData;
        uint64_t pendingTextureRevision = 0;
        std::shared_ptr<const std::vector<float>> pendingStaticCatalogData;
        std::shared_ptr<const std::vector<float>> pendingLineCatalogData;
        std::shared_ptr<const std::vector<float>> pendingDynamicObjectData;
        std::shared_ptr<const std::vector<float>> pendingDeepSkyObjectData;
        uint64_t pendingStaticCatalogRevision = 0;
        uint64_t pendingLineCatalogRevision = 0;
        uint64_t pendingDynamicObjectRevision = 0;
        uint64_t pendingDeepSkyObjectRevision = 0;
        {
            std::unique_lock<std::mutex> lock(mutex_);
            // 渲染线程在冷却期内只等待，不提前消费中间快照。新的输入会覆盖 latestFrame_，
            // 到下一个显示帧只绘制最终视口，避免滑动时积累 GPU 命令和交换缓冲请求。
            while (running_ && renderRequested_ &&
                std::chrono::steady_clock::now() < nextPresentationAt) {
                condition_.wait_until(lock, nextPresentationAt);
            }
            condition_.wait(lock, [this]() { return !running_ || renderRequested_; });
            if (!running_) {
                break;
            }
            width = width_;
            height = height_;
            frame = latestFrame_;
            pendingTextureData = textureData_;
            pendingTextureRevision = textureRevision_;
            pendingStaticCatalogData = staticCatalogData_;
            pendingLineCatalogData = lineCatalogData_;
            pendingDynamicObjectData = dynamicObjectData_;
            pendingDeepSkyObjectData = deepSkyObjectData_;
            pendingStaticCatalogRevision = staticCatalogRevision_;
            pendingLineCatalogRevision = lineCatalogRevision_;
            pendingDynamicObjectRevision = dynamicObjectRevision_;
            pendingDeepSkyObjectRevision = deepSkyObjectRevision_;
            renderRequested_ = false;
        }

        if (pendingTextureData != nullptr && pendingTextureRevision > uploadedTextureRevision) {
            UpdatePhase(SkyRendererPhase::AssetsLoading, "decoding 6000x3000 sky texture");
            if (!texture.DecodeAndUpload(*pendingTextureData, error)) {
                UpdatePhase(SkyRendererPhase::Failed, error);
                OH_LOG_Print(LOG_APP, LOG_ERROR, SKY_LOG_DOMAIN, SKY_LOG_TAG,
                    "surface %{public}s texture failed: %{public}s", surfaceId_.c_str(), error.c_str());
                break;
            }
            uploadedTextureRevision = pendingTextureRevision;
            {
                std::lock_guard<std::mutex> lock(mutex_);
                status_.textureWidth = texture.Width();
                status_.textureHeight = texture.Height();
                status_.textureMemoryBytes = texture.EstimatedMemoryBytes();
                status_.message = "sky texture uploaded; waiting for presentation";
            }
            OH_LOG_Print(LOG_APP, LOG_INFO, SKY_LOG_DOMAIN, SKY_LOG_TAG,
                "surface %{public}s texture ready: %{public}ux%{public}u, estimatedBytes=%{public}llu",
                surfaceId_.c_str(), texture.Width(), texture.Height(),
                static_cast<unsigned long long>(texture.EstimatedMemoryBytes()));
        }

        if (pendingStaticCatalogData != nullptr &&
            pendingStaticCatalogRevision > uploadedStaticCatalogRevision) {
            if (!catalogs.UploadStars(*pendingStaticCatalogData, error)) {
                UpdatePhase(SkyRendererPhase::Failed, error);
                OH_LOG_Print(LOG_APP, LOG_ERROR, SKY_LOG_DOMAIN, SKY_LOG_TAG,
                    "surface %{public}s star catalog failed: %{public}s", surfaceId_.c_str(), error.c_str());
                break;
            }
            uploadedStaticCatalogRevision = pendingStaticCatalogRevision;
        }
        if (pendingLineCatalogData != nullptr && pendingLineCatalogRevision > uploadedLineCatalogRevision) {
            if (!catalogs.UploadLines(*pendingLineCatalogData, error)) {
                UpdatePhase(SkyRendererPhase::Failed, error);
                OH_LOG_Print(LOG_APP, LOG_ERROR, SKY_LOG_DOMAIN, SKY_LOG_TAG,
                    "surface %{public}s line catalog failed: %{public}s", surfaceId_.c_str(), error.c_str());
                break;
            }
            uploadedLineCatalogRevision = pendingLineCatalogRevision;
        }
        if (pendingDynamicObjectData != nullptr &&
            pendingDynamicObjectRevision > uploadedDynamicObjectRevision) {
            if (!catalogs.UploadDynamicObjects(*pendingDynamicObjectData, error)) {
                UpdatePhase(SkyRendererPhase::Failed, error);
                OH_LOG_Print(LOG_APP, LOG_ERROR, SKY_LOG_DOMAIN, SKY_LOG_TAG,
                    "surface %{public}s dynamic object catalog failed: %{public}s",
                    surfaceId_.c_str(), error.c_str());
                break;
            }
            uploadedDynamicObjectRevision = pendingDynamicObjectRevision;
            std::lock_guard<std::mutex> lock(mutex_);
            status_.dynamicObjectCount = catalogs.DynamicObjectCount();
            status_.bufferMemoryBytes = catalogs.BufferMemoryBytes();
            if (!dynamicCatalogReadyLogged) {
                dynamicCatalogReadyLogged = true;
                OH_LOG_Print(LOG_APP, LOG_INFO, SKY_LOG_DOMAIN, SKY_LOG_TAG,
                    "surface %{public}s dynamic objects ready: count=%{public}u",
                    surfaceId_.c_str(), catalogs.DynamicObjectCount());
            }
        }
        if (pendingDeepSkyObjectData != nullptr &&
            pendingDeepSkyObjectRevision > uploadedDeepSkyObjectRevision) {
            if (!catalogs.UploadDeepSkyObjects(*pendingDeepSkyObjectData, error)) {
                UpdatePhase(SkyRendererPhase::Failed, error);
                OH_LOG_Print(LOG_APP, LOG_ERROR, SKY_LOG_DOMAIN, SKY_LOG_TAG,
                    "surface %{public}s deep sky catalog failed: %{public}s",
                    surfaceId_.c_str(), error.c_str());
                break;
            }
            uploadedDeepSkyObjectRevision = pendingDeepSkyObjectRevision;
            std::lock_guard<std::mutex> lock(mutex_);
            status_.deepSkyObjectCount = catalogs.DeepSkyObjectCount();
            status_.bufferMemoryBytes = catalogs.BufferMemoryBytes();
            if (!deepSkyCatalogReadyLogged) {
                deepSkyCatalogReadyLogged = true;
                OH_LOG_Print(LOG_APP, LOG_INFO, SKY_LOG_DOMAIN, SKY_LOG_TAG,
                    "surface %{public}s deep sky objects ready: count=%{public}u",
                    surfaceId_.c_str(), catalogs.DeepSkyObjectCount());
            }
        }
        if (catalogs.Ready()) {
            std::lock_guard<std::mutex> lock(mutex_);
            status_.staticCatalogReady = true;
            status_.starCount = catalogs.StarCount();
            status_.lineVertexCount = catalogs.LineVertexCount();
            status_.dynamicObjectCount = catalogs.DynamicObjectCount();
            status_.deepSkyObjectCount = catalogs.DeepSkyObjectCount();
            status_.bufferMemoryBytes = catalogs.BufferMemoryBytes();
            if (!catalogReadyLogged) {
                catalogReadyLogged = true;
                OH_LOG_Print(LOG_APP, LOG_INFO, SKY_LOG_DOMAIN, SKY_LOG_TAG,
                    "surface %{public}s catalog ready: stars=%{public}u, lineVertices=%{public}u, bytes=%{public}llu",
                    surfaceId_.c_str(), catalogs.StarCount(), catalogs.LineVertexCount(),
                    static_cast<unsigned long long>(catalogs.BufferMemoryBytes()));
            }
        }

        glViewport(0, 0, static_cast<GLsizei>(width), static_cast<GLsizei>(height));
        glDisable(GL_DEPTH_TEST);
        glDisable(GL_BLEND);
        if (texture.Ready()) {
            texture.Bind();
        }
        shader.Bind(frame, width, height, texture.Ready());
        glDrawArrays(GL_TRIANGLES, 0, 3);
        catalogs.Draw(frame, width, height);
        // 地平线最后叠加，确保交互时 GPU 银河、星点、星座线和动态目标不会各自失步。
        shader.DrawHorizonOverlay(frame, width, height);
        if (!egl.SwapBuffers(error)) {
            const SkyRendererStatus status = GetStatus();
            UpdatePhase(status.renderedFrames == 0 ? SkyRendererPhase::Failed : SkyRendererPhase::ContextLost,
                error);
            OH_LOG_Print(LOG_APP, LOG_ERROR, SKY_LOG_DOMAIN, SKY_LOG_TAG,
                "surface %{public}s swap failed: %{public}s", surfaceId_.c_str(), error.c_str());
            break;
        }
        nextPresentationAt = std::chrono::steady_clock::now() + SKY_PRESENT_INTERVAL;
        {
            std::lock_guard<std::mutex> lock(mutex_);
            ++status_.renderedFrames;
            if (texture.Ready() && status_.phase != SkyRendererPhase::Ready) {
                // READY 的唯一依据是银河纹理首帧已经成功交换，纯色骨架不能冒充摄影底图就绪。
                status_.phase = SkyRendererPhase::Ready;
                status_.message = "first textured GPU frame presented";
            }
        }
    }

    texture.Destroy();
    catalogs.Destroy();
    shader.Destroy();
    egl.Destroy();
    OH_LOG_Print(LOG_APP, LOG_INFO, SKY_LOG_DOMAIN, SKY_LOG_TAG,
        "surface %{public}s stopped", surfaceId_.c_str());
}

} // namespace starfinding
