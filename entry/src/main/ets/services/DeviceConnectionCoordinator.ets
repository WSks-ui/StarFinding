import { common } from '@kit.AbilityKit';
import {
  CameraCapabilities,
  CameraState,
  ConnectionState,
  DevicePairingPreview,
  DevicePairingScanResult,
  DevicePairingScanState,
  DevicePairingValidationResult,
  DigitalTwinPhase,
  DigitalTwinSnapshot,
  GatewayEndpointConfig,
  GatewayHealth,
  MountState,
  ObserverState,
  ObservationRunMode,
  TrackingMode
} from '../models';
import {
  DeviceConnectionSettings,
  DeviceConnectionSettingsStore
} from './DeviceConnectionSettingsStore';
import { DevicePairingScanner } from './DevicePairingScanner';
import { DevicePairingService } from './DevicePairingService';
import { ObservationRunModePolicy } from './ObservationRunModePolicy';
import {
  ManualSlewDirection,
  ManualSlewRate,
  OnStepLX200Client
} from './OnStepLX200Client';
import { RaspberryPiClient } from './RaspberryPiClient';

export interface DeviceConnectionCoordinatorState {
  mountConnection: ConnectionState;
  gatewayServiceConnection: ConnectionState;
  gatewayConnection: ConnectionState;
  mountHomed: boolean;
  mountCoordinatesTopocentric: boolean;
  locationSynced: boolean;
  tracking: boolean;
  manualSlewDirection: ManualSlewDirection;
  manualSlewDeadlineAtMs: number;
  operationBusy: boolean;
  mountRaHours: number;
  mountDecDegrees: number;
  mountSlewing: boolean;
  mountUpdatedAtMs: number;
  gatewayUpdatedAtMs: number;
  mountDetail: string;
  gatewayDetail: string;
  connectionSettingsOpen: boolean;
  mountHostInput: string;
  mountPortInput: string;
  gatewayHostInput: string;
  gatewayPortInput: string;
  pairingBusy: boolean;
  pairingPreview?: DevicePairingPreview;
  gatewayServiceVersion: string;
  deviceOperationMessage: string;
  cameraCapabilities?: CameraCapabilities;
}

export type DeviceConnectionStateListener = (state: DeviceConnectionCoordinatorState) => void;
export type DeviceConnectionMessageListener = (message: string) => void;
export type DeviceRunModeProvider = () => ObservationRunMode;
export type DeviceTaskActiveProvider = () => boolean;

/**
 * 真实设备连接协调器。
 *
 * Socket/HTTP 客户端、地址存储、扫码确认、连接状态与轮询定时器都由同一对象持有。
 * 页面只提交明确事件并消费状态快照，不能再分别修改“连接、回零、同步、跟踪”证明。
 */
export class DeviceConnectionCoordinator {
  /** 比赛演示只允许短按点动；持续运动必须由专业控制器和物理限位承担。 */
  static readonly MANUAL_SLEW_LIMIT_MS: number = 3000;
  private readonly stateListener: DeviceConnectionStateListener;
  private readonly messageListener: DeviceConnectionMessageListener;
  private readonly runModeProvider: DeviceRunModeProvider;
  private readonly taskActiveProvider: DeviceTaskActiveProvider;
  private readonly mountClient: OnStepLX200Client = new OnStepLX200Client();
  private readonly gatewayClient: RaspberryPiClient = new RaspberryPiClient();
  private readonly pairingScanner: DevicePairingScanner = new DevicePairingScanner();

  private mountConnection: ConnectionState = ConnectionState.DISCONNECTED;
  private gatewayServiceConnection: ConnectionState = ConnectionState.DISCONNECTED;
  private gatewayConnection: ConnectionState = ConnectionState.DISCONNECTED;
  private mountHomed: boolean = false;
  private mountCoordinatesTopocentric: boolean = false;
  private locationSynced: boolean = false;
  private tracking: boolean = false;
  private manualSlewDirection: ManualSlewDirection = ManualSlewDirection.NONE;
  private manualSlewDeadlineAtMs: number = 0;
  private manualSlewTimer: number = -1;
  private manualSlewGeneration: number = 0;
  private operationBusy: boolean = false;
  private mountRaHours: number = 0;
  private mountDecDegrees: number = 0;
  private mountSlewing: boolean = false;
  private mountUpdatedAtMs: number = 0;
  private gatewayUpdatedAtMs: number = 0;
  private mountDetail: string = '10.42.0.20:9999';
  private gatewayDetail: string = '10.42.0.1:8000';
  private connectionSettingsOpen: boolean = false;
  private mountHostInput: string = '10.42.0.20';
  private mountPortInput: string = '9999';
  private gatewayHostInput: string = '10.42.0.1';
  private gatewayPortInput: string = '8000';
  private pairingBusy: boolean = false;
  private pairingPreview: DevicePairingPreview | undefined = undefined;
  private gatewayServiceVersion: string = '';
  private deviceOperationMessage: string = '';
  private cameraCapabilities: CameraCapabilities | undefined = undefined;
  private settingsStore: DeviceConnectionSettingsStore | undefined = undefined;
  private settingsLoading: boolean = false;
  private settings: DeviceConnectionSettings = DeviceConnectionSettingsStore.defaults();
  private mountPollTimer: number = -1;
  private gatewayPollTimer: number = -1;

