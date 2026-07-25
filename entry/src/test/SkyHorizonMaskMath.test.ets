import { describe, expect, it } from '@ohos/hypium';
import { SkyHorizonDirection, SkyHorizonMaskMath } from
  '../main/ets/services/SkyHorizonMaskMath';

const FIXED_TIME_MS: number = Date.UTC(2026, 6, 15, 0, 0, 0);

function dot(first: SkyHorizonDirection, second: SkyHorizonDirection): number {
  return SkyHorizonMaskMath.altitudeSine(first, second);
}

function normalize(direction: SkyHorizonDirection): SkyHorizonDirection {
  const length: number = Math.sqrt(dot(direction, direction));
  return { x: direction.x / length, y: direction.y / length, z: direction.z / length };
}

export default function skyHorizonMaskMathTest(): void {
  describe('GPU 地平遮罩数学', () => {
    it('天顶、地平与天底的点积高度符号正确', 0, () => {
      const zenith: SkyHorizonDirection = SkyHorizonMaskMath.observerZenithIcrs(
        34.75, 113.62, FIXED_TIME_MS);
      const nadir: SkyHorizonDirection = { x: -zenith.x, y: -zenith.y, z: -zenith.z };
      // 与天顶正交的方向必定位于几何地平线，纬度未到极点时 xy 正交向量稳定有效。
      const horizon: SkyHorizonDirection = normalize({ x: -zenith.y, y: zenith.x, z: 0.0 });
      expect(Math.abs(dot(zenith, zenith) - 1.0) < 0.000001).assertTrue();
      expect(dot(zenith, zenith) > 0.999999).assertTrue();
      expect(Math.abs(dot(horizon, zenith)) < 0.000001).assertTrue();
      expect(dot(nadir, zenith) < -0.999999).assertTrue();
    });

    it('赤经 0h 与 24h 映射为同一 ICRS 方向', 0, () => {
      const zero: SkyHorizonDirection = SkyHorizonMaskMath.equatorialDirection(0.0, 18.0);
      const wrap: SkyHorizonDirection = SkyHorizonMaskMath.equatorialDirection(24.0, 18.0);
      expect(Math.abs(zero.x - wrap.x) < 0.000001).assertTrue();
      expect(Math.abs(zero.y - wrap.y) < 0.000001).assertTrue();
      expect(Math.abs(zero.z - wrap.z) < 0.000001).assertTrue();
    });

    it('南北纬度会将天顶分别推向赤道天球南北半球', 0, () => {
      const north: SkyHorizonDirection = SkyHorizonMaskMath.observerZenithIcrs(
        51.5, 0.0, FIXED_TIME_MS);
      const south: SkyHorizonDirection = SkyHorizonMaskMath.observerZenithIcrs(
        -33.9, 0.0, FIXED_TIME_MS);
      expect(north.z > 0.0).assertTrue();
      expect(south.z < 0.0).assertTrue();
    });

    it('跨日恒星时连续推进且一天约前进 0.986 度', 0, () => {
      const first: number = SkyHorizonMaskMath.greenwichSiderealDegrees(FIXED_TIME_MS);
      const second: number = SkyHorizonMaskMath.greenwichSiderealDegrees(FIXED_TIME_MS + 86400000.0);
      const difference: number = (second - first + 360.0) % 360.0;
      expect(Math.abs(difference - 0.98564736629) < 0.00001).assertTrue();
    });
  });
}
