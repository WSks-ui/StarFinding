import { common } from '@kit.AbilityKit';
import { CelestialCatalog } from '../data';
import {
  CameraPreflightResult,
  CaptureMode,
  CapturePlan,
  CaptureProduct,
  CelestialObject,
  ConnectionState,
  EnhancementTask,
  EquatorialCoordinate,
  GatewaySubtaskKind,
  HorizontalCoordinate,
  ImageFormat,
  MountState,
  MountTargetCoordinate,
  ObserverState,
  ObservationRunMode,
  RefractionMode,
  SessionKind,
  SessionStatus,
  TaskSession,
  TaskSessionStoreSnapshot,
  TaskStatus,
  TaskTargetSnapshot,
  TrackingMode,
  WorkflowCheckpoint,
  WorkflowStage,
  WorkflowStepState
} from '../models';
import { AIEnhancementClient } from './AIEnhancementClient';
import {
  CaptureWorkflowCancelledError,
  CaptureWorkflowCoordinator,
  CaptureWorkflowProgress,
  CaptureWorkflowReconciliation,
  CaptureWorkflowResumeState,
  CaptureWorkflowResult
} from './CaptureWorkflowCoordinator';
import {
  DeviceConnectionCoordinator,
  DeviceConnectionCoordinatorState
} from './DeviceConnectionCoordinator';
import { EphemerisService } from './EphemerisService';
import { GatewayFile } from './RaspberryPiClient';
import { ObservationExecutionPolicy } from './ObservationExecutionPolicy';
import { ObservationRunModePolicy } from './ObservationRunModePolicy';
import { TaskSessionStore } from './TaskSessionStore';

interface PreparedSessionTarget {
  target: CelestialObject;
  coordinate: EquatorialCoordinate;
}

export interface TaskSessionCoordinatorState {
  captureMode: number;
  exposureSeconds: number;
  frameCount: number;
  iso: number;
  intervalSeconds: number;
  taskStatus: TaskStatus;
  taskProgress: number;
  completedFrames: number;
  activeTaskSession?: TaskSession;
  taskHistory: TaskSession[];
  taskStoreReady: boolean;
  taskStoreWarning: string;
  taskStopRequested: boolean;
  cameraPreflightResult?: CameraPreflightResult;
  taskStage: string;
  activeTaskId: string;
  plateSolveCount: number;
  correctionCount: number;
  stackFileUrl: string;
  timelapseFileUrl: string;
  workflowWarningText: string;
  aiEndpoint: string;
  aiToken: string;
  aiStatus: string;
  aiFileUrl: string;
  aiModelVersion: string;
  operationBusy: boolean;
  emergencyMessage: string;
  aiConfigured: boolean;
}

export type TaskSessionStateListener = (state: TaskSessionCoordinatorState) => void;
export type TaskSessionMessageListener = (message: string) => void;
export type TaskSessionNavigationListener = () => void;
export type TaskSelectedTargetProvider = () => CelestialObject;
export type TaskSelectedHorizontalProvider = () => HorizontalCoordinate | undefined;
export type TaskObserverProvider = () => ObserverState | undefined;
export type TaskRunModeProvider = () => ObservationRunMode;
export type TaskSimulatedTimeProvider = () => boolean;

/**
 * 拍摄任务中心协调器。
 *
 * 会话存储、冻结计划、工作流检查点、网关恢复、软取消和任务轮询都由此对象持有。
 * Index 只负责把状态快照交给 ArkUI，并在协调器发出导航事件时关闭弹层、打开任务页。
 */
export class TaskSessionCoordinator {
  private readonly deviceCoordinator: DeviceConnectionCoordinator;
  private readonly selectedTargetProvider: TaskSelectedTargetProvider;
  private readonly selectedHorizontalProvider: TaskSelectedHorizontalProvider;
  private readonly observerProvider: TaskObserverProvider;
  private readonly runModeProvider: TaskRunModeProvider;
  private readonly simulatedTimeProvider: TaskSimulatedTimeProvider;
  private readonly stateListener: TaskSessionStateListener;
  private readonly messageListener: TaskSessionMessageListener;
  private readonly navigationListener: TaskSessionNavigationListener;
  private readonly workflow: CaptureWorkflowCoordinator;
  private readonly aiClient: AIEnhancementClient = new AIEnhancementClient();

  private captureMode: number = 0;
  private exposureSeconds: number = 15;
  private frameCount: number = 20;
  private iso: number = 800;
  private intervalSeconds: number = 2;
  private taskStatus: TaskStatus = TaskStatus.PENDING;
  private taskProgress: number = 0;
  private completedFrames: number = 0;
  private activeTaskSession: TaskSession | undefined = undefined;
  private taskHistory: TaskSession[] = [];
  private taskStoreReady: boolean = false;
  private taskStoreWarning: string = '';
  private taskStopRequested: boolean = false;
  private cameraPreflightResult: CameraPreflightResult | undefined = undefined;
  private taskStage: string = '等待创建';
  private activeTaskId: string = '';
  private plateSolveCount: number = 0;
  private correctionCount: number = 0;
  private stackFileUrl: string = '';
  private timelapseFileUrl: string = '';
  private workflowWarningText: string = '';
  private aiEndpoint: string = '';
  private aiToken: string = '';
  private aiStatus: string = '未配置';
  private aiFileUrl: string = '';
  private aiModelVersion: string = '';
  private operationBusy: boolean = false;
  private emergencyMessage: string = '';
  private store: TaskSessionStore | undefined = undefined;
  private taskPollTimer: number = -1;
  private captureRunGeneration: number = 0;

  constructor(deviceCoordinator: DeviceConnectionCoordinator,
    selectedTargetProvider: TaskSelectedTargetProvider,
    selectedHorizontalProvider: TaskSelectedHorizontalProvider,
    observerProvider: TaskObserverProvider, runModeProvider: TaskRunModeProvider,
    simulatedTimeProvider: TaskSimulatedTimeProvider,
    stateListener: TaskSessionStateListener, messageListener: TaskSessionMessageListener,
    navigationListener: TaskSessionNavigationListener) {
    this.deviceCoordinator = deviceCoordinator;
    this.selectedTargetProvider = selectedTargetProvider;
    this.selectedHorizontalProvider = selectedHorizontalProvider;
    this.observerProvider = observerProvider;
    this.runModeProvider = runModeProvider;
    this.simulatedTimeProvider = simulatedTimeProvider;
    this.stateListener = stateListener;
    this.messageListener = messageListener;
    this.navigationListener = navigationListener;
    this.workflow = new CaptureWorkflowCoordinator(
      deviceCoordinator.getMountClient(), deviceCoordinator.getGatewayClient());
  }