  constructor(stateListener: DeviceConnectionStateListener,
    messageListener: DeviceConnectionMessageListener, runModeProvider: DeviceRunModeProvider,
    taskActiveProvider: DeviceTaskActiveProvider) {
    this.stateListener = stateListener;
    this.messageListener = messageListener;
    this.runModeProvider = runModeProvider;
    this.taskActiveProvider = taskActiveProvider;
    this.applySettings(this.settings);
  }

  getMountClient(): OnStepLX200Client {
    return this.mountClient;
  }

  getGatewayClient(): RaspberryPiClient {
    return this.gatewayClient;
  }

  getCameraCapabilities(): CameraCapabilities | undefined {
    return this.cameraCapabilities;
  }

  getState(): DeviceConnectionCoordinatorState {
    return {
      mountConnection: this.mountConnection,
      gatewayServiceConnection: this.gatewayServiceConnection,
      gatewayConnection: this.gatewayConnection,
      mountHomed: this.mountHomed,
      mountCoordinatesTopocentric: this.mountCoordinatesTopocentric,
      locationSynced: this.locationSynced,
      tracking: this.tracking,
      manualSlewDirection: this.manualSlewDirection,
      manualSlewDeadlineAtMs: this.manualSlewDeadlineAtMs,
      operationBusy: this.operationBusy,
      mountRaHours: this.mountRaHours,
      mountDecDegrees: this.mountDecDegrees,
      mountSlewing: this.mountSlewing,
      mountUpdatedAtMs: this.mountUpdatedAtMs,
      gatewayUpdatedAtMs: this.gatewayUpdatedAtMs,
      mountDetail: this.mountDetail,
      gatewayDetail: this.gatewayDetail,
      connectionSettingsOpen: this.connectionSettingsOpen,
      mountHostInput: this.mountHostInput,
      mountPortInput: this.mountPortInput,
      gatewayHostInput: this.gatewayHostInput,
      gatewayPortInput: this.gatewayPortInput,
      pairingBusy: this.pairingBusy,
      pairingPreview: this.pairingPreview,
      gatewayServiceVersion: this.gatewayServiceVersion,
      deviceOperationMessage: this.deviceOperationMessage,
      cameraCapabilities: this.cameraCapabilities
    };
  }

  async initialize(context: common.Context | undefined): Promise<void> {
    if (this.settingsStore !== undefined || this.settingsLoading) return;
    this.settingsLoading = true;
    try {
      if (context === undefined) throw new Error('无法取得设备地址存储上下文');
      const store: DeviceConnectionSettingsStore = new DeviceConnectionSettingsStore(context);
      const savedSettings: DeviceConnectionSettings = await store.initialize();
      this.settingsStore = store;
      this.applySettings(savedSettings);
    } catch (error) {
      // Preferences 不可用时保留安全默认地址，但绝不因为恢复地址自动连接硬件。
      this.report(`设备地址存储不可用，已使用默认地址：${error}`);
    } finally {
      this.settingsLoading = false;
      this.publish();
    }
  }

  connectionSettingsLocked(): boolean {
    if (!ObservationRunModePolicy.allowsHardwareAccess(this.runModeProvider())) return true;
    const mountBusy: boolean = this.mountConnection === ConnectionState.CONNECTED ||
      this.mountConnection === ConnectionState.CONNECTING;
    const gatewayBusy: boolean = this.gatewayServiceConnection === ConnectionState.CONNECTED ||
      this.gatewayServiceConnection === ConnectionState.CONNECTING;
    return mountBusy || gatewayBusy || this.operationBusy || this.taskActiveProvider();
  }

  toggleConnectionSettings(): void {
    if (this.connectionSettingsLocked()) {
      this.report('请先断开设备并结束活动会话，再修改网络地址');
      return;
    }
    this.connectionSettingsOpen = !this.connectionSettingsOpen;
    this.publish();
  }

