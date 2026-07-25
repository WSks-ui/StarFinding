import { describe, expect, it } from '@ohos/hypium';
import {
  NormalSkyViewState,
  SkyMapOrientation,
  SkyMapSize
} from '../main/ets/models/NormalSkyModels';
import { NormalSkyInteractionController } from
  '../main/ets/services/NormalSkyInteractionController';
import { NormalSkyViewStateService } from '../main/ets/services/NormalSkyViewStateService';

const INTERACTION_TEST_SIZE: SkyMapSize = {
  widthPixels: 1000.0,
  heightPixels: 700.0
};

export default function normalSkyInteractionControllerTest(): void {
  describe('普通星图交互控制器', () => {
    it('拖动只通过单一视口回调发布四元数快照', 0, () => {
      const initial: NormalSkyViewState = NormalSkyViewStateService.defaultState();
      let latest: NormalSkyViewState = initial;
      let interactionActive: boolean = false;
      let frameCount: number = 0;
      const controller: NormalSkyInteractionController = new NormalSkyInteractionController(
        initial,
        (viewState: NormalSkyViewState): void => { latest = viewState; },
        (active: boolean): void => { interactionActive = active; },
        (): void => { frameCount++; },
        (): void => {});

      controller.beginPan();
      controller.updatePan(INTERACTION_TEST_SIZE, 80.0, -40.0);

      expect(interactionActive).assertTrue();
      expect(frameCount).assertEqual(1);
      expect(NormalSkyViewStateService.snapshot(latest).centerRaHours ===
        NormalSkyViewStateService.snapshot(initial).centerRaHours).assertFalse();
      controller.finish();
      expect(interactionActive).assertFalse();
    });

    it('复位会终止未完成事务并发布稳定视口', 0, () => {
      const initial: NormalSkyViewState = NormalSkyViewStateService.defaultState();
      let interactionActive: boolean = false;
      let latest: NormalSkyViewState = initial;
      const controller: NormalSkyInteractionController = new NormalSkyInteractionController(
        initial,
        (viewState: NormalSkyViewState): void => { latest = viewState; },
        (active: boolean): void => { interactionActive = active; },
        (): void => {},
        (): void => {});

      controller.beginPan();
      controller.updatePan(INTERACTION_TEST_SIZE, 120.0, 30.0);
      controller.home(undefined, SkyMapOrientation.EQUATORIAL_NORTH_UP);

      expect(interactionActive).assertFalse();
      expect(latest.orientation === SkyMapOrientation.EQUATORIAL_NORTH_UP).assertTrue();
      expect(Number.isFinite(latest.fieldOfViewDegrees)).assertTrue();
    });
  });
}
