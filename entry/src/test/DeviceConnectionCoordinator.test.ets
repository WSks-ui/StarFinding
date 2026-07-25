import { describe, expect, it } from '@ohos/hypium';
import { ObservationRunMode } from '../main/ets/models';
import {
  DeviceConnectionCoordinator,
  DeviceConnectionCoordinatorState
} from '../main/ets/services/DeviceConnectionCoordinator';

export default function deviceConnectionCoordinatorTest(): void {
  describe('设备连接协调器', () => {
    it('输入地址只改变编辑快照，不会自动连接硬件', 0, () => {
      const coordinator: DeviceConnectionCoordinator = new DeviceConnectionCoordinator(
        (_next: DeviceConnectionCoordinatorState): void => {},
        (_message: string): void => {},
        (): ObservationRunMode => ObservationRunMode.REAL,
        (): boolean => false);

      coordinator.setMountHostInput('192.168.137.20');
      const state: DeviceConnectionCoordinatorState = coordinator.getState();
      expect(state.mountHostInput).assertEqual('192.168.137.20');
      expect(state.mountConnection.toString()).assertEqual('disconnected');
    });

    it('演练运行域锁定真实设备地址编辑', 0, () => {
      const coordinator: DeviceConnectionCoordinator = new DeviceConnectionCoordinator(
        (_state: DeviceConnectionCoordinatorState): void => {},
        (_message: string): void => {},
        (): ObservationRunMode => ObservationRunMode.SIMULATION,
        (): boolean => false);
      expect(coordinator.connectionSettingsLocked()).assertTrue();
    });
  });
}