  setMountHostInput(value: string): void {
    this.mountHostInput = value;
    this.publish();
  }

  setMountPortInput(value: string): void {
    this.mountPortInput = value;
    this.publish();
  }

  setGatewayHostInput(value: string): void {
    this.gatewayHostInput = value;
    this.publish();
  }

  setGatewayPortInput(value: string): void {
    this.gatewayPortInput = value;
    this.publish();
  }

  restoreDefaults(): void {
    if (this.connectionSettingsLocked()) {
      this.report('设备连接中，不能修改网络地址');
      return;
    }
    const defaults: DeviceConnectionSettings = DeviceConnectionSettingsStore.defaults();
    // 恢复默认值只影响编辑快照，必须再次保存才会更新客户端终点。
    this.mountHostInput = defaults.mountHost;
    this.mountPortInput = defaults.mountPort.toString();
    this.gatewayHostInput = defaults.gatewayHost;
    this.gatewayPortInput = defaults.gatewayPort.toString();
    this.report('已回填 StarScope 默认地址；保存后才会应用');
  }

  async scanPairingCode(context: common.Context | undefined, scanKitAvailable: boolean): Promise<void> {
    if (!this.allowRealHardwareAction('扫描并应用真实设备配置')) return;
    if (this.connectionSettingsLocked()) {
      this.report('请先断开设备并结束活动会话，再扫描设备码');
      return;
    }
    if (!scanKitAvailable) {
      this.report('当前设备不支持 Scan Kit，请使用手动地址配置');
      return;
    }
    if (this.pairingBusy) return;
    if (context === undefined) {
      this.report('无法取得扫码页面上下文，请使用手动地址配置');
      return;
    }
    this.pairingBusy = true;
    this.publish();
    try {
      const scanResult: DevicePairingScanResult = await this.pairingScanner.scan(context);
      if (scanResult.state !== DevicePairingScanState.SUCCESS) {
        if (scanResult.message.length > 0) this.report(scanResult.message);
        return;
      }
      const validation: DevicePairingValidationResult = DevicePairingService.validateCode(
        scanResult.originalValue, this.settings, Date.now());
      if (!validation.success || validation.preview === undefined) {
        this.pairingPreview = undefined;
        this.report(`设备码未通过安全校验：${validation.message}`);
        return;
      }
      this.pairingPreview = validation.preview;
      this.report('设备码校验通过；确认保存前不会修改地址或连接硬件');
    } finally {
      this.pairingBusy = false;
      this.publish();
    }
  }

  cancelPairing(): void {
    this.pairingPreview = undefined;
    this.report('已取消设备码导入，当前连接配置保持不变');
  }

  async confirmPairing(context: common.Context | undefined): Promise<void> {
    if (!this.allowRealHardwareAction('保存真实设备配置')) return;
    const preview: DevicePairingPreview | undefined = this.pairingPreview;
    if (preview === undefined || this.pairingBusy) return;
    if (this.connectionSettingsLocked()) {
      this.report('设备连接或会话进行中，不能应用扫码配置');
      return;
    }
    this.pairingBusy = true;
    this.publish();
    try {
      if (this.settingsStore === undefined) await this.initialize(context);
      const store: DeviceConnectionSettingsStore | undefined = this.settingsStore;
      if (store === undefined) throw new Error('设备地址存储尚未准备好，请稍后重试');
      const next: DeviceConnectionSettings = new DeviceConnectionSettings(
        preview.configuration.mountHost, preview.configuration.mountPort,
        preview.configuration.gatewayHost, preview.configuration.gatewayPort);
      await store.save(next);
      this.applySettings(next);
      this.pairingPreview = undefined;
      this.connectionSettingsOpen = false;
      this.report(`已保存 ${preview.deviceName} 配置；请手动执行连接检测`);
    } catch (error) {
      this.report(`扫码配置未保存：${error}`);
    } finally {
      this.pairingBusy = false;
      this.publish();
    }
  }

  async saveSettings(context: common.Context | undefined): Promise<void> {
    if (!this.allowRealHardwareAction('保存真实设备地址')) return;
    if (this.connectionSettingsLocked()) {
      this.report('设备连接中，不能修改网络地址');
      return;
    }
    this.operationBusy = true;
    this.publish();
    try {
      const next: DeviceConnectionSettings = DeviceConnectionSettingsStore.createFromText(
        this.mountHostInput, this.mountPortInput, this.gatewayHostInput, this.gatewayPortInput);
      if (this.settingsStore === undefined) await this.initialize(context);
      const store: DeviceConnectionSettingsStore | undefined = this.settingsStore;
      if (store === undefined) throw new Error('设备地址存储尚未准备好，请稍后重试');
      await store.save(next);
      this.applySettings(next);
      this.connectionSettingsOpen = false;
      this.report(`已应用赤道仪 ${this.mountEndpointText()}，网关 ${this.gatewayEndpointText()}；请手动执行连接检测`);
    } catch (error) {
      this.report(`设备地址未保存：${error}`);
    } finally {
      this.operationBusy = false;
      this.publish();
    }
  }

