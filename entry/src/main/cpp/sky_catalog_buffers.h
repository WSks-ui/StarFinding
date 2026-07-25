#ifndef STARFINDING_SKY_CATALOG_BUFFERS_H
#define STARFINDING_SKY_CATALOG_BUFFERS_H

#include <GLES3/gl3.h>

#include "sky_render_types.h"

#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

namespace starfinding {

/**
 * 固定天球目录的 GPU 所有者。
 *
 * 恒星每项 6 个 float：ICRS x/y/z、星等、颜色桶、稳定目录序号。
 * 星座线每个顶点 6 个 float：自身 ICRS x/y/z、同线段另一端 x/y/z。
 * 后三项让 Vertex Shader 能在任一端落到天球背面时同时丢弃整段，避免极区出现贯屏长线。
 * 太阳系每项 10 个 float：方向、图符、基准尺寸、选中状态、亮度、照明比例、
 * 土星环倾角和月面明暗缘位置角；Messier 深空目录仍是原有 7 项精简记录。
 * 两者使用独立 VBO，便于页面按图层开关和交互状态分别控制，避免与停手后的 Canvas 图符重叠。
 */
class SkyCatalogBuffers {
public:
    SkyCatalogBuffers() = default;
    ~SkyCatalogBuffers();

    SkyCatalogBuffers(const SkyCatalogBuffers&) = delete;
    SkyCatalogBuffers& operator=(const SkyCatalogBuffers&) = delete;

    bool Create(std::string& error);
    bool UploadStars(const std::vector<float>& values, std::string& error);
    bool UploadLines(const std::vector<float>& values, std::string& error);
    bool UploadDynamicObjects(const std::vector<float>& values, std::string& error);
    bool UploadDeepSkyObjects(const std::vector<float>& values, std::string& error);
    void Draw(const SkyFrameSnapshot& frame, uint64_t surfaceWidth, uint64_t surfaceHeight) const;
    void Destroy();

    bool Ready() const;
    uint32_t StarCount() const;
    uint32_t LineVertexCount() const;
    uint32_t DynamicObjectCount() const;
    uint32_t DeepSkyObjectCount() const;
    uint64_t BufferMemoryBytes() const;

private:
    GLuint starProgram_ = 0;
    GLuint lineProgram_ = 0;
    GLuint dynamicObjectProgram_ = 0;
    GLuint starVao_ = 0;
    GLuint starVbo_ = 0;
    GLuint lineVao_ = 0;
    GLuint lineVbo_ = 0;
    GLuint dynamicObjectVao_ = 0;
    GLuint dynamicObjectVbo_ = 0;
    GLuint deepSkyObjectVao_ = 0;
    GLuint deepSkyObjectVbo_ = 0;
    GLsizei starCount_ = 0;
    GLsizei lineVertexCount_ = 0;
    GLsizei dynamicObjectCount_ = 0;
    GLsizei deepSkyObjectCount_ = 0;
    uint64_t bufferMemoryBytes_ = 0;
};

} // namespace starfinding

#endif