  getState(): TaskSessionCoordinatorState {
    const history: TaskSession[] = [];
    for (let index: number = 0; index < this.taskHistory.length; index++) {
      history.push(TaskSessionStore.copySession(this.taskHistory[index]));
    }
    return {
      captureMode: this.captureMode,
      exposureSeconds: this.exposureSeconds,
      frameCount: this.frameCount,
      iso: this.iso,
      intervalSeconds: this.intervalSeconds,
      taskStatus: this.taskStatus,
      taskProgress: this.taskProgress,
      completedFrames: this.completedFrames,
      activeTaskSession: this.activeTaskSession === undefined ? undefined :
        TaskSessionStore.copySession(this.activeTaskSession),
      taskHistory: history,
      taskStoreReady: this.taskStoreReady,
      taskStoreWarning: this.taskStoreWarning,
      taskStopRequested: this.taskStopRequested,
      cameraPreflightResult: this.cameraPreflightResult,
      taskStage: this.taskStage,
      activeTaskId: this.activeTaskId,
      plateSolveCount: this.plateSolveCount,
      correctionCount: this.correctionCount,
      stackFileUrl: this.stackFileUrl,
      timelapseFileUrl: this.timelapseFileUrl,
      workflowWarningText: this.workflowWarningText,
      aiEndpoint: this.aiEndpoint,
      aiToken: this.aiToken,
      aiStatus: this.aiStatus,
      aiFileUrl: this.aiFileUrl,
      aiModelVersion: this.aiModelVersion,
      operationBusy: this.operationBusy,
      emergencyMessage: this.emergencyMessage,
      aiConfigured: this.aiClient.isConfigured()
    };
  }

  async initialize(context: common.Context | undefined): Promise<void> {
    if (this.taskStoreReady || this.store !== undefined) return;
    try {
      if (context === undefined) throw new Error('无法取得任务会话存储上下文');
      const store: TaskSessionStore = new TaskSessionStore(context);
      this.store = store;
      this.applyStoreSnapshot(await store.initialize());
      this.taskStoreReady = true;
      this.publish();
      if (this.activeTaskSession !== undefined) {
        // 重启恢复只能进入“中断并对账”，不允许自动补发 GOTO、跟踪或快门。
        const interrupted: TaskSession = TaskSessionStore.copySession(this.activeTaskSession);
        interrupted.status = SessionStatus.INTERRUPTED;
        interrupted.statusDetail = '应用重新启动，仅恢复记录并对账；未发送设备指令';
        interrupted.updatedAtMs = Date.now();
        await store.saveActive(interrupted);
        this.activeTaskSession = interrupted;
        this.publish();
        await this.refreshActiveSession();
      }
    } catch (error) {
      this.taskStoreReady = false;
      this.taskStoreWarning = `任务会话存储不可用：${error}`;
      this.publish();
    }
  }

  hasActiveSession(): boolean {
    return this.activeTaskSession !== undefined &&
      !TaskSessionStore.isTerminal(this.activeTaskSession.status);
  }

  canStartCapture(): boolean {
    const device: DeviceConnectionCoordinatorState = this.deviceCoordinator.getState();
    if (!ObservationRunModePolicy.allowsHardwareAccess(this.runModeProvider()) || !this.taskStoreReady ||
      this.activeTaskSession !== undefined || this.operationBusy || device.operationBusy ||
      device.mountConnection !== ConnectionState.CONNECTED || !device.mountHomed ||
      !device.mountCoordinatesTopocentric || !this.selectedTargetProvider().gotoAllowed ||
      this.selectedTargetProvider().id === 'solar-sun' || this.simulatedTimeProvider()) return false;
    const horizontal: HorizontalCoordinate | undefined = this.selectedHorizontalProvider();
    if (horizontal === undefined || horizontal.altitudeDegrees < 10.0) return false;
    return this.captureMode === 0 || device.gatewayConnection === ConnectionState.CONNECTED;
  }

  captureReadinessText(): string {
    const device: DeviceConnectionCoordinatorState = this.deviceCoordinator.getState();
    const target: CelestialObject = this.selectedTargetProvider();
    if (!ObservationRunModePolicy.allowsHardwareAccess(this.runModeProvider())) {
      return '演练模式只播放数字孪生流程；退出后才能执行真实观测';
    }
    if (!this.taskStoreReady) return '正在读取任务会话，请稍候';
    if (this.activeTaskSession !== undefined) return '已有进行中的会话，请先在任务中心结束或继续';
    if (this.operationBusy || device.operationBusy) return '正在执行设备操作，请稍候';
    if (device.mountConnection !== ConnectionState.CONNECTED) return '请先连接 OnStepX 赤道仪';
    if (this.simulatedTimeProvider()) return '模拟时间只用于浏览和规划，立即观测/拍摄已禁用';
    if (!device.mountCoordinatesTopocentric) return '固件坐标模式不是 TOPOCENTRIC(1)，自动运动已锁定';
    if (!device.mountHomed) return '自动运动前必须完成两轴回零';
    if (this.observerProvider() === undefined) return '需要系统定位才能计算目标方向';
    if (target.id === 'solar-sun') return '太阳永久禁止普通 GOTO';
    if (!target.gotoAllowed || target.coordinate === undefined) return '目标缺少可靠坐标，禁止自动 GOTO';
    const horizontal: HorizontalCoordinate | undefined = this.selectedHorizontalProvider();
    if (horizontal === undefined || horizontal.altitudeDegrees < 10.0) return '目标当前低于 10° 安全高度';
    if (this.captureMode > 0 && device.gatewayConnection !== ConnectionState.CONNECTED) {
      return '请先连接 EOS R7 相机网关';
    }
    return device.locationSynced ? '目标方向与设备安全检查通过' :
      '准备就绪；开始前将自动同步地点和真实时间';
  }

  setCaptureMode(mode: number): void {
    if (mode < 0 || mode > 2) return;
    this.captureMode = mode;
    this.publish();
  }

  adjustSetting(setting: number, delta: number, minimum: number, maximum: number): void {
    if (setting === 0) this.exposureSeconds = this.clamp(this.exposureSeconds + delta, minimum, maximum);
    if (setting === 1) this.frameCount = this.clamp(this.frameCount + delta, minimum, maximum);
    if (setting === 2) this.iso = this.clamp(this.iso + delta, minimum, maximum);
    if (setting === 3) this.intervalSeconds = this.clamp(this.intervalSeconds + delta, minimum, maximum);
    this.publish();
  }

