#ifndef STARFINDING_SKY_RENDER_TYPES_H
#define STARFINDING_SKY_RENDER_TYPES_H

#include <cstdint>

namespace starfinding {

constexpr uint32_t SKY_LAYER_CONSTELLATION_LINES = 1U << 0U;
constexpr uint32_t SKY_LAYER_STARS = 1U << 1U;
constexpr uint32_t SKY_LAYER_SOLAR_SYSTEM = 1U << 2U;
constexpr uint32_t SKY_LAYER_DEEP_SKY = 1U << 3U;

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
};

} // namespace starfinding

#endif
