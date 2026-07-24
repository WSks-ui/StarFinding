#ifndef STARFINDING_SKY_RENDERER_ENGINE_H
#define STARFINDING_SKY_RENDERER_ENGINE_H

#include <condition_variable>
#include <cstdint>
#include <mutex>
#include <string>
#include <thread>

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
};

class SkyRendererEngine {
public:
    explicit SkyRendererEngine(std::string surfaceId);
    ~SkyRendererEngine();

    SkyRendererEngine(const SkyRendererEngine&) = delete;
    SkyRendererEngine& operator=(const SkyRendererEngine&) = delete;

    void Start(void* nativeWindow, uint64_t width, uint64_t height);
    void Resize(uint64_t width, uint64_t height);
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
    SkyRendererStatus status_;
};

} // namespace starfinding

#endif