  setAiEndpoint(value: string): void {
    this.aiEndpoint = value;
    this.publish();
  }

  setAiToken(value: string): void {
    this.aiToken = value;
    this.publish();
  }

  applyAiConfiguration(): void {
    const endpoint: string = this.aiEndpoint.trim();
    if (this.operationBusy || this.taskStatus === TaskStatus.RUNNING) {
      this.aiStatus = '任务进行中，暂不能修改';
      this.publish();
      return;
    }
    if (!endpoint.startsWith('https://')) {
      this.aiClient.clearEndpoint();
      this.aiStatus = '仅允许 HTTPS 地址';
      this.publish();
      return;
    }
    this.aiClient.setEndpoint({
      baseUrl: endpoint,
      accessToken: this.aiToken.trim(),
      requestTimeoutMs: 120000
    });
    this.aiStatus = '已配置 · 等待堆栈';
    this.publish();
  }

  async startCapture(): Promise<void> {
    if (!this.allowRealHardwareAction('创建真实观测会话')) return;
    if (this.simulatedTimeProvider()) {
      this.report('模拟时间只用于浏览和规划，未发送任何设备指令');
      return;
    }
    if (!this.canStartCapture()) return;
    const target: CelestialObject = this.selectedTargetProvider();
    const observer: ObserverState | undefined = this.observerProvider();
    if (target.id === 'solar-sun' || observer === undefined) return;
    const capturePlan: CapturePlan = this.buildCapturePlan(target);
    const runGeneration: number = ++this.captureRunGeneration;
    this.operationBusy = true;
    this.emergencyMessage = '';
    this.taskStopRequested = false;
    this.publish();
    let sessionId: string = '';
    try {
      if (capturePlan.mode !== CaptureMode.OBSERVE_ONLY) {
        this.cameraPreflightResult = await this.deviceCoordinator.getGatewayClient().cameraPreflight(capturePlan);
        this.publish();
        if (!this.cameraPreflightResult.ready) {
          this.navigationListener();
          this.report(`EOS R7 预检未通过：${this.cameraPreflightResult.blockers.join('、')}`);
          return;
        }
      } else {
        this.cameraPreflightResult = undefined;
      }
      const session: TaskSession = this.createSession(capturePlan, target);
      sessionId = session.id;
      await this.saveActiveSession(session);
      this.navigationListener();
      const prepared: PreparedSessionTarget = await this.prepareMount(sessionId, target, runGeneration);
      if (capturePlan.mode === CaptureMode.OBSERVE_ONLY) {
        await this.updateSessionStage(sessionId, WorkflowStage.TRACKING, WorkflowStepState.ACTIVE,
          `${capturePlan.targetName} 已到位，恒星时跟踪已启动`, SessionStatus.RUNNING, 75);
        this.report(`${capturePlan.targetName} 已到位，恒星时跟踪已启动`);
        return;
      }
      await this.runCameraSession(sessionId, prepared.coordinate, runGeneration, undefined);
    } catch (error) {
      await this.finishSessionFromError(sessionId, runGeneration, error);
    } finally {
      this.operationBusy = false;
      this.publish();
    }
  }

  async refreshActiveSession(): Promise<void> {
    if (!this.allowRealHardwareAction('刷新真实网关子任务')) return;
    const active: TaskSession | undefined = this.activeTaskSession;
    if (active === undefined) return;
    try {
      const reconciliation: CaptureWorkflowReconciliation =
        await this.workflow.reconcile(active.checkpoint);
      const updated: TaskSession = TaskSessionStore.copySession(active);
      const previousJpegCount: number = updated.jpegFileIds.length;
      updated.checkpoint = reconciliation.checkpoint;
      updated.stage = reconciliation.checkpoint.stage;
      updated.status = reconciliation.sessionStatus === SessionStatus.FAILED ? SessionStatus.INTERRUPTED :
        reconciliation.sessionStatus;
      updated.statusDetail = reconciliation.detail;
      updated.updatedAtMs = Date.now();
      if (reconciliation.childTask !== undefined) {
        updated.progressPercent = Math.max(updated.progressPercent,
          reconciliation.childTask.progressPercent);
        if (!updated.gatewayTaskIds.includes(reconciliation.childTask.taskId)) {
          updated.gatewayTaskIds.push(reconciliation.childTask.taskId);
        }
      }
      this.appendGatewayProducts(updated, reconciliation.files);
      const addedJpegCount: number = Math.max(0, updated.jpegFileIds.length - previousJpegCount);
      if (reconciliation.checkpoint.childKind === GatewaySubtaskKind.CAPTURE &&
        reconciliation.sessionStatus === SessionStatus.WAITING_FOR_USER && addedJpegCount > 0) {
        updated.completedFrames = Math.min(updated.plan.frameCount, updated.completedFrames + 1);
      }
      if (reconciliation.sessionStatus === SessionStatus.CANCELLED) {
        updated.status = SessionStatus.CANCELLED;
        updated.completedAtMs = updated.updatedAtMs;
        await this.archiveSession(updated);
        return;
      }
      await this.saveActiveSession(updated);
      if (reconciliation.monitoring) this.startPolling();
      else this.clearPolling();
    } catch (error) {
      const current: TaskSession | undefined = this.activeTaskSession;
      if (current === undefined) return;
      const interrupted: TaskSession = TaskSessionStore.copySession(current);
      interrupted.status = SessionStatus.INTERRUPTED;
      interrupted.statusDetail = `网关状态读取失败：${error}`;
      interrupted.updatedAtMs = Date.now();
      try {
        await this.saveActiveSession(interrupted);
      } catch (storageError) {
        this.taskStoreWarning = `恢复状态保存失败：${storageError}`;
        this.publish();
      }
    }
  }

