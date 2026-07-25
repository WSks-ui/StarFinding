import { describe, expect, it } from '@ohos/hypium';
import { CelestialCatalog } from '../main/ets/data';
import {
  CelestialObject,
  HorizontalCoordinate,
  ObservationRunMode,
  ObserverState
} from '../main/ets/models';
import {
  DeviceConnectionCoordinator,
  DeviceConnectionCoordinatorState
} from '../main/ets/services/DeviceConnectionCoordinator';
import {
  TaskSessionCoordinator,
  TaskSessionCoordinatorState
} from '../main/ets/services/TaskSessionCoordinator';

function testTarget(): CelestialObject {
  const target: CelestialObject | undefined = CelestialCatalog.getById('star-vega');
  if (target === undefined) throw new Error('测试目录缺少织女星');
  return target;
}

export default function taskSessionCoordinatorTest(): void {
  describe('任务会话协调器', () => {
    it('拍摄参数通过协调器快照更新且不会创建幽灵会话', 0, () => {
      const device: DeviceConnectionCoordinator = new DeviceConnectionCoordinator(
        (_state: DeviceConnectionCoordinatorState): void => {},
        (_message: string): void => {},
        (): ObservationRunMode => ObservationRunMode.REAL,
        (): boolean => false);
      const coordinator: TaskSessionCoordinator = new TaskSessionCoordinator(
        device,
        (): CelestialObject => testTarget(),
        (): HorizontalCoordinate | undefined => undefined,
        (): ObserverState | undefined => undefined,
        (): ObservationRunMode => ObservationRunMode.REAL,
        (): boolean => false,
        (_next: TaskSessionCoordinatorState): void => {},
        (_message: string): void => {},
        (): void => {});

      coordinator.setCaptureMode(1);
      coordinator.adjustSetting(0, 15, 1, 600);
      const state: TaskSessionCoordinatorState = coordinator.getState();
      expect(state.captureMode).assertEqual(1);
      expect(state.exposureSeconds).assertEqual(30);
      expect(state.activeTaskSession === undefined).assertTrue();
      expect(coordinator.captureReadinessText()).assertEqual('正在读取任务会话，请稍候');
    });
  });
}
