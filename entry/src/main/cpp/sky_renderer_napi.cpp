#include "sky_renderer_engine.h"

#include <ace/xcomponent/native_interface_xcomponent.h>
#include <hilog/log.h>
#include <napi/native_api.h>
#include <node_api.h>

#include <cstdint>
#include <memory>
#include <mutex>
#include <string>
#include <unordered_map>

namespace {

constexpr unsigned int SKY_LOG_DOMAIN = 0x3900;
constexpr const char* SKY_LOG_TAG = "StarFindingSky";

std::mutex gRendererMutex;
std::unordered_map<std::string, std::shared_ptr<starfinding::SkyRendererEngine>> gRenderers;

void SetStringProperty(napi_env env, napi_value object, const char* name, const std::string& value)
{
    napi_value property = nullptr;
    napi_create_string_utf8(env, value.c_str(), NAPI_AUTO_LENGTH, &property);
    napi_set_named_property(env, object, name, property);
}

void SetIntProperty(napi_env env, napi_value object, const char* name, int32_t value)
{
    napi_value property = nullptr;
    napi_create_int32(env, value, &property);
    napi_set_named_property(env, object, name, property);
}

void SetDoubleProperty(napi_env env, napi_value object, const char* name, double value)
{
    napi_value property = nullptr;
    napi_create_double(env, value, &property);
    napi_set_named_property(env, object, name, property);
}

napi_value GetRendererStatus(napi_env env, napi_callback_info info)
{
    size_t argumentCount = 1;
    napi_value arguments[1] = { nullptr };
    napi_get_cb_info(env, info, &argumentCount, arguments, nullptr, nullptr);

    std::string requestedId;
    if (argumentCount == 1 && arguments[0] != nullptr) {
        size_t textLength = 0;
        if (napi_get_value_string_utf8(env, arguments[0], nullptr, 0, &textLength) == napi_ok) {
            // N-API 会写入结尾的 \0，临时多分配一个字符，避免越过 std::string 的有效范围。
            requestedId.resize(textLength + 1);
            size_t copiedLength = 0;
            napi_get_value_string_utf8(env, arguments[0], requestedId.data(), textLength + 1, &copiedLength);
            requestedId.resize(copiedLength);
        }
    }

    std::shared_ptr<starfinding::SkyRendererEngine> engine;
    std::string resolvedId = requestedId;
    {
        std::lock_guard<std::mutex> lock(gRendererMutex);
        const auto iterator = gRenderers.find(requestedId);
        if (iterator != gRenderers.end()) {
            engine = iterator->second;
        } else if (gRenderers.size() == 1) {
            // 部分系统版本会为组件 ID 附加实例后缀；单实例时仍可安全返回唯一渲染器状态。
            engine = gRenderers.begin()->second;
            resolvedId = gRenderers.begin()->first;
        }
    }

    starfinding::SkyRendererStatus status;
    if (engine != nullptr) {
        status = engine->GetStatus();
    } else {
        status.message = "renderer instance is not registered";
    }

    napi_value result = nullptr;
    napi_create_object(env, &result);
    SetIntProperty(env, result, "phase", static_cast<int32_t>(status.phase));
    SetStringProperty(env, result, "message", status.message);
    SetStringProperty(env, result, "surfaceId", resolvedId);
    SetStringProperty(env, result, "eglVendor", status.eglVendor);
    SetStringProperty(env, result, "eglVersion", status.eglVersion);
    SetStringProperty(env, result, "glVersion", status.glVersion);
    SetStringProperty(env, result, "glRenderer", status.glRenderer);
    SetIntProperty(env, result, "maxTextureSize", status.maxTextureSize);
    SetDoubleProperty(env, result, "renderedFrames", static_cast<double>(status.renderedFrames));
    return result;
}

std::string ComponentId(OH_NativeXComponent* component)
{
    char id[OH_XCOMPONENT_ID_LEN_MAX + 1] = {};
    uint64_t size = sizeof(id);
    if (component == nullptr || OH_NativeXComponent_GetXComponentId(component, id, &size) != 0) {
        return "unknown";
    }
    return std::string(id);
}

void OnSurfaceCreated(OH_NativeXComponent* component, void* window)
{
    uint64_t width = 1;
    uint64_t height = 1;
    OH_NativeXComponent_GetXComponentSize(component, window, &width, &height);
    const std::string id = ComponentId(component);
    auto engine = std::make_shared<starfinding::SkyRendererEngine>(id);
    {
        std::lock_guard<std::mutex> lock(gRendererMutex);
        gRenderers[id] = engine;
    }
    engine->Start(window, width, height);
}

void OnSurfaceChanged(OH_NativeXComponent* component, void* window)
{
    uint64_t width = 1;
    uint64_t height = 1;
    OH_NativeXComponent_GetXComponentSize(component, window, &width, &height);
    const std::string id = ComponentId(component);
    std::shared_ptr<starfinding::SkyRendererEngine> engine;
    {
        std::lock_guard<std::mutex> lock(gRendererMutex);
        const auto iterator = gRenderers.find(id);
        if (iterator != gRenderers.end()) {
            engine = iterator->second;
        }
    }
    if (engine != nullptr) {
        engine->Resize(width, height);
    }
}

void OnSurfaceDestroyed(OH_NativeXComponent* component, void* window)
{
    (void)window;
    const std::string id = ComponentId(component);
    std::shared_ptr<starfinding::SkyRendererEngine> engine;
    {
        std::lock_guard<std::mutex> lock(gRendererMutex);
        const auto iterator = gRenderers.find(id);
        if (iterator != gRenderers.end()) {
            engine = iterator->second;
            gRenderers.erase(iterator);
        }
    }
    if (engine != nullptr) {
        engine->Stop();
    }
}

void DispatchTouchEvent(OH_NativeXComponent* component, void* window)
{
    (void)component;
    (void)window;
    // 手势继续由 ArkTS 的统一四元数控制器解释，原生 Surface 不建立第二套输入语义。
}

OH_NativeXComponent_Callback gCallbacks = {
    OnSurfaceCreated,
    OnSurfaceChanged,
    OnSurfaceDestroyed,
    DispatchTouchEvent
};

napi_value Init(napi_env env, napi_value exports)
{
    const napi_property_descriptor properties[] = {
        { "getRendererStatus", nullptr, GetRendererStatus, nullptr, nullptr, nullptr, napi_default, nullptr }
    };
    napi_define_properties(env, exports, sizeof(properties) / sizeof(properties[0]), properties);

    napi_value nativeObject = nullptr;
    if (napi_get_named_property(env, exports, OH_NATIVE_XCOMPONENT_OBJ, &nativeObject) != napi_ok ||
        nativeObject == nullptr) {
        // 普通 ArkTS import 只使用状态查询；XComponent 创建时 exports 才包含原生组件对象。
        return exports;
    }
    napi_valuetype nativeObjectType = napi_undefined;
    if (napi_typeof(env, nativeObject, &nativeObjectType) != napi_ok ||
        nativeObjectType == napi_undefined || nativeObjectType == napi_null) {
        return exports;
    }

    OH_NativeXComponent* component = nullptr;
    if (napi_unwrap(env, nativeObject, reinterpret_cast<void**>(&component)) != napi_ok ||
        component == nullptr) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, SKY_LOG_DOMAIN, SKY_LOG_TAG,
            "native XComponent unwrap failed");
        return exports;
    }
    const int32_t result = OH_NativeXComponent_RegisterCallback(component, &gCallbacks);
    OH_LOG_Print(LOG_APP, result == 0 ? LOG_INFO : LOG_ERROR, SKY_LOG_DOMAIN, SKY_LOG_TAG,
        "register XComponent callbacks result=%{public}d", result);
    return exports;
}

napi_module gModule = {
    1,
    0,
    nullptr,
    Init,
    "sky_renderer",
    nullptr,
    { nullptr, nullptr, nullptr, nullptr }
};

} // namespace

extern "C" __attribute__((constructor)) void RegisterSkyRendererModule()
{
    napi_module_register(&gModule);
}