  async continueActiveSession(): Promise<void> {
    if (!this.allowRealHardwareAction('继续真实观测会话')) return;
    const active: TaskSession | undefined = this.activeTaskSession;
    if (active === undefined || this.operationBusy) return;
    const target: CelestialObject = this.sessionTarget(active);
    if (target.id === 'solar-sun') {
      this.report('太阳永久禁止普通 GOTO');
      return;
    }
    const runGeneration: number = ++this.captureRunGeneration;
    this.operationBusy = true;
    this.taskStopRequested = false;
    this.publish();
    try {
      const remainingCapture: boolean = active.kind !== SessionKind.OBSERVATION &&
        active.completedFrames < active.plan.frameCount;
      if (remainingCapture) {
        this.cameraPreflightResult =
          await this.deviceCoordinator.getGatewayClient().cameraPreflight(active.plan);
        if (!this.cameraPreflightResult.ready) {
          const blocked: TaskSession = TaskSessionStore.copySession(active);
          blocked.status = SessionStatus.INTERRUPTED;
          blocked.statusDetail = `EOS R7 预检未通过：${this.cameraPreflightResult.blockers.join('、')}`;
          blocked.updatedAtMs = Date.now();
          await this.saveActiveSession(blocked);
          return;
        }
      }
      let coordinate: EquatorialCoordinate | undefined = EphemerisService.skyCoordinate(target, Date.now());
      if (remainingCapture || active.kind === SessionKind.OBSERVATION) {
        const prepared: PreparedSessionTarget = await this.prepareMount(active.id, target, runGeneration);
        coordinate = prepared.coordinate;
      }
      if (active.kind === SessionKind.OBSERVATION) {
        await this.updateSessionStage(active.id, WorkflowStage.TRACKING, WorkflowStepState.ACTIVE,
          `${active.target.name} 已恢复观测，恒星时跟踪已启动`, SessionStatus.RUNNING, 75);
        return;
      }
      if (coordinate === undefined) throw new Error('无法恢复目标坐标');
      await this.runCameraSession(active.id, coordinate, runGeneration,
        await this.buildResumeState(active));
    } catch (error) {
      await this.finishSessionFromError(active.id, runGeneration, error);
    } finally {
      this.operationBusy = false;
      this.publish();
    }
  }

  async endObservationSession(): Promise<void> {
    if (!this.allowRealHardwareAction('结束真实观测会话')) return;
    const active: TaskSession | undefined = this.activeTaskSession;
    if (active === undefined || active.kind !== SessionKind.OBSERVATION ||
      active.status !== SessionStatus.RUNNING || this.operationBusy) return;
    this.operationBusy = true;
    this.publish();
    const completed: TaskSession = TaskSessionStore.copySession(active);
    try {
      if (this.deviceCoordinator.getState().mountConnection === ConnectionState.CONNECTED) {
        await this.deviceCoordinator.getMountClient().stopTracking();
        this.deviceCoordinator.markTrackingState(false);
      }
      completed.status = SessionStatus.SUCCEEDED;
      completed.stage = WorkflowStage.COMPLETE;
      completed.progressPercent = 100;
      completed.statusDetail = '观测会话已结束并归档';
      completed.errorMessage = '';
      completed.checkpoint.stage = WorkflowStage.COMPLETE;
      completed.checkpoint.stepState = WorkflowStepState.SUCCEEDED;
      completed.checkpoint.detail = completed.statusDetail;
    } catch (error) {
      completed.status = SessionStatus.FAILED;
      completed.statusDetail = `观测会话结束时停止跟踪失败：${error}`;
      completed.errorMessage = `${error}`;
      completed.checkpoint.stepState = WorkflowStepState.FAILED;
    }
    completed.updatedAtMs = Date.now();
    completed.completedAtMs = completed.updatedAtMs;
    await this.archiveSession(completed);
    this.operationBusy = false;
    this.publish();
  }

  async archiveInterruptedSession(): Promise<void> {
    if (!ObservationRunModePolicy.allowsHardwareAccess(this.runModeProvider())) {
      this.report('演练会话不会写入真实历史，无需归档');
      return;
    }
    const active: TaskSession | undefined = this.activeTaskSession;
    if (active === undefined || (active.status !== SessionStatus.INTERRUPTED &&
      active.status !== SessionStatus.WAITING_FOR_USER) || this.operationBusy) return;
    const archived: TaskSession = TaskSessionStore.copySession(active);
    archived.status = SessionStatus.FAILED;
    archived.checkpoint.stepState = WorkflowStepState.FAILED;
    archived.statusDetail = archived.errorMessage.length > 0 ? archived.statusDetail : '用户结束了未完成会话';
    archived.errorMessage = archived.errorMessage.length > 0 ? archived.errorMessage : '会话由用户结束并归档';
    archived.updatedAtMs = Date.now();
    archived.completedAtMs = archived.updatedAtMs;
    await this.archiveSession(archived);
  }

  async cancelActiveTask(): Promise<void> {
    if (!this.allowRealHardwareAction('停止真实拍摄任务')) return;
    const active: TaskSession | undefined = this.activeTaskSession;
    if (active === undefined || active.kind === SessionKind.OBSERVATION ||
      (active.status !== SessionStatus.PREPARING && active.status !== SessionStatus.RUNNING) ||
      this.taskStopRequested) return;
    this.taskStopRequested = true;
    this.publish();
    try {
      if (active.stage === WorkflowStage.SAFETY_CHECK || active.stage === WorkflowStage.GOTO ||
        active.stage === WorkflowStage.TRACKING) {
        this.captureRunGeneration++;
        await this.deviceCoordinator.getMountClient().abort();
      } else {
        await this.workflow.cancel();
      }
      const current: TaskSession | undefined = this.activeTaskSession;
      if (current !== undefined) {
        const stopping: TaskSession = TaskSessionStore.copySession(current);
        stopping.statusDetail = '正在完成当前曝光，后续帧已停止';
        stopping.updatedAtMs = Date.now();
        await this.saveActiveSession(stopping);
      }
      this.report('正在完成当前曝光，后续帧已停止');
    } catch (error) {
      this.report(`停止后续曝光未获完整确认：${error}`);
    }
  }

  async emergencyStopReal(): Promise<void> {
    this.captureRunGeneration++;
    this.emergencyMessage = '正在发送软件急停；物理急停仍需人工确认';
    this.deviceCoordinator.markTrackingState(false);
    if (this.taskStatus === TaskStatus.RUNNING) {
      this.taskStatus = TaskStatus.CANCELLED;
      this.taskStopRequested = true;
      this.clearPolling();
    }
    this.publish();
    const workflowStop: Promise<void> = this.workflow.cancel();
    const mountStop: Promise<void> = this.deviceCoordinator.getMountClient().abort();
    const errors: string[] = [];
    try {
      await mountStop;
    } catch (error) {
      errors.push(`赤道仪：${error}`);
    }
    try {
      await workflowStop;
    } catch (error) {
      errors.push(`相机网关：${error}`);
    }
    this.emergencyMessage = errors.length === 0 ?
      '软件急停已发送；请确认独立物理急停和电机状态' :
      `软件急停未获完整确认：${errors.join('；')}；立即使用物理急停`;
    const active: TaskSession | undefined = this.activeTaskSession;
    if (active !== undefined && active.kind === SessionKind.OBSERVATION) {
      const cancelled: TaskSession = TaskSessionStore.copySession(active);
      cancelled.status = SessionStatus.CANCELLED;
      cancelled.checkpoint.stepState = WorkflowStepState.CANCELLED;
      cancelled.statusDetail = '观测会话已由软件急停结束；请确认物理急停';
      cancelled.errorMessage = errors.join('；');
      cancelled.updatedAtMs = Date.now();
      cancelled.completedAtMs = cancelled.updatedAtMs;
      try {
        await this.archiveSession(cancelled);
      } catch (storageError) {
        this.taskStoreWarning = `急停会话保存失败：${storageError}`;
      }
    }
    this.report(this.emergencyMessage);
  }

