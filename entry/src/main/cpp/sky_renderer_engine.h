#ifndef STARFINDING_SKY_RENDERER_ENGINE_H
#define STARFINDING_SKY_RENDERER_ENGINE_H

#include <condition_variable>
#include <cstdint>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#include "sky_render_types.h"

namespace starfinding {

enum class SkyRendererPhase : int32_t {
    Uninitialized = 0,
    SurfaceWaiting = 1,
    ContextReady = 2,
    AssetsLoading = 3,
    Ready = 4,
    Paused = 5,
    ContextLost = 6,
    Failed = 7,
    Fallback = 8
};

struct SkyRendererStatus {
    SkyRendererPhase phase = SkyRendererPhase::Uninitialized;
    std::string message;
    std::string eglVendor;
    std::string eglVersion;
    std::string glVersion;
    std::string glRenderer;
    int32_t maxTextureSize = 0;
    uint64_t renderedFrames = 0;
    uint32_t textureWidth = 0;
    uint32_t textureHeight = 0;
    uint64_t textureMemoryBytes = 0;
    bool staticCatalogReady = false;
    uint32_t starCount = 0;
    uint32_t lineVertexCount = 0;
    uint32_t dynamicObjectCount = 0;
    uint32_t deepSkyObjectCount = 0;
    uint64_t bufferMemoryBytes = 0;
};

class SkyRendererEngine {
public:
    explicit SkyRendererEngine(std::string surfaceId);
    ~SkyRendererEngine();

    SkyRendererEngine(const SkyRendererEngine&) = delete;
    SkyRendererEngine& operator=(const SkyRendererEngine&) = delete;

    void Start(void* nativeWindow, uint64_t width, uint64_t height);
    void Resize(uint64_t width, uint64_t height);
    void SubmitFrame(const SkyFrameSnapshot& frame);
    void SubmitTextureData(std::shared_ptr<const std::vector<uint8_t>> textureData);
    void SubmitStaticCatalog(std::shared_ptr<const std::vector<float>> catalogData);
    void SubmitLineCatalog(std::shared_ptr<const std::vector<float>> catalogData);
    void SubmitDynamicObjects(std::shared_ptr<const std::vector<float>> objectData);
    void SubmitDeepSkyObjects(std::shared_ptr<const std::vector<float>> objectData);
    void Stop();
    SkyRendererStatus GetStatus();

private:
    void RenderLoop();
    void UpdatePhase(SkyRendererPhase phase, const std::string& message);

    std::string surfaceId_;
    std::mutex mutex_;
    std::condition_variable condition_;
    std::thread renderThread_;
    void* nativeWindow_ = nullptr;
    uint64_t width_ = 1;
    uint64_t height_ = 1;
    bool running_ = false;
    bool renderRequested_ = false;
    SkyFrameSnapshot latestFrame_;
    std::shared_ptr<const std::vector<uint8_t>> textureData_;
    uint64_t textureRevision_ = 0;
    std::shared_ptr<const std::vector<float>> staticCatalogData_;
    std::shared_ptr<const std::vector<float>> lineCatalogData_;
    std::shared_ptr<const std::vector<float>> dynamicObjectData_;
    std::shared_ptr<const std::vector<float>> deepSkyObjectData_;
    uint64_t staticCatalogRevision_ = 0;
    uint64_t lineCatalogRevision_ = 0;
    uint64_t dynamicObjectRevision_ = 0;
    uint64_t deepSkyObjectRevision_ = 0;
    SkyRendererStatus status_;
};

} // namespace starfinding

#endif
