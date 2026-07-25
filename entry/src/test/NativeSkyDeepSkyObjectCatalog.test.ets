import { describe, expect, it } from '@ohos/hypium';
import {
  NativeSkyDeepSkyObjectBuffer,
  NativeSkyDeepSkyObjectCatalog,
  NATIVE_SKY_DEEP_SKY_OBJECT_STRIDE
} from '../main/ets/services/NativeSkyDeepSkyObjectCatalog';

export default function nativeSkyDeepSkyObjectCatalogTest(): void {
  describe('GPU Messier 深空目录', () => {
    it('包含110个固定目标且方向、步长和图符编号有效', 0, () => {
      const buffer: NativeSkyDeepSkyObjectBuffer =
        NativeSkyDeepSkyObjectCatalog.build('messier-31');
      expect(buffer.objectCount).assertEqual(110);
      expect(buffer.values.length).assertEqual(110 * NATIVE_SKY_DEEP_SKY_OBJECT_STRIDE);
      let selectedCount: number = 0;
      for (let offset: number = 0; offset < buffer.values.length;
        offset += NATIVE_SKY_DEEP_SKY_OBJECT_STRIDE) {
        const x: number = buffer.values[offset];
        const y: number = buffer.values[offset + 1];
        const z: number = buffer.values[offset + 2];
        expect(Number.isFinite(x) && Number.isFinite(y) && Number.isFinite(z)).assertTrue();
        const norm: number = Math.sqrt(x * x + y * y + z * z);
        expect(Math.abs(norm - 1.0) < 0.00001).assertTrue();
        const glyphKind: number = buffer.values[offset + 3];
        expect(glyphKind >= 9.0 && glyphKind <= 15.0).assertTrue();
        expect(buffer.values[offset + 4] > 0.0).assertTrue();
        if (buffer.values[offset + 5] > 0.5) selectedCount++;
      }
      expect(selectedCount).assertEqual(1);
      expect(buffer.selectedObjectId).assertEqual('messier-31');
    });

    it('非Messier选择不产生选中项并共享稳定缓存键', 0, () => {
      const star: NativeSkyDeepSkyObjectBuffer =
        NativeSkyDeepSkyObjectCatalog.build('star-vega');
      const planet: NativeSkyDeepSkyObjectBuffer =
        NativeSkyDeepSkyObjectCatalog.build('planet-jupiter');
      expect(star.selectedObjectId).assertEqual('');
      expect(planet.selectedObjectId).assertEqual('');
      expect(NativeSkyDeepSkyObjectCatalog.selectionKey('star-vega')).assertEqual(
        NativeSkyDeepSkyObjectCatalog.selectionKey('planet-jupiter'));
      let selectedCount: number = 0;
      for (let offset: number = 0; offset < star.values.length;
        offset += NATIVE_SKY_DEEP_SKY_OBJECT_STRIDE) {
        if (star.values[offset + 5] > 0.5) selectedCount++;
      }
      expect(selectedCount).assertEqual(0);
    });
  });
}