  applySimulationSnapshot(session: TaskSession): void {
    this.taskProgress = session.progressPercent;
    this.completedFrames = session.completedFrames;
    this.taskStage = session.statusDetail;
    this.activeTaskId = session.id;
    this.taskStatus = this.mapTaskStatus(session.status);
    this.publish();
  }

  prepareForSimulation(): void {
    this.cameraPreflightResult = undefined;
    this.emergencyMessage = '';
    this.publish();
  }

  stopSimulation(message: string): void {
    this.taskStatus = TaskStatus.CANCELLED;
    this.taskStopRequested = true;
    this.emergencyMessage = message;
    this.report(message);
  }

  resetAfterSimulation(): void {
    this.taskStatus = TaskStatus.PENDING;
    this.taskProgress = 0;
    this.completedFrames = 0;
    this.taskStage = '等待创建';
    this.activeTaskId = '';
    this.taskStopRequested = false;
    this.emergencyMessage = '';
    this.publish();
  }

  clearEmergencyMessage(): void {
    this.emergencyMessage = '';
    this.publish();
  }

  clearPolling(): void {
    if (this.taskPollTimer >= 0) {
      clearInterval(this.taskPollTimer);
      this.taskPollTimer = -1;
    }
  }

  private buildCapturePlan(target: CelestialObject): CapturePlan {
    const mode: CaptureMode = this.captureMode === 2 ? CaptureMode.TIMELAPSE :
      (this.captureMode === 1 ? CaptureMode.SMART_LONG_EXPOSURE : CaptureMode.OBSERVE_ONLY);
    const warnings: string[] = [];
    if (!target.recommendedFor18mm) {
      warnings.push('18mm 下目标不会成为清晰主体，仅适合作为环境星野的一部分。');
    }
    const horizontal: HorizontalCoordinate | undefined = this.selectedHorizontalProvider();
    if (horizontal !== undefined && horizontal.altitudeDegrees < 20.0) {
      warnings.push('目标高度低于 20°，城市光污染和大气消光会明显增加。');
    }
    const capabilities = this.deviceCoordinator.getCameraCapabilities();
    return {
      id: `plan-${Date.now()}-${target.id}`,
      mode: mode,
      targetId: target.id,
      targetName: target.nameZh,
      exposureSeconds: mode === CaptureMode.OBSERVE_ONLY ? 0 : this.exposureSeconds,
      frameCount: mode === CaptureMode.OBSERVE_ONLY ? 0 : this.frameCount,
      intervalSeconds: mode === CaptureMode.OBSERVE_ONLY ? 0 : this.intervalSeconds,
      iso: mode === CaptureMode.OBSERVE_ONLY ? 0 : this.iso,
      aperture: 4.0,
      imageFormat: capabilities !== undefined && !capabilities.rawSupported ?
        ImageFormat.JPEG : ImageFormat.RAW_JPEG,
      outputFps: 25,
      enablePlateSolve: mode === CaptureMode.SMART_LONG_EXPOSURE,
      enableDriftCorrection: mode === CaptureMode.SMART_LONG_EXPOSURE,
      enableLocalStack: mode === CaptureMode.SMART_LONG_EXPOSURE,
      enableCloudEnhancement: mode === CaptureMode.SMART_LONG_EXPOSURE,
      recommendationReason: '城市环境采用短子曝光；18mm 广角优先记录大尺度星野。',
      warnings: warnings
    };
  }

  private createSession(plan: CapturePlan, target: CelestialObject): TaskSession {
    const now: number = Date.now();
    const targetSnapshot: TaskTargetSnapshot = {
      id: target.id,
      name: target.nameZh,
      designation: target.designation,
      type: target.type,
      coordinate: target.coordinate,
      precision: target.precision,
      gotoAllowed: target.gotoAllowed
    };
    const kind: SessionKind = plan.mode === CaptureMode.OBSERVE_ONLY ? SessionKind.OBSERVATION :
      (plan.mode === CaptureMode.SMART_LONG_EXPOSURE ? SessionKind.SMART_LONG_EXPOSURE :
        SessionKind.TIMELAPSE);
    return {
      id: `session-${now}-${target.id}`,
      kind: kind,
      status: SessionStatus.PREPARING,
      stage: WorkflowStage.SAFETY_CHECK,
      progressPercent: 1,
      completedFrames: 0,
      plan: plan,
      target: targetSnapshot,
      checkpoint: {
        stage: WorkflowStage.SAFETY_CHECK,
        stepState: WorkflowStepState.ACTIVE,
        childKind: GatewaySubtaskKind.NONE,
        operationKey: '',
        childTaskId: '',
        requestStartedAtMs: now,
        responseReceivedAtMs: 0,
        requiresManualContinue: false,
        detail: '正在重新检查真实设备安全条件'
      },
      gatewayTaskIds: [],
      jpegFileIds: [],
      rawFileIds: [],
      plateSolveCount: 0,
      correctionCount: 0,
      products: [],
      warnings: plan.warnings.slice(),
      statusDetail: '正在重新检查真实设备安全条件',
      errorMessage: '',
      createdAtMs: now,
      startedAtMs: now,
      updatedAtMs: now,
      completedAtMs: 0
    };
  }

