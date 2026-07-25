import { describe, expect, it } from '@ohos/hypium';
import {
  NativeSkyDynamicObjectBuffer,
  NativeSkyDynamicObjectCatalog,
  NATIVE_SKY_DYNAMIC_OBJECT_STRIDE
} from '../main/ets/services/NativeSkyDynamicObjectCatalog';

const FIXED_TIME_MS: number = Date.UTC(2026, 6, 15, 0, 0, 30);

export default function nativeSkyDynamicObjectCatalogTest(): void {
  describe('GPU 太阳系动态目录', () => {
    it('全天目录包含全部九个动态目标并保持固定步长', 0, () => {
      const buffer: NativeSkyDynamicObjectBuffer =
        NativeSkyDynamicObjectCatalog.build(FIXED_TIME_MS, 'planet-jupiter');
      expect(buffer.objectCount).assertEqual(9);
      expect(buffer.values.length).assertEqual(9 * NATIVE_SKY_DYNAMIC_OBJECT_STRIDE);
      let selectedCount: number = 0;
      for (let offset: number = 0; offset < buffer.values.length;
        offset += NATIVE_SKY_DYNAMIC_OBJECT_STRIDE) {
        const norm: number = Math.sqrt(buffer.values[offset] * buffer.values[offset] +
          buffer.values[offset + 1] * buffer.values[offset + 1] +
          buffer.values[offset + 2] * buffer.values[offset + 2]);
        expect(Math.abs(norm - 1.0) < 0.00001).assertTrue();
        expect(buffer.values[offset + 3] >= 0.0 && buffer.values[offset + 3] <= 8.0).assertTrue();
        expect(buffer.values[offset + 4] > 0.0).assertTrue();
        expect(buffer.values[offset + 7] >= 0.0 && buffer.values[offset + 7] <= 1.0).assertTrue();
        expect(Number.isFinite(buffer.values[offset + 8])).assertTrue();
        expect(Number.isFinite(buffer.values[offset + 9])).assertTrue();
        if (buffer.values[offset + 5] > 0.5) selectedCount++;
      }
      expect(selectedCount).assertEqual(1);
    });

    it('同一分钟使用同一星历桶且选择变化不改变天球方向', 0, () => {
      const jupiter: NativeSkyDynamicObjectBuffer =
        NativeSkyDynamicObjectCatalog.build(FIXED_TIME_MS, 'planet-jupiter');
      const mars: NativeSkyDynamicObjectBuffer =
        NativeSkyDynamicObjectCatalog.build(FIXED_TIME_MS + 20000.0, 'planet-mars');
      expect(jupiter.timestampBucket).assertEqual(mars.timestampBucket);
      for (let offset: number = 0; offset < jupiter.values.length;
        offset += NATIVE_SKY_DYNAMIC_OBJECT_STRIDE) {
        expect(jupiter.values[offset]).assertEqual(mars.values[offset]);
        expect(jupiter.values[offset + 1]).assertEqual(mars.values[offset + 1]);
        expect(jupiter.values[offset + 2]).assertEqual(mars.values[offset + 2]);
      }
    });
  });
}
