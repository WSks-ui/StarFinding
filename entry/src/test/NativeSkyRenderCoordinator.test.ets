import { describe, expect, it } from '@ohos/hypium';
import { SkyLayerVisibility } from '../main/ets/models/NormalSkyModels';
import { SkyGpuRendererPhase } from '../main/ets/models/SkyRenderModels';
import { NativeSkyRenderCoordinator } from
  '../main/ets/services/NativeSkyRenderCoordinator';
import { SkySurveyBackdropStatus } from '../main/ets/services/SkySurveyBackdropService';

function allNativeLayers(): SkyLayerVisibility {
  return {
    galacticPlane: true,
    constellationLines: true,
    equatorialGrid: true,
    ecliptic: true,
    horizon: true,
    deepSky: true,
    solarSystem: true,
    directionGuides: true
  };
}

export default function nativeSkyRenderCoordinatorTest(): void {
  describe('GPU 天球渲染协调器', () => {
    it('动态图层只在交互和静态目录就绪时启用', 0, () => {
      const coordinator: NativeSkyRenderCoordinator = new NativeSkyRenderCoordinator(
        (_status: SkySurveyBackdropStatus, _submitted: boolean,
          _ready: boolean, _message: string): void => {});
      const idleMask: number = coordinator.layerMask(allNativeLayers(), false, true, true);
      const interactiveMask: number = coordinator.layerMask(allNativeLayers(), true, true, true);

      expect(idleMask).assertEqual(19);
      expect(interactiveMask).assertEqual(31);
    });

    it('无地点时不会启用 GPU 地平线位', 0, () => {
      const coordinator: NativeSkyRenderCoordinator = new NativeSkyRenderCoordinator(
        (_status: SkySurveyBackdropStatus, _submitted: boolean,
          _ready: boolean, _message: string): void => {});
      const mask: number = coordinator.layerMask(allNativeLayers(), true, true, false);
      expect(mask).assertEqual(15);
    });

    it('摄影中央观察区只在星座连线开启时写入独立 GPU 位', 0, () => {
      const coordinator: NativeSkyRenderCoordinator = new NativeSkyRenderCoordinator(
        (_status: SkySurveyBackdropStatus, _submitted: boolean,
          _ready: boolean, _message: string): void => {});
      const photographyMask: number = coordinator.layerMask(allNativeLayers(), false, true, true, true);
      expect(photographyMask).assertEqual(51);

      const layersWithoutLines: SkyLayerVisibility = allNativeLayers();
      layersWithoutLines.constellationLines = false;
      const withoutLinesMask: number = coordinator.layerMask(
        layersWithoutLines, false, true, true, true);
      expect(withoutLinesMask).assertEqual(18);
    });

    it('切回导航模式会清除旧 GPU 可见状态', 0, () => {
      let status: SkySurveyBackdropStatus = SkySurveyBackdropStatus.DISABLED;
      const coordinator: NativeSkyRenderCoordinator = new NativeSkyRenderCoordinator(
        (nextStatus: SkySurveyBackdropStatus, _submitted: boolean,
          _ready: boolean, _message: string): void => { status = nextStatus; });
      coordinator.applyRendererPhase(SkyGpuRendererPhase.READY, 'ready');
      expect(status).assertEqual(SkySurveyBackdropStatus.READY);
      coordinator.disable();
      expect(status).assertEqual(SkySurveyBackdropStatus.DISABLED);
    });
  });
}