  private async prepareMount(sessionId: string, target: CelestialObject,
    runGeneration: number): Promise<PreparedSessionTarget> {
    if (!this.allowRealHardwareAction('准备赤道仪观测')) throw new Error('演练模式禁止准备真实赤道仪');
    const observer: ObserverState | undefined = this.observerProvider();
    const device: DeviceConnectionCoordinatorState = this.deviceCoordinator.getState();
    if (observer === undefined) throw new Error('缺少真实观测地点');
    if (device.mountConnection !== ConnectionState.CONNECTED || !device.mountHomed ||
      !device.mountCoordinatesTopocentric) {
      throw new Error('赤道仪连接、回零或站心坐标模式不满足安全条件');
    }
    await this.updateSessionStage(sessionId, WorkflowStage.SAFETY_CHECK, WorkflowStepState.ACTIVE,
      '正在同步真实地点和设备时间', SessionStatus.PREPARING, 4);
    const motionTimeMs: number = Date.now();
    const currentObserver: ObserverState = {
      latitudeDegrees: observer.latitudeDegrees,
      longitudeDegrees: observer.longitudeDegrees,
      elevationMeters: observer.elevationMeters,
      timestampMs: motionTimeMs
    };
    const geometricHorizontal: HorizontalCoordinate | undefined = EphemerisService.horizontalCoordinate(
      target, currentObserver, motionTimeMs, RefractionMode.NONE);
    if (geometricHorizontal === undefined || geometricHorizontal.altitudeDegrees < 10.0) {
      throw new Error('目标无折射几何高度低于 10°，禁止自动运动');
    }
    await this.deviceCoordinator.getMountClient().setObserver(
      currentObserver, new Date().getTimezoneOffset() / 60.0);
    this.throwIfCancelled(runGeneration);
    this.deviceCoordinator.markLocationSynced();
    const mountCoordinate: MountTargetCoordinate = ObservationExecutionPolicy.buildMountTarget(
      target, currentObserver, motionTimeMs);
    const coordinate: EquatorialCoordinate | undefined = EphemerisService.skyCoordinate(target, motionTimeMs);
    if (coordinate === undefined) throw new Error('无法生成带坐标帧的目标方向');
    await this.updateSessionStage(sessionId, WorkflowStage.GOTO, WorkflowStepState.ACTIVE,
      `正在 GOTO ${target.designation}`, SessionStatus.PREPARING, 10);
    this.report(`正在 GOTO ${target.designation}`);
    await this.deviceCoordinator.getMountClient().gotoRaDec(mountCoordinate);
    this.throwIfCancelled(runGeneration);
    await this.waitForMountMotion(runGeneration);
    this.throwIfCancelled(runGeneration);
    await this.deviceCoordinator.getMountClient().startTracking(TrackingMode.SIDEREAL);
    this.throwIfCancelled(runGeneration);
    this.deviceCoordinator.markTrackingState(true);
    await this.updateSessionStage(sessionId, WorkflowStage.TRACKING, WorkflowStepState.SUCCEEDED,
      '目标已到位，恒星时跟踪已启动', SessionStatus.RUNNING, 14);
    return { target: target, coordinate: coordinate };
  }

  private async runCameraSession(sessionId: string, coordinate: EquatorialCoordinate,
    runGeneration: number, resumeState: CaptureWorkflowResumeState | undefined): Promise<void> {
    const active: TaskSession | undefined = this.activeTaskSession;
    if (active === undefined || active.id !== sessionId) throw new Error('活动会话不存在');
    const plan: CapturePlan = active.plan;
    this.taskStatus = TaskStatus.RUNNING;
    this.stackFileUrl = '';
    this.timelapseFileUrl = '';
    this.aiFileUrl = '';
    this.aiModelVersion = '';
    this.publish();
    const result: CaptureWorkflowResult = await this.workflow.run(
      plan, coordinate, (progress: CaptureWorkflowProgress): void => {
        if (runGeneration === this.captureRunGeneration || this.taskStopRequested) {
          this.applyWorkflowProgress(sessionId, progress);
        }
      }, async (checkpoint: WorkflowCheckpoint): Promise<void> => {
        await this.persistWorkflowCheckpoint(sessionId, checkpoint);
      }, resumeState);
    let completed: TaskSession | undefined = this.activeTaskSession;
    if (completed === undefined || completed.id !== sessionId) throw new Error('活动会话已结束');
    completed = TaskSessionStore.copySession(completed);
    completed.plateSolveCount = result.plateSolveCount;
    completed.correctionCount = result.correctionCount;
    completed.warnings = this.mergeStrings(completed.warnings, result.warnings);
    this.appendGatewayProducts(completed, result.captureFiles);
    if (result.stackFile !== undefined) this.appendGatewayProduct(completed, result.stackFile);
    if (result.timelapseFile !== undefined) this.appendGatewayProduct(completed, result.timelapseFile);
    this.stackFileUrl = result.stackFile === undefined ? '' : result.stackFile.downloadUrl;
    this.timelapseFileUrl = result.timelapseFile === undefined ? '' : result.timelapseFile.downloadUrl;
    if (plan.enableCloudEnhancement && this.stackFileUrl.length > 0) {
      if (this.aiClient.isConfigured()) {
        try {
          await this.saveActiveSession(completed);
          await this.updateSessionStage(sessionId, WorkflowStage.CLOUD_ENHANCEMENT, WorkflowStepState.ACTIVE,
            '正在提交受约束云增强', SessionStatus.RUNNING, 94);
          const enhancement: EnhancementTask = await this.enhanceStack(this.stackFileUrl, runGeneration);
          this.aiFileUrl = enhancement.resultFileUrl;
          this.aiModelVersion = enhancement.modelVersion;
          completed = this.activeTaskSession === undefined ? completed :
            TaskSessionStore.copySession(this.activeTaskSession);
          completed.products.push({
            kind: 'ai',
            fileName: 'AI 增强结果',
            downloadUrl: enhancement.resultFileUrl,
            createdAtMs: enhancement.updatedAtMs
          });
        } catch (error) {
          completed.warnings.push(`云增强跳过，本地堆栈仍可用：${error}`);
        }
      } else {
        this.aiStatus = '未配置 · 已保留本地结果';
      }
    }
    this.throwIfCancelled(runGeneration);
    completed.status = SessionStatus.SUCCEEDED;
    completed.stage = WorkflowStage.COMPLETE;
    completed.progressPercent = 100;
    completed.statusDetail = completed.warnings.length === 0 ? '拍摄、本地处理与可选增强流程完成' :
      '拍摄完成，部分后处理已降级';
    completed.errorMessage = '';
    completed.updatedAtMs = Date.now();
    completed.completedAtMs = completed.updatedAtMs;
    completed.checkpoint.stage = WorkflowStage.COMPLETE;
    completed.checkpoint.stepState = WorkflowStepState.SUCCEEDED;
    completed.checkpoint.detail = completed.statusDetail;
    this.report(completed.statusDetail);
    await this.archiveSession(completed);
  }

