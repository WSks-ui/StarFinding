#ifndef STARFINDING_SKY_RENDER_TYPES_H
#define STARFINDING_SKY_RENDER_TYPES_H

#include <cstdint>

namespace starfinding {

constexpr uint32_t SKY_LAYER_CONSTELLATION_LINES = 1U << 0U;
constexpr uint32_t SKY_LAYER_STARS = 1U << 1U;
constexpr uint32_t SKY_LAYER_SOLAR_SYSTEM = 1U << 2U;
constexpr uint32_t SKY_LAYER_DEEP_SKY = 1U << 3U;
/** 地平线并非目录图层；该位只控制最终 GPU 暗区与地平线叠加。 */
constexpr uint32_t SKY_LAYER_HORIZON = 1U << 4U;
/** 摄影模式的中央观察区仅衰减星座线，不影响银河纹理、恒星或动态目标。 */
constexpr uint32_t SKY_LAYER_PHOTOGRAPHY_FOCUS = 1U << 5U;

/** ArkTS 与原生渲染线程之间固定布局的最小视口快照。 */
struct SkyFrameSnapshot {
    uint64_t revision = 0;
    double quaternionX = 0.0;
    double quaternionY = 0.0;
    double quaternionZ = 0.0;
    double quaternionW = 1.0;
    double fieldOfViewDegrees = 100.0;
    double viewportWidth = 1.0;
    double viewportHeight = 1.0;
    double timestampMs = 0.0;
    uint32_t layerMask = SKY_LAYER_CONSTELLATION_LINES | SKY_LAYER_STARS;
    /**
     * 地点始终由 ArkTS 明确标记可用性。0/0 坐标在无地点时也可能是合法数值，
     * 因而 native 侧绝不能仅靠经纬度是否为零推断是否应显示地平线。
     */
    double observerLatitudeDegrees = 0.0;
    double observerLongitudeDegrees = 0.0;
    bool observerAvailable = false;
};

} // namespace starfinding

#endif