  async toggleMountConnection(): Promise<void> {
    if (!this.allowRealHardwareAction('连接赤道仪') || this.operationBusy) return;
    this.operationBusy = true;
    this.publish();
    try {
      if (this.mountConnection === ConnectionState.CONNECTED) {
        if (this.manualSlewDirection !== ManualSlewDirection.NONE) {
          await this.stopManualSlew('连接断开前已停止点动');
        }
        await this.mountClient.disconnect();
        this.clearMountPolling();
        this.resetMountState(ConnectionState.DISCONNECTED);
        this.report('赤道仪已断开');
      } else {
        this.mountConnection = ConnectionState.CONNECTING;
        this.report(`正在连接 ${this.mountEndpointText()} 并执行坐标模式自检`);
        await this.mountClient.connect(this.settings.mountHost, this.settings.mountPort);
        this.mountCoordinatesTopocentric = this.mountClient.isCoordinateModeCompatible();
        this.applyMountState(await this.mountClient.refreshState());
        this.startMountPolling();
        this.report(this.mountCoordinatesTopocentric ?
          'OnStepX 已连接并确认 TOPOCENTRIC(1)；自动运动前请先回零' :
          `OnStepX 已连接，但 :GXEE# 返回 ${this.mountClient.getCoordinateModeResponse() || '空值'}；GOTO/SYNC 已锁定`);
      }
    } catch (error) {
      this.clearMountPolling();
      await this.mountClient.disconnect();
      this.resetMountState(ConnectionState.ERROR);
      this.report(`赤道仪连接失败：${error}`);
    } finally {
      this.operationBusy = false;
      this.publish();
    }
  }

  async toggleGatewayConnection(): Promise<void> {
    if (!this.allowRealHardwareAction('连接相机网关') || this.operationBusy) return;
    if (this.gatewayServiceConnection === ConnectionState.CONNECTED) {
      this.clearGatewayPolling();
      this.gatewayServiceConnection = ConnectionState.DISCONNECTED;
      this.gatewayConnection = ConnectionState.DISCONNECTED;
      this.cameraCapabilities = undefined;
      this.gatewayDetail = this.gatewayEndpointText();
      this.gatewayServiceVersion = '';
      this.gatewayUpdatedAtMs = 0;
      this.report('已停止相机网关与 EOS R7 状态检测');
      return;
    }
    this.operationBusy = true;
    this.gatewayServiceConnection = ConnectionState.CONNECTING;
    this.gatewayConnection = ConnectionState.DISCONNECTED;
    this.report(`正在检测 ${this.gatewayEndpointText()} 相机网关`);
    try {
      const health: GatewayHealth = await this.gatewayClient.health();
      if (!health.online) throw new Error('网关健康检查未通过');
      this.gatewayServiceConnection = ConnectionState.CONNECTED;
      this.gatewayServiceVersion = health.serviceVersion;
      const cameraState: CameraState = await this.gatewayClient.cameraStatus();
      this.applyGatewayCameraState(cameraState);
      if (cameraState.connection === ConnectionState.CONNECTED ||
        cameraState.connection === ConnectionState.SIMULATED) {
        this.cameraCapabilities = await this.gatewayClient.cameraCapabilities();
      } else {
        this.cameraCapabilities = undefined;
      }
      this.startGatewayPolling();
      if (cameraState.connection === ConnectionState.SIMULATED) {
        this.report('网关在线，但正在使用模拟相机；真实拍摄保持禁用');
      } else if (cameraState.connection === ConnectionState.CONNECTED) {
        this.report('相机网关在线并检测到真实 EOS R7');
      } else {
        this.report('相机网关在线，但尚未检测到 EOS R7 USB 连接');
      }
    } catch (error) {
      this.clearGatewayPolling();
      this.gatewayServiceConnection = ConnectionState.ERROR;
      this.gatewayConnection = ConnectionState.DISCONNECTED;
      this.cameraCapabilities = undefined;
      this.gatewayDetail = this.gatewayEndpointText();
      this.gatewayServiceVersion = '';
      this.gatewayUpdatedAtMs = 0;
      this.report(`相机网关检测失败：${error}`);
    } finally {
      this.operationBusy = false;
      this.publish();
    }
  }

