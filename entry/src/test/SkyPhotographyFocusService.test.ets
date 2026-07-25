import { describe, expect, it } from '@ohos/hypium';
import { SkyPhotographyFocusService } from '../main/ets/services/SkyPhotographyFocusService';

function closeTo(actual: number, expected: number, tolerance: number): boolean {
  return Math.abs(actual - expected) <= tolerance;
}

export default function skyPhotographyFocusServiceTest(): void {
  describe('摄影星图中央观察区', () => {
    it('中央 60%×64% 区域保持完整权重', 0, () => {
      expect(closeTo(SkyPhotographyFocusService.focusWeightAt(500.0, 360.0, 1000.0, 720.0),
        1.0, 0.000001)).assertTrue();
      expect(closeTo(SkyPhotographyFocusService.focusWeightAt(200.0, 130.0, 1000.0, 720.0),
        1.0, 0.000001)).assertTrue();
    });

    it('宽 84%或高90%外的普通标签被完全淡出', 0, () => {
      expect(closeTo(SkyPhotographyFocusService.focusWeightAt(80.0, 360.0, 1000.0, 720.0),
        0.0, 0.000001)).assertTrue();
      expect(closeTo(SkyPhotographyFocusService.focusWeightAt(500.0, 20.0, 1000.0, 720.0),
        0.0, 0.000001)).assertTrue();
    });

    it('过渡区连续衰减且外围线条仍保留15%上下文', 0, () => {
      const transition: number = SkyPhotographyFocusService.focusWeightAt(
        360.0, 360.0, 1000.0, 720.0);
      expect(transition > 0.0 && transition < 1.0).assertTrue();
      expect(closeTo(SkyPhotographyFocusService.lineOpacityFactorAt(0.0, 0.0, 1000.0, 720.0),
        SkyPhotographyFocusService.PERIPHERAL_LINE_OPACITY, 0.000001)).assertTrue();
    });

    it('横竖屏均按各自中心保持相同焦点规则', 0, () => {
      expect(closeTo(SkyPhotographyFocusService.focusWeightAt(300.0, 500.0, 600.0, 1000.0),
        1.0, 0.000001)).assertTrue();
      expect(closeTo(SkyPhotographyFocusService.focusWeightAt(20.0, 500.0, 600.0, 1000.0),
        0.0, 0.000001)).assertTrue();
    });
  });
}
