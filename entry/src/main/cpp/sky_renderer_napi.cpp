#include "sky_renderer_engine.h"

#include <ace/xcomponent/native_interface_xcomponent.h>
#include <hilog/log.h>
#include <napi/native_api.h>
#include <node_api.h>

#include <algorithm>
#include <cstdint>
#include <memory>
#include <mutex>
#include <string>
#include <unordered_map>
#include <vector>

namespace {

constexpr unsigned int SKY_LOG_DOMAIN = 0x3900;
constexpr const char* SKY_LOG_TAG = "StarFindingSky";
// 这两个布局必须与 ArkTS 目录构建器和 SkyCatalogBuffers 保持同一契约。
// 太阳系附带月相与土星环外观参数，深空目录则继续是精简的静态 7 项记录。
constexpr size_t DYNAMIC_OBJECT_STRIDE = 10;
constexpr size_t DEEP_SKY_OBJECT_STRIDE = 7;

std::mutex gRendererMutex;
std::unordered_map<std::string, std::shared_ptr<starfinding::SkyRendererEngine>> gRenderers;
std::shared_ptr<const std::vector<uint8_t>> gSkyTextureData;
std::shared_ptr<const std::vector<float>> gStaticCatalogData;
std::shared_ptr<const std::vector<float>> gLineCatalogData;
std::shared_ptr<const std::vector<float>> gDynamicObjectData;
std::shared_ptr<const std::vector<float>> gDeepSkyObjectData;
starfinding::SkyFrameSnapshot gLatestFrame;
bool gHasLatestFrame = false;

std::string ReadString(napi_env env, napi_value value)
{
    if (value == nullptr) {
        return {};
    }
    size_t textLength = 0;
    if (napi_get_value_string_utf8(env, value, nullptr, 0, &textLength) != napi_ok) {
        return {};
    }
    // N-API 会写入结尾的 \0，临时多分配一个字符，避免越过 std::string 的有效范围。
    std::string result(textLength + 1, '\0');
    size_t copiedLength = 0;
    if (napi_get_value_string_utf8(env, value, result.data(), result.size(), &copiedLength) != napi_ok) {
        return {};
    }
    result.resize(copiedLength);
    return result;
}

std::shared_ptr<starfinding::SkyRendererEngine> FindRendererLocked(const std::string& requestedId,
    std::string* resolvedId = nullptr)
{
    const auto iterator = gRenderers.find(requestedId);
    if (iterator != gRenderers.end()) {
        if (resolvedId != nullptr) {
            *resolvedId = iterator->first;
        }
        return iterator->second;
    }
    if (gRenderers.size() == 1) {
        if (resolvedId != nullptr) {
            *resolvedId = gRenderers.begin()->first;
        }
        return gRenderers.begin()->second;
    }
    return nullptr;
}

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

void SetBoolProperty(napi_env env, napi_value object, const char* name, bool value)
{
    napi_value property = nullptr;
    napi_get_boolean(env, value, &property);
    napi_set_named_property(env, object, name, property);
}

size_t TypedArrayElementCount(napi_env env, napi_value typedArray,
    size_t reportedLength, size_t elementByteSize)
{
    napi_value byteLengthValue = nullptr;
    uint32_t byteLength = 0;
    if (napi_get_named_property(env, typedArray, "byteLength", &byteLengthValue) == napi_ok &&
        byteLengthValue != nullptr && napi_get_value_uint32(env, byteLengthValue, &byteLength) == napi_ok &&
        elementByteSize > 0 && byteLength % elementByteSize == 0) {
        /*
         * API 23 真机对 napi_get_typedarray_info 的 length 返回字节数，而标准 N-API
         * 语义是元素数。直接读取 TypedArray.byteLength 可同时兼容两种实现，并阻止
         * Float32/Float64 缓冲被扩大 4/8 倍后越界复制。
         */
        return static_cast<size_t>(byteLength) / elementByteSize;
    }
    return reportedLength;
}

napi_value GetRendererStatus(napi_env env, napi_callback_info info)
{
    size_t argumentCount = 1;
    napi_value arguments[1] = { nullptr };
    napi_get_cb_info(env, info, &argumentCount, arguments, nullptr, nullptr);

    const std::string requestedId = argumentCount == 1 ? ReadString(env, arguments[0]) : std::string();

    std::shared_ptr<starfinding::SkyRendererEngine> engine;
    std::string resolvedId = requestedId;
    {
        std::lock_guard<std::mutex> lock(gRendererMutex);
        // 部分系统版本会为组件 ID 附加实例后缀；单实例时仍可安全返回唯一渲染器状态。
        engine = FindRendererLocked(requestedId, &resolvedId);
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
    SetIntProperty(env, result, "textureWidth", static_cast<int32_t>(status.textureWidth));
    SetIntProperty(env, result, "textureHeight", static_cast<int32_t>(status.textureHeight));
    SetDoubleProperty(env, result, "textureMemoryBytes", static_cast<double>(status.textureMemoryBytes));
    SetBoolProperty(env, result, "staticCatalogReady", status.staticCatalogReady);
    SetIntProperty(env, result, "starCount", static_cast<int32_t>(status.starCount));
    SetIntProperty(env, result, "lineVertexCount", static_cast<int32_t>(status.lineVertexCount));
    SetIntProperty(env, result, "dynamicObjectCount", static_cast<int32_t>(status.dynamicObjectCount));
    SetIntProperty(env, result, "deepSkyObjectCount", static_cast<int32_t>(status.deepSkyObjectCount));
    SetDoubleProperty(env, result, "bufferMemoryBytes", static_cast<double>(status.bufferMemoryBytes));
    return result;
}

napi_value SubmitFrame(napi_env env, napi_callback_info info)
{
    size_t argumentCount = 2;
    napi_value arguments[2] = { nullptr, nullptr };
    napi_get_cb_info(env, info, &argumentCount, arguments, nullptr, nullptr);
    bool accepted = false;
    if (argumentCount == 2) {
        napi_typedarray_type arrayType = napi_uint8_array;
        size_t elementCount = 0;
        void* rawData = nullptr;
        napi_value arrayBuffer = nullptr;
        size_t byteOffset = 0;
        if (napi_get_typedarray_info(env, arguments[1], &arrayType, &elementCount, &rawData,
            &arrayBuffer, &byteOffset) == napi_ok && arrayType == napi_float64_array && rawData != nullptr) {
            elementCount = TypedArrayElementCount(env, arguments[1], elementCount, sizeof(double));
        }
        if (arrayType == napi_float64_array && elementCount >= 9 && rawData != nullptr) {
            const auto* values = static_cast<const double*>(rawData);
            starfinding::SkyFrameSnapshot frame;
            frame.revision = static_cast<uint64_t>(std::max(0.0, values[0]));
            frame.quaternionX = values[1];
            frame.quaternionY = values[2];
            frame.quaternionZ = values[3];
            frame.quaternionW = values[4];
            frame.fieldOfViewDegrees = values[5];
            frame.viewportWidth = values[6];
            frame.viewportHeight = values[7];
            frame.timestampMs = values[8];
            frame.layerMask = elementCount >= 10 ? static_cast<uint32_t>(std::max(0.0, values[9])) :
                starfinding::SKY_LAYER_CONSTELLATION_LINES | starfinding::SKY_LAYER_STARS;
            // 13 项布局：地点数值与可用性必须同时携带，避免把无地点误判成赤道/本初子午线。
            if (elementCount >= 13) {
                frame.observerLatitudeDegrees = values[10];
                frame.observerLongitudeDegrees = values[11];
                frame.observerAvailable = values[12] > 0.5;
            }

            std::shared_ptr<starfinding::SkyRendererEngine> engine;
            {
                std::lock_guard<std::mutex> lock(gRendererMutex);
                gLatestFrame = frame;
                gHasLatestFrame = true;
                engine = FindRendererLocked(ReadString(env, arguments[0]));
            }
            if (engine != nullptr) {
                engine->SubmitFrame(frame);
            }
            accepted = true;
        }
    }
    napi_value result = nullptr;
    napi_get_boolean(env, accepted, &result);
    return result;
}

std::shared_ptr<const std::vector<float>> CopyFloat32Array(napi_env env, napi_value value,
    size_t minimumElementCount, size_t stride)
{
    napi_typedarray_type arrayType = napi_uint8_array;
    size_t elementCount = 0;
    void* rawData = nullptr;
    napi_value arrayBuffer = nullptr;
    size_t byteOffset = 0;
    if (napi_get_typedarray_info(env, value, &arrayType, &elementCount, &rawData,
        &arrayBuffer, &byteOffset) != napi_ok || arrayType != napi_float32_array || rawData == nullptr) {
        return nullptr;
    }
    elementCount = TypedArrayElementCount(env, value, elementCount, sizeof(float));
    if (elementCount < minimumElementCount || elementCount % stride != 0) {
        return nullptr;
    }
    const auto* values = static_cast<const float*>(rawData);
    return std::make_shared<const std::vector<float>>(values, values + elementCount);
}

napi_value SubmitStaticCatalog(napi_env env, napi_callback_info info)
{
    size_t argumentCount = 2;
    napi_value arguments[2] = { nullptr, nullptr };
    napi_get_cb_info(env, info, &argumentCount, arguments, nullptr, nullptr);
    bool accepted = false;
    if (argumentCount == 2) {
        const auto catalogData = CopyFloat32Array(env, arguments[1], 6, 6);
        if (catalogData != nullptr) {
            std::shared_ptr<starfinding::SkyRendererEngine> engine;
            {
                std::lock_guard<std::mutex> lock(gRendererMutex);
                gStaticCatalogData = catalogData;
                engine = FindRendererLocked(ReadString(env, arguments[0]));
            }
            if (engine != nullptr) engine->SubmitStaticCatalog(catalogData);
            accepted = true;
        }
    }
    napi_value result = nullptr;
    napi_get_boolean(env, accepted, &result);
    return result;
}

napi_value SubmitLineCatalog(napi_env env, napi_callback_info info)
{
    size_t argumentCount = 2;
    napi_value arguments[2] = { nullptr, nullptr };
    napi_get_cb_info(env, info, &argumentCount, arguments, nullptr, nullptr);
    bool accepted = false;
    if (argumentCount == 2) {
        const auto catalogData = CopyFloat32Array(env, arguments[1], 12, 12);
        if (catalogData != nullptr) {
            std::shared_ptr<starfinding::SkyRendererEngine> engine;
            {
                std::lock_guard<std::mutex> lock(gRendererMutex);
                gLineCatalogData = catalogData;
                engine = FindRendererLocked(ReadString(env, arguments[0]));
            }
            if (engine != nullptr) engine->SubmitLineCatalog(catalogData);
            accepted = true;
        }
    }
    napi_value result = nullptr;
    napi_get_boolean(env, accepted, &result);
    return result;
}

napi_value SubmitDynamicObjects(napi_env env, napi_callback_info info)
{
    size_t argumentCount = 2;
    napi_value arguments[2] = { nullptr, nullptr };
    napi_get_cb_info(env, info, &argumentCount, arguments, nullptr, nullptr);
    bool accepted = false;
    if (argumentCount == 2) {
        const auto objectData = CopyFloat32Array(env, arguments[1], DYNAMIC_OBJECT_STRIDE,
            DYNAMIC_OBJECT_STRIDE);
        if (objectData != nullptr) {
            std::shared_ptr<starfinding::SkyRendererEngine> engine;
            {
                std::lock_guard<std::mutex> lock(gRendererMutex);
                // 缓存全天太阳系小目录，Surface 重建后只重传，不重新执行星历。
                gDynamicObjectData = objectData;
                engine = FindRendererLocked(ReadString(env, arguments[0]));
            }
            if (engine != nullptr) engine->SubmitDynamicObjects(objectData);
            accepted = true;
        }
    }
    napi_value result = nullptr;
    napi_get_boolean(env, accepted, &result);
    return result;
}

napi_value SubmitDeepSkyObjects(napi_env env, napi_callback_info info)
{
    size_t argumentCount = 2;
    napi_value arguments[2] = { nullptr, nullptr };
    napi_get_cb_info(env, info, &argumentCount, arguments, nullptr, nullptr);
    bool accepted = false;
    if (argumentCount == 2) {
        const auto objectData = CopyFloat32Array(env, arguments[1], DEEP_SKY_OBJECT_STRIDE,
            DEEP_SKY_OBJECT_STRIDE);
        if (objectData != nullptr) {
            std::shared_ptr<starfinding::SkyRendererEngine> engine;
            {
                std::lock_guard<std::mutex> lock(gRendererMutex);
                // Messier 目录是固定全天目录；Surface 重建时直接复用，不在 UI 线程再次生成。
                gDeepSkyObjectData = objectData;
                engine = FindRendererLocked(ReadString(env, arguments[0]));
            }
            if (engine != nullptr) engine->SubmitDeepSkyObjects(objectData);
            accepted = true;
        }
    }
    napi_value result = nullptr;
    napi_get_boolean(env, accepted, &result);
    return result;
}

napi_value SubmitTextureData(napi_env env, napi_callback_info info)
{
    size_t argumentCount = 2;
    napi_value arguments[2] = { nullptr, nullptr };
    napi_get_cb_info(env, info, &argumentCount, arguments, nullptr, nullptr);
    bool accepted = false;
    if (argumentCount == 2) {
        napi_typedarray_type arrayType = napi_uint8_array;
        size_t elementCount = 0;
        void* rawData = nullptr;
        napi_value arrayBuffer = nullptr;
        size_t byteOffset = 0;
        if (napi_get_typedarray_info(env, arguments[1], &arrayType, &elementCount, &rawData,
            &arrayBuffer, &byteOffset) == napi_ok && arrayType == napi_uint8_array &&
            elementCount > 0 && rawData != nullptr) {
            const auto* bytes = static_cast<const uint8_t*>(rawData);
            auto textureData = std::make_shared<const std::vector<uint8_t>>(bytes, bytes + elementCount);
            std::shared_ptr<starfinding::SkyRendererEngine> engine;
            {
                std::lock_guard<std::mutex> lock(gRendererMutex);
                gSkyTextureData = textureData;
                engine = FindRendererLocked(ReadString(env, arguments[0]));
            }
            if (engine != nullptr) {
                engine->SubmitTextureData(textureData);
            }
            accepted = true;
        }
    }
    napi_value result = nullptr;
    napi_get_boolean(env, accepted, &result);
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
    std::shared_ptr<const std::vector<uint8_t>> textureData;
    std::shared_ptr<const std::vector<float>> staticCatalogData;
    std::shared_ptr<const std::vector<float>> lineCatalogData;
    std::shared_ptr<const std::vector<float>> dynamicObjectData;
    std::shared_ptr<const std::vector<float>> deepSkyObjectData;
    starfinding::SkyFrameSnapshot frame;
    bool hasFrame = false;
    {
        std::lock_guard<std::mutex> lock(gRendererMutex);
        gRenderers[id] = engine;
        textureData = gSkyTextureData;
        staticCatalogData = gStaticCatalogData;
        lineCatalogData = gLineCatalogData;
        dynamicObjectData = gDynamicObjectData;
        deepSkyObjectData = gDeepSkyObjectData;
        frame = gLatestFrame;
        hasFrame = gHasLatestFrame;
    }
    engine->Start(window, width, height);
    if (hasFrame) {
        engine->SubmitFrame(frame);
    }
    if (textureData != nullptr) {
        engine->SubmitTextureData(textureData);
    }
    if (staticCatalogData != nullptr) {
        engine->SubmitStaticCatalog(staticCatalogData);
    }
    if (lineCatalogData != nullptr) {
        engine->SubmitLineCatalog(lineCatalogData);
    }
    if (dynamicObjectData != nullptr) {
        engine->SubmitDynamicObjects(dynamicObjectData);
    }
    if (deepSkyObjectData != nullptr) {
        engine->SubmitDeepSkyObjects(deepSkyObjectData);
    }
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
        { "getRendererStatus", nullptr, GetRendererStatus, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "submitFrame", nullptr, SubmitFrame, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "submitTextureData", nullptr, SubmitTextureData, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "submitStaticCatalog", nullptr, SubmitStaticCatalog, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "submitLineCatalog", nullptr, SubmitLineCatalog, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "submitDynamicObjects", nullptr, SubmitDynamicObjects, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "submitDeepSkyObjects", nullptr, SubmitDeepSkyObjects, nullptr, nullptr, nullptr, napi_default, nullptr }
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