  async homeMount(): Promise<void> {
    if (!this.allowRealHardwareAction('赤道仪回零') || this.operationBusy) return;
    if (this.manualSlewDirection !== ManualSlewDirection.NONE) {
      this.report('请先松开方向键并确认点动停止，再执行回零');
      return;
    }
    if (this.mountConnection !== ConnectionState.CONNECTED || !this.mountCoordinatesTopocentric) {
      this.report('请先连接赤道仪并通过 TOPOCENTRIC 坐标模式自检');
      return;
    }
    this.operationBusy = true;
    this.mountHomed = false;
    this.publish();
    try {
      await this.mountClient.home();
      this.report('两轴正在寻找常闭原点开关；完成后状态将自动更新');
    } catch (error) {
      this.report(`回零失败：${error}`);
    } finally {
      this.operationBusy = false;
      this.publish();
    }
  }

  async syncObserver(observer: ObserverState | undefined, simulatedTimeBlocked: boolean): Promise<void> {
    if (!this.allowRealHardwareAction('同步地点和时间') || this.operationBusy || observer === undefined) return;
    if (this.manualSlewDirection !== ManualSlewDirection.NONE) {
      this.report('手动点动期间不能同步地点和时间');
      return;
    }
    if (this.mountConnection !== ConnectionState.CONNECTED || !this.mountCoordinatesTopocentric) {
      this.report('赤道仪尚未完成连接自检，不能同步地点和时间');
      return;
    }
    if (simulatedTimeBlocked) {
      this.report('模拟时间只用于浏览和规划，已阻止同步设备时间');
      return;
    }
    this.operationBusy = true;
    this.publish();
    try {
      const current: ObserverState = {
        latitudeDegrees: observer.latitudeDegrees,
        longitudeDegrees: observer.longitudeDegrees,
        elevationMeters: observer.elevationMeters,
        timestampMs: Date.now()
      };
      await this.mountClient.setObserver(current, new Date().getTimezoneOffset() / 60.0);
      this.locationSynced = true;
      this.report('系统定位、本机日期和时间已同步到 OnStepX');
    } catch (error) {
      this.locationSynced = false;
      this.report(`位置时间同步失败：${error}`);
    } finally {
      this.operationBusy = false;
      this.publish();
    }
  }

  async toggleTracking(): Promise<void> {
    if (!this.allowRealHardwareAction('控制恒星时跟踪') || this.operationBusy) return;
    if (this.manualSlewDirection !== ManualSlewDirection.NONE) {
      this.report('请先松开方向键并确认点动停止，再控制跟踪');
      return;
    }
    if (this.mountConnection !== ConnectionState.CONNECTED || !this.mountCoordinatesTopocentric ||
      !this.mountHomed || !this.locationSynced) {
      this.report('完成连接自检、两轴回零和地点时间同步后才能控制跟踪');
      return;
    }
    this.operationBusy = true;
    this.publish();
    try {
      if (this.tracking) {
        await this.mountClient.stopTracking();
        this.report('恒星时跟踪已停止');
      } else {
        await this.mountClient.startTracking(TrackingMode.SIDEREAL);
        this.report('恒星时跟踪已启动');
      }
      await this.refreshMountState();
    } catch (error) {
      this.report(`跟踪控制失败：${error}`);
    } finally {
      this.operationBusy = false;
      this.publish();
    }
  }

  async parkMount(): Promise<void> {
    if (!this.allowRealHardwareAction('停放赤道仪') || this.operationBusy) return;
    if (this.manualSlewDirection !== ManualSlewDirection.NONE) {
      this.report('请先松开方向键并确认点动停止，再执行停放');
      return;
    }
    if (this.mountConnection !== ConnectionState.CONNECTED || !this.mountHomed) {
      this.report('赤道仪连接并完成回零后才能执行停放');
      return;
    }
    this.operationBusy = true;
    this.publish();
    try {
      await this.mountClient.park();
      this.tracking = false;
      this.report('赤道仪正在停放，请观察机械运动和物理限位');
    } catch (error) {
      this.report(`停放失败：${error}`);
    } finally {
      this.operationBusy = false;
      this.publish();
    }
  }

  startPolling(): void {
    if (this.mountConnection === ConnectionState.CONNECTED) this.startMountPolling();
    if (this.gatewayServiceConnection === ConnectionState.CONNECTED) this.startGatewayPolling();
  }

  stopPolling(): void {
    this.clearMountPolling();
    this.clearGatewayPolling();
    if (this.manualSlewDirection !== ManualSlewDirection.NONE) {
      // 页面进入后台时 ArkUI 可能收不到 TouchType.Up，必须主动补发停止。
      this.stopManualSlew('页面已离开，点动自动停止');
    }
  }

