#include "sky_egl_context.h"

#include <EGL/eglext.h>

#include <sstream>

namespace starfinding {
namespace {

std::string EglErrorText(const char* operation)
{
    std::ostringstream stream;
    stream << operation << " failed, EGL error=0x" << std::hex << eglGetError();
    return stream.str();
}

} // namespace

SkyEglContext::~SkyEglContext()
{
    Destroy();
}

bool SkyEglContext::Initialize(void* nativeWindow, std::string& error)
{
    if (nativeWindow == nullptr) {
        error = "native window is null";
        return false;
    }

    display_ = eglGetDisplay(EGL_DEFAULT_DISPLAY);
    if (display_ == EGL_NO_DISPLAY || eglInitialize(display_, nullptr, nullptr) != EGL_TRUE) {
        error = EglErrorText("eglInitialize");
        Destroy();
        return false;
    }

    if (eglBindAPI(EGL_OPENGL_ES_API) != EGL_TRUE) {
        error = EglErrorText("eglBindAPI");
        Destroy();
        return false;
    }

    const EGLint configAttributes[] = {
        EGL_SURFACE_TYPE, EGL_WINDOW_BIT,
        EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT_KHR,
        EGL_RED_SIZE, 8,
        EGL_GREEN_SIZE, 8,
        EGL_BLUE_SIZE, 8,
        EGL_ALPHA_SIZE, 8,
        EGL_DEPTH_SIZE, 0,
        EGL_STENCIL_SIZE, 0,
        EGL_NONE
    };
    EGLConfig config = nullptr;
    EGLint configCount = 0;
    if (eglChooseConfig(display_, configAttributes, &config, 1, &configCount) != EGL_TRUE ||
        configCount < 1 || config == nullptr) {
        error = EglErrorText("eglChooseConfig");
        Destroy();
        return false;
    }

    const EGLint contextAttributes[] = {
        EGL_CONTEXT_CLIENT_VERSION, 3,
        EGL_NONE
    };
    context_ = eglCreateContext(display_, config, EGL_NO_CONTEXT, contextAttributes);
    if (context_ == EGL_NO_CONTEXT) {
        error = EglErrorText("eglCreateContext");
        Destroy();
        return false;
    }

    surface_ = eglCreateWindowSurface(
        display_, config, reinterpret_cast<EGLNativeWindowType>(nativeWindow), nullptr);
    if (surface_ == EGL_NO_SURFACE) {
        error = EglErrorText("eglCreateWindowSurface");
        Destroy();
        return false;
    }
    if (!MakeCurrent(error)) {
        return false;
    }
    // 部分驱动不会在窗口表面上可靠采用默认交换间隔。显式请求 VSync，
    // 再配合渲染线程的快照合帧，避免滑动时出现无意义的高频 SwapBuffers。
    eglSwapInterval(display_, 1);
    return true;
}

bool SkyEglContext::MakeCurrent(std::string& error)
{
    if (display_ == EGL_NO_DISPLAY || surface_ == EGL_NO_SURFACE || context_ == EGL_NO_CONTEXT) {
        error = "EGL context is incomplete";
        return false;
    }
    if (eglMakeCurrent(display_, surface_, surface_, context_) != EGL_TRUE) {
        error = EglErrorText("eglMakeCurrent");
        return false;
    }
    return true;
}

bool SkyEglContext::SwapBuffers(std::string& error)
{
    if (eglSwapBuffers(display_, surface_) != EGL_TRUE) {
        error = EglErrorText("eglSwapBuffers");
        return false;
    }
    return true;
}

void SkyEglContext::Destroy()
{
    if (display_ != EGL_NO_DISPLAY) {
        eglMakeCurrent(display_, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
        if (surface_ != EGL_NO_SURFACE) {
            eglDestroySurface(display_, surface_);
        }
        if (context_ != EGL_NO_CONTEXT) {
            eglDestroyContext(display_, context_);
        }
        eglTerminate(display_);
    }
    surface_ = EGL_NO_SURFACE;
    context_ = EGL_NO_CONTEXT;
    display_ = EGL_NO_DISPLAY;
}

std::string SkyEglContext::EglVendor() const
{
    if (display_ == EGL_NO_DISPLAY) {
        return "unavailable";
    }
    const char* value = eglQueryString(display_, EGL_VENDOR);
    return value == nullptr ? "unavailable" : value;
}

std::string SkyEglContext::EglVersion() const
{
    if (display_ == EGL_NO_DISPLAY) {
        return "unavailable";
    }
    const char* value = eglQueryString(display_, EGL_VERSION);
    return value == nullptr ? "unavailable" : value;
}

} // namespace starfinding