  private async updateSessionStage(sessionId: string, stage: WorkflowStage, state: WorkflowStepState,
    detail: string, status: SessionStatus, progressPercent: number): Promise<void> {
    const active: TaskSession | undefined = this.activeTaskSession;
    if (active === undefined || active.id !== sessionId) throw new Error('活动会话已变化');
    const updated: TaskSession = TaskSessionStore.copySession(active);
    updated.stage = stage;
    updated.status = status;
    updated.progressPercent = progressPercent;
    updated.statusDetail = detail;
    updated.updatedAtMs = Date.now();
    updated.checkpoint = {
      stage: stage,
      stepState: state,
      childKind: GatewaySubtaskKind.NONE,
      operationKey: '',
      childTaskId: '',
      requestStartedAtMs: updated.updatedAtMs,
      responseReceivedAtMs: updated.updatedAtMs,
      requiresManualContinue: false,
      detail: detail
    };
    await this.saveActiveSession(updated);
  }

  private async persistWorkflowCheckpoint(sessionId: string,
    checkpoint: WorkflowCheckpoint): Promise<void> {
    const active: TaskSession | undefined = this.activeTaskSession;
    if (active === undefined || active.id !== sessionId) throw new Error('活动会话已结束，拒绝继续网关请求');
    const updated: TaskSession = TaskSessionStore.copySession(active);
    updated.stage = checkpoint.stage;
    updated.checkpoint = checkpoint;
    updated.status = SessionStatus.RUNNING;
    updated.statusDetail = checkpoint.detail;
    updated.updatedAtMs = Date.now();
    if (checkpoint.childTaskId.length > 0 && !updated.gatewayTaskIds.includes(checkpoint.childTaskId)) {
      updated.gatewayTaskIds.push(checkpoint.childTaskId);
    }
    await this.saveActiveSession(updated);
  }

  private applyWorkflowProgress(sessionId: string, progress: CaptureWorkflowProgress): void {
    const active: TaskSession | undefined = this.activeTaskSession;
    if (active === undefined || active.id !== sessionId) return;
    const updated: TaskSession = TaskSessionStore.copySession(active);
    updated.stage = progress.stage;
    updated.progressPercent = progress.progressPercent;
    updated.completedFrames = progress.completedFrames;
    updated.status = SessionStatus.RUNNING;
    updated.statusDetail = progress.stageText;
    updated.checkpoint = progress.checkpoint;
    updated.jpegFileIds = progress.jpegFileIds.slice();
    updated.rawFileIds = progress.rawFileIds.slice();
    updated.plateSolveCount = progress.plateSolveCount;
    updated.correctionCount = progress.correctionCount;
    updated.updatedAtMs = Date.now();
    if (progress.activeTaskId.length > 0 && !updated.gatewayTaskIds.includes(progress.activeTaskId)) {
      updated.gatewayTaskIds.push(progress.activeTaskId);
    }
    this.activeTaskSession = updated;
    this.applySessionState(updated);
    this.publish();
  }

  private async saveActiveSession(session: TaskSession): Promise<void> {
    const store: TaskSessionStore | undefined = this.store;
    if (store === undefined) throw new Error('任务会话存储尚未初始化');
    await store.saveActive(session);
    this.activeTaskSession = TaskSessionStore.copySession(session);
    this.applySessionState(session);
    this.publish();
  }

  private async archiveSession(session: TaskSession): Promise<void> {
    const store: TaskSessionStore | undefined = this.store;
    if (store === undefined) throw new Error('任务会话存储尚未初始化');
    await store.archive(session);
    this.applyStoreSnapshot(store.getSnapshot());
    this.applySessionState(session);
    this.taskStopRequested = false;
    this.clearPolling();
    this.publish();
  }

  private applyStoreSnapshot(snapshot: TaskSessionStoreSnapshot): void {
    this.activeTaskSession = snapshot.activeSession === undefined ? undefined :
      TaskSessionStore.copySession(snapshot.activeSession);
    const history: TaskSession[] = [];
    for (let index: number = 0; index < snapshot.history.length; index++) {
      history.push(TaskSessionStore.copySession(snapshot.history[index]));
    }
    this.taskHistory = history;
    this.taskStoreWarning = snapshot.warning;
    if (this.activeTaskSession !== undefined) this.applySessionState(this.activeTaskSession);
  }

  private applySessionState(session: TaskSession): void {
    this.taskStatus = this.mapTaskStatus(session.status);
    this.taskProgress = session.progressPercent;
    this.completedFrames = session.completedFrames;
    this.taskStage = session.statusDetail;
    this.activeTaskId = session.checkpoint.childTaskId;
    this.plateSolveCount = session.plateSolveCount;
    this.correctionCount = session.correctionCount;
    this.workflowWarningText = session.warnings.join('；');
    this.applyProducts(session.products);
  }

  private applyProducts(products: CaptureProduct[]): void {
    for (let index: number = 0; index < products.length; index++) {
      const product: CaptureProduct = products[index];
      if (product.kind === 'stack') this.stackFileUrl = product.downloadUrl;
      if (product.kind === 'timelapse') this.timelapseFileUrl = product.downloadUrl;
      if (product.kind === 'ai') this.aiFileUrl = product.downloadUrl;
    }
  }

  private async finishSessionFromError(sessionId: string, runGeneration: number,
    error: Object): Promise<void> {
    const active: TaskSession | undefined = this.activeTaskSession;
    if (sessionId.length === 0 || active === undefined || active.id !== sessionId) {
      this.report(`任务未创建：${error}`);
      return;
    }
    const failed: TaskSession = TaskSessionStore.copySession(active);
    const cancelled: boolean = runGeneration !== this.captureRunGeneration || this.taskStopRequested ||
      error instanceof CaptureWorkflowCancelledError;
    failed.status = cancelled ? SessionStatus.CANCELLED : SessionStatus.INTERRUPTED;
    failed.checkpoint.stepState = cancelled ? WorkflowStepState.CANCELLED : WorkflowStepState.FAILED;
    failed.errorMessage = `${error}`;
    failed.statusDetail = cancelled ? `会话已取消：${error}` : `会话已中断，等待人工重试：${error}`;
    failed.updatedAtMs = Date.now();
    this.report(failed.statusDetail);
    try {
      if (cancelled) {
        failed.completedAtMs = failed.updatedAtMs;
        await this.archiveSession(failed);
      } else {
        await this.saveActiveSession(failed);
      }
    } catch (storageError) {
      this.taskStoreWarning = `终态会话保存失败：${storageError}`;
      this.publish();
    }
  }