  /**
   * 启动按住式手动点动。先在本地建立方向事务，再发送单次合并命令；若松手回调先于
   * Socket Promise 返回，generation 会阻止迟到的启动结果重新点亮运动状态。
   */
  async startManualSlew(direction: ManualSlewDirection,
    rate: ManualSlewRate = ManualSlewRate.FINE): Promise<void> {
    if (!this.allowRealHardwareAction('手动点动赤道仪')) return;
    if (direction === ManualSlewDirection.NONE || this.operationBusy ||
      this.manualSlewDirection !== ManualSlewDirection.NONE) return;
    if (this.taskActiveProvider()) {
      this.report('活动任务进行中，手动点动已锁定');
      return;
    }
    if (this.mountConnection !== ConnectionState.CONNECTED || !this.mountCoordinatesTopocentric) {
      this.report('请先连接赤道仪并通过 TOPOCENTRIC 坐标模式自检');
      return;
    }
    if (!this.locationSynced) {
      this.report('请先同步地点和设备时间，再使用安全点动');
      return;
    }
    if (this.tracking) {
      this.report('请先停止恒星时跟踪，再使用安全点动');
      return;
    }
    if (this.mountSlewing) {
      this.report('赤道仪正在执行其他运动，手动点动已锁定');
      return;
    }

    const generation: number = ++this.manualSlewGeneration;
    this.clearManualSlewTimer();
    this.manualSlewDirection = direction;
    this.manualSlewDeadlineAtMs = Date.now() + DeviceConnectionCoordinator.MANUAL_SLEW_LIMIT_MS;
    this.operationBusy = true;
    this.publish();
    // 安全上限从手指按下开始计时，不能等待 Socket Promise 返回后才启动。
    this.manualSlewTimer = setTimeout(() => {
      this.stopManualSlew('已达到 3 秒安全上限，点动自动停止');
    }, DeviceConnectionCoordinator.MANUAL_SLEW_LIMIT_MS);
    try {
      await this.mountClient.startManualSlew(direction, rate);
      if (generation !== this.manualSlewGeneration ||
        this.manualSlewDirection !== direction) {
        await this.mountClient.stopManualSlew(direction);
        return;
      }
      this.mountSlewing = true;
      this.report(`赤道仪正在向${this.manualSlewDirectionText(direction)}点动；松手立即停止`);
    } catch (error) {
      if (generation === this.manualSlewGeneration) {
        this.clearManualSlewTimer();
        this.manualSlewDirection = ManualSlewDirection.NONE;
        this.manualSlewDeadlineAtMs = 0;
        this.mountSlewing = false;
      }
      this.report(`手动点动未启动：${error}`);
    } finally {
      this.operationBusy = false;
      this.publish();
    }
  }

  /** 松手、触摸取消、超时、页面离开和断开连接统一进入这一停止路径。 */
  async stopManualSlew(reason: string = '已松开方向键，点动停止'): Promise<void> {
    const direction: ManualSlewDirection = this.manualSlewDirection;
    const wasActive: boolean = direction !== ManualSlewDirection.NONE;
    const shouldSendStop: boolean = wasActive || this.mountConnection === ConnectionState.CONNECTED;
    this.manualSlewGeneration++;
    this.clearManualSlewTimer();
    this.manualSlewDirection = ManualSlewDirection.NONE;
    this.manualSlewDeadlineAtMs = 0;
    this.mountSlewing = false;
    this.publish();
    if (!shouldSendStop) return;
    try {
      await this.mountClient.stopManualSlew(direction);
      this.report(reason);
    } catch (error) {
      // 软件没有收到停止写入确认时，保持“可能仍在运动”的保守状态并允许再次按立即停止。
      this.mountSlewing = true;
      this.publish();
      this.report(`点动停止命令发送失败，请立即使用物理急停：${error}`);
    }
  }

  markLocationUnsynced(): void {
    this.locationSynced = false;
    this.publish();
  }

  markLocationSynced(): void {
    this.locationSynced = true;
    this.publish();
  }

  markTrackingState(tracking: boolean): void {
    this.tracking = tracking;
    if (!tracking) this.mountSlewing = false;
    this.publish();
  }

  reportExternalMessage(message: string): void {
    this.report(message);
  }

