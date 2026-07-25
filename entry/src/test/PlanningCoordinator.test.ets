import { describe, expect, it } from '@ohos/hypium';
import { CelestialCatalog } from '../main/ets/data';
import { CelestialObject } from '../main/ets/models';
import {
  PlanningCoordinator,
  PlanningCoordinatorState
} from '../main/ets/services/PlanningCoordinator';

function vega(): CelestialObject {
  const target: CelestialObject | undefined = CelestialCatalog.getById('star-vega');
  if (target === undefined) throw new Error('测试目录缺少织女星');
  return target;
}

export default function planningCoordinatorTest(): void {
  describe('规划协调器', () => {
    it('查看目标不写入清单，只有添加事件才改变目标数', 0, () => {
      const coordinator: PlanningCoordinator = new PlanningCoordinator(
        (): CelestialObject => vega(),
        (_next: PlanningCoordinatorState): void => {},
        (_message: string): void => {},
        (): void => {});

      coordinator.initialize();
      coordinator.openSelectedTarget();
      let state: PlanningCoordinatorState = coordinator.getState();
      expect(state.plannedTargetIds.length).assertEqual(0);

      coordinator.addSelectedTarget();
      state = coordinator.getState();
      expect(state.plannedTargetIds.length).assertEqual(1);
      expect(state.activePlanningTargetId).assertEqual('star-vega');
    });

    it('今晚和明晚由同一状态快照原子切换', 0, () => {
      const coordinator: PlanningCoordinator = new PlanningCoordinator(
        (): CelestialObject => vega(),
        (_next: PlanningCoordinatorState): void => {},
        (_message: string): void => {},
        (): void => {});
      coordinator.initialize();
      let state: PlanningCoordinatorState = coordinator.getState();
      const tonightStart: number = state.period.startAtMs;

      coordinator.selectDay(1);
      state = coordinator.getState();
      expect(state.planningDayOffset).assertEqual(1);
      expect(state.period.startAtMs - tonightStart).assertEqual(24 * 60 * 60 * 1000);
    });
  });
}