  private async waitForMountMotion(runGeneration: number): Promise<void> {
    for (let attempt: number = 0; attempt < 75; attempt++) {
      this.throwIfCancelled(runGeneration);
      const state: MountState = await this.deviceCoordinator.getMountClient().refreshState();
      this.throwIfCancelled(runGeneration);
      this.deviceCoordinator.applyExternalMountState(state);
      if (!state.slewing) return;
      await this.delay(1000);
    }
    throw new Error('GOTO 超过 75 秒仍未完成，已禁止触发快门');
  }

  private async enhanceStack(sourceUrl: string, runGeneration: number): Promise<EnhancementTask> {
    this.throwIfCancelled(runGeneration);
    this.aiStatus = '正在上传';
    this.taskStage = '正在把本地堆栈提交到受约束增强服务';
    this.taskProgress = 94;
    this.publish();
    let task: EnhancementTask = await this.aiClient.create(sourceUrl, 0.65);
    for (let attempt: number = 0; attempt < 900; attempt++) {
      this.throwIfCancelled(runGeneration);
      if (task.status === TaskStatus.SUCCEEDED) {
        if (task.resultFileUrl.length === 0) throw new Error('云端任务成功但没有返回结果文件');
        this.aiStatus = '增强完成';
        this.publish();
        return task;
      }
      if (task.status === TaskStatus.FAILED || task.status === TaskStatus.CANCELLED) {
        throw new Error(task.errorMessage.length > 0 ? task.errorMessage : '云端增强任务未成功');
      }
      this.aiStatus = task.status === TaskStatus.PENDING ? '云端排队中' : '云端处理中';
      this.publish();
      await this.delay(1000);
      this.throwIfCancelled(runGeneration);
      task = await this.aiClient.get(task.id);
    }
    throw new Error('云端增强超过 15 分钟仍未完成');
  }

  private async buildResumeState(session: TaskSession): Promise<CaptureWorkflowResumeState> {
    const files: GatewayFile[] = [];
    const seen: Set<string> = new Set<string>();
    for (let taskIndex: number = 0; taskIndex < session.gatewayTaskIds.length; taskIndex++) {
      const taskFiles: GatewayFile[] =
        await this.deviceCoordinator.getGatewayClient().listFiles(session.gatewayTaskIds[taskIndex], 20);
      for (let fileIndex: number = 0; fileIndex < taskFiles.length; fileIndex++) {
        const file: GatewayFile = taskFiles[fileIndex];
        if (!seen.has(file.id)) {
          files.push(file);
          seen.add(file.id);
        }
      }
    }
    return {
      completedFrames: session.completedFrames,
      captureFiles: files,
      jpegFileIds: session.jpegFileIds.slice(),
      rawFileIds: session.rawFileIds.slice(),
      plateSolveCount: session.plateSolveCount,
      correctionCount: session.correctionCount,
      warnings: session.warnings.slice()
    };
  }

  private sessionTarget(session: TaskSession): CelestialObject {
    const catalogTarget: CelestialObject | undefined = CelestialCatalog.getById(session.target.id);
    if (catalogTarget !== undefined) return catalogTarget;
    return {
      id: session.target.id,
      type: session.target.type,
      nameZh: session.target.name,
      nameEn: session.target.designation,
      designation: session.target.designation,
      constellation: '',
      coordinate: session.target.coordinate,
      description: '从冻结任务会话恢复的目标',
      tags: [session.target.name, session.target.designation],
      precision: session.target.precision,
      gotoAllowed: session.target.gotoAllowed,
      recommendedFor18mm: true
    };
  }

  private appendGatewayProducts(session: TaskSession, files: GatewayFile[]): void {
    for (let index: number = 0; index < files.length; index++) {
      this.appendGatewayProduct(session, files[index]);
    }
  }

  private appendGatewayProduct(session: TaskSession, file: GatewayFile): void {
    let exists: boolean = false;
    for (let index: number = 0; index < session.products.length; index++) {
      if (session.products[index].downloadUrl === file.downloadUrl) {
        exists = true;
        break;
      }
    }
    if (!exists) {
      session.products.push({
        kind: file.kind,
        fileName: file.name,
        downloadUrl: file.downloadUrl,
        createdAtMs: file.createdAtMs
      });
    }
    const lowerName: string = file.name.toLowerCase();
    if ((file.mimeType.toLowerCase() === 'image/jpeg' || lowerName.endsWith('.jpg') ||
      lowerName.endsWith('.jpeg')) && !session.jpegFileIds.includes(file.id)) {
      session.jpegFileIds.push(file.id);
    }
    if ((file.kind === 'raw' || lowerName.endsWith('.cr3')) && !session.rawFileIds.includes(file.id)) {
      session.rawFileIds.push(file.id);
    }
  }

  private mergeStrings(left: string[], right: string[]): string[] {
    const result: string[] = left.slice();
    for (let index: number = 0; index < right.length; index++) {
      if (!result.includes(right[index])) result.push(right[index]);
    }
    return result;
  }

  private startPolling(): void {
    this.clearPolling();
    this.taskPollTimer = setInterval(() => { this.refreshActiveSession(); }, 2000);
  }

  private throwIfCancelled(runGeneration: number): void {
    if (runGeneration !== this.captureRunGeneration) throw new Error('拍摄流程已由用户取消或急停');
  }

  private allowRealHardwareAction(actionName: string): boolean {
    if (ObservationRunModePolicy.allowsHardwareAccess(this.runModeProvider())) return true;
    this.report(`演练模式已阻止“${actionName}”；未访问任何真实设备`);
    return false;
  }

  private mapTaskStatus(status: SessionStatus): TaskStatus {
    if (status === SessionStatus.SUCCEEDED) return TaskStatus.SUCCEEDED;
    if (status === SessionStatus.FAILED || status === SessionStatus.INTERRUPTED) return TaskStatus.FAILED;
    if (status === SessionStatus.CANCELLED) return TaskStatus.CANCELLED;
    if (status === SessionStatus.PREPARING || status === SessionStatus.RUNNING) {
      return TaskStatus.RUNNING;
    }
    return TaskStatus.PENDING;
  }

  private delay(milliseconds: number): Promise<void> {
    return new Promise<void>((resolve: () => void) => { setTimeout(resolve, milliseconds); });
  }

  private clamp(value: number, minimum: number, maximum: number): number {
    return Math.max(minimum, Math.min(maximum, value));
  }

  private report(message: string): void {
    this.messageListener(message);
    this.publish();
  }

  private publish(): void {
    this.stateListener(this.getState());
  }
}