  applySimulationSnapshot(snapshot: DigitalTwinSnapshot): void {
    this.clearManualSlewState();
    this.mountConnection = snapshot.mount.connection;
    this.gatewayServiceConnection = ConnectionState.SIMULATED;
    this.gatewayConnection = snapshot.camera.connection;
    this.mountHomed = snapshot.mount.homed;
    this.mountCoordinatesTopocentric = snapshot.phase !== DigitalTwinPhase.DEVICE_DISCOVERY;
    this.locationSynced = snapshot.phase !== DigitalTwinPhase.DEVICE_DISCOVERY &&
      snapshot.phase !== DigitalTwinPhase.CAMERA_PREFLIGHT && snapshot.phase !== DigitalTwinPhase.GOTO;
    this.tracking = snapshot.mount.trackingMode !== TrackingMode.STOPPED &&
      snapshot.mount.trackingMode !== TrackingMode.UNKNOWN;
    this.mountSlewing = snapshot.mount.slewing;
    this.mountRaHours = snapshot.mount.rightAscensionHours;
    this.mountDecDegrees = snapshot.mount.declinationDegrees;
    this.mountUpdatedAtMs = snapshot.mount.updatedAtMs;
    this.gatewayUpdatedAtMs = snapshot.camera.updatedAtMs;
    this.mountDetail = '数字孪生脚本 · 未连接 OnStepX';
    this.gatewayDetail = `${snapshot.camera.cameraModel} · 未访问 Linux 网关`;
    this.report(`${snapshot.note}；${snapshot.warning}`);
  }

  resetAfterSimulation(): void {
    this.stopPolling();
    this.clearManualSlewState();
    this.resetMountState(ConnectionState.DISCONNECTED);
    this.gatewayServiceConnection = ConnectionState.DISCONNECTED;
    this.gatewayConnection = ConnectionState.DISCONNECTED;
    this.gatewayUpdatedAtMs = 0;
    this.gatewayServiceVersion = '';
    this.mountDetail = this.mountEndpointText();
    this.gatewayDetail = this.gatewayEndpointText();
    this.publish();
  }

  async refreshMountState(): Promise<void> {
    if (!ObservationRunModePolicy.allowsHardwareAccess(this.runModeProvider()) ||
      this.mountConnection !== ConnectionState.CONNECTED) return;
    try {
      this.applyMountState(await this.mountClient.refreshState());
      this.publish();
    } catch (error) {
      this.clearMountPolling();
      await this.mountClient.disconnect();
      this.resetMountState(ConnectionState.ERROR);
      this.report(`赤道仪连接已中断，安全状态已撤销：${error}`);
    }
  }

  /** 工作流已经读取到状态时直接提交，避免为了刷新 UI 再发送一次 LX200 请求。 */
  applyExternalMountState(state: MountState): void {
    this.applyMountState(state);
    this.publish();
  }

  private applySettings(settings: DeviceConnectionSettings): void {
    this.settings = DeviceConnectionSettingsStore.copy(settings);
    this.mountHostInput = this.settings.mountHost;
    this.mountPortInput = this.settings.mountPort.toString();
    this.gatewayHostInput = this.settings.gatewayHost;
    this.gatewayPortInput = this.settings.gatewayPort.toString();
    this.mountDetail = this.mountEndpointText();
    this.gatewayDetail = this.gatewayEndpointText();
    const endpoint: GatewayEndpointConfig = {
      baseUrl: `http://${this.settings.gatewayHost}:${this.settings.gatewayPort}`,
      requestTimeoutMs: 5000,
      readTimeoutMs: 30000
    };
    this.gatewayClient.setEndpoint(endpoint);
  }

  private startMountPolling(): void {
    if (!ObservationRunModePolicy.allowsHardwareAccess(this.runModeProvider())) return;
    this.clearMountPolling();
    this.mountPollTimer = setInterval(() => { this.refreshMountState(); }, 2000);
  }

  private clearMountPolling(): void {
    if (this.mountPollTimer >= 0) {
      clearInterval(this.mountPollTimer);
      this.mountPollTimer = -1;
    }
  }

  private startGatewayPolling(): void {
    if (!ObservationRunModePolicy.allowsHardwareAccess(this.runModeProvider())) return;
    this.clearGatewayPolling();
    this.gatewayPollTimer = setInterval(() => { this.pollGatewayState(); }, 3000);
  }

  private clearGatewayPolling(): void {
    if (this.gatewayPollTimer >= 0) {
      clearInterval(this.gatewayPollTimer);
      this.gatewayPollTimer = -1;
    }
  }

