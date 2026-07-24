#ifndef STARFINDING_SKY_EGL_CONTEXT_H
#define STARFINDING_SKY_EGL_CONTEXT_H

#include <EGL/egl.h>

#include <string>

namespace starfinding {

class SkyEglContext {
public:
    SkyEglContext() = default;
    ~SkyEglContext();

    SkyEglContext(const SkyEglContext&) = delete;
    SkyEglContext& operator=(const SkyEglContext&) = delete;

    bool Initialize(void* nativeWindow, std::string& error);
    bool MakeCurrent(std::string& error);
    bool SwapBuffers(std::string& error);
    void Destroy();

    std::string EglVendor() const;
    std::string EglVersion() const;

private:
    EGLDisplay display_ = EGL_NO_DISPLAY;
    EGLSurface surface_ = EGL_NO_SURFACE;
    EGLContext context_ = EGL_NO_CONTEXT;
};

} // namespace starfinding

#endif
