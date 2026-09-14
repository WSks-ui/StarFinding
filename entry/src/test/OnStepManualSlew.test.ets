import { describe, expect, it } from '@ohos/hypium';
import { ObservationRunMode } from '../main/ets/models';
import {
  ManualSlewDirection,
  ManualSlewRate,
  OnStepLX200Client
} from '../main/ets/services/OnStepLX200Client';
import {
  DeviceConnectionCoordinator,
  DeviceConnectionCoordinatorState
} from '../main/ets/services/DeviceConnectionCoordinator';

export default function onStepManualSlewTest(): void {
  describe('OnStepX 安全点动', () => {
    it('四个方向使用标准 LX200 点动命令', 0, () => {
      expect(OnStepLX200Client.manualSlewStartCommand(
        ManualSlewDirection.NORTH, ManualSlewRate.FINE)).assertEqual(':RC#:Mn#');
      expect(OnStepLX200Client.manualSlewStartCommand(
        ManualSlewDirection.SOUTH, ManualSlewRate.FINE)).assertEqual(':RC#:Ms#');
      expect(OnStepLX200Client.manualSlewStartCommand(
        ManualSlewDirection.EAST, ManualSlewRate.FINE)).assertEqual(':RC#:Me#');
      expect(OnStepLX200Client.manualSlewStartCommand(
        ManualSlewDirection.WEST, ManualSlewRate.FINE)).assertEqual(':RC#:Mw#');
    });

    it('演示档仅使用中速且不开放最高速', 0, () => {
      expect(OnStepLX200Client.manualSlewStartCommand(
        ManualSlewDirection.NORTH, ManualSlewRate.DEMO)).assertEqual(':RM#:Mn#');
      expect(OnStepLX200Client.manualSlewStartCommand(
        ManualSlewDirection.NORTH, ManualSlewRate.DEMO).includes(':RS#')).assertFalse();
    });

    it('方向停止后始终补发全局停止', 0, () => {
      expect(OnStepLX200Client.manualSlewStopCommand(ManualSlewDirection.NORTH)).assertEqual(':Qn#:Q#');
      expect(OnStepLX200Client.manualSlewStopCommand(ManualSlewDirection.SOUTH)).assertEqual(':Qs#:Q#');
      expect(OnStepLX200Client.manualSlewStopCommand(ManualSlewDirection.EAST)).assertEqual(':Qe#:Q#');
      expect(OnStepLX200Client.manualSlewStopCommand(ManualSlewDirection.WEST)).assertEqual(':Qw#:Q#');
      expect(OnStepLX200Client.manualSlewStopCommand(ManualSlewDirection.NONE)).assertEqual(':Q#');
    });

    it('冷启动点动使用时间自检与跟踪开关唤醒驱动器', 0, () => {
      expect(OnStepLX200Client.DATE_TIME_READY_QUERY_COMMAND).assertEqual(':GX89#');
      expect(OnStepLX200Client.MANUAL_SLEW_WAKE_COMMAND).assertEqual(':Te#');
      expect(OnStepLX200Client.MANUAL_SLEW_STANDBY_COMMAND).assertEqual(':Td#');
    });

    it('NONE 方向不能生成启动命令', 0, () => {
      let rejected: boolean = false;
      try {
        OnStepLX200Client.manualSlewStartCommand(ManualSlewDirection.NONE, ManualSlewRate.FINE);
      } catch (error) {
        rejected = error instanceof Error && error.message.includes('NONE');
      }
      expect(rejected).assertTrue();
    });

    it('协调器初始静止且安全上限固定为三秒', 0, () => {
      const coordinator: DeviceConnectionCoordinator = new DeviceConnectionCoordinator(
        (_state: DeviceConnectionCoordinatorState): void => {},
        (_message: string): void => {},
        (): ObservationRunMode => ObservationRunMode.REAL,
        (): boolean => false);
      expect(coordinator.getState().manualSlewDirection.toString()).assertEqual('none');
      expect(coordinator.getState().manualSlewDeadlineAtMs).assertEqual(0);
      expect(DeviceConnectionCoordinator.MANUAL_SLEW_LIMIT_MS).assertEqual(3000);
    });

    it('演练模式不会建立真实点动事务', 0, async () => {
      const coordinator: DeviceConnectionCoordinator = new DeviceConnectionCoordinator(
        (_state: DeviceConnectionCoordinatorState): void => {},
        (_message: string): void => {},
        (): ObservationRunMode => ObservationRunMode.SIMULATION,
        (): boolean => false);
      await coordinator.startManualSlew(ManualSlewDirection.NORTH, ManualSlewRate.DEMO);
      expect(coordinator.getState().manualSlewDirection.toString()).assertEqual('none');
      expect(coordinator.getState().mountSlewing).assertFalse();
    });
  });
}