  private async pollGatewayState(): Promise<void> {
    if (!ObservationRunModePolicy.allowsHardwareAccess(this.runModeProvider()) ||
      this.gatewayServiceConnection !== ConnectionState.CONNECTED) return;
    try {
      const previousConnection: ConnectionState = this.gatewayConnection;
      const cameraState: CameraState = await this.gatewayClient.cameraStatus();
      this.applyGatewayCameraState(cameraState);
      if (this.cameraCapabilities === undefined &&
        (cameraState.connection === ConnectionState.CONNECTED ||
          cameraState.connection === ConnectionState.SIMULATED)) {
        this.cameraCapabilities = await this.gatewayClient.cameraCapabilities();
      }
      if (previousConnection !== cameraState.connection) {
        if (cameraState.connection === ConnectionState.CONNECTED) {
          this.report('已检测到真实 EOS R7，拍摄功能可以进行安全检查');
        } else if (cameraState.connection === ConnectionState.SIMULATED) {
          this.report('检测到模拟相机，真实拍摄保持禁用');
        } else {
          this.cameraCapabilities = undefined;
          this.report('EOS R7 USB 已断开，新的拍摄任务已禁用');
        }
      }
      this.publish();
    } catch (error) {
      this.clearGatewayPolling();
      this.gatewayServiceConnection = ConnectionState.ERROR;
      this.gatewayConnection = ConnectionState.DISCONNECTED;
      this.cameraCapabilities = undefined;
      this.gatewayDetail = this.gatewayEndpointText();
      this.gatewayServiceVersion = '';
      this.gatewayUpdatedAtMs = 0;
      this.report(`相机网关连接已中断：${error}`);
    }
  }

  private applyMountState(state: MountState): void {
    this.mountConnection = state.connection;
    this.mountRaHours = state.rightAscensionHours;
    this.mountDecDegrees = state.declinationDegrees;
    this.mountSlewing = this.manualSlewDirection !== ManualSlewDirection.NONE || state.slewing;
    this.mountUpdatedAtMs = state.updatedAtMs;
    // :GU# 的 H 仅表示当前处于机械零位；本连接周期内一旦确认过就保留回零证明。
    if (state.homed) this.mountHomed = true;
    this.tracking = state.trackingMode !== TrackingMode.STOPPED &&
      state.trackingMode !== TrackingMode.UNKNOWN;
  }

  private applyGatewayCameraState(state: CameraState): void {
    this.gatewayConnection = state.connection;
    this.gatewayUpdatedAtMs = state.updatedAtMs;
    const serviceLabel: string = this.gatewayServiceVersion.length > 0 ?
      this.gatewayServiceVersion : 'StarFinding Gateway';
    const deviceDetail: string = state.cameraModel.length > 0 ?
      `${state.cameraModel} · ${serviceLabel}` : serviceLabel;
    this.gatewayDetail = `${this.gatewayEndpointText()} · ${deviceDetail}`;
  }

  private resetMountState(connection: ConnectionState): void {
    this.clearManualSlewState();
    this.mountConnection = connection;
    this.mountHomed = false;
    this.mountCoordinatesTopocentric = false;
    this.locationSynced = false;
    this.tracking = false;
    this.mountSlewing = false;
    this.mountRaHours = 0;
    this.mountDecDegrees = 0;
    this.mountUpdatedAtMs = 0;
  }

  private clearManualSlewTimer(): void {
    if (this.manualSlewTimer >= 0) {
      clearTimeout(this.manualSlewTimer);
      this.manualSlewTimer = -1;
    }
  }

  private clearManualSlewState(): void {
    this.manualSlewGeneration++;
    this.clearManualSlewTimer();
    this.manualSlewDirection = ManualSlewDirection.NONE;
    this.manualSlewDeadlineAtMs = 0;
  }

  private manualSlewDirectionText(direction: ManualSlewDirection): string {
    if (direction === ManualSlewDirection.NORTH) return '北';
    if (direction === ManualSlewDirection.SOUTH) return '南';
    if (direction === ManualSlewDirection.EAST) return '东';
    if (direction === ManualSlewDirection.WEST) return '西';
    return '未知方向';
  }

  private allowRealHardwareAction(actionName: string): boolean {
    if (ObservationRunModePolicy.allowsHardwareAccess(this.runModeProvider())) return true;
    this.report(`演练模式已阻止“${actionName}”；未访问任何真实设备`);
    return false;
  }

  private mountEndpointText(): string {
    return `${this.settings.mountHost}:${this.settings.mountPort}`;
  }

  private gatewayEndpointText(): string {
    return `${this.settings.gatewayHost}:${this.settings.gatewayPort}`;
  }

  private report(message: string): void {
    this.deviceOperationMessage = message;
    this.messageListener(message);
    this.publish();
  }

  private publish(): void {
    this.stateListener(this.getState());
  }
}
