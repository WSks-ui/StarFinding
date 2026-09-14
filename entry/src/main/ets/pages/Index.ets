import { common } from '@kit.AbilityKit';
import { FrameCallback } from '@kit.ArkUI';
import router from '@ohos.router';
import { ArSkyDome } from '../components/ArSkyDome';
import { AppScaffold } from '../components/AppScaffold';
import { DeviceCameraPreview } from '../components/DeviceCameraPreview';
import { DeviceWorkspace } from '../components/DeviceWorkspace';
import lazy { HuaweiArCameraView } from '../components/HuaweiArCameraView';
import { NormalSkyControls } from '../components/NormalSkyControls';
import { NormalSkyWorkspace } from '../components/NormalSkyWorkspace';
import { NormalSkyOrientationOverlay } from '../components/NormalSkyOrientationOverlay';
import { NormalSkyTimeControls } from '../components/NormalSkyTimeControls';
import { PlanningDrawer } from '../components/PlanningDrawer';
import { ResultsWorkspace } from '../components/ResultsWorkspace';
import { SkyWorkspace } from '../components/SkyWorkspace';
import { TaskWorkspace } from '../components/TaskWorkspace';
import { CelestialCatalog } from '../data';
import {
  ArCalibration,
  AppDestination,
  AppLayoutClass,
  AppMiniBarKind,
  AppMiniBarPresentation,
  AppWorkspaceLayout,
  CameraPreflightResult,
  CatalogPrecision,
  CelestialObject,
  CelestialType,
  ConnectionState,
  CaptureMode,
  CapturePlan,
  DevicePose,
  DevicePairingPreview,
  DigitalTwinListener,
  DigitalTwinPhase,
  DigitalTwinSnapshot,
  EquatorialCoordinate,
  GestureFrame,
  HandGesture,
  HorizontalCoordinate,
  HarmonyFeatureSnapshot,
  ImageFormat,
  LiveObservationState,
  NormalSkyScene,
  NormalSkyPlaybackSpeed,
  NormalSkyTimeMode,
  NormalSkyTimeState,
  NormalSkyViewState,
  NormalSkyViewport,
  ObservationNightPeriod,
  ObservationShareResult,
  ObservationRunMode,
  ObservationPlanningResult,
  ObserverState,
  OutingRecommendation,
  PlanningPageState,
  PlanningSnapshot,
  PlanningTargetSummary,
  ProjectedSkyObject,
  RefractionMode,
  ReplayAssetSource,
  SkyLayerVisibility,
  SkyGuideInsets,
  SkyMapOrientation,
  SkyMapSize,
  SolarSystemAppearance,
  TaskSession,
  TaskTargetSnapshot,
  TaskStatus,
  VisibilityStatus,
  WeatherDataStatus
} from '../models';
import { DEFAULT_SKY_LAYERS } from '../models/NormalSkyModels';
import { SessionStatus } from '../models/TaskSessionModels';
import { SkyGpuRendererPhase } from '../models/SkyRenderModels';
import {
  ArTrackingQuality,
  ArTrackingSource,
  Quaternion,
  SkyDomeFrame
} from '../models/ArSkyModels';
import type {
  HuaweiArFrameSnapshot,
  HuaweiArViewStatus
} from '../models/HuaweiArModels';
import { HuaweiArViewPhase } from '../models/HuaweiArModels';
import {
  AstronomyService,
  AppLayoutService,
  CameraHandFrameSource,
  DevicePoseService,
  DeviceConnectionCoordinator,
  DeviceConnectionCoordinatorState,
  DigitalTwinReplayService,
  EphemerisService,
  GestureInterpreter,
  HarmonyFeatureCapabilityService,
  HandFrameSourceState,
  HandFrameSourceStatus,
  HandInferenceBackend,
  HandLandmarkAnalyzer,
  HandLandmarkAnalyzerState,
  HandLandmarkAnalyzerStatus,
  HandLandmarkAnalysisResult,
  MindSporeLiteHandLandmarkAnalyzer,
  NormalSkyGestureUpdate,
  NormalSkyLayoutService,
  NormalSkyCatalogMetadata,
  NormalSkyCatalogService,
  NormalSkyProjectionService,
  NormalSkySceneService,
  NormalSkyTimeService,
  NormalSkyViewStateService,
  ObservationExecutionPolicy,
  ObservationShareService,
  ObservationRunModePolicy,
  PlanningCoordinator,
  PlanningCoordinatorState,
  PlanningPeriodService,
  PlanningSnapshotService,
  LiveObservationService,
  SimulationEntryDecision,
  SimulationEntryState,
  SkyBackdropMode,
  SkySurveyBackdropStatus,
  TaskSessionCoordinator,
  TaskSessionCoordinatorState,
  TaskSessionPresentationService,
  VisibleStar,
  VisibleStarCatalogMetadata,
  VisibleStarCatalogService,
  XiaoyiAgentPhase,
  XiaoyiAgentService,
  UnavailableHandLandmarkAnalyzer
} from '../services';
import { ArEngineCapabilityService } from '../services/ArEngineCapabilityService';
import { HuaweiArPoseAdapter } from '../services/HuaweiArPoseAdapter';
import { SkyDomeProjectionService } from '../services/SkyDomeProjectionService';
import { SkyDomeSceneService } from '../services/SkyDomeSceneService';
import { MotionTokens } from '../utils/MotionTokens';
import { NormalSkyInteractionController } from '../services/NormalSkyInteractionController';
import { NativeSkyRenderCoordinator } from '../services/NativeSkyRenderCoordinator';

/** 星图首屏只展示少量重点目标；详情、搜索和规划统一使用 CelestialCatalog 的规范 ID。 */
const FEATURED_TARGET_IDS: string[] = [
  'star-vega', 'star-altair', 'star-deneb', 'messier-31', 'messier-8', 'solar-moon'
];

/**
 * EntryAbility 在加载页面前写入共享上下文；只有该上下文存在时才创建真实离线模型。
 * 异常启动路径必须诚实降级为不可用分析器，不能生成占位关键点冒充识别结果。
 */
function createHandLandmarkAnalyzer(): HandLandmarkAnalyzer {
  const context: common.UIAbilityContext | undefined =
    AppStorage.get<common.UIAbilityContext>('uiAbilityContext');
  if (context === undefined) {
    return new UnavailableHandLandmarkAnalyzer('应用上下文未就绪，无法加载离线手势模型');
  }
  return new MindSporeLiteHandLandmarkAnalyzer(context);
}

function emptyNormalSkyScene(): NormalSkyScene {
  return {
    viewportSnapshot: NormalSkyProjectionService.defaultViewport(),
    staticObjects: [],
    dynamicObjects: [],
    objects: [],
    constellationLines: [],
    gridLines: [],
    eclipticLines: [],
    galacticPlaneLines: [],
    horizonLines: [],
    trajectoryLines: [],
    horizonMask: [],
    orientationSnapshot: {
      orientation: SkyMapOrientation.EQUATORIAL_NORTH_UP,
      centerRaHours: 0.0,
      centerDecDegrees: 0.0,
      northScreenAngleDegrees: 0.0,
      eastScreenAngleDegrees: -90.0,
      markers: []
    },
    staticRevision: 0,
    dynamicRevision: 0,
    generatedAtMs: 0
  };
}

/*
 * MatePad 11.5 2026 的屏幕可运行在 120 Hz，而完整天球目录以 60 Hz 重投影已经足够。
 * 10 ms 门槛让 60 Hz 屏幕逐帧更新，并在 120 Hz 屏幕上稳定隔帧一次，避免追逐
 * 8.3 ms 触摸事件造成高低帧交替。
 */
const NORMAL_SCENE_MIN_FRAME_INTERVAL_NS: number = 10000000.0;
/**
 * 普通星图交互更新跟随 ArkUI 下一显示帧执行，避免固定 16ms 定时器等待时间与场景构建耗时相加。
 * 回调实例由页面长期复用，不在高频手势事件中分配临时对象。
 */
class NormalSceneFrameCallback extends FrameCallback {
  private readonly action: (frameTimeInNano: number) => void;

  constructor(action: (frameTimeInNano: number) => void) {
    super();
    this.action = action;
  }

  onFrame(frameTimeInNano: number): void {
    this.action(frameTimeInNano);
  }

  onIdle(_timeLeftInNano: number): void {
  }
}

@Entry
@Component
struct Index {
  @State private activeDestination: AppDestination = AppDestination.SKY;
  @State private workspaceDirection: number = 1;
  @State private observationRunMode: ObservationRunMode = ObservationRunMode.REAL;
  @State private digitalTwinSnapshot: DigitalTwinSnapshot | undefined = undefined;
  @State private digitalTwinPlaying: boolean = false;
  @State private digitalTwinPhaseText: string = '';
  @State private digitalTwinSourceText: string = '';
  @State private skyMode: number = 1;
  @State private selectedTargetId: string = 'star-vega';
  /** 小艺状态只来自 Agent Framework Kit 的实时探测，不能凭 API Level 或设备型号假设可用。 */
  @State private xiaoyiAgentPhase: XiaoyiAgentPhase = XiaoyiAgentPhase.NOT_CONFIGURED;
  /** 系统组件的初始问题不能依赖已挂载后的 options 热更新；目标变化时使用此 ID 重建组件。 */
  @State private xiaoyiAgentQueryTargetId: string = '';
  @State private xiaoyiAgentQueryText: string = '';
  @State private targetSearch: string = '';
  @State private gestureEnabled: boolean = false;
  @State private gestureStatus: string = '手势模型尚未预热';
  @State private gestureModelLoading: boolean = false;
  @State private gestureModelReady: boolean = false;
  @State private gestureModelRunning: boolean = false;
  @State private gestureModelError: string = '';
  @State private gestureCameraActive: boolean = false;
  @State private gesturePerformanceText: string = '';
  private normalViewState: NormalSkyViewState = NormalSkyViewStateService.defaultState();
  /**
   * Canvas 与控件只读取该快照；所有交互必须通过 normalViewState 更新四元数长期姿态。
   * 该值不能声明为顶层 @State：手指移动事件可能达到 120 Hz，若每次都触发 Index 整页响应，
   * 会绕过下方 16 ms 场景节流并显著挤占 Canvas 的主线程帧预算。normalScene 更新时会让
   * 普通星图及其控件在同一渲染帧读取最新快照。
   */
  private normalViewport: NormalSkyViewport = NormalSkyViewStateService.snapshot(
    NormalSkyViewStateService.defaultState());
  @State private normalScene: NormalSkyScene = emptyNormalSkyScene();
  @State private normalLayers: SkyLayerVisibility = DEFAULT_SKY_LAYERS;
  /**
   * 普通星图是默认首屏，首帧应优先尝试展示真实银河底图；Native GPU 未就绪或失败时，
   * 下方状态机仍会保留 Canvas 导航星图，因此这里不会把首屏退化为黑屏或空白背景。
   */
  @State private normalBackdropMode: SkyBackdropMode = SkyBackdropMode.VISIBLE_PHOTOGRAPHY;
  /**
   * 页面只保存 Native GPU 后端的真实状态。READY 表示 6000×3000 银河纹理首帧已经交换，
   * NormalSkyMap 此时才透明并隐藏纹理中已有的普通恒星，加载或失败期间始终保留导航星图。
   */
  @State private skySurveyBackdropStatus: SkySurveyBackdropStatus =
    SkySurveyBackdropStatus.DISABLED;
  /** 目录数据已被 NAPI 接受；与原生实际上传完成状态分开记录，避免重建 Surface 时误判。 */
  @State private nativeSkyCatalogSubmitted: boolean = false;
  @State private nativeSkyStaticCatalogReady: boolean = false;
  @State private normalTimeState: NormalSkyTimeState = NormalSkyTimeService.realtime();
  @State private normalLayerPanelOpen: boolean = false;
  @State private skyViewportWidth: number = 600;
  @State private skyViewportHeight: number = 500;
  // 非星图页面也需要知道可用宽度，避免手机和分屏窗口继续沿用 Pad 固定布局。
  @State private contentViewportWidth: number = 1024;
  @State private contentViewportHeight: number = 720;
  @State private calibrationEnabled: boolean = false;
  @State private calibrationText: string = '未校准';
  @State private calibrationFeedbackActive: boolean = false;
  @State private mountConnection: ConnectionState = ConnectionState.DISCONNECTED;
  @State private gatewayServiceConnection: ConnectionState = ConnectionState.DISCONNECTED;
  @State private gatewayConnection: ConnectionState = ConnectionState.DISCONNECTED;
  @State private mountHomed: boolean = false;
  @State private mountCoordinatesTopocentric: boolean = false;
  @State private tracking: boolean = false;
  @State private captureMode: number = 0;
  @State private expertOpen: boolean = false;
  @State private exposureSeconds: number = 15;
  @State private frameCount: number = 20;
  @State private iso: number = 800;
  @State private intervalSeconds: number = 2;
  @State private showCapturePanel: boolean = false;
  @State private taskStatus: TaskStatus = TaskStatus.PENDING;
  @State private taskProgress: number = 0;
  @State private completedFrames: number = 0;
  @State private activeTaskSession: TaskSession | undefined = undefined;
  @State private taskHistory: TaskSession[] = [];
  @State private taskStoreReady: boolean = false;
  @State private taskStoreWarning: string = '';
  /** 首次进入本页显示版本边界，避免用户把比赛演示能力误认为正式商用承诺。 */
  @State private showDemoVersionNotice: boolean = true;
  @State private taskStopRequested: boolean = false;
  @State private cameraPreflightResult: CameraPreflightResult | undefined = undefined;
  @State private emergencyMessage: string = '';
  @State private operationMessage: string = '';
  @State private operationBusy: boolean = false;
  @State private locationText: string = '等待定位';
  @State private locationAccuracy: number = 0;
  @State private locationSynced: boolean = false;
  @State private poseHeading: number = 0;
  @State private posePitch: number = 0;
  @State private poseRoll: number = 0;
  @State private poseReady: boolean = false;
  @State private skyDomeRevealLevel: number = 2;
  @State private huaweiArViewEnabled: boolean = false;
  @State private arTrackingText: string = '传感器天穹';
  @State private skyDomeFrame: SkyDomeFrame = {
    timestampNs: 0,
    trackingQuality: ArTrackingQuality.INITIALIZING,
    trackingSource: ArTrackingSource.SENSOR_FUSION,
    viewport: { widthPixels: 600, heightPixels: 500 },
    markers: [],
    guideLines: []
  };
  @State private mountRaHours: number = 0;
  @State private mountDecDegrees: number = 0;
  @State private mountSlewing: boolean = false;
  @State private mountUpdatedAtMs: number = 0;
  @State private gatewayUpdatedAtMs: number = 0;
  @State private mountDetail: string = '10.42.0.20:9999';
  @State private gatewayDetail: string = '10.42.0.1:8000';
  @State private connectionSettingsOpen: boolean = false;
  @State private mountHostInput: string = '10.42.0.20';
  @State private mountPortInput: string = '9999';
  @State private gatewayHostInput: string = '10.42.0.1';
  @State private gatewayPortInput: string = '8000';
  @State private pairingBusy: boolean = false;
  @State private pairingPreview: DevicePairingPreview | undefined = undefined;
  @State private harmonyFeatureSnapshot: HarmonyFeatureSnapshot =
    HarmonyFeatureCapabilityService.inspect();
  @State private gatewayServiceVersion: string = '';
  @State private deviceOperationMessage: string = '';
  @State private taskStage: string = '等待创建';
  @State private activeTaskId: string = '';
  @State private catalogStatus: string = '星表加载中';
  @State private normalCatalogStatus: string = '星座线加载中';
  @State private plateSolveCount: number = 0;
  @State private correctionCount: number = 0;
  @State private stackFileUrl: string = '';
  @State private timelapseFileUrl: string = '';
  @State private workflowWarningText: string = '';
  @State private aiEndpoint: string = '';
  @State private aiToken: string = '';
  @State private aiStatus: string = '未配置';
  @State private aiFileUrl: string = '';
  @State private aiModelVersion: string = '';
  @State private aiConfiguredValue: boolean = false;
  @State private planningDayOffset: number = 0;
  @State private plannedTargetIds: string[] = [];
  @State private activePlanningTargetId: string = '';
  @State private plannedTargetSummaries: PlanningTargetSummary[] = [];
  @State private planningResult: ObservationPlanningResult | undefined = undefined;
  @State private activePlanningResult: ObservationPlanningResult | undefined = undefined;
  @State private activePlanningSnapshot: PlanningSnapshot | undefined = undefined;
  @State private planningBusy: boolean = false;
  @State private planningLocationBusy: boolean = false;
  @State private planningLocationProvisional: boolean = false;
  @State private planningLocationSource: string = '等待定位';
  @State private manualLatitudeText: string = '';
  @State private manualLongitudeText: string = '';
  @State private weatherStatus: WeatherDataStatus = WeatherDataStatus.NOT_REQUESTED;
  @State private weatherMessage: string = '天气未获取 · 仅按天文条件规划';
  @State private observer: ObserverState | undefined = undefined;
  @State private skyOverlayPanel: number = 0;
  @State private skyChromeVisible: boolean = true;
  @State private planningLocationEditorOpen: boolean = false;
  @State private planningPeriodState: ObservationNightPeriod = PlanningPeriodService.resolve(Date.now(), 0);
  @State private planningPageStateValue: PlanningPageState = PlanningPageState.NEEDS_LOCATION;
  @State private weatherDetailsValue: string = '';
  @State private weatherSourceShortValue: string = '仅天文条件';
  @State private weatherRequiresConfirmationValue: boolean = false;

  private selectedCustomTarget: CelestialObject | undefined = undefined;
  private calibration: ArCalibration | undefined = undefined;
  private readonly digitalTwinReplayService: DigitalTwinReplayService = new DigitalTwinReplayService();
  private readonly digitalTwinListener: DigitalTwinListener = (snapshot: DigitalTwinSnapshot): void => {
    this.applyDigitalTwinSnapshot(snapshot);
  };
  private readonly deviceConnectionCoordinator: DeviceConnectionCoordinator =
    new DeviceConnectionCoordinator(
      (state: DeviceConnectionCoordinatorState): void => {
        this.applyDeviceConnectionCoordinatorState(state);
      },
      (message: string): void => { this.operationMessage = message; },
      (): ObservationRunMode => this.observationRunMode,
      (): boolean => this.taskSessionCoordinator.hasActiveSession());
  private readonly taskSessionCoordinator: TaskSessionCoordinator = new TaskSessionCoordinator(
    this.deviceConnectionCoordinator,
    (): CelestialObject => this.selectedTarget(),
    (): HorizontalCoordinate | undefined => this.selectedHorizontal(),
    (): ObserverState | undefined => this.observer,
    (): ObservationRunMode => this.observationRunMode,
    (): boolean => this.simulatedDeviceTimeBlocked(),
    (state: TaskSessionCoordinatorState): void => { this.applyTaskSessionCoordinatorState(state); },
    (message: string): void => { this.operationMessage = message; },
    (): void => {
      this.setCapturePanelVisible(false);
      this.navigateToDestination(AppDestination.TASK);
    });
  private readonly planningCoordinator: PlanningCoordinator = new PlanningCoordinator(
    (): CelestialObject => this.selectedTarget(),
    (state: PlanningCoordinatorState): void => { this.applyPlanningCoordinatorState(state); },
    (message: string): void => { this.operationMessage = message; },
    (): void => {
      // 地点变化会影响地平线、AR 投影和设备同步资格，统一由页面刷新显示层。
      this.deviceConnectionCoordinator.markLocationUnsynced();
      this.updateNormalScene();
      this.updateProjectedTargets(true);
    });
  private readonly poseService: DevicePoseService = new DevicePoseService();
  private readonly visibleStarCatalog: VisibleStarCatalogService = new VisibleStarCatalogService();
  private readonly normalSkyCatalog: NormalSkyCatalogService = new NormalSkyCatalogService();
  private readonly normalSkySceneService: NormalSkySceneService =
    new NormalSkySceneService(this.visibleStarCatalog, this.normalSkyCatalog);
  private readonly skyDomeSceneService: SkyDomeSceneService = new SkyDomeSceneService();
  private readonly gestureInterpreter: GestureInterpreter = new GestureInterpreter();
  private readonly xiaoyiAgentService: XiaoyiAgentService = new XiaoyiAgentService();
  private readonly normalSkyInteractionController: NormalSkyInteractionController =
    new NormalSkyInteractionController(
      this.normalViewState,
      (viewState: NormalSkyViewState): void => { this.applyNormalViewState(viewState); },
      (active: boolean): void => {
        this.normalSceneInteractive = active;
        if (active) this.submitNativeSkyFrame();
      },
      (): void => { this.scheduleNormalSceneUpdate(true); },
      (): void => {
        if (this.activeDestination === AppDestination.SKY && this.skyMode === 1) {
          this.updateNormalScene();
        }
      });
  private readonly nativeSkyRenderCoordinator: NativeSkyRenderCoordinator =
    new NativeSkyRenderCoordinator((status: SkySurveyBackdropStatus,
      catalogSubmitted: boolean, staticCatalogReady: boolean, message: string): void => {
      const previousStatus: SkySurveyBackdropStatus = this.skySurveyBackdropStatus;
      this.skySurveyBackdropStatus = status;
      this.nativeSkyCatalogSubmitted = catalogSubmitted;
      this.nativeSkyStaticCatalogReady = staticCatalogReady;
      if (status === SkySurveyBackdropStatus.FAILED &&
        status !== previousStatus && message.length > 0) {
        this.operationMessage = message;
      }
    });
  private readonly handAnalyzer: HandLandmarkAnalyzer = createHandLandmarkAnalyzer();
  private readonly handFrameSource: CameraHandFrameSource = new CameraHandFrameSource(
    this.handAnalyzer,
    (result: HandLandmarkAnalysisResult) => { this.applyHandLandmarks(result); },
    (status: HandFrameSourceStatus) => {
      this.applyHandFrameSourceStatus(status);
    });
  private lastProjectionAtMs: number = 0;
  private domeCatalogStars: VisibleStar[] = [];
  private lastSensorPose: DevicePose | undefined = undefined;
  private arEngineOrientation: Quaternion | undefined = undefined;
  private arEngineFrameTimestampNs: number = 0;
  // 系统定位与手动地点可能并发；代次变化后，旧定位结果不得覆盖用户刚确认的坐标。
  // 每次开始拍摄分配一个代次；取消或急停递增代次，使所有 await 之后的旧流程立即失效。
  private deviceOperationBusy: boolean = false;
  private taskOperationBusy: boolean = false;
  private normalSceneTimer: number = -1;
  private normalTimeLastTickMs: number = 0;
  private normalSceneUpdateTimer: number = -1;
  private normalSceneFramePending: boolean = false;
  private lastNormalSceneFrameTimeNs: number = 0.0;
  private normalViewportGeneration: number = 0;
  /** 与 NativeSkyMapView 共用固定布局；最后三项显式携带地点，手势热路径不触发 Index 整页响应。 */
  private readonly normalSceneFrameCallback: NormalSceneFrameCallback =
    new NormalSceneFrameCallback((frameTimeInNano: number): void => {
      this.flushNormalSceneFrame(frameTimeInNano);
    });
  /**
   * 这是渲染可见状态，不只是手势控制器内部标记，必须使用 @State。
   * 否则手指按下后 NormalSkyMap 收不到变化，旧 Canvas 标签会盖在实时 GPU 天球上。
   */
  @State private normalSceneInteractive: boolean = false;
  private gestureModelGeneration: number = 0;
  private gestureSessionStartedAtMs: number = 0;
  private lastAcceptedGestureFrameAtMs: number = 0;
  private gestureSourceRunGeneration: number = 0;
  private lastGestureMetricsAtMs: number = 0;
  /** 页面销毁或重新进入时使旧的异步能力探测失效，防止迟到结果覆盖当前界面。 */
  private xiaoyiAgentCheckGeneration: number = 0;
  private pageVisible: boolean = false;
  aboutToAppear(): void {
    this.pageVisible = true;
    this.planningCoordinator.initialize();
    this.digitalTwinReplayService.subscribe(this.digitalTwinListener);
    this.initializeTaskSessions();
    this.initializeDeviceConnectionSettings();
    if (this.skyMode === 0) this.startArExperimentRuntime();
    this.loadVisibleStarCatalog();
    this.loadNormalSkyCatalog();
    this.updateNormalScene();
    this.startNormalSceneTimer();
    this.updateProjectedTargets(true);
    if (this.skyMode === 1) {
      // 只加载离线模型，不挂载前摄组件，因此这里不会触发相机权限请求。
      this.prewarmGestureModel();
    }
    if (this.mountConnection === ConnectionState.CONNECTED) this.startMountPolling();
    if (this.gatewayServiceConnection === ConnectionState.CONNECTED) this.startGatewayPolling();
  }

  /** AR 只在实验功能明确打开后检查能力并订阅姿态，普通星图不应为此产生权限或错误提示。 */
  private startArExperimentRuntime(): void {
    // AR 页面可能在上一次初始化失败后再次进入；先停止旧传感器订阅并清除旧姿态，
    // 避免两个回调同时刷新天穹、加重相机缓冲压力。
    this.poseService.stop();
    this.arEngineOrientation = undefined;
    this.arEngineFrameTimestampNs = 0;
    const arCapability = ArEngineCapabilityService.inspect();
    this.huaweiArViewEnabled = arCapability.available;
    this.arTrackingText = arCapability.available ? 'AR Engine 初始化' : '传感器天穹';
    try {
      this.poseService.start((pose: DevicePose) => {
        this.lastSensorPose = pose;
        if (this.activeDestination !== AppDestination.SKY || this.skyMode !== 0 ||
          this.arEngineOrientation !== undefined) {
          return;
        }
        this.poseHeading = pose.headingDegrees;
        this.posePitch = pose.pitchDegrees;
        this.poseRoll = pose.rollDegrees;
        this.poseReady = true;
        this.updateProjectedTargets();
      });
    } catch (error) {
      this.poseReady = false;
      this.operationMessage = `AR 实验功能不可用：${error}`;
    }
  }

  aboutToDisappear(): void {
    this.pageVisible = false;
    this.xiaoyiAgentCheckGeneration++;
    this.digitalTwinReplayService.pause();
    this.digitalTwinReplayService.unsubscribe(this.digitalTwinListener);
    this.digitalTwinPlaying = false;
    this.gestureModelGeneration++;
    this.gestureCameraActive = false;
    this.gestureModelLoading = false;
    this.gestureModelReady = false;
    this.gestureModelRunning = false;
    this.invalidateGestureSession();
    this.poseService.stop();
    this.clearMountPolling();
    this.clearGatewayPolling();
    this.clearTaskPolling();
    this.clearNormalMotion();
    this.clearNormalSceneTimer();
    this.visibleStarCatalog.clear();
    this.normalSkyCatalog.clear();
    this.domeCatalogStars = [];
    this.lastSensorPose = undefined;
    this.arEngineOrientation = undefined;
    this.arEngineFrameTimestampNs = 0;
    this.handFrameSource.close();
  }

  /**
   * ARView 使用原生相机 Surface，不能只把 skyMode 改回普通星图。
   * 退出动作必须先使 ARView 卸载、停止传感器回调并清除原生姿态，再恢复普通星图，
   * 否则离开 AR 后相机仍可能继续占用缓冲区，造成界面无响应或反复报错。
   */
  private exitArExperiment(): void {
    if (this.skyMode !== 0) {
      return;
    }
    this.huaweiArViewEnabled = false;
    this.arEngineOrientation = undefined;
    this.arEngineFrameTimestampNs = 0;
    this.poseService.stop();
    this.arTrackingText = '已退出 AR 天穹';
    this.operationMessage = '';
    this.getUIContext().animateTo(MotionTokens.standard(), () => {
      this.skyMode = 1;
    });
    this.prewarmGestureModel();
    this.updateGestureCameraActivity();
    this.updateNormalScene();
  }

  /** AR 实验页面拦截系统返回键，确保即使浮层被原生相机 Surface 遮挡也能返回普通星图。 */
  onBackPress(): boolean {
    if (this.skyMode !== 0) {
      return false;
    }
    this.exitArExperiment();
    return true;
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      AppScaffold({
        destination: this.activeDestination,
        layout: this.appWorkspaceLayout(),
        miniBar: this.miniBarPresentation(),
        skyContent: (): void => { this.SkyDestinationPage(); },
        planningContent: (): void => { this.PlanningDestinationPage(); },
        deviceContent: (): void => { this.DeviceDestinationPage(); },
        taskContent: (): void => { this.TaskDestinationPage(); },
        resultsContent: (): void => { this.ResultsDestinationPage(); },
        onDestinationChange: (destination: AppDestination): void => {
          this.navigateToDestination(destination);
        },
        onMiniBarAction: (): void => {
          this.navigateToDestination(this.activeTaskSession === undefined ?
            AppDestination.DEVICE : AppDestination.TASK);
        }
      })

      if (this.showCapturePanel) {
        this.CaptureOverlay()
      }

      if (this.simulationActive()) {
        this.DigitalTwinWatermark()
      }

      if (this.showDemoVersionNotice) {
        this.DemoVersionNotice()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.app_background_primary'))
    .onAreaChange((_oldValue: Area, newValue: Area) => {
      const width: number = Number(newValue.width);
      const height: number = Number(newValue.height);
      if (Number.isFinite(width) && width > 0) this.contentViewportWidth = width;
      if (Number.isFinite(height) && height > 0) this.contentViewportHeight = height;
    })
  }

  /**
   * 启动提示使用页面内模态层而非系统 AlertDialog，保证在沉浸式窗口、分屏和 Pad 横屏下
   * 都与应用的暗色星图保持一致；仅拦截首次进入的操作，不影响底图和离线目录的后台加载。
   */
  @Builder
  private DemoVersionNotice() {
    Stack({ alignContent: Alignment.Center }) {
      Column({ space: 16 }) {
        SymbolGlyph($r('sys.symbol.info_circle_fill'))
          .fontSize(28).fontColor([$r('app.color.app_brand')])

        Text($r('app.string.demo_version_notice_title'))
          .fontSize(20).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.sky_text_primary')).textAlign(TextAlign.Center)

        Text($r('app.string.demo_version_notice_message'))
          .fontSize(14).lineHeight(22).textAlign(TextAlign.Center)
          .fontColor($r('app.color.sky_text_secondary'))

        Button($r('app.string.demo_version_notice_confirm'))
          .width('100%').height(48).fontSize(15).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.app_on_brand')).backgroundColor($r('app.color.app_brand'))
          .borderRadius(24)
          .onClick((): void => { this.showDemoVersionNotice = false; })
      }
      .width(this.isPhoneWorkspace() ? '84%' : 360)
      .padding(24)
      .backgroundColor($r('app.color.app_surface_primary'))
      .border({ width: 1, color: $r('app.color.sky_border') })
      .borderRadius($r('app.float.corner_card'))
      .shadow({ radius: 28, color: '#B8000000', offsetX: 0, offsetY: 12 })
    }
    .width('100%').height('100%')
    .backgroundColor('#99000000')
    .zIndex(1000)
  }

  @Builder
  private SkyDestinationPage() {
    if (this.activeDestination === AppDestination.SKY) {
      this.SkyWorkspace()
    }
  }

  @Builder
  private PlanningDestinationPage() {
    if (this.activeDestination === AppDestination.PLANNING) {
      PlanningDrawer({
        fullPage: true,
        expandedLayout: this.appWorkspaceLayout().layoutClass === AppLayoutClass.EXPANDED,
        pageMargin: this.appWorkspaceLayout().pageMargin,
        drawerWidth: this.contentViewportWidth,
        drawerHeight: this.contentViewportHeight,
        pageState: this.planningPageState(),
        period: this.planningPeriod(),
        dayOffset: this.planningDayOffset,
        activeTargetId: this.activePlanningTarget().id,
        activeTargetName: this.activePlanningTarget().nameZh,
        activeDesignation: this.activePlanningTarget().designation,
        activeTargetIncluded: this.plannedTargetIds.includes(this.activePlanningTarget().id),
        targetCount: this.plannedTargetIds.length,
        snapshot: this.activePlanningSnapshot,
        targetSummaries: this.plannedTargetSummaries,
        weatherMessage: this.weatherMessage,
        weatherDetailsText: this.weatherDetailsText(),
        locationText: this.locationText,
        locationSource: this.planningLocationSource,
        locationEditorOpen: this.planningLocationEditorOpen,
        manualLatitudeText: this.manualLatitudeText,
        manualLongitudeText: this.manualLongitudeText,
        busy: this.planningBusy || this.planningLocationBusy,
        onDayChange: (dayOffset: number): void => { this.selectPlanningDay(dayOffset); },
        onToggleLocationEditor: (): void => { this.togglePlanningLocationEditor(); },
        onLatitudeChange: (value: string): void => { this.planningCoordinator.setManualLatitude(value); },
        onLongitudeChange: (value: string): void => { this.planningCoordinator.setManualLongitude(value); },
        onApplyManualLocation: (): void => { this.applyManualPlanningLocation(); },
        onUseCurrentLocation: (): void => { this.refreshLocation(); },
        onRefreshWeather: (): void => { this.refreshWeatherForecast(); },
        onSharePlan: (): void => { this.shareActivePlanningSnapshot(); },
        onAddActiveTarget: (): void => { this.addActivePlanningTargetToPlan(); },
        onSelectTarget: (targetId: string): void => { this.selectPlanningTarget(targetId); },
        onRemoveTarget: (targetId: string): void => { this.removePlannedTarget(targetId); }
      })
    }
  }

  @Builder
  private DeviceDestinationPage() {
    if (this.activeDestination === AppDestination.DEVICE) {
      this.ActiveWorkspaceContent()
    }
  }

  @Builder
  private TaskDestinationPage() {
    if (this.activeDestination === AppDestination.TASK) {
      this.ActiveWorkspaceContent()
    }
  }

  @Builder
  private ResultsDestinationPage() {
    if (this.activeDestination === AppDestination.RESULTS) {
      this.ActiveWorkspaceContent()
    }
  }

  @Builder
  private DigitalTwinWatermark() {
    Row({ space: 7 }) {
      Circle().width(7).height(7).fill($r('app.color.app_brand'))
      Text($r('app.string.digital_twin_watermark'))
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.app_on_brand'))
      Text(this.digitalTwinSourceText)
        .fontSize(9)
        .fontColor($r('app.color.app_on_brand'))
        .opacity(0.82)
    }
    .height(34)
    .padding({ left: 12, right: 12 })
    .backgroundColor($r('app.color.app_brand'))
    .borderRadius(17)
    .position({ x: Math.max(8, this.contentViewportWidth - 236), y: 8 })
    .zIndex(400)
  }

  @Builder
  private ActiveWorkspaceContent() {
    Column() {
      if (this.activeDestination !== AppDestination.RESULTS) {
        this.Header()
      }
      if (this.activeDestination === AppDestination.DEVICE) {
      DeviceWorkspace({
        compact: this.contentViewportWidth < 900,
        pageMargin: this.workspacePageMargin(),
        runMode: this.observationRunMode,
        digitalTwinPlaying: this.digitalTwinPlaying,
        digitalTwinPhaseText: this.digitalTwinPhaseText,
        digitalTwinSourceText: this.digitalTwinSourceText,
        mountConnection: this.mountConnection,
        gatewayServiceConnection: this.gatewayServiceConnection,
        cameraConnection: this.gatewayConnection,
        mountDetail: this.mountDetail,
        gatewayDetail: this.gatewayDetail,
        connectionSettingsOpen: this.connectionSettingsOpen,
        connectionSettingsLocked: this.connectionSettingsLocked(),
        mountHostInput: this.mountHostInput,
        mountPortInput: this.mountPortInput,
        gatewayHostInput: this.gatewayHostInput,
        gatewayPortInput: this.gatewayPortInput,
        scanKitAvailable: this.harmonyFeatureSnapshot.scanKit.available,
        pairingBusy: this.pairingBusy,
        pairingPreview: this.pairingPreview,
        harmonyFeatures: this.harmonyFeatureSnapshot,
        mountHomed: this.mountHomed,
        coordinateModeCompatible: this.mountCoordinatesTopocentric,
        tracking: this.tracking,
        locationSynced: this.locationSynced,
        observerAvailable: this.observer !== undefined,
        simulatedTimeActive: this.simulatedDeviceTimeBlocked(),
        locationText: this.locationText,
        mountRaHours: this.mountRaHours,
        mountDecDegrees: this.mountDecDegrees,
        mountSlewing: this.mountSlewing,
        mountUpdatedAtMs: this.mountUpdatedAtMs,
        gatewayUpdatedAtMs: this.gatewayUpdatedAtMs,
        deviceMessage: this.deviceOperationMessage,
        emergencyMessage: this.emergencyMessage,
        onToggleMount: (): void => { this.toggleMountConnection(); },
        onToggleGateway: (): void => { this.toggleGatewayConnection(); },
        onEnterSimulation: (): void => { this.enterDigitalTwinMode(); },
        onExitSimulation: (): void => { this.exitDigitalTwinMode(); },
        onToggleSimulationPlayback: (): void => { this.toggleDigitalTwinPlayback(); },
        onRestartSimulation: (): void => { this.restartDigitalTwinPlayback(); },
        onToggleConnectionSettings: (): void => { this.toggleConnectionSettings(); },
        onMountHostChange: (value: string): void => {
          this.deviceConnectionCoordinator.setMountHostInput(value);
        },
        onMountPortChange: (value: string): void => {
          this.deviceConnectionCoordinator.setMountPortInput(value);
        },
        onGatewayHostChange: (value: string): void => {
          this.deviceConnectionCoordinator.setGatewayHostInput(value);
        },
        onGatewayPortChange: (value: string): void => {
          this.deviceConnectionCoordinator.setGatewayPortInput(value);
        },
        onSaveConnectionSettings: (): void => { this.saveDeviceConnectionSettings(); },
        onRestoreConnectionDefaults: (): void => { this.restoreDeviceConnectionDefaults(); },
        onScanDeviceCode: (): void => { this.scanDevicePairingCode(); },
        onConfirmPairing: (): void => { this.confirmDevicePairing(); },
        onCancelPairing: (): void => { this.cancelDevicePairing(); },
        onRefreshHarmonyFeatures: (): void => {
          this.harmonyFeatureSnapshot = HarmonyFeatureCapabilityService.inspect();
        },
        onHomeMount: (): void => { this.homeMount(); },
        onSyncObserver: (): void => { this.syncObserverToMount(); },
        onToggleTracking: (): void => { this.toggleTracking(); },
        onParkMount: (): void => { this.parkMount(); }
      })
        .transition(MotionTokens.page(this.workspaceDirection))
      } else if (this.activeDestination === AppDestination.TASK) {
      TaskWorkspace({
        compact: TaskSessionPresentationService.resolveLayout(this.contentViewportWidth).compact,
        pageMargin: TaskSessionPresentationService.resolveLayout(this.contentViewportWidth).pageMargin,
        runMode: this.observationRunMode,
        replayManifest: this.digitalTwinSnapshot === undefined ? undefined :
          this.digitalTwinSnapshot.assetManifest,
        digitalTwinPlaying: this.digitalTwinPlaying,
        activeSession: this.displayedTaskSession(),
        history: this.taskHistory,
        storeReady: this.simulationActive() ? true : this.taskStoreReady,
        storeWarning: this.simulationActive() ? '' : this.taskStoreWarning,
        stopRequested: this.taskStopRequested,
        mountConnection: this.mountConnection,
        cameraConnection: this.gatewayConnection,
        mountHomed: this.mountHomed,
        coordinateModeCompatible: this.mountCoordinatesTopocentric,
        locationSynced: this.locationSynced,
        preflight: this.cameraPreflightResult,
        liveObservation: this.currentLiveObservation(),
        onGoToSky: (): void => { this.navigateToImmersiveSky(); },
        onRefresh: (): void => { this.refreshActiveTaskSession(); },
        onStop: (): void => { this.cancelActiveTask(); },
        onContinue: (): void => { this.continueActiveTaskSession(); },
        onArchive: (): void => { this.archiveInterruptedTaskSession(); },
        onEndObservation: (): void => { this.endObservationSession(); },
        onOpenProducts: (): void => { this.navigateToSection(3); },
        onToggleSimulationPlayback: (): void => { this.toggleDigitalTwinPlayback(); },
        onRestartSimulation: (): void => { this.restartDigitalTwinPlayback(); },
        onExitSimulation: (): void => { this.exitDigitalTwinMode(); },
        onShareReport: (): void => { this.shareDisplayedTaskReport(); }
      })
        .transition(MotionTokens.page(this.workspaceDirection))
      } else {
      ResultsWorkspace({
        compact: this.isCompactWorkspace(),
        pageMargin: this.workspacePageMargin(),
        activeSession: this.activeTaskSession,
        history: this.taskHistory,
        aiEndpoint: this.aiEndpoint,
        aiToken: this.aiToken,
        aiStatus: this.aiStatus,
        aiConfigured: this.aiConfiguredValue,
        onEndpointChange: (value: string): void => { this.taskSessionCoordinator.setAiEndpoint(value); },
        onTokenChange: (value: string): void => { this.taskSessionCoordinator.setAiToken(value); },
        onApplyConfiguration: (): void => { this.applyAiConfiguration(); }
      })
        .transition(MotionTokens.page(this.workspaceDirection))
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private Header() {
    Row({ space: 16 }) {
      Column({ space: 3 }) {
        Text(this.sectionTitle())
          .fontSize(this.isPhoneWorkspace() ? 22 : $r('app.float.font_page_title'))
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.app_text_primary'))
          .width('100%')
        Text(this.sectionSubtitle())
          .fontSize($r('app.float.font_caption'))
          .fontColor($r('app.color.app_text_secondary'))
          .width('100%')
      }
      .layoutWeight(1)

      if (this.isCompactWorkspace()) {
        this.HeaderStatus('状态', this.connectionText(this.mountConnection), this.connectionColor(this.mountConnection))
      } else {
        this.HeaderStatus('位置', this.locationText, this.observer === undefined ? '#F4BA58' : '#57C995')
        this.HeaderStatus('时间', this.currentTimeText(), '#72D3F5')
      }
    }
    .width('100%')
    .height(this.isPhoneWorkspace() ? 108 : 120)
    .padding({ left: this.workspacePageMargin(), right: this.workspacePageMargin(), top: 40 })
    .border({ width: { bottom: 1 }, color: $r('app.color.app_divider') })
  }

  @Builder
  private HeaderStatus(label: string, value: string, color: ResourceColor) {
    Row({ space: 8 }) {
      Circle().width(7).height(7).fill(color)
      Column({ space: 1 }) {
        Text(label).fontSize(10).fontColor('#778397')
        Text(value).fontSize(12).fontColor('#DDE3EC')
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width(this.isCompactWorkspace() ? 112 : 160)
    .height(48)
    .padding({ left: 14, right: 14 })
    .backgroundColor($r('app.color.app_surface_secondary'))
    .borderRadius($r('app.float.corner_card'))
  }

  @Builder
  private SkyWorkspace() {
    SkyWorkspace({
      skyMode: this.skyMode,
      showWorkspaceNavigation: false,
      leftNavigationInset: this.skyLeftNavigationInset(),
      chromeVisible: this.skyChromeVisible,
      overlayPanel: this.skyOverlayPanel,
      viewportWidth: this.skyViewportWidth,
      viewportHeight: this.skyViewportHeight,
      targetSearch: this.targetSearch,
      observerAvailable: this.observer !== undefined,
      locationText: this.locationText,
      currentTimeText: this.currentTimeText(),
      mountConnection: this.mountConnection,
      gatewayConnection: this.gatewayConnection,
      taskStatus: this.taskStatus,
      emergencyMessage: this.emergencyMessage,
      operationMessage: this.operationMessage,
      targetName: this.selectedTarget().nameZh,
      recommendationTitle: this.planningRecommendationTitle(),
      recommendationColor: this.planningRecommendationColor(),
      planningWindowText: this.planningPeekWindowText(),
      weatherSourceText: this.weatherSourceShortText(),
      poseReady: this.poseReady,
      poseHeading: this.poseHeading,
      posePitch: this.posePitch,
      calibrationText: this.calibrationText,
      calibrationEnabled: this.calibrationEnabled,
      calibrationFeedbackActive: this.calibrationFeedbackActive,
      arTrackingText: this.arTrackingText,
      domeRevealLevel: this.skyDomeRevealLevel,
      gestureEnabled: this.gestureEnabled,
      gestureCameraActive: this.gestureCameraActive,
      normalViewport: this.normalViewport,
      normalOrientationSnapshot: this.normalScene.orientationSnapshot,
      skyCanvas: (): void => { this.SkyCanvas(); },
      gesturePreview: (): void => { this.SkyGesturePreview(); },
      normalControls: (): void => { this.NormalSkyControlOverlay(); },
      normalTimeControls: (): void => { this.NormalSkyTimeOverlay(); },
      normalOrientation: (): void => { this.NormalSkyDirectionOverlay(); },
      targetDrawer: (): void => { this.SkyTargetDrawer(); },
      planningDrawer: (): void => { this.SkyPlanningDrawer(); },
      onViewportChange: (width: number, height: number): void => {
        this.skyViewportWidth = width;
        this.skyViewportHeight = height;
        this.updateNormalScene();
        this.updateProjectedTargets(true);
      },
      onSearchChange: (value: string): void => { this.targetSearch = value; },
      onSearchSubmit: (value: string): void => {
        this.targetSearch = value;
        this.performTargetSearch();
      },
      onOpenPanel: (panel: number): void => { this.openSkyPanel(panel); },
      onOpenPlanning: (): void => { this.navigateToDestination(AppDestination.PLANNING); },
      onNavigate: (section: number): void => { this.navigateToSection(section); },
      onImmersive: (): void => { this.navigateToImmersiveSky(); },
      onChromeVisibleChange: (visible: boolean): void => {
        this.getUIContext().animateTo(MotionTokens.standard(), () => { this.skyChromeVisible = visible; });
        this.updateGestureCameraActivity();
        if (this.skyMode === 1) this.scheduleNormalSceneUpdate();
      },
      onNoticeDismiss: (): void => {
        this.taskSessionCoordinator.clearEmergencyMessage();
        this.operationMessage = '';
      },
      onModeChange: (mode: number): void => { this.selectSkyMode(mode); },
      onReturnNormal: (): void => { this.exitArExperiment(); },
      onDomeRevealChange: (level: number): void => {
        this.getUIContext().animateTo(MotionTokens.quick(), () => { this.skyDomeRevealLevel = level; });
        this.updateProjectedTargets(true);
      },
      onEmergencyStop: (): void => { this.triggerEmergencyStop(); },
      onOpenPlanningLocation: (): void => {
        this.revealSkyPanel(2);
        this.planningCoordinator.setLocationEditorOpen(true);
      }
    })
  }

  @Builder
  private SkyCanvas() {
    Stack() {
      if (this.skyMode === 0) {
        Stack() {
          if (this.huaweiArViewEnabled) {
            // 组件使用 import lazy；只有能力检测通过并进入此分支时才实例化 AR Engine 原生模块。
            HuaweiArCameraView({
              cornerRadius: 0,
              onFrameUpdate: (snapshot: HuaweiArFrameSnapshot): void => {
                this.handleHuaweiArFrame(snapshot);
              },
              onStatusChange: (status: HuaweiArViewStatus): void => {
                this.handleHuaweiArStatus(status);
              }
            })
          } else {
            DeviceCameraPreview({ useFrontCamera: false, cornerRadius: 0 })
          }
          ArSkyDome({
            frame: this.skyDomeFrame,
            widthPixels: this.skyViewportWidth,
            heightPixels: this.skyViewportHeight,
            onMarkerSelected: (markerId: string) => {
              this.selectSkyDomeMarker(markerId);
            }
          })
        }
        .width('100%')
        .height('100%')
        .transition(TransitionEffect.OPACITY.animation(MotionTokens.standard()))
      } else {
        NormalSkyWorkspace({
          scene: this.normalScene,
          viewState: this.normalViewState,
          widthPixels: this.skyViewportWidth,
          heightPixels: this.skyViewportHeight,
          snapshotRevision: this.normalViewportGeneration,
          timestampMs: this.normalTimeState.timestampMs,
          layerMask: this.nativeSkyLayerMask(),
          backdropMode: this.normalBackdropMode,
          photographyBackdropVisible: this.hasVisibleSkySurveyBackdrop(),
          gpuStaticCatalogVisible: this.hasVisibleNativeSkyStaticCatalog(),
          interactionActive: this.normalSceneInteractive,
          observerLatitudeDegrees: this.observer === undefined ? 0.0 : this.observer.latitudeDegrees,
          observerLongitudeDegrees: this.observer === undefined ? 0.0 : this.observer.longitudeDegrees,
          observerAvailable: this.observer !== undefined,
          onPhaseChange: (phase: SkyGpuRendererPhase, message: string): void => {
            this.applyNativeSkyRendererPhase(phase, message);
          },
          onCatalogReadyChange: (ready: boolean): void => {
            this.nativeSkyRenderCoordinator.applyCatalogReady(ready);
          },
          onObjectSelected: (objectId: string): void => {
            this.selectNormalSkyObject(objectId);
          },
          onPanStart: (): void => { this.normalSkyInteractionController.beginPan(); },
          onPanUpdate: (offsetX: number, offsetY: number): void => {
            this.normalSkyInteractionController.updatePan(
              this.normalSkySize(), offsetX, offsetY);
          },
          onPanEnd: (velocityX: number, velocityY: number): void => {
            this.normalSkyInteractionController.endPan(
              this.normalSkySize(), velocityX, velocityY);
          },
          onScaleStart: (): void => {
            this.normalSkyInteractionController.beginPointerScale();
          },
          onScaleUpdate: (scale: number, anchorX: number, anchorY: number): void => {
            this.normalSkyInteractionController.updatePointerScale(
              this.normalSkySize(), scale, anchorX, anchorY);
          },
          onScaleEnd: (): void => {
            this.normalSkyInteractionController.endPointerScale();
          },
          onRotationStart: (): void => {
            this.normalSkyInteractionController.beginPointerRotation();
          },
          onRotationUpdate: (angle: number, anchorX: number, anchorY: number): void => {
            this.normalSkyInteractionController.updatePointerRotation(
              this.normalSkySize(), angle, anchorX, anchorY);
          },
          onRotationEnd: (): void => {
            this.normalSkyInteractionController.endPointerRotation();
          }
        })
      }

      if (this.skyMode === 0) {
        Text('+')
          .fontSize(24).fontColor($r('app.color.app_brand'))
          .width(30).height(30).textAlign(TextAlign.Center)
          .position({ x: this.skyViewportWidth / 2 - 15, y: this.skyViewportHeight / 2 - 15 })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private NormalSkyControlOverlay() {
    NormalSkyControls({
      viewport: this.normalViewport,
      layers: this.normalLayers,
      backdropMode: this.normalBackdropMode,
      backdropStatus: this.skySurveyBackdropStatus,
      panelOpen: this.normalLayerPanelOpen,
      viewportWidth: this.skyViewportWidth,
      viewportHeight: this.skyViewportHeight,
      catalogStatus: this.catalogStatus,
      lineCatalogStatus: this.normalCatalogStatus,
      onHome: (): void => { this.homeNormalSky(); },
      onResetNorth: (): void => { this.resetNormalSkyNorth(); },
      onZoomIn: (): void => { this.zoomNormalSky(1.35); },
      onZoomOut: (): void => { this.zoomNormalSky(0.74); },
      onTogglePanel: (): void => {
        this.normalLayerPanelOpen = !this.normalLayerPanelOpen;
        this.scheduleNormalSceneUpdate();
      },
      onFieldOfViewChange: (fieldOfViewDegrees: number): void => {
        this.setNormalSkyFieldOfView(fieldOfViewDegrees);
      },
      onLayerChange: (layer: number, enabled: boolean): void => { this.setNormalLayer(layer, enabled); },
      onBackdropModeChange: (mode: SkyBackdropMode): void => {
        this.setNormalSkyBackdropMode(mode);
      },
      onOpenArExperiment: (): void => { this.selectSkyMode(0); }
    })
  }

  @Builder
  private NormalSkyTimeOverlay() {
    NormalSkyTimeControls({
      timeState: this.normalTimeState,
      viewportWidth: this.skyViewportWidth,
      viewportHeight: this.skyViewportHeight,
      compact: this.useSkyBottomSheet(),
      onReturnNow: (): void => { this.returnNormalSkyToRealtime(); },
      onTogglePlayback: (): void => { this.toggleNormalSkyPlayback(); },
      onTimeSelected: (timestampMs: number): void => { this.selectNormalSkyTime(timestampMs); },
      onSpeedSelected: (speed: NormalSkyPlaybackSpeed): void => {
        this.setNormalSkyPlaybackSpeed(speed);
      }
    })
  }

  @Builder
  private NormalSkyDirectionOverlay() {
    if (NormalSkyLayoutService.showCompass(this.skyViewportWidth, this.normalLayerPanelOpen)) {
      NormalSkyOrientationOverlay({
        snapshot: this.normalScene.orientationSnapshot,
        viewportWidth: this.skyViewportWidth,
        viewportHeight: this.skyViewportHeight,
        guideInsets: this.normalSkyGuideInsets(),
        compactDrawerOpen: this.useSkyBottomSheet() && this.skyOverlayPanel > 0,
        onResetNorth: (): void => { this.resetNormalSkyNorth(); }
      })
    }
  }

  @Builder
  private SkyGesturePreview() {
    Row({ space: 8 }) {
      DeviceCameraPreview({
        useFrontCamera: true,
        cornerRadius: 6,
        handFrameSource: this.handFrameSource
      })
        .width(this.useSkyBottomSheet() ? 108 : 132)
        .height(this.useSkyBottomSheet() ? 72 : 84)
      if (!this.useSkyBottomSheet()) {
        Column({ space: 4 }) {
          Text('手势').fontSize(11).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
          Text(this.gestureStatus).fontSize(10).fontColor('#72D3F5')
          if (this.gesturePerformanceText.length > 0) {
            Text(this.gesturePerformanceText).fontSize(9).fontColor('#9BB4C4')
          }
        }
      }
    }
    .padding(6).backgroundColor('#111720')
    .border({ width: 1, color: '#2D4657' }).borderRadius(8)
    .position({
      x: this.useSkyBottomSheet() ? 12 : 90,
      y: Math.max(76, this.skyBottomControlY() - (this.useSkyBottomSheet() ? 84 : 98))
    })
  }

  @Builder
  private SkyTargetDrawer() {
    Column({ space: 0 }) {
      if (this.useSkyBottomSheet()) {
        Rect().width(44).height(4).fill($r('app.color.sky_text_tertiary'))
          .borderRadius(2).margin({ top: 10, bottom: 8 })
      }
      Row() {
        Column({ space: 3 }) {
          Text('天体详情').fontSize(18).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.sky_text_primary'))
          Text(this.selectedVisibilityText()).fontSize(12).fontColor(this.selectedVisibilityColor())
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Button() {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(20).fontColor([$r('app.color.sky_text_secondary')])
        }
          .width(48).height(48)
          .backgroundColor($r('app.color.app_surface_primary')).borderRadius(24)
          .onClick(() => { this.openSkyPanel(1); })
      }.width('100%').padding({ left: 20, right: 14, top: 10, bottom: 12 })

      Scroll() {
        Column({ space: 12 }) {
          Row() {
            Column({ space: 3 }) {
              Text(this.selectedTarget().nameZh)
                .fontSize(24).fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.sky_text_primary')).width('100%')
              Text(`${this.selectedTarget().nameEn} · ${this.selectedTarget().constellation}`)
                .fontSize(12).fontColor($r('app.color.sky_text_secondary')).width('100%')
            }.layoutWeight(1)
            Text(this.selectedTarget().designation)
              .fontSize(12).fontColor($r('app.color.app_on_brand'))
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .backgroundColor($r('app.color.app_warning')).borderRadius($r('app.float.corner_tag'))
          }.width('100%')

          Row() {
            this.TargetMetric(0)
            this.TargetMetric(1)
            this.TargetMetric(2)
          }
          .width('100%').height(64).backgroundColor($r('app.color.sky_background'))
          .borderRadius($r('app.float.corner_card'))

          Text(this.selectedTarget().description)
            .fontSize(14).lineHeight(22).fontColor($r('app.color.sky_text_secondary')).width('100%')

          this.XiaoyiAgentPanel()

          Column({ space: 7 }) {
            this.TargetInfoLine(0)
            this.TargetInfoLine(1)
            this.TargetInfoLine(2)
            if (this.selectedTarget().precision === CatalogPrecision.DYNAMIC) {
              this.TargetInfoLine(3)
              this.TargetInfoLine(4)
            }
            this.TargetInfoLine(5)
          }.width('100%')

          Column({ space: 7 }) {
            Text('今晚观测').fontSize(12).fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.sky_text_primary')).width('100%')
            this.TargetInfoLine(6)
            this.TargetInfoLine(7)
            this.TargetInfoLine(8)
          }
          .width('100%').padding(12).backgroundColor($r('app.color.sky_background'))
          .borderRadius($r('app.float.corner_card'))

          Row() {
            Text(this.selectedTarget().recommendedFor18mm ? '广角友好' : '目标尺寸较小')
              .fontSize(12).fontColor(this.selectedTarget().recommendedFor18mm ?
                $r('app.color.app_success') : $r('app.color.app_warning'))
            Blank()
            Text(this.selectedVisibilityText()).fontSize(10).fontColor(this.selectedVisibilityColor())
          }
          .width('100%').padding(12).backgroundColor($r('app.color.sky_surface_soft'))
          .borderRadius($r('app.float.corner_card'))

          if (this.skyMode === 0) {
            Row({ space: 8 }) {
              Button(this.calibrationEnabled ? '重新校准' : '一星校准')
                .layoutWeight(1).height(48).fontSize(14)
                .fontColor($r('app.color.sky_text_primary'))
                .backgroundColor($r('app.color.app_surface_primary')).borderRadius(24)
                .onClick(() => { this.calibrateSelectedTarget(); })
              Button('定位')
                .layoutWeight(1).height(48).fontSize(14)
                .fontColor($r('app.color.sky_text_primary'))
                .backgroundColor($r('app.color.app_surface_primary')).borderRadius(24)
                .onClick(() => { this.refreshLocation(); })
            }
          } else {
            Row() {
              Column({ space: 2 }) {
                Text('前摄手势').fontSize(14).fontColor($r('app.color.sky_text_secondary'))
                Text(this.gestureCapabilityText())
                  .fontSize(10).fontColor($r('app.color.sky_text_tertiary'))
              }.alignItems(HorizontalAlign.Start)
              Blank()
              if (this.gestureModelLoading) {
                LoadingProgress().width(20).height(20).color($r('app.color.app_brand'))
              }
              Toggle({ type: ToggleType.Switch, isOn: this.gestureEnabled })
                .enabled(this.gestureModelAvailable())
                .selectedColor('#57C995')
                .onChange((value: boolean) => { this.setGestureEnabled(value); })
            }.width('100%').height(48)
          }
        }
        .width('100%').padding({ left: 14, right: 14, bottom: 12 })
      }
      .layoutWeight(1).width('100%')

      Column({ space: 8 }) {
        Row({ space: 8 }) {
          Button(this.isSelectedTargetPlanned() ? '已加入计划' : '加入计划')
            .layoutWeight(1).height(48).fontSize(14)
            .fontColor($r('app.color.sky_text_primary'))
            .backgroundColor($r('app.color.app_surface_primary')).borderRadius(24)
            .onClick(() => { this.addSelectedTargetToPlan(); })
          Button('查看规划')
            .layoutWeight(1).height(48).fontSize(14).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.app_on_brand')).backgroundColor($r('app.color.app_brand')).borderRadius(24)
            .onClick(() => { this.openPlanningForSelectedTarget(); })
        }.width('100%')
        Button('拍摄 / 观测')
          .width('100%').height(48).fontSize(14).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.sky_text_primary'))
          .backgroundColor($r('app.color.app_surface_tertiary')).borderRadius(24)
          .onClick(() => { this.setCapturePanelVisible(true); })
        Text(this.captureReadinessText())
          .fontSize(10).lineHeight(15).fontColor($r('app.color.sky_text_tertiary'))
          .width('100%').textAlign(TextAlign.Center).maxLines(2)
      }
      .width('100%').padding({ left: 16, right: 16, top: 12, bottom: 16 })
      .border({ width: { top: 1 }, color: $r('app.color.sky_border') })
    }
    .width(this.skyDrawerWidth()).height(this.skyDrawerHeight())
    .backgroundColor($r('app.color.sky_surface_strong'))
    .backgroundBlurStyle(BlurStyle.Thick)
    .border({ width: 1, color: $r('app.color.sky_border') })
    .borderRadius($r('app.float.corner_modal'))
    .position({ x: this.skyDrawerX(), y: this.skyDrawerY() })
    .transition(MotionTokens.drawer(this.useSkyBottomSheet()))
  }

  @Builder
  private XiaoyiAgentPanel() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Circle().width(8).height(8).fill(this.xiaoyiAgentStatusColor())
        Text($r('app.string.xiaoyi_agent_title'))
          .fontSize(14).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.sky_text_primary'))
      }
      .width('100%')

      if (this.xiaoyiAgentPhase === XiaoyiAgentPhase.READY) {
        Text($r('app.string.xiaoyi_agent_ready_detail'))
          .fontSize(12).lineHeight(18).fontColor($r('app.color.sky_text_secondary')).width('100%')
        /**
         * Agent Framework Kit 位于独立路由页，避免没有预装该系统 HSP 的设备在首页加载期崩溃。
         * 先把当前公开天体问题写入共享状态，再由路由页按需创建真实 FunctionComponent。
         */
        Button($r('app.string.xiaoyi_agent_open'))
          .width('100%').height(48).fontSize(14).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.sky_text_primary'))
          .backgroundColor($r('app.color.app_brand')).borderRadius(24)
          .onClick((): void => { this.openXiaoyiAgent(); })
        Text($r('app.string.xiaoyi_agent_context_note'))
          .fontSize(10).lineHeight(15).fontColor($r('app.color.sky_text_tertiary')).width('100%')
      } else if (this.xiaoyiAgentPhase === XiaoyiAgentPhase.CHECKING) {
        Row({ space: 8 }) {
          LoadingProgress().width(18).height(18).color($r('app.color.app_brand'))
          Text($r('app.string.xiaoyi_agent_checking'))
            .fontSize(12).fontColor($r('app.color.sky_text_secondary'))
        }
        .width('100%').height(30)
      } else {
        Text(this.xiaoyiAgentStatusText())
          .fontSize(12).lineHeight(18).fontColor($r('app.color.sky_text_secondary')).width('100%')
        if (this.shouldShowXiaoyiAgentRetry()) {
          Button($r('app.string.xiaoyi_agent_retry'))
            .width('100%').height(40).fontSize(12).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.sky_text_primary'))
            .backgroundColor($r('app.color.app_surface_primary')).borderRadius(20)
            .onClick(() => { this.refreshXiaoyiAgentCapability(); })
        }
      }
    }
    .width('100%').padding(12).backgroundColor($r('app.color.sky_surface_soft'))
    .border({ width: 1, color: $r('app.color.sky_border') })
    .borderRadius($r('app.float.corner_card'))
  }

  @Builder
  private SkyPlanningDrawer() {
    PlanningDrawer({
      drawerWidth: this.skyDrawerWidth(),
      drawerHeight: this.skyDrawerHeight(),
      drawerX: this.skyDrawerX(),
      drawerY: this.skyDrawerY(),
      bottomSheet: this.useSkyBottomSheet(),
      pageState: this.planningPageState(),
      period: this.planningPeriod(),
      dayOffset: this.planningDayOffset,
      activeTargetId: this.activePlanningTarget().id,
      activeTargetName: this.activePlanningTarget().nameZh,
      activeDesignation: this.activePlanningTarget().designation,
      activeTargetIncluded: this.plannedTargetIds.includes(this.activePlanningTarget().id),
      targetCount: this.plannedTargetIds.length,
      snapshot: this.activePlanningSnapshot,
      targetSummaries: this.plannedTargetSummaries,
      weatherMessage: this.weatherMessage,
      weatherDetailsText: this.weatherDetailsText(),
      locationText: this.locationText,
      locationSource: this.planningLocationSource,
      locationEditorOpen: this.planningLocationEditorOpen,
      manualLatitudeText: this.manualLatitudeText,
      manualLongitudeText: this.manualLongitudeText,
      busy: this.planningBusy || this.planningLocationBusy,
      onClose: (): void => { this.openSkyPanel(2); },
      onDayChange: (dayOffset: number): void => { this.selectPlanningDay(dayOffset); },
      onToggleLocationEditor: (): void => { this.togglePlanningLocationEditor(); },
      onLatitudeChange: (value: string): void => { this.planningCoordinator.setManualLatitude(value); },
      onLongitudeChange: (value: string): void => { this.planningCoordinator.setManualLongitude(value); },
      onApplyManualLocation: (): void => { this.applyManualPlanningLocation(); },
      onUseCurrentLocation: (): void => { this.refreshLocation(); },
      onRefreshWeather: (): void => { this.refreshWeatherForecast(); },
      onSharePlan: (): void => { this.shareActivePlanningSnapshot(); },
      onAddActiveTarget: (): void => { this.addActivePlanningTargetToPlan(); },
      onSelectTarget: (targetId: string): void => { this.selectPlanningTarget(targetId); },
      onRemoveTarget: (targetId: string): void => { this.removePlannedTarget(targetId); }
    })
  }

  /**
   * @Builder 的普通字符串参数在目标切换后可能保留首次求值结果。
   * 这里只传固定类型编号，并在 Builder 内直接读取 @State 依赖，确保名称、星等和坐标原子更新。
   */
  @Builder
  private TargetMetric(kind: number) {
    Column({ space: 3 }) {
      if (kind === 0) {
        Text('星等').fontSize(12).fontColor($r('app.color.sky_text_tertiary'))
        Text(this.magnitudeText()).fontSize(14).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.sky_text_primary'))
      } else if (kind === 1) {
        Text('高度').fontSize(12).fontColor($r('app.color.sky_text_tertiary'))
        Text(this.targetAltitudeText()).fontSize(14).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.sky_text_primary'))
      } else {
        Text('方位').fontSize(12).fontColor($r('app.color.sky_text_tertiary'))
        Text(this.targetAzimuthText()).fontSize(14).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.sky_text_primary'))
      }
    }.layoutWeight(1)
  }

  @Builder
  private TargetInfoLine(kind: number) {
    Row() {
      if (kind === 0) {
        Text('目标类型').fontSize(12).fontColor($r('app.color.sky_text_tertiary'))
      } else if (kind === 1) {
        Text('赤经 / 赤纬').fontSize(12).fontColor($r('app.color.sky_text_tertiary'))
      } else if (kind === 2) {
        Text('角尺寸').fontSize(12).fontColor($r('app.color.sky_text_tertiary'))
      } else if (kind === 3) {
        Text('实时外观').fontSize(12).fontColor($r('app.color.sky_text_tertiary'))
      } else if (kind === 4) {
        Text('当前距离').fontSize(12).fontColor($r('app.color.sky_text_tertiary'))
      } else if (kind === 5) {
        Text('18mm 适配').fontSize(12).fontColor($r('app.color.sky_text_tertiary'))
      } else if (kind === 6) {
        Text('升起 / 中天 / 落下').fontSize(12).fontColor($r('app.color.sky_text_tertiary'))
      } else if (kind === 7) {
        Text('最佳窗口').fontSize(12).fontColor($r('app.color.sky_text_tertiary'))
      } else {
        Text('天气').fontSize(12).fontColor($r('app.color.sky_text_tertiary'))
      }
      Blank()
      if (kind === 0) {
        Text(this.selectedTypeText()).fontSize(12).fontColor($r('app.color.sky_text_secondary'))
          .textAlign(TextAlign.End)
      } else if (kind === 1) {
        Text(this.coordinateText()).fontSize(12).fontColor($r('app.color.sky_text_secondary'))
          .textAlign(TextAlign.End)
      } else if (kind === 2) {
        Text(this.angularSizeText()).fontSize(12).fontColor($r('app.color.sky_text_secondary'))
          .textAlign(TextAlign.End)
      } else if (kind === 3) {
        Text(this.solarSystemAppearanceText()).fontSize(12).fontColor($r('app.color.sky_text_secondary'))
          .textAlign(TextAlign.End)
      } else if (kind === 4) {
        Text(this.solarSystemDistanceText()).fontSize(12).fontColor($r('app.color.sky_text_secondary'))
          .textAlign(TextAlign.End)
      } else if (kind === 5) {
        Text(this.selectedTarget().recommendedFor18mm ? '推荐广角拍摄' : '适合观测或环境构图')
          .fontSize(12).fontColor($r('app.color.sky_text_secondary')).textAlign(TextAlign.End)
      } else if (kind === 6) {
        Text(`${this.planningEventText('rise')} / ${this.planningEventText('transit')} / ` +
          `${this.planningEventText('set')}`)
          .fontSize(12).fontColor($r('app.color.sky_text_secondary')).textAlign(TextAlign.End)
      } else if (kind === 7) {
        Text(this.planningPeekWindowText()).fontSize(12).fontColor($r('app.color.sky_text_secondary'))
          .textAlign(TextAlign.End)
      } else {
        Text(this.weatherSourceShortText()).fontSize(12).fontColor($r('app.color.sky_text_secondary'))
          .textAlign(TextAlign.End)
      }
    }.width('100%')
  }

  @Builder
  private CaptureOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Rect().width('100%').height('100%').fill('#000000').opacity(0.72)
        .transition(TransitionEffect.OPACITY.animation(MotionTokens.standard()))
        .onClick(() => { this.setCapturePanelVisible(false); })

      Scroll() {
        Column({ space: 14 }) {
          Row() {
            Column({ space: 3 }) {
              Text('拍摄方案 / 观测').fontSize(22).fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.sky_text_primary')).width('100%')
              Text(this.selectedTarget().nameZh + ' · ' + this.selectedTarget().designation)
                .fontSize(13).fontColor($r('app.color.sky_text_secondary')).width('100%')
            }.layoutWeight(1)
            Button() {
              SymbolGlyph($r('sys.symbol.xmark'))
                .fontSize(20).fontColor([$r('app.color.sky_text_secondary')])
            }
              .width(48).height(48)
              .backgroundColor($r('app.color.app_surface_primary')).borderRadius(24)
              .onClick(() => { this.setCapturePanelVisible(false); })
          }.width('100%')

          Row({ space: 8 }) {
            this.CaptureModeButton('仅观测', 0)
            this.CaptureModeButton('智能长曝光', 1)
            this.CaptureModeButton('延时摄影', 2)
          }.width('100%')

          if (this.captureMode > 0) {
            Column({ space: 10 }) {
              this.NumberSetting('单帧曝光', this.exposureSeconds.toString() + ' 秒', -5, 5, 5, 30, 0)
              this.NumberSetting('拍摄张数', this.frameCount.toString() + ' 张', -5, 5, 5, 120, 1)
              this.NumberSetting('感光度', 'ISO ' + this.iso.toString(), -200, 200, 200, 3200, 2)
              if (this.captureMode === 2) {
                this.NumberSetting('拍摄间隔', this.intervalSeconds.toString() + ' 秒', -1, 1, 1, 60, 3)
              }
            }
            .width('100%')
            .padding(16)
            .backgroundColor($r('app.color.sky_background'))
            .borderRadius($r('app.float.corner_card'))
            .transition(MotionTokens.drawer(true))
          }

          Row() {
            Text('专家参数').fontSize(14).fontColor($r('app.color.sky_text_secondary'))
            Blank()
            Toggle({ type: ToggleType.Switch, isOn: this.expertOpen })
              .selectedColor($r('app.color.app_success'))
              .onChange((value: boolean) => {
                this.getUIContext().animateTo(MotionTokens.standard(), () => { this.expertOpen = value; });
              })
          }.width('100%').height(34)

          if (this.expertOpen) {
            Text('RAW+JPEG · 拍摄后可提交板解析、堆栈、延时制片和受约束云端增强')
              .fontSize(13).fontColor($r('app.color.sky_text_secondary')).width('100%').lineHeight(20)
              .transition(MotionTokens.capsule())
          }

          if (!this.selectedTarget().recommendedFor18mm && this.captureMode > 0) {
            Text('当前目标角尺寸较小，18mm 广角照片中不会成为清晰主体。建议仅观测或选择银河区域。')
              .fontSize(13).fontColor($r('app.color.app_warning')).lineHeight(20).width('100%')
              .padding(12).backgroundColor('#33240F').borderRadius($r('app.float.corner_card'))
          }

          Button(this.captureMode === 0 ? 'GOTO 并开始观测' : 'GOTO 并创建拍摄任务')
            .width('100%').height(52).fontSize(15).fontWeight(FontWeight.Bold)
            .fontColor(this.canStartCapture() ?
              $r('app.color.app_on_brand') : $r('app.color.app_text_tertiary'))
            .backgroundColor(this.canStartCapture() ?
              $r('app.color.app_success') : $r('app.color.app_surface_primary'))
            .borderRadius(26)
            .onClick(() => {
              if (this.canStartCapture()) {
                this.startCaptureTask();
              }
            })
          Text(this.captureReadinessText())
            .fontSize(12).fontColor(this.canStartCapture() ?
              $r('app.color.app_success') : $r('app.color.sky_text_tertiary'))
            .width('100%').textAlign(TextAlign.Center)
        }
        .width('100%')
        .padding(24)
      }
      .width(this.captureOverlayWidth())
      .constraintSize({ maxHeight: this.captureOverlayMaxHeight() })
      .backgroundColor($r('app.color.sky_surface_strong'))
      .backgroundBlurStyle(BlurStyle.Thick)
      .border({ width: 1, color: $r('app.color.sky_border') })
      .borderRadius($r('app.float.corner_modal'))
      .transition(MotionTokens.modal())

      if (this.mountConnection !== ConnectionState.DISCONNECTED ||
        this.gatewayConnection !== ConnectionState.DISCONNECTED || this.taskStatus === TaskStatus.RUNNING) {
        Button() {
          SymbolGlyph($r('sys.symbol.stop_circle_fill'))
            .fontSize(24).fontColor([$r('app.color.sky_text_primary')])
        }
          .width(48).height(48)
          .backgroundColor($r('app.color.app_error_container')).borderRadius(24)
          .position({ x: 16, y: 16 })
          .onClick(() => { this.triggerEmergencyStop(); })
      }
    }
    .width('100%')
    .height('100%')
    .zIndex(100)
    .transition(TransitionEffect.OPACITY.animation(MotionTokens.standard()))
  }

  @Builder
  private CaptureModeButton(label: string, mode: number) {
    Button(label)
      .layoutWeight(1).height(48).fontSize(14)
      .fontColor(this.captureMode === mode ?
        $r('app.color.app_on_brand') : $r('app.color.sky_text_secondary'))
      .backgroundColor(this.captureMode === mode ?
        $r('app.color.app_brand') : $r('app.color.app_surface_primary'))
      .borderRadius(24)
      .animation(MotionTokens.quick())
      .onClick(() => {
        this.getUIContext().animateTo(MotionTokens.standard(), () => {
          this.taskSessionCoordinator.setCaptureMode(mode);
        });
      })
  }

  @Builder
  private NumberSetting(label: string, value: string, minus: number, plus: number,
    minimum: number, maximum: number, setting: number) {
    Row() {
      Text(label).fontSize(13).fontColor($r('app.color.sky_text_secondary')).width(104)
      Text('-').width(40).height(40).fontSize(18).textAlign(TextAlign.Center)
        .fontColor($r('app.color.sky_text_primary'))
        .backgroundColor($r('app.color.app_surface_primary')).borderRadius(20)
        .onClick(() => { this.adjustSetting(setting, minus, minimum, maximum); })
      Text(value).fontSize(14).fontColor($r('app.color.sky_text_primary')).layoutWeight(1)
        .textAlign(TextAlign.Center)
      Text('+').width(40).height(40).fontSize(18).textAlign(TextAlign.Center)
        .fontColor($r('app.color.app_on_brand')).backgroundColor($r('app.color.app_brand')).borderRadius(20)
        .onClick(() => { this.adjustSetting(setting, plus, minimum, maximum); })
    }.width('100%').height(44)
  }

  private useSkyBottomSheet(): boolean {
    return this.skyViewportWidth < 840 || this.skyViewportHeight < 600;
  }

  private skyBottomControlY(): number {
    return Math.max(this.skyTopChromeY() + 60,
      this.skyViewportHeight - (this.useSkyBottomSheet() ? 156 : 76));
  }

  private skyDrawerWidth(): number {
    if (this.useSkyBottomSheet()) {
      return this.skyViewportWidth < 260 ? Math.max(0, this.skyViewportWidth - 16) :
        Math.max(240, this.skyViewportWidth - 24);
    }
    return this.skyOverlayPanel === 2 ? 420 : 350;
  }

  private skyDrawerY(): number {
    if (!this.useSkyBottomSheet()) return this.skyTopChromeY() + 60;
    if (this.skyViewportHeight < 360) return this.skyTopChromeY();
    return Math.max(this.skyTopChromeY() + 60, Math.min(190, this.skyViewportHeight * 0.30));
  }

  private skyDrawerHeight(): number {
    const y: number = this.skyDrawerY();
    if (this.useSkyBottomSheet()) return Math.max(0, this.skyViewportHeight - y -
      (this.skyViewportHeight < 360 ? 16 : 96));
    return Math.max(280, this.skyViewportHeight - y - 20);
  }

  private skyDrawerX(): number {
    if (this.useSkyBottomSheet()) return 12;
    return Math.max(90, this.skyViewportWidth - this.skyDrawerWidth() - 16);
  }

  private captureOverlayWidth(): number {
    return Math.min(480, Math.max(0, this.skyViewportWidth - 16));
  }

  private captureOverlayMaxHeight(): number {
    return Math.max(0, this.skyViewportHeight - 16);
  }

  private isCompactWorkspace(): boolean {
    return this.contentViewportWidth < 600;
  }

  private isPhoneWorkspace(): boolean {
    return this.contentViewportWidth < 600;
  }

  private workspacePageMargin(): number {
    return this.appWorkspaceLayout().pageMargin;
  }

  private appWorkspaceLayout(): AppWorkspaceLayout {
    return AppLayoutService.resolve(this.contentViewportWidth);
  }

  /** 左侧悬浮胶囊只在展开横屏出现；紧凑窗口继续保留星图原有的 16vp 左边距。 */
  private skyLeftNavigationInset(): number {
    const layout: AppWorkspaceLayout = this.appWorkspaceLayout();
    return layout.layoutClass === AppLayoutClass.EXPANDED ? layout.tabBarWidth : 0;
  }

  private miniBarPresentation(): AppMiniBarPresentation {
    const session: TaskSession | undefined = this.displayedTaskSession();
    if (session !== undefined && (session.status === SessionStatus.PREPARING ||
      session.status === SessionStatus.RUNNING || session.status === SessionStatus.WAITING_FOR_USER ||
      session.status === SessionStatus.INTERRUPTED)) {
      return {
        kind: AppMiniBarKind.ACTIVE_SESSION,
        title: session.target.name,
        detail: this.taskStage.length > 0 ? this.taskStage : session.statusDetail,
        progressText: session.kind === 'observation' ? '观测中' :
          `${session.completedFrames}/${session.plan.frameCount}`
      };
    }
    if (this.digitalTwinPlaying) {
      return {
        kind: AppMiniBarKind.DIGITAL_TWIN,
        title: $r('app.string.digital_twin_watermark'),
        detail: this.digitalTwinPhaseText.length > 0 ? this.digitalTwinPhaseText :
          $r('app.string.digital_twin_waiting'),
        progressText: $r('app.string.digital_twin_play')
      };
    }
    return { kind: AppMiniBarKind.HIDDEN, title: '', detail: '', progressText: '' };
  }

  /**
   * 一级导航必须在这里统一收口。离开星图时先终止高频交互和前摄，再让 HdsTabs 更新内容，
   * 否则规划页虽然已出现，普通星图的手势帧仍可能占用主线程。
   */
  private navigateToDestination(destination: AppDestination): void {
    if (destination === this.activeDestination) {
      if (destination === AppDestination.PLANNING) this.refreshPlanningAndWeather();
      return;
    }
    if (this.activeDestination === AppDestination.SKY && this.skyMode === 1) {
      this.clearNormalMotion();
      this.finishNormalSceneInteraction();
    }
    this.workspaceDirection = AppLayoutService.indexOf(destination) >
      AppLayoutService.indexOf(this.activeDestination) ? 1 : -1;
    this.activeDestination = destination;
    this.showCapturePanel = destination === AppDestination.SKY ? this.showCapturePanel : false;
    if (destination === AppDestination.PLANNING) {
      this.ensureActivePlanningTarget();
      this.skyOverlayPanel = 0;
      this.planningLocationEditorOpen = false;
      this.refreshPlanningAndWeather();
    } else if (destination === AppDestination.SKY) {
      this.skyChromeVisible = true;
      if (this.skyMode === 1) {
        this.prewarmGestureModel();
        this.updateNormalScene();
      } else {
        this.updateProjectedTargets(true);
      }
    }
    this.updateGestureCameraActivity();
  }

  private skyTopChromeY(): number {
    // 抽屉和手势预览仍由 Index 持有，必须与 SkyWorkspace 使用同一安全区计算。
    return this.skyViewportHeight < 420 ? 28 : 40;
  }

  private navigateToSection(section: number): void {
    if (section === 1) this.navigateToDestination(AppDestination.DEVICE);
    else if (section === 2) this.navigateToDestination(AppDestination.TASK);
    else if (section === 3) this.navigateToDestination(AppDestination.RESULTS);
    else this.navigateToDestination(AppDestination.SKY);
  }

  private navigateToImmersiveSky(): void {
    this.navigateToDestination(AppDestination.SKY);
    this.skyOverlayPanel = 0;
    this.skyChromeVisible = false;
    this.updateGestureCameraActivity();
    if (this.skyMode === 1) this.scheduleNormalSceneUpdate();
  }

  private openSkyPanel(panel: number): void {
    const willOpen: boolean = this.skyOverlayPanel !== panel;
    this.getUIContext().animateTo(MotionTokens.spring(), () => {
      this.activeDestination = AppDestination.SKY;
      this.skyChromeVisible = true;
      this.skyOverlayPanel = this.skyOverlayPanel === panel ? 0 : panel;
    });
    if (panel === 1 && willOpen) {
      this.prepareXiaoyiTargetEntry();
    }
    this.updateGestureCameraActivity();
    if (this.skyMode === 1) this.scheduleNormalSceneUpdate();
  }

  /** 点选和搜索必须显式打开面板，不能复用再次点击关闭的交互。 */
  private revealSkyPanel(panel: number): void {
    this.getUIContext().animateTo(MotionTokens.spring(), () => {
      this.activeDestination = AppDestination.SKY;
      this.skyChromeVisible = true;
      this.skyOverlayPanel = panel;
    });
    if (panel === 1) {
      this.prepareXiaoyiTargetEntry();
    }
    this.updateGestureCameraActivity();
    if (this.skyMode === 1) this.scheduleNormalSceneUpdate();
  }

  private selectSkyMode(mode: number): void {
    if (mode === this.skyMode) return;
    if (mode === 1 && this.skyMode === 0) {
      this.exitArExperiment();
      return;
    }
    const leavingSimulatedTime: boolean = mode === 0 &&
      this.normalTimeState.mode === NormalSkyTimeMode.SIMULATED;
    if (leavingSimulatedTime) {
      this.normalTimeState = NormalSkyTimeService.realtime(Date.now());
      this.operationMessage = 'AR 星图始终使用真实当前时间，已自动退出模拟时间';
    } else if (mode === 1 && this.normalTimeState.mode === NormalSkyTimeMode.REALTIME) {
      this.normalTimeState = NormalSkyTimeService.realtime(Date.now());
      /*
       * AR 能力检测属于 AR 页面上下文。此前在启动时记录的“设备不支持
       * AR Engine”会一直挂在普通星图上，遮挡天体并让用户误以为普通星图
       * 也不可用。切入普通星图时清理这类一次性提示；普通星图自身的
       * 定位、星表或规划错误仍会在对应操作中重新显示。
       */
      this.operationMessage = '';
    }
    this.getUIContext().animateTo(MotionTokens.standard(), () => {
      this.skyMode = mode;
    });
    if (mode === 0) {
      this.startArExperimentRuntime();
      this.clearNormalMotion();
      this.finishNormalSceneInteraction();
      this.setGestureEnabled(false);
      this.updateProjectedTargets(true);
    } else {
      this.prewarmGestureModel();
      this.updateGestureCameraActivity();
      this.updateNormalScene();
    }
  }

  private setCapturePanelVisible(visible: boolean): void {
    if (visible === this.showCapturePanel) return;
    this.getUIContext().animateTo(MotionTokens.standard(), () => {
      this.showCapturePanel = visible;
    });
    this.updateGestureCameraActivity();
  }

  private setGestureEnabled(value: boolean): void {
    if (!value) {
      this.gestureEnabled = false;
      this.updateGestureCameraActivity();
      this.gestureStatus = this.gestureModelReady ? '手势模型已就绪' : this.gestureCapabilityText();
      return;
    }
    // 相机输出或一次推理失败不代表模型文件失效；模型仍就绪时允许用户显式重试。
    if (this.gestureModelReady) this.gestureModelError = '';
    if (this.skyMode !== 1 || !this.gestureModelAvailable()) {
      this.gestureEnabled = false;
      this.updateGestureCameraActivity();
      if (!this.gestureModelLoading) this.prewarmGestureModel();
      this.operationMessage = this.gestureModelLoading ?
        '手势模型正在预热，请稍后再开启' : `手势控制未启动：${this.gestureCapabilityText()}`;
      return;
    }
    this.gestureEnabled = true;
    this.gestureModelError = '';
    this.updateGestureCameraActivity();
  }

  private gestureModelAvailable(): boolean {
    return this.gestureModelReady && !this.gestureModelLoading;
  }

  private gestureCapabilityText(): string {
    if (this.gestureModelLoading) return '正在预热手势模型';
    if (this.gestureModelError.length > 0) return this.gestureModelError;
    if (this.gestureModelReady) return this.gestureStatus;
    return '手势模型尚未就绪';
  }

  private gestureBackendText(status: HandLandmarkAnalyzerStatus): string {
    if (status.inferenceBackend === HandInferenceBackend.NNRT_ACCELERATOR) {
      return status.backendDeviceName.length > 0 ?
        `NNRT Accelerator 已启用 · ${status.backendDeviceName}` : 'NNRT Accelerator 已启用';
    }
    if (status.inferenceBackend === HandInferenceBackend.NNRT_GPU) {
      return status.backendDeviceName.length > 0 ?
        `NNRT GPU 已启用 · ${status.backendDeviceName}` : 'NNRT GPU 已启用';
    }
    if (status.inferenceBackend === HandInferenceBackend.CPU_DIAGNOSTIC) {
      return 'CPU 诊断模式（不建议实时使用）';
    }
    return '当前设备没有可用手势加速';
  }

  /**
   * 模型预热只读取 HAP 内的离线模型并创建推理会话，不创建 CameraKit 会话，
   * 因此进入普通星图不会提前弹出相机权限。用户明确开启手势后才挂载前摄组件。
   */
  private async prewarmGestureModel(): Promise<void> {
    if (this.gestureModelReady || this.gestureModelLoading || !this.pageVisible) return;
    const generation: number = ++this.gestureModelGeneration;
    this.gestureModelLoading = true;
    this.gestureModelError = '';
    this.gestureStatus = '正在预热手势模型';
    try {
      const status: HandLandmarkAnalyzerStatus = await this.handFrameSource.prewarm();
      if (!this.pageVisible || generation !== this.gestureModelGeneration) return;
      const ready: boolean = status.available && status.modelLoaded &&
        (status.state === HandLandmarkAnalyzerState.READY ||
          status.state === HandLandmarkAnalyzerState.ANALYZING);
      this.gestureModelReady = ready;
      if (ready) {
        this.gestureModelError = '';
        this.gestureStatus = this.gestureBackendText(status);
      } else {
        this.gestureModelError = status.message.length > 0 ? status.message : '手势模型初始化失败';
        this.gestureStatus = this.gestureModelError;
        this.gestureEnabled = false;
      }
    } catch (error) {
      if (!this.pageVisible || generation !== this.gestureModelGeneration) return;
      this.gestureModelReady = false;
      this.gestureEnabled = false;
      this.gestureModelError = error instanceof Error && error.message.length > 0 ?
        error.message : '手势模型初始化失败';
      this.gestureStatus = this.gestureModelError;
    } finally {
      if (this.pageVisible && generation === this.gestureModelGeneration) {
        this.gestureModelLoading = false;
        this.updateGestureCameraActivity();
      }
    }
  }

  /**
   * “模型已就绪”和“前摄正在运行”是两件事。抽屉、拍摄面板或其他工作区出现时，
   * 保留用户开关但卸载前摄；恢复时建立新的帧时间边界，旧推理回调不能进入视口。
   */
  private updateGestureCameraActivity(): void {
    const shouldRun: boolean = this.pageVisible && this.gestureEnabled && this.gestureModelAvailable() &&
      this.activeDestination === AppDestination.SKY && this.skyMode === 1 && this.skyOverlayPanel === 0 &&
      this.skyChromeVisible && !this.showCapturePanel;
    const activityChanged: boolean = shouldRun !== this.gestureCameraActive;
    if (activityChanged) {
      this.gestureCameraActive = shouldRun;
      this.gestureModelRunning = false;
      this.invalidateGestureSession();
    }
    if (shouldRun) {
      if (activityChanged) {
        this.gestureSessionStartedAtMs = Date.now();
        this.gestureStatus = '正在启动前摄识别';
      }
    } else if (this.gestureEnabled && this.gestureModelReady) {
      if (this.activeDestination !== AppDestination.SKY || this.skyMode !== 1) {
        this.gestureStatus = '已暂停：返回普通星图后恢复';
      } else if (this.showCapturePanel) {
        this.gestureStatus = '已暂停：关闭拍摄面板后恢复';
      } else if (this.skyOverlayPanel !== 0) {
        this.gestureStatus = '已暂停：关闭抽屉后恢复';
      } else if (!this.skyChromeVisible) {
        this.gestureStatus = '已暂停：显示界面控件后恢复';
      } else {
        this.gestureStatus = this.gestureBackendText(this.handFrameSource.getStatus().analyzer);
      }
    }
  }

  private invalidateGestureSession(): void {
    this.gestureSessionStartedAtMs = 0;
    this.lastAcceptedGestureFrameAtMs = 0;
    this.gestureSourceRunGeneration = 0;
    this.gestureInterpreter.reset();
    this.normalSkyInteractionController.endSingleHandTransform();
  }

  private applyHandFrameSourceStatus(status: HandFrameSourceStatus): void {
    if (!this.pageVisible) return;
    const analyzerReady: boolean = status.analyzer.available && status.analyzer.modelLoaded &&
      (status.analyzer.state === HandLandmarkAnalyzerState.READY ||
        status.analyzer.state === HandLandmarkAnalyzerState.ANALYZING);
    this.gestureModelReady = analyzerReady;
    this.gestureModelRunning = this.gestureCameraActive && status.state === HandFrameSourceState.RUNNING;
    if (this.gestureCameraActive && (status.state === HandFrameSourceState.PREPARING ||
      status.state === HandFrameSourceState.READY || status.state === HandFrameSourceState.RUNNING)) {
      this.gestureSourceRunGeneration = status.runGeneration;
    }
    const failed: boolean = status.state === HandFrameSourceState.ERROR ||
      status.analyzer.state === HandLandmarkAnalyzerState.ERROR ||
      status.analyzer.state === HandLandmarkAnalyzerState.UNAVAILABLE;
    if (failed) {
      this.gestureModelError = status.message.length > 0 ? status.message : status.analyzer.message;
      this.gestureStatus = this.gestureModelError;
      this.gestureEnabled = false;
      this.gestureCameraActive = false;
      this.invalidateGestureSession();
      return;
    }
    if (analyzerReady) this.gestureModelError = '';
    if (this.gestureCameraActive) {
      this.gestureStatus = status.message;
    } else if (!this.gestureEnabled && analyzerReady) {
      this.gestureStatus = '手势模型已就绪';
    }
  }

  private selectedTarget(): CelestialObject {
    if (this.selectedCustomTarget !== undefined && this.selectedCustomTarget.id === this.selectedTargetId) {
      return this.selectedCustomTarget;
    }
    const catalogTarget: CelestialObject | undefined = CelestialCatalog.getById(this.selectedTargetId);
    if (catalogTarget !== undefined) {
      return catalogTarget;
    }
    const fallback: CelestialObject | undefined = CelestialCatalog.getById('star-vega');
    if (fallback === undefined) {
      throw new Error('离线目录缺少默认目标 star-vega');
    }
    return fallback;
  }

  /**
   * Agent Framework Kit 需要同时通过系统能力、华为账号、隐私协议、网络和应用关联校验。
   * 探测只在页面可见期保留结果；离开页面后的迟到 Promise 不能再影响下一次进入的状态。
   */
  private async refreshXiaoyiAgentCapability(): Promise<void> {
    const generation: number = ++this.xiaoyiAgentCheckGeneration;
    if (!this.xiaoyiAgentService.isConfigured()) {
      this.xiaoyiAgentPhase = XiaoyiAgentPhase.NOT_CONFIGURED;
      return;
    }
    this.xiaoyiAgentPhase = XiaoyiAgentPhase.CHECKING;
    const context: common.UIAbilityContext | undefined =
      AppStorage.get<common.UIAbilityContext>('uiAbilityContext');
    const phase: XiaoyiAgentPhase = await this.xiaoyiAgentService.inspect(context);
    if (!this.pageVisible || generation !== this.xiaoyiAgentCheckGeneration) {
      return;
    }
    this.xiaoyiAgentPhase = phase;
  }

  /**
   * 只在用户打开天体详情时准备小艺入口，避免应用启动时无意义地触发账号、网络或隐私相关探测。
   * 已成功的能力结果在本次页面生命周期内复用；失败状态在下一次打开详情时允许重新检查。
   */
  private prepareXiaoyiTargetEntry(): void {
    const target: CelestialObject = this.selectedTarget();
    this.xiaoyiAgentQueryTargetId = target.id;
    this.xiaoyiAgentQueryText = this.xiaoyiAgentService.buildTargetQuery(target);
    if (this.xiaoyiAgentPhase === XiaoyiAgentPhase.READY) {
      return;
    }
    this.refreshXiaoyiAgentCapability();
  }

  /**
   * 小艺系统组件只在用户主动点击后才加载。这样模拟器或旧系统即使缺少 Agent HSP，
   * 也不会影响星图、规划、设备和任务的正常启动。
   */
  private openXiaoyiAgent(): void {
    if (this.xiaoyiAgentPhase !== XiaoyiAgentPhase.READY) {
      return;
    }
    AppStorage.setOrCreate<string>('xiaoyiAgentQueryText', this.xiaoyiAgentQueryText);
    AppStorage.setOrCreate<string>('xiaoyiAgentTargetName', this.selectedTarget().nameZh);
    router.pushUrl({ url: 'pages/XiaoyiAgent' }).catch((): void => {
      this.xiaoyiAgentPhase = XiaoyiAgentPhase.INTERNAL_ERROR;
    });
  }

  private shouldShowXiaoyiAgentRetry(): boolean {
    return this.xiaoyiAgentPhase !== XiaoyiAgentPhase.NOT_CONFIGURED &&
      this.xiaoyiAgentPhase !== XiaoyiAgentPhase.CHECKING &&
      this.xiaoyiAgentPhase !== XiaoyiAgentPhase.READY;
  }

  private xiaoyiAgentStatusText(): Resource {
    if (this.xiaoyiAgentPhase === XiaoyiAgentPhase.NOT_CONFIGURED) {
      return $r('app.string.xiaoyi_agent_not_configured');
    }
    if (this.xiaoyiAgentPhase === XiaoyiAgentPhase.CONTEXT_UNAVAILABLE) {
      return $r('app.string.xiaoyi_agent_context_unavailable');
    }
    if (this.xiaoyiAgentPhase === XiaoyiAgentPhase.DEVICE_UNSUPPORTED) {
      return $r('app.string.xiaoyi_agent_device_unsupported');
    }
    if (this.xiaoyiAgentPhase === XiaoyiAgentPhase.PRIVACY_AGREEMENT_REQUIRED) {
      return $r('app.string.xiaoyi_agent_privacy_required');
    }
    if (this.xiaoyiAgentPhase === XiaoyiAgentPhase.HUAWEI_ID_REQUIRED) {
      return $r('app.string.xiaoyi_agent_huawei_id_required');
    }
    if (this.xiaoyiAgentPhase === XiaoyiAgentPhase.NETWORK_UNAVAILABLE) {
      return $r('app.string.xiaoyi_agent_network_unavailable');
    }
    if (this.xiaoyiAgentPhase === XiaoyiAgentPhase.AGENT_CONFIGURATION_INVALID) {
      return $r('app.string.xiaoyi_agent_configuration_invalid');
    }
    if (this.xiaoyiAgentPhase === XiaoyiAgentPhase.AGENT_UNAVAILABLE_FOR_APP) {
      return $r('app.string.xiaoyi_agent_unavailable_for_app');
    }
    return $r('app.string.xiaoyi_agent_internal_error');
  }

  private xiaoyiAgentStatusColor(): ResourceColor {
    if (this.xiaoyiAgentPhase === XiaoyiAgentPhase.READY) {
      return $r('app.color.app_success');
    }
    if (this.xiaoyiAgentPhase === XiaoyiAgentPhase.CHECKING) {
      return $r('app.color.app_brand');
    }
    if (this.xiaoyiAgentPhase === XiaoyiAgentPhase.NOT_CONFIGURED ||
      this.xiaoyiAgentPhase === XiaoyiAgentPhase.PRIVACY_AGREEMENT_REQUIRED ||
      this.xiaoyiAgentPhase === XiaoyiAgentPhase.HUAWEI_ID_REQUIRED ||
      this.xiaoyiAgentPhase === XiaoyiAgentPhase.AGENT_UNAVAILABLE_FOR_APP) {
      return $r('app.color.app_warning');
    }
    return $r('app.color.app_error');
  }

  private performTargetSearch(): void {
    const keyword: string = this.targetSearch.trim();
    if (keyword.length === 0) {
      this.operationMessage = '请输入天体名称、Messier 编号、HIP/HYG 标识或星座名';
      return;
    }
    const catalogMatches: CelestialObject[] = CelestialCatalog.search(keyword, 1);
    if (catalogMatches.length > 0) {
      this.selectedCustomTarget = catalogMatches[0];
      this.selectedTargetId = catalogMatches[0].id;
      this.operationMessage = `已从离线天体目录选择 ${catalogMatches[0].nameZh}`;
      this.focusNormalSkyOnSelected();
      this.refreshPlanning();
      this.revealSkyPanel(1);
      return;
    }
    if (this.visibleStarCatalog.isLoaded()) {
      const stars: VisibleStar[] = this.visibleStarCatalog.search(keyword, 1);
      if (stars.length > 0) {
        this.selectedCustomTarget = this.visibleStarCatalog.toCelestialObject(stars[0]);
        this.selectedTargetId = this.selectedCustomTarget.id;
        this.operationMessage = `已从 HYG 离线星表选择 ${this.selectedCustomTarget.nameZh}`;
        this.focusNormalSkyOnSelected();
        this.refreshPlanning();
        this.revealSkyPanel(1);
        return;
      }
    }
    this.operationMessage = this.visibleStarCatalog.isLoaded() ?
      `离线目录中未找到“${keyword}”` : `天体目录中未找到“${keyword}”，HYG 恒星表仍在加载`;
  }

  private selectedCoordinate(): EquatorialCoordinate | undefined {
    return EphemerisService.skyCoordinate(this.selectedTarget(), this.activeSkyTimestampMs());
  }

  private selectedHorizontal(): HorizontalCoordinate | undefined {
    if (this.observer === undefined) {
      return undefined;
    }
    const currentObserver: ObserverState = {
      latitudeDegrees: this.observer.latitudeDegrees,
      longitudeDegrees: this.observer.longitudeDegrees,
      elevationMeters: this.observer.elevationMeters,
      timestampMs: this.activeSkyTimestampMs()
    };
    return EphemerisService.horizontalCoordinate(
      this.selectedTarget(), currentObserver, currentObserver.timestampMs, RefractionMode.NORMAL);
  }

  private magnitudeText(): string {
    const appearance: SolarSystemAppearance | undefined = this.selectedAppearance();
    if (appearance !== undefined) return appearance.magnitude.toFixed(2);
    const magnitude: number | undefined = this.selectedTarget().magnitude;
    return magnitude === undefined ? '--' : magnitude.toFixed(2);
  }

  private coordinateText(): string {
    const coordinate: EquatorialCoordinate | undefined = this.selectedCoordinate();
    if (coordinate === undefined) {
      return '按当前时间计算';
    }
    return coordinate.raHours.toFixed(3) + 'h / ' + coordinate.decDegrees.toFixed(2) + '°';
  }

  private targetAltitudeText(): string {
    const horizontal: HorizontalCoordinate | undefined = this.selectedHorizontal();
    return horizontal === undefined ? '--' : `${horizontal.altitudeDegrees.toFixed(1)}°`;
  }

  private targetAzimuthText(): string {
    const horizontal: HorizontalCoordinate | undefined = this.selectedHorizontal();
    return horizontal === undefined ? '--' : `${horizontal.azimuthDegrees.toFixed(1)}°`;
  }

  private angularSizeText(): string {
    const appearance: SolarSystemAppearance | undefined = this.selectedAppearance();
    if (appearance !== undefined && appearance.angularDiameterArcSeconds > 0.0) {
      if (appearance.angularDiameterArcSeconds >= 60.0) {
        return (appearance.angularDiameterArcSeconds / 60.0).toFixed(2) + '\'';
      }
      return appearance.angularDiameterArcSeconds.toFixed(1) + '"';
    }
    const size: number | undefined = this.selectedTarget().angularSizeDegrees;
    if (size === undefined || size === 0) {
      return '恒星点源';
    }
    return size.toFixed(2) + '°';
  }

  private selectedAppearance(): SolarSystemAppearance | undefined {
    return EphemerisService.appearance(this.selectedTarget(), this.activeSkyTimestampMs());
  }

  private solarSystemAppearanceText(): string {
    const appearance: SolarSystemAppearance | undefined = this.selectedAppearance();
    if (appearance === undefined) return '按当前时刻计算';
    if (appearance.objectId === 'solar-sun') return '完整日面 · 普通 GOTO 永久禁用';
    let result: string = `照明 ${(appearance.illuminatedFraction * 100.0).toFixed(1)}%`;
    if (appearance.objectId === 'solar-moon' && appearance.moonPhaseDegrees !== undefined) {
      result = `${this.moonPhaseLabel(appearance.moonPhaseDegrees)} · ${result}`;
    }
    if (appearance.ringTiltDegrees !== undefined) {
      const sign: string = appearance.ringTiltDegrees >= 0.0 ? '+' : '';
      result += ` · 环倾角 ${sign}${appearance.ringTiltDegrees.toFixed(1)}°`;
    } else if (appearance.objectId === 'solar-moon' || appearance.objectId === 'planet-mercury' ||
      appearance.objectId === 'planet-venus') {
      result += ` · 相位角 ${appearance.phaseAngleDegrees.toFixed(1)}°`;
    }
    return result;
  }

  private solarSystemDistanceText(): string {
    const appearance: SolarSystemAppearance | undefined = this.selectedAppearance();
    if (appearance === undefined) return '--';
    if (appearance.objectId === 'solar-moon') {
      return `${(appearance.distanceAu * 149597870.7).toFixed(0)} km`;
    }
    return `${appearance.distanceAu.toFixed(4)} AU`;
  }

  private moonPhaseLabel(phaseDegrees: number): string {
    const normalized: number = AstronomyService.normalizeDegrees(phaseDegrees);
    if (normalized < 22.5 || normalized >= 337.5) return '朔月';
    if (normalized < 67.5) return '娥眉月';
    if (normalized < 112.5) return '上弦月';
    if (normalized < 157.5) return '盈凸月';
    if (normalized < 202.5) return '满月';
    if (normalized < 247.5) return '亏凸月';
    if (normalized < 292.5) return '下弦月';
    return '残月';
  }

  private selectedVisibilityText(): string {
    if (this.observer === undefined) return '待设置地点';
    if (this.selectedCoordinate() === undefined) return '仅资料';
    const horizontal: HorizontalCoordinate | undefined = this.selectedHorizontal();
    if (horizontal === undefined) return '待计算';
    if (horizontal.altitudeDegrees >= 20) return '当前适合';
    if (horizontal.altitudeDegrees >= 0) return '低空可见';
    return '地平线下';
  }

  private selectedVisibilityColor(): ResourceColor {
    const horizontal: HorizontalCoordinate | undefined = this.selectedHorizontal();
    if (horizontal === undefined) return $r('app.color.app_text_secondary');
    if (horizontal.altitudeDegrees >= 20) return $r('app.color.app_success');
    if (horizontal.altitudeDegrees >= 0) return $r('app.color.app_warning');
    return $r('app.color.app_text_tertiary');
  }

  private isSelectedTargetPlanned(): boolean {
    return this.plannedTargetIds.includes(this.selectedTargetId);
  }

  private addSelectedTargetToPlan(): void {
    this.planningCoordinator.addSelectedTarget();
  }

  /**
   * 目标详情的“查看规划”属于星图上下文：保留选中的目标并打开覆盖式规划抽屉，
   * 不能跳转一级规划工作区，否则用户会丢失正在浏览的天区和目标详情。
   */
  private openPlanningForSelectedTarget(): void {
    this.planningCoordinator.openSelectedTarget();
    this.revealSkyPanel(2);
  }

  private addActivePlanningTargetToPlan(): void {
    this.planningCoordinator.addActiveTarget();
  }

  private removePlannedTarget(targetId: string): void {
    this.planningCoordinator.removeTarget(targetId);
  }

  private selectPlanningTarget(targetId: string): void {
    this.planningCoordinator.selectTarget(targetId);
  }

  private ensureActivePlanningTarget(): void {
    this.planningCoordinator.ensureActiveTarget();
  }

  private activePlanningTarget(): CelestialObject {
    return this.planningCoordinator.activeTarget();
  }

  private planningPeriod(): ObservationNightPeriod {
    return this.planningPeriodState;
  }

  private planningPageState(): PlanningPageState {
    return this.planningPageStateValue;
  }

  private refreshPlanningAndWeather(): void {
    this.planningCoordinator.refreshPlanningAndWeather();
  }

  private selectPlanningDay(dayOffset: number): void {
    this.planningCoordinator.selectDay(dayOffset);
  }

  private togglePlanningLocationEditor(): void {
    this.planningCoordinator.toggleLocationEditor();
  }

  private applyManualPlanningLocation(): void {
    this.planningCoordinator.applyManualLocation();
  }

  private async refreshWeatherForecast(): Promise<void> {
    await this.planningCoordinator.refreshWeatherForecast();
  }

  private refreshPlanning(): void {
    this.planningCoordinator.refreshPlanning();
  }

  /** 将协调器的固定状态快照映射到 ArkUI；页面不再拼装规划异步结果。 */
  private applyPlanningCoordinatorState(state: PlanningCoordinatorState): void {
    this.planningDayOffset = state.planningDayOffset;
    this.plannedTargetIds = state.plannedTargetIds;
    this.activePlanningTargetId = state.activePlanningTargetId;
    this.plannedTargetSummaries = state.plannedTargetSummaries;
    this.planningResult = state.planningResult;
    this.activePlanningResult = state.activePlanningResult;
    this.activePlanningSnapshot = state.activePlanningSnapshot;
    this.planningBusy = state.planningBusy;
    this.planningLocationBusy = state.planningLocationBusy;
    this.planningLocationProvisional = state.planningLocationProvisional;
    this.planningLocationSource = state.planningLocationSource;
    this.manualLatitudeText = state.manualLatitudeText;
    this.manualLongitudeText = state.manualLongitudeText;
    this.weatherStatus = state.weatherStatus;
    this.weatherMessage = state.weatherMessage;
    this.weatherDetailsValue = state.weatherDetailsText;
    this.weatherSourceShortValue = state.weatherSourceShortText;
    this.weatherRequiresConfirmationValue = state.weatherRequiresConfirmation;
    this.observer = state.observer;
    this.locationText = state.locationText;
    this.locationAccuracy = state.locationAccuracy;
    this.planningLocationEditorOpen = state.planningLocationEditorOpen;
    this.planningPeriodState = state.period;
    this.planningPageStateValue = state.pageState;
  }

  private weatherStatusColor(): ResourceColor {
    if (this.weatherStatus === WeatherDataStatus.LIVE) return $r('app.color.app_brand');
    if (this.weatherStatus === WeatherDataStatus.CACHED || this.weatherStatus === WeatherDataStatus.LOADING) {
      return $r('app.color.app_warning');
    }
    return $r('app.color.app_text_secondary');
  }

  private planningRecommendationTitle(): string {
    if (this.planningResult === undefined) return '等待规划';
    if (this.weatherStatus === WeatherDataStatus.LOADING) return '正在更新预报';
    if (this.weatherStatus === WeatherDataStatus.NOT_REQUESTED ||
      this.weatherStatus === WeatherDataStatus.UNAVAILABLE) return '仅天文条件';
    if (this.weatherRequiresConfirmation()) return '天气待确认';
    const nightLabel: string = this.planningDayOffset === 0 ? '今晚' : '明晚';
    if (this.planningResult.recommendation === OutingRecommendation.GOOD) return `${nightLabel}条件较好`;
    if (this.planningResult.recommendation === OutingRecommendation.CAUTION) return `${nightLabel}条件一般`;
    if (this.planningResult.recommendation === OutingRecommendation.POOR) return `${nightLabel}暂不推荐`;
    if (this.planningResult.recommendation === OutingRecommendation.ASTRONOMY_ONLY) return '仅天文条件';
    return '暂无窗口';
  }

  private planningRecommendationColor(): ResourceColor {
    if (this.weatherStatus === WeatherDataStatus.LOADING || this.weatherRequiresConfirmation()) {
      return $r('app.color.app_warning');
    }
    return this.planningResult === undefined ? $r('app.color.app_text_secondary') :
      this.recommendationColor(this.planningResult.recommendation);
  }

  /**
   * Open-Meteo 提供的是逐小时预报，不是现场实况。缓存或获取超过三小时后仍可用于参考，
   * 但界面必须降级为“天气待确认”，避免给用户过度确定的出行建议。
   */
  private weatherRequiresConfirmation(): boolean {
    return this.weatherRequiresConfirmationValue;
  }

  private weatherSourceShortText(): string {
    return this.weatherSourceShortValue;
  }

  private planningPeekWindowText(): string {
    if (this.planningResult === undefined) {
      return `${this.selectedVisibilityText()} · ${this.targetAltitudeText()}`;
    }
    if (this.planningResult.recommendedCaptureWindow !== undefined) {
      return `${this.formatClockTime(this.planningResult.recommendedCaptureWindow.startAtMs)}–` +
        `${this.formatClockTime(this.planningResult.recommendedCaptureWindow.endAtMs)}`;
    }
    if (this.planningResult.bestWindow !== undefined) {
      return `天文 ${this.formatClockTime(this.planningResult.bestWindow.startAtMs)}–` +
        `${this.formatClockTime(this.planningResult.bestWindow.endAtMs)}`;
    }
    return `${this.selectedVisibilityText()} · ${this.targetAltitudeText()}`;
  }

  private recommendationColor(recommendation: OutingRecommendation): ResourceColor {
    if (recommendation === OutingRecommendation.GOOD) return $r('app.color.app_success');
    if (recommendation === OutingRecommendation.CAUTION ||
      recommendation === OutingRecommendation.ASTRONOMY_ONLY) return $r('app.color.app_warning');
    if (recommendation === OutingRecommendation.POOR) return $r('app.color.app_error');
    return $r('app.color.app_text_tertiary');
  }

  private planningEventText(kind: string): string {
    if (this.planningResult === undefined) return '--';
    if (kind === 'rise') {
      if (this.planningResult.riseTransitSet.status === VisibilityStatus.ALWAYS_ABOVE_HORIZON) return '整段可见';
      return this.formatPlanningTime(this.planningResult.riseTransitSet.riseAtMs);
    }
    if (kind === 'set') return this.formatPlanningTime(this.planningResult.riseTransitSet.setAtMs);
    return this.formatPlanningTime(this.planningResult.riseTransitSet.transitAtMs);
  }

  private formatPlanningTime(timestampMs?: number): string {
    if (timestampMs === undefined) return '--';
    const date: Date = new Date(timestampMs);
    return `${this.pad2(date.getMonth() + 1)}-${this.pad2(date.getDate())} ` +
      `${this.pad2(date.getHours())}:${this.pad2(date.getMinutes())}`;
  }

  private formatClockTime(timestampMs: number): string {
    const date: Date = new Date(timestampMs);
    return `${this.pad2(date.getHours())}:${this.pad2(date.getMinutes())}`;
  }

  private connectionText(state: ConnectionState): string {
    if (state === ConnectionState.CONNECTED) return '已连接';
    if (state === ConnectionState.CONNECTING) return '连接中';
    if (state === ConnectionState.ERROR) return '异常';
    if (state === ConnectionState.SIMULATED) return '模拟';
    return '未连接';
  }

  private connectionColor(state: ConnectionState): ResourceColor {
    if (state === ConnectionState.CONNECTED) return $r('app.color.app_success');
    if (state === ConnectionState.CONNECTING) return $r('app.color.app_warning');
    if (state === ConnectionState.ERROR) return $r('app.color.app_error');
    if (state === ConnectionState.SIMULATED) return $r('app.color.app_brand');
    return $r('app.color.app_text_tertiary');
  }

  private sectionTitle(): string {
    if (this.activeDestination === AppDestination.SKY) return this.skyMode === 0 ? 'AR 寻星' : '普通星图';
    if (this.activeDestination === AppDestination.PLANNING) return '观测规划';
    if (this.activeDestination === AppDestination.DEVICE) return '设备控制';
    if (this.activeDestination === AppDestination.TASK) return '拍摄任务';
    return '图像后期';
  }

  private sectionSubtitle(): string {
    if (this.activeDestination === AppDestination.SKY) return '定位、姿态与离线星表驱动的实时天空视图';
    if (this.activeDestination === AppDestination.PLANNING) return '目标可见窗口、月光与逐小时天气预报联合评估';
    if (this.activeDestination === AppDestination.DEVICE) return 'OnStepX 赤道仪与 EOS R7 网关';
    if (this.activeDestination === AppDestination.TASK) return '板解析、漂移校正、堆栈与延时视频';
    return '原片、堆栈和受约束 AI 结果可追溯对比';
  }

  private currentTimeText(): string {
    // 只有普通星图允许显示模拟时间；设备、任务和后期页始终使用真实设备时钟。
    const timestampMs: number = this.activeDestination === AppDestination.SKY ?
      this.activeSkyTimestampMs() : Date.now();
    const date: Date = new Date(timestampMs);
    return this.pad2(date.getHours()) + ':' + this.pad2(date.getMinutes());
  }

  private weatherDetailsText(): string {
    return this.weatherDetailsValue;
  }

  private activeSkyTimestampMs(): number {
    return this.skyMode === 1 ? this.normalTimeState.timestampMs : Date.now();
  }

  private simulatedDeviceTimeBlocked(): boolean {
    return ObservationExecutionPolicy.blocksDeviceTime(
      this.skyMode === 1, this.normalTimeState.mode);
  }

  private pad2(value: number): string {
    return value < 10 ? '0' + value.toString() : value.toString();
  }

  private canStartCapture(): boolean {
    return this.taskSessionCoordinator.canStartCapture();
  }

  private captureReadinessText(): string {
    return this.taskSessionCoordinator.captureReadinessText();
  }

  private adjustSetting(setting: number, delta: number, minimum: number, maximum: number): void {
    this.taskSessionCoordinator.adjustSetting(setting, delta, minimum, maximum);
  }

  private clamp(value: number, minimum: number, maximum: number): number {
    return Math.max(minimum, Math.min(maximum, value));
  }

  private async loadVisibleStarCatalog(): Promise<void> {
    const context: common.UIAbilityContext | undefined =
      AppStorage.get<common.UIAbilityContext>('uiAbilityContext');
    if (context === undefined) {
      this.catalogStatus = '星表上下文不可用';
      return;
    }
    try {
      const metadata: VisibleStarCatalogMetadata = await this.visibleStarCatalog.load(context);
      this.catalogStatus = `${metadata.loadedCount.toLocaleString()} 星 · 离线`;
      // 星表按星等排序，预先缓存天穹所需上限，姿态刷新时不再复制全部 8921 条记录。
      this.domeCatalogStars = this.visibleStarCatalog.filterByMagnitude(5.8, 860);
      this.ensureNativeSkyCatalogUploaded();
      this.updateNormalScene();
      this.updateProjectedTargets(true);
    } catch (error) {
      this.catalogStatus = '离线星表加载失败';
      this.operationMessage = `星表加载失败：${error}`;
    }
  }

  private selectedTypeText(): string {
    const type: CelestialType = this.selectedTarget().type;
    if (type === CelestialType.STAR) return '恒星';
    if (type === CelestialType.CONSTELLATION) return '星座';
    if (type === CelestialType.MESSIER) return 'Messier 深空天体';
    if (type === CelestialType.SUN) return '太阳';
    if (type === CelestialType.MOON) return '月球';
    if (type === CelestialType.PLANET) return '行星';
    return '天体';
  }

  private async loadNormalSkyCatalog(): Promise<void> {
    const context: common.UIAbilityContext | undefined =
      AppStorage.get<common.UIAbilityContext>('uiAbilityContext');
    if (context === undefined) {
      this.normalCatalogStatus = '星座线上下文不可用';
      return;
    }
    try {
      const metadata: NormalSkyCatalogMetadata = await this.normalSkyCatalog.load(context);
      this.normalCatalogStatus = `${metadata.constellationCount} 星座 · 离线`;
      this.ensureNativeSkyCatalogUploaded();
      this.updateNormalScene();
    } catch (error) {
      this.normalCatalogStatus = '离线星座线加载失败';
      this.operationMessage = `星座线加载失败：${error}`;
    }
  }

  private ensureNativeSkyCatalogUploaded(): void {
    const message: string = this.nativeSkyRenderCoordinator.ensureCatalogUploaded(
      this.visibleStarCatalog, this.normalSkyCatalog);
    if (message.length > 0) this.operationMessage = message;
  }

  private normalSkySize(): SkyMapSize {
    return {
      widthPixels: Math.max(1.0, this.skyViewportWidth),
      heightPixels: Math.max(1.0, this.skyViewportHeight)
    };
  }

  private applyNormalViewState(viewState: NormalSkyViewState): void {
    this.normalViewState = NormalSkyViewStateService.normalizeState(viewState);
    this.normalViewport = NormalSkyViewStateService.snapshot(this.normalViewState);
    this.normalViewportGeneration++;
    this.submitNativeSkyFrame();
  }

  private normalObserver(timestampMs: number): ObserverState | undefined {
    if (this.observer === undefined) {
      return undefined;
    }
    return {
      latitudeDegrees: this.observer.latitudeDegrees,
      longitudeDegrees: this.observer.longitudeDegrees,
      elevationMeters: this.observer.elevationMeters,
      timestampMs: timestampMs
    };
  }

  private updateNormalScene(): void {
    this.clearScheduledNormalSceneUpdate();
    this.rebuildNormalScene();
    this.submitNativeSkyFrame();
  }

  private scheduleNormalSceneUpdate(interactive: boolean = false): void {
    if (interactive) {
      if (this.hasVisibleNativeSkyStaticCatalog()) {
        // GPU 已拥有全天恒星和星座线；交互中只提交四元数，停手后再重建一次标签和命中目录。
        return;
      }
      /*
       * 目录层恢复已通过真机验证的球面重投影链路。上一版把旧视口整体做仿射变换，
       * 长距离拖动后没有新星可补入，宽视场和天极附近还会产生旋转、缩放锚点漂移。
       * 正式高清银河将由 Native GPU 使用同一四元数绘制，不再把二维近似放回此链路。
       */
      if (this.normalSceneFramePending) return;
      this.normalSceneFramePending = true;
      this.getUIContext().postFrameCallback(this.normalSceneFrameCallback);
      return;
    }
    if (this.normalSceneUpdateTimer >= 0) return;
    this.normalSceneUpdateTimer = setTimeout(() => {
      this.normalSceneUpdateTimer = -1;
      this.rebuildNormalScene();
    }, 16);
  }

  private flushNormalSceneFrame(frameTimeInNano: number): void {
    if (!this.normalSceneFramePending) {
      return;
    }
    if (this.activeDestination !== AppDestination.SKY || this.skyMode !== 1) {
      this.normalSceneFramePending = false;
      return;
    }
    if (this.lastNormalSceneFrameTimeNs > 0.0 &&
      frameTimeInNano - this.lastNormalSceneFrameTimeNs < NORMAL_SCENE_MIN_FRAME_INTERVAL_NS) {
      this.getUIContext().postFrameCallback(this.normalSceneFrameCallback);
      return;
    }
    this.normalSceneFramePending = false;
    this.lastNormalSceneFrameTimeNs = frameTimeInNano;
    this.rebuildNormalScene();
  }

  private clearScheduledNormalSceneUpdate(): void {
    // postFrameCallback 没有取消接口；清除 pending 后，已入队回调会安全地空操作。
    this.normalSceneFramePending = false;
    this.lastNormalSceneFrameTimeNs = 0.0;
    if (this.normalSceneUpdateTimer >= 0) {
      clearTimeout(this.normalSceneUpdateTimer);
      this.normalSceneUpdateTimer = -1;
    }
  }

  private rebuildNormalScene(): void {
    const timestampMs: number = this.normalTimeState.timestampMs;
    this.normalScene = this.normalSkySceneService.build({
      viewport: this.normalViewport,
      size: this.normalSkySize(),
      layers: this.normalLayers,
      selectedTargetId: this.selectedTargetId,
      timestampMs: timestampMs,
      observer: this.normalObserver(timestampMs),
      guideInsets: this.normalSkyGuideInsets(),
      interactive: this.normalSceneInteractive,
      showDirectionMarkers: NormalSkyLayoutService.showDirectionMarkers(
        this.useSkyBottomSheet(), this.skyOverlayPanel)
    });
    this.ensureNativeSkyDynamicObjectsUploaded(timestampMs);
    this.ensureNativeSkyDeepSkyObjectsUploaded();
  }

  private ensureNativeSkyDynamicObjectsUploaded(timestampMs: number): void {
    if (this.normalBackdropMode !== SkyBackdropMode.VISIBLE_PHOTOGRAPHY) return;
    const message: string = this.nativeSkyRenderCoordinator.ensureDynamicObjects(
      timestampMs, this.selectedTargetId);
    if (message.length > 0) this.operationMessage = message;
  }

  private ensureNativeSkyDeepSkyObjectsUploaded(): void {
    if (this.normalBackdropMode !== SkyBackdropMode.VISIBLE_PHOTOGRAPHY) return;
    const message: string = this.nativeSkyRenderCoordinator.ensureDeepSkyObjects(
      this.selectedTargetId);
    if (message.length > 0) this.operationMessage = message;
  }

  private isPhotographyBackdropActive(): boolean {
    return this.pageVisible && this.activeDestination === AppDestination.SKY && this.skyMode === 1 &&
      this.normalBackdropMode === SkyBackdropMode.VISIBLE_PHOTOGRAPHY;
  }

  /** 首帧成功且视场足够宽时才露出 GPU 银河；深视场继续使用清晰的目录导航星图。 */
  private hasVisibleSkySurveyBackdrop(): boolean {
    return this.nativeSkyRenderCoordinator.hasVisibleBackdrop(
      this.isPhotographyBackdropActive(), this.normalViewport.fieldOfViewDegrees);
  }

  private hasVisibleNativeSkyStaticCatalog(): boolean {
    return this.nativeSkyRenderCoordinator.hasVisibleStaticCatalog(
      this.isPhotographyBackdropActive(), this.normalViewport.fieldOfViewDegrees);
  }

  private nativeSkyLayerMask(): number {
    return this.nativeSkyRenderCoordinator.layerMask(
      this.normalLayers, this.normalSceneInteractive,
      this.hasVisibleNativeSkyStaticCatalog(), this.observer !== undefined,
      this.hasVisibleSkySurveyBackdrop());
  }

  /**
   * 直接跨 NAPI 提交当前四元数和地点快照，避免为了更新 GPU 的 13 个数字而让整个 Index 响应。
   * 原生侧只保留最新快照；即使 120 Hz 触摸产生更快事件，也不会形成待绘队列。
   */
  private submitNativeSkyFrame(): void {
    this.nativeSkyRenderCoordinator.submitFrame(
      this.isPhotographyBackdropActive(), this.normalViewportGeneration,
      this.normalViewState, this.skyViewportWidth, this.skyViewportHeight,
      this.normalTimeState.timestampMs, this.nativeSkyLayerMask(), this.observer);
  }

  /** 原生 READY 仅能由首帧成功交换触发，Surface 创建和 EGL 初始化期间继续保留导航星图。 */
  private applyNativeSkyRendererPhase(phase: SkyGpuRendererPhase, message: string): void {
    this.nativeSkyRenderCoordinator.applyRendererPhase(phase, message);
  }

  private setNormalLayer(layer: number, enabled: boolean): void {
    const next: SkyLayerVisibility = {
      galacticPlane: this.normalLayers.galacticPlane,
      constellationLines: this.normalLayers.constellationLines,
      equatorialGrid: this.normalLayers.equatorialGrid,
      ecliptic: this.normalLayers.ecliptic,
      horizon: this.normalLayers.horizon,
      deepSky: this.normalLayers.deepSky,
      solarSystem: this.normalLayers.solarSystem,
      directionGuides: this.normalLayers.directionGuides
    };
    if (layer === 0) next.galacticPlane = enabled;
    if (layer === 1) next.constellationLines = enabled;
    if (layer === 2) next.equatorialGrid = enabled;
    if (layer === 3) next.ecliptic = enabled;
    if (layer === 4) next.horizon = enabled;
    if (layer === 5) next.deepSky = enabled;
    if (layer === 6) next.solarSystem = enabled;
    if (layer === 7) next.directionGuides = enabled;
    this.normalLayers = next;
    this.submitNativeSkyFrame();
    this.updateNormalScene();
  }

  private setNormalSkyBackdropMode(mode: SkyBackdropMode): void {
    if (mode === this.normalBackdropMode) {
      return;
    }
    this.normalBackdropMode = mode;
    if (mode === SkyBackdropMode.NAVIGATION) {
      this.nativeSkyRenderCoordinator.disable();
      this.operationMessage = '已切换为导航星图';
    } else {
      this.operationMessage = '已切换为摄影底图；仅作视觉参考，不参与定位或设备控制';
    }
    this.updateNormalScene();
  }

  private normalSkyGuideInsets(): SkyGuideInsets {
    return NormalSkyLayoutService.guideInsets({
      viewportWidth: this.skyViewportWidth,
      viewportHeight: this.skyViewportHeight,
      chromeVisible: this.skyChromeVisible,
      compact: this.useSkyBottomSheet(),
      overlayPanel: this.skyOverlayPanel,
      drawerWidth: this.skyDrawerWidth(),
      layerPanelOpen: this.normalLayerPanelOpen
    });
  }

  private homeNormalSky(): void {
    this.normalSkyInteractionController.home(
      this.normalObserver(this.normalTimeState.timestampMs), this.normalViewState.orientation);
    this.updateNormalScene();
  }

  private resetNormalSkyNorth(): void {
    this.normalSkyInteractionController.resetNorth(
      this.normalObserver(this.normalTimeState.timestampMs));
    this.updateNormalScene();
  }

  private toggleNormalSkyOrientation(): void {
    this.clearNormalMotion();
    const orientation: SkyMapOrientation =
      this.normalViewState.orientation === SkyMapOrientation.EQUATORIAL_NORTH_UP ?
        SkyMapOrientation.HORIZON_ZENITH : SkyMapOrientation.EQUATORIAL_NORTH_UP;
    this.normalSkyInteractionController.home(
      this.normalObserver(this.normalTimeState.timestampMs), orientation);
    if (orientation === SkyMapOrientation.HORIZON_ZENITH && this.observer === undefined) {
      this.operationMessage = '地平线需要观测地点；当前仍可浏览完整离线天球';
    } else {
      this.operationMessage = orientation === SkyMapOrientation.HORIZON_ZENITH ?
        '已切换为天顶居中的地平视图' : '已切换为北上东左的赤道视图';
    }
    this.updateNormalScene();
  }

  private returnNormalSkyToRealtime(): void {
    this.normalTimeState = NormalSkyTimeService.realtime(Date.now());
    this.normalSkySceneService.invalidateForTimeSelection();
    this.operationMessage = '普通星图已回到真实当前时间';
    this.updateNormalScene();
  }

  private selectNormalSkyTime(timestampMs: number): void {
    this.clearNormalMotion();
    this.normalTimeState = NormalSkyTimeService.selectTime(
      this.normalTimeState, timestampMs);
    this.normalSkySceneService.invalidateForTimeSelection();
    this.operationMessage = '已进入模拟时间；设备 GOTO、同步和拍摄保持禁用';
    this.updateNormalScene();
  }

  private toggleNormalSkyPlayback(): void {
    this.normalTimeState = NormalSkyTimeService.togglePlayback(this.normalTimeState);
    this.normalTimeLastTickMs = Date.now();
    this.operationMessage = this.normalTimeState.playing ?
      '模拟时间正在播放；设备操作保持禁用' : '模拟时间已暂停';
    this.updateNormalScene();
  }

  private setNormalSkyPlaybackSpeed(speed: NormalSkyPlaybackSpeed): void {
    this.normalTimeState = NormalSkyTimeService.setSpeed(this.normalTimeState, speed);
    this.normalTimeLastTickMs = Date.now();
    this.updateNormalScene();
  }

  private zoomNormalSky(scale: number): void {
    this.normalSkyInteractionController.zoom(this.normalSkySize(), scale,
      this.skyViewportWidth / 2.0, this.skyViewportHeight / 2.0);
    this.scheduleNormalSceneUpdate();
  }

  private setNormalSkyFieldOfView(fieldOfViewDegrees: number): void {
    this.clearNormalMotion();
    const target: number = this.clamp(fieldOfViewDegrees,
      NormalSkyProjectionService.MIN_FIELD_OF_VIEW_DEGREES,
      NormalSkyProjectionService.MAX_FIELD_OF_VIEW_DEGREES);
    this.normalSkyInteractionController.setFieldOfView(this.normalSkySize(), target,
      this.skyViewportWidth / 2.0, this.skyViewportHeight / 2.0);
  }

  private selectNormalSkyObject(objectId: string): void {
    let target: CelestialObject | undefined = CelestialCatalog.getById(objectId);
    if (target !== undefined) {
      this.selectedCustomTarget = undefined;
    } else {
      let projected: ProjectedSkyObject | undefined = undefined;
      for (let index: number = 0; index < this.normalScene.objects.length; index++) {
        if (this.normalScene.objects[index].id === objectId) {
          projected = this.normalScene.objects[index];
          break;
        }
      }
      if (projected !== undefined) {
        const star: VisibleStar | undefined = this.visibleStarCatalog.getById(projected.designation);
        if (star !== undefined) {
          target = this.visibleStarCatalog.toCelestialObject(star);
          this.selectedCustomTarget = target;
        }
      }
    }
    if (target === undefined) {
      return;
    }
    this.selectedTargetId = target.id;
    this.operationMessage = `已在普通星图中选择 ${target.nameZh}`;
    this.updateNormalScene();
    this.refreshPlanning();
    this.revealSkyPanel(1);
  }

  private focusNormalSkyOnSelected(): void {
    const coordinate: EquatorialCoordinate | undefined = this.selectedCoordinate();
    if (coordinate === undefined) {
      this.updateNormalScene();
      return;
    }
    const target: CelestialObject = this.selectedTarget();
    const targetField: number = target.type === CelestialType.CONSTELLATION ?
      this.clamp((target.angularSizeDegrees === undefined ? 35.0 : target.angularSizeDegrees) * 1.8,
        20.0, 90.0) : 30.0;
    const destination: NormalSkyViewState = NormalSkyViewStateService.flyTo(
      this.normalViewState, coordinate, targetField);
    if (this.skyMode !== 1) {
      this.normalSkyInteractionController.setViewState(destination);
      this.updateNormalScene();
      return;
    }
    this.normalSkyInteractionController.startFly(destination);
  }

  private clearNormalMotion(): void {
    this.normalSkyInteractionController.clearMotion();
  }

  private startNormalSceneTimer(): void {
    this.clearNormalSceneTimer();
    this.normalTimeLastTickMs = Date.now();
    this.normalSceneTimer = setInterval(() => {
      const nowMs: number = Date.now();
      if (this.activeDestination !== AppDestination.SKY || this.skyMode !== 1) {
        this.normalTimeLastTickMs = nowMs;
        return;
      }
      const elapsedMs: number = Math.max(0.0, nowMs - this.normalTimeLastTickMs);
      this.normalTimeLastTickMs = nowMs;
      if (this.normalTimeState.mode === NormalSkyTimeMode.SIMULATED && this.normalTimeState.playing) {
        this.normalTimeState = NormalSkyTimeService.tick(
          this.normalTimeState, elapsedMs, nowMs);
        this.scheduleNormalSceneUpdate();
      } else if (this.normalTimeState.mode === NormalSkyTimeMode.REALTIME &&
        nowMs - this.normalTimeState.timestampMs >= 1000.0) {
        this.normalTimeState = NormalSkyTimeService.tick(
          this.normalTimeState, elapsedMs, nowMs);
        if (nowMs - this.normalScene.generatedAtMs >= 60000.0) this.scheduleNormalSceneUpdate();
      }
    }, 100);
  }

  private clearNormalSceneTimer(): void {
    this.finishNormalSceneInteraction();
    if (this.normalSceneTimer >= 0) {
      clearInterval(this.normalSceneTimer);
      this.normalSceneTimer = -1;
    }
    this.normalTimeLastTickMs = 0;
  }

  /**
   * 统一结束普通星图的高频交互事务。
   *
   * 页面切换、模式切换和 Ability 退出都必须清除待处理帧、惯性收敛定时器；
   * 否则返回星图后可能继续消费上一段交互的帧并留下旧命中场景。
   */
  private finishNormalSceneInteraction(): void {
    this.clearScheduledNormalSceneUpdate();
    this.normalSkyInteractionController.finish();
  }

  private applyHandLandmarks(result: HandLandmarkAnalysisResult): void {
    // 相机卸载前可能仍有一帧推理在途；会话起始时间和单调帧时间共同阻止旧回调修改视口。
    if (!this.gestureCameraActive || !this.gestureModelRunning || !this.gestureEnabled ||
      this.activeDestination !== AppDestination.SKY ||
      this.skyMode !== 1 || this.skyOverlayPanel !== 0 || !this.skyChromeVisible ||
      this.showCapturePanel ||
      this.gestureSourceRunGeneration <= 0 ||
      result.runGeneration !== this.gestureSourceRunGeneration ||
      !Number.isFinite(result.frameReceivedAtMs) ||
      result.frameReceivedAtMs < this.gestureSessionStartedAtMs ||
      result.frameReceivedAtMs <= this.lastAcceptedGestureFrameAtMs) {
      return;
    }
    this.lastAcceptedGestureFrameAtMs = result.frameReceivedAtMs;
    this.updateGesturePerformanceText(result);
    const frame: GestureFrame = this.gestureInterpreter.interpret(
      result.hands, result.frameReceivedAtMs);
    let normalSkyChanged: boolean = false;
    // 选择和复位优先于张掌三轴变换，保持闭合期间不会继续拖动或缩放。
    if (frame.gesture === HandGesture.PINCH_SELECT) {
      this.endSingleHandTransform();
      this.selectNearestGestureTarget(
        frame.selectX * this.skyViewportWidth, frame.selectY * this.skyViewportHeight);
      this.gestureStatus = '捏合选择';
    } else if (frame.gesture === HandGesture.FIST_RESET) {
      this.endSingleHandTransform();
      this.normalSkyInteractionController.home(
        this.normalObserver(this.normalTimeState.timestampMs), this.normalViewState.orientation);
      normalSkyChanged = true;
      this.gestureStatus = '握拳复位';
    } else if (frame.gesture === HandGesture.SINGLE_HAND_TRANSFORM) {
      const update: NormalSkyGestureUpdate =
        this.normalSkyInteractionController.updateSingleHandTransform(
          this.normalSkySize(), frame.transform);
      normalSkyChanged = update.changed;
      this.gestureStatus = this.singleHandTransformStatus(update);
    } else if (result.hands.length > 0) {
      this.endSingleHandTransform();
      this.gestureStatus = '已检测手部';
    } else {
      this.endSingleHandTransform();
      this.gestureStatus = '等待手部进入画面';
    }
    if (normalSkyChanged && frame.gesture === HandGesture.FIST_RESET) this.updateNormalScene();
  }

  private updateGesturePerformanceText(result: HandLandmarkAnalysisResult): void {
    const nowMs: number = Date.now();
    if (nowMs - this.lastGestureMetricsAtMs < 500.0) {
      return;
    }
    this.lastGestureMetricsAtMs = nowMs;
    const sourceStatus: HandFrameSourceStatus = this.handFrameSource.getStatus();
    const analyzerStatus: HandLandmarkAnalyzerStatus = sourceStatus.analyzer;
    const backend: string = this.gestureBackendText(analyzerStatus);
    // 相机 imageArrival 与页面可能位于不同 ArkTS 运行时。耗时统计随结果快照传回，
    // 不再从 UI 线程重新读取分析器内部计数，避免真机显示 0ms / 0fps 的假指标。
    const average: string = result.averageInferenceMs.toFixed(0);
    const p95: string = result.p95InferenceMs.toFixed(0);
    const fps: string = result.inferenceFps.toFixed(1);
    this.gesturePerformanceText =
      `${backend} · ${average}ms / P95 ${p95}ms · ${fps}fps · 丢帧${result.droppedFrameCount}`;
  }

  private endSingleHandTransform(): void {
    this.normalSkyInteractionController.endSingleHandTransform();
  }

  private singleHandTransformStatus(update: NormalSkyGestureUpdate): string {
    const names: string[] = [];
    if (update.translationChanged) names.push('平移');
    if (update.rotationChanged) names.push('旋转');
    if (update.scaleChanged) names.push('缩放');
    return names.length > 0 ? `单掌${names.join(' / ')}` : '单掌已稳定';
  }

  private selectNearestGestureTarget(screenX: number, screenY: number): void {
    const nearest: ProjectedSkyObject | undefined = NormalSkyProjectionService.hitTest(
      this.normalScene.objects, screenX, screenY, 18.0);
    if (nearest !== undefined) {
      this.selectNormalSkyObject(nearest.id);
    }
  }

  private async refreshLocation(): Promise<void> {
    await this.planningCoordinator.refreshLocation();
  }

  private handleHuaweiArFrame(snapshot: HuaweiArFrameSnapshot): void {
    // 原生 ARView 销毁与帧回调可能交错到达；退出后绝不能让旧帧继续刷新 AR 状态。
    if (this.activeDestination !== AppDestination.SKY || this.skyMode !== 0 || !this.huaweiArViewEnabled) {
      return;
    }
    if (snapshot.displayQuaternion === undefined) {
      const hadNativePose: boolean = this.arEngineOrientation !== undefined;
      this.arEngineOrientation = undefined;
      this.arEngineFrameTimestampNs = 0;
      this.applyLastSensorPose();
      if (hadNativePose) this.updateProjectedTargets(true);
      return;
    }
    const converted: Quaternion = HuaweiArPoseAdapter.toSkyDomeOrientation({
      x: snapshot.displayQuaternion.x,
      y: snapshot.displayQuaternion.y,
      z: snapshot.displayQuaternion.z,
      w: snapshot.displayQuaternion.w
    });
    this.arEngineOrientation = this.arEngineOrientation === undefined ? converted :
      SkyDomeProjectionService.slerpQuaternion(this.arEngineOrientation, converted, 0.72);
    this.arEngineFrameTimestampNs = snapshot.frameTimestampNs;
    this.updateProjectedTargets();
  }

  private handleHuaweiArStatus(status: HuaweiArViewStatus): void {
    // 退出 AR 后的 DESTROYED/FAILED 仅代表旧会话回收，不能覆盖普通星图的反馈信息。
    if (this.activeDestination !== AppDestination.SKY || this.skyMode !== 0) {
      return;
    }
    this.arTrackingText = status.message;
    if (status.phase === HuaweiArViewPhase.RUNNING || status.phase === HuaweiArViewPhase.LIMITED ||
      status.phase === HuaweiArViewPhase.INITIALIZING || status.phase === HuaweiArViewPhase.CHECKING ||
      status.phase === HuaweiArViewPhase.REQUESTING_PERMISSION || status.phase === HuaweiArViewPhase.DESTROYED) {
      return;
    }
    if (status.phase === HuaweiArViewPhase.UNSUPPORTED ||
      status.phase === HuaweiArViewPhase.PERMISSION_REQUIRED || status.phase === HuaweiArViewPhase.FAILED) {
      // AR Engine 是增强链路而非页面前提；初始化失败时释放原生视图并回到 CameraKit + 传感器。
      this.arEngineOrientation = undefined;
      this.arEngineFrameTimestampNs = 0;
      this.huaweiArViewEnabled = false;
      this.arTrackingText = '传感器天穹';
      this.applyLastSensorPose();
      this.operationMessage = `${status.message}，已切换到传感器预览`;
      this.updateProjectedTargets(true);
    }
  }

  private applyLastSensorPose(): void {
    if (this.lastSensorPose === undefined) return;
    this.poseHeading = this.lastSensorPose.headingDegrees;
    this.posePitch = this.lastSensorPose.pitchDegrees;
    this.poseRoll = this.lastSensorPose.rollDegrees;
    this.poseReady = true;
  }

  private updateProjectedTargets(force: boolean = false): void {
    const now: number = Date.now();
    if (!force && now - this.lastProjectionAtMs < 20) {
      return;
    }
    this.lastProjectionAtMs = now;
    const pose: DevicePose = {
      // 传感器尚未输出时仍显示静态预览天穹；该姿态只影响视觉，不进入任何设备控制流程。
      headingDegrees: this.poseReady ? this.poseHeading : 180.0,
      pitchDegrees: this.poseReady ? this.posePitch : 35.0,
      rollDegrees: this.poseReady ? this.poseRoll : 0.0
    };
    try {
      const frame: SkyDomeFrame = this.skyDomeSceneService.createFrame({
        observer: this.domeObserver(now),
        pose: pose,
        viewport: {
          widthPixels: this.skyViewportWidth,
          heightPixels: this.skyViewportHeight
        },
        catalogStars: this.domeCatalogStars,
        featuredTargets: this.domeFeaturedTargets(),
        selectedTargetId: this.selectedTargetId,
        revealLevel: this.skyDomeRevealLevel,
        calibration: this.calibration,
        orientation: this.arEngineOrientation,
        trackingQuality: this.arEngineOrientation === undefined ?
          (this.poseReady ? ArTrackingQuality.NORMAL : ArTrackingQuality.INITIALIZING) : ArTrackingQuality.HIGH,
        trackingSource: this.arEngineOrientation === undefined ?
          ArTrackingSource.SENSOR_FUSION : ArTrackingSource.HUAWEI_AR_ENGINE,
        timestampNs: this.arEngineOrientation === undefined ? now * 1000000.0 : this.arEngineFrameTimestampNs
      });
      if (!this.poseReady && this.arEngineOrientation === undefined) {
        frame.trackingQuality = ArTrackingQuality.INITIALIZING;
      }
      this.skyDomeFrame = frame;
    } catch (error) {
      this.operationMessage = `天穹渲染数据更新失败：${error}`;
    }
  }

  /**
   * 无定位时仅为 AR 视觉预览使用上海城市坐标，使首次打开不会出现空白画面。
   * GOTO、拍摄安全检查、天气和观测规划始终直接读取 this.observer，不会消费该回退值。
   */
  private domeObserver(timestampMs: number): ObserverState {
    if (this.observer !== undefined) {
      return {
        latitudeDegrees: this.observer.latitudeDegrees,
        longitudeDegrees: this.observer.longitudeDegrees,
        elevationMeters: this.observer.elevationMeters,
        timestampMs: timestampMs
      };
    }
    return {
      latitudeDegrees: 31.2304,
      longitudeDegrees: 121.4737,
      elevationMeters: 12.0,
      timestampMs: timestampMs
    };
  }

  private domeFeaturedTargets(): CelestialObject[] {
    const targets: CelestialObject[] = [];
    for (let index: number = 0; index < FEATURED_TARGET_IDS.length; index++) {
      const target: CelestialObject | undefined = CelestialCatalog.getById(FEATURED_TARGET_IDS[index]);
      if (target !== undefined) {
        targets.push(target);
      }
    }
    if (this.selectedCustomTarget !== undefined) {
      targets.push(this.selectedCustomTarget);
    }
    return targets;
  }

  private selectSkyDomeMarker(markerId: string): void {
    if (markerId.startsWith('target:')) {
      const targetId: string = markerId.substring('target:'.length);
      const target: CelestialObject | undefined = CelestialCatalog.getById(targetId);
      if (target === undefined && (this.selectedCustomTarget === undefined ||
        this.selectedCustomTarget.id !== targetId)) {
        return;
      }
      if (target !== undefined) {
        this.selectedCustomTarget = undefined;
        this.selectedTargetId = target.id;
        this.operationMessage = `已在天穹中选择 ${target.nameZh}`;
      }
    } else if (markerId.startsWith('catalog:')) {
      const starId: string = markerId.substring('catalog:'.length);
      const star: VisibleStar | undefined = this.visibleStarCatalog.getById(starId);
      if (star === undefined) {
        return;
      }
      this.selectedCustomTarget = this.visibleStarCatalog.toCelestialObject(star);
      this.selectedTargetId = this.selectedCustomTarget.id;
      this.operationMessage = `已在天穹中选择 ${this.selectedCustomTarget.nameZh}`;
    } else {
      return;
    }
    this.revealSkyPanel(1);
    this.refreshPlanning();
    this.updateProjectedTargets(true);
  }

  private calibrateSelectedTarget(): void {
    const horizontal: HorizontalCoordinate | undefined = this.selectedHorizontal();
    if (!this.poseReady || horizontal === undefined) {
      this.calibrationText = '需要定位与姿态';
      this.operationMessage = '请开启定位，将目标置于画面中心后再执行一星校准';
      return;
    }
    this.calibration = AstronomyService.calibrateFromAnchor(horizontal, {
      headingDegrees: this.poseHeading,
      pitchDegrees: this.posePitch,
      rollDegrees: this.poseRoll
    }, this.selectedTargetId, Date.now());
    this.getUIContext().animateTo(MotionTokens.spring(), () => {
      this.calibrationEnabled = true;
      this.calibrationFeedbackActive = true;
      this.calibrationText = `已校准 · ${this.selectedTarget().designation}`;
      this.operationMessage = '一星校准已应用；移动 Pad 检查叠加是否跟随目标';
    });
    setTimeout(() => {
      this.getUIContext().animateTo(MotionTokens.quick(), () => {
        this.calibrationFeedbackActive = false;
      });
    }, MotionTokens.EMPHASIZED_MS);
    this.updateProjectedTargets(true);
  }

  private simulationActive(): boolean {
    return this.observationRunMode === ObservationRunMode.SIMULATION;
  }

  private displayedTaskSession(): TaskSession | undefined {
    if (this.simulationActive() && this.digitalTwinSnapshot !== undefined) {
      return this.digitalTwinSnapshot.session;
    }
    return this.activeTaskSession;
  }

  /**
   * 系统实况窗需要额外权益，因此比赛版先把 TaskSession 映射为可信的应用内实况状态。
   * 数字孪生使用脚本 sequence；真实会话使用更新时间作为更新标识，两者都不会控制硬件。
   */
  private currentLiveObservation(): LiveObservationState | undefined {
    const session: TaskSession | undefined = this.displayedTaskSession();
    const sequence: number = this.simulationActive() && this.digitalTwinSnapshot !== undefined ?
      this.digitalTwinSnapshot.sequence : (session === undefined ? 0 : session.updatedAtMs);
    return LiveObservationService.fromSession(session, this.observationRunMode, sequence);
  }

  /** 分享当前规划原子快照，不读取或附带任何设备 IP、端口、令牌和调试日志。 */
  private async shareActivePlanningSnapshot(): Promise<void> {
    if (!this.harmonyFeatureSnapshot.systemShare.available) {
      this.operationMessage = '当前设备没有可用的系统分享能力';
      return;
    }
    const snapshot: PlanningSnapshot | undefined = this.activePlanningSnapshot;
    if (snapshot === undefined || !PlanningSnapshotService.isConsistent(snapshot)) {
      this.operationMessage = '规划结果仍在更新，暂时不能分享';
      return;
    }
    const context: common.UIAbilityContext | undefined =
      AppStorage.get<common.UIAbilityContext>('uiAbilityContext');
    if (context === undefined) {
      this.operationMessage = '无法取得系统分享上下文';
      return;
    }
    const target: CelestialObject = this.activePlanningTarget();
    const result: ObservationShareResult = await ObservationShareService.share(context,
      ObservationShareService.createPlanningPayload({
        snapshot: snapshot,
        targetName: target.nameZh,
        designation: target.designation
      }));
    this.operationMessage = result.message;
  }

  /**
   * 分享任务报告时只使用冻结会话与演练素材清单。
   * 演练模式强制添加“模拟素材 · 非现场实拍”，避免比赛材料把脚本回放误写成现场实拍。
   */
  private async shareDisplayedTaskReport(): Promise<void> {
    if (!this.harmonyFeatureSnapshot.systemShare.available) {
      this.operationMessage = '当前设备没有可用的系统分享能力';
      return;
    }
    const session: TaskSession | undefined = this.displayedTaskSession();
    if (session === undefined) {
      this.operationMessage = '当前没有可分享的观测会话';
      return;
    }
    const context: common.UIAbilityContext | undefined =
      AppStorage.get<common.UIAbilityContext>('uiAbilityContext');
    if (context === undefined) {
      this.operationMessage = '无法取得系统分享上下文';
      return;
    }
    const result: ObservationShareResult = await ObservationShareService.share(context,
      ObservationShareService.createTaskReportPayload({
        session: session,
        replayManifest: this.simulationActive() && this.digitalTwinSnapshot !== undefined ?
          this.digitalTwinSnapshot.assetManifest : undefined
      }));
    this.operationMessage = result.message;
  }

  private enterDigitalTwinMode(): void {
    if (this.simulationActive()) return;
    const entryState: SimulationEntryState = {
      mountDisconnected: this.mountConnection === ConnectionState.DISCONNECTED,
      gatewayDisconnected: this.gatewayServiceConnection === ConnectionState.DISCONNECTED &&
        this.gatewayConnection === ConnectionState.DISCONNECTED,
      realSessionInactive: this.activeTaskSession === undefined,
      operationIdle: !this.operationBusy
    };
    const decision: SimulationEntryDecision =
      ObservationRunModePolicy.evaluateSimulationEntry(entryState);
    if (!decision.allowed) {
      this.reportDeviceOperation(decision.reason);
      return;
    }

    this.clearMountPolling();
    this.clearGatewayPolling();
    this.clearTaskPolling();
    this.observationRunMode = ObservationRunMode.SIMULATION;
    this.digitalTwinSnapshot = undefined;
    this.digitalTwinPlaying = false;
    this.taskSessionCoordinator.prepareForSimulation();
    this.deviceConnectionCoordinator.resetAfterSimulation();

    const target: CelestialObject = this.selectedTarget();
    const targetSnapshot: TaskTargetSnapshot = {
      id: target.id,
      name: target.nameZh,
      designation: target.designation,
      type: target.type,
      coordinate: target.coordinate,
      precision: target.precision,
      gotoAllowed: target.gotoAllowed
    };
    const plan: CapturePlan = this.buildDigitalTwinPlan(target);
    this.digitalTwinReplayService.loadStandardDemo(plan, targetSnapshot);
    this.digitalTwinReplayService.play(4.0);
    this.digitalTwinPlaying = true;
    this.navigateToDestination(AppDestination.DEVICE);
    this.reportDeviceOperation('已进入数字孪生演练；当前状态、任务和素材均与真实设备隔离');
  }

  private exitDigitalTwinMode(): void {
    if (!this.simulationActive()) return;
    this.digitalTwinReplayService.pause();
    this.digitalTwinPlaying = false;
    this.digitalTwinSnapshot = undefined;
    this.digitalTwinPhaseText = '';
    this.digitalTwinSourceText = '';
    this.observationRunMode = ObservationRunMode.REAL;
    // 演练产生的回零、同步、跟踪和连接证明不能带回真实运行域。
    this.deviceConnectionCoordinator.resetAfterSimulation();
    this.taskSessionCoordinator.resetAfterSimulation();
    this.reportDeviceOperation('已退出演练模式；真实设备保持断开，需重新连接、自检、回零和同步');
  }

  private toggleDigitalTwinPlayback(): void {
    if (!this.simulationActive()) return;
    if (this.digitalTwinPlaying) {
      this.digitalTwinReplayService.pause();
      this.digitalTwinPlaying = false;
      this.reportDeviceOperation('数字孪生演练已暂停');
      return;
    }
    if (this.digitalTwinSnapshot !== undefined &&
      (this.digitalTwinSnapshot.phase === DigitalTwinPhase.COMPLETE ||
        this.digitalTwinSnapshot.phase === DigitalTwinPhase.STOPPED)) {
      this.restartDigitalTwinPlayback();
      return;
    }
    this.digitalTwinReplayService.play(4.0);
    this.digitalTwinPlaying = true;
    this.reportDeviceOperation('数字孪生演练继续播放');
  }

  private restartDigitalTwinPlayback(): void {
    if (!this.simulationActive()) return;
    // 清除上一轮序号后再从 sequence=1 开始，避免正常重播被误判为乱序快照。
    this.digitalTwinSnapshot = undefined;
    this.digitalTwinReplayService.restart(4.0);
    this.digitalTwinPlaying = true;
    this.reportDeviceOperation('数字孪生演练已从设备发现阶段重新开始');
  }

  private buildDigitalTwinPlan(target: CelestialObject): CapturePlan {
    return {
      id: `digital-twin-plan-${Date.now()}-${target.id}`,
      mode: CaptureMode.SMART_LONG_EXPOSURE,
      targetId: target.id,
      targetName: target.nameZh,
      exposureSeconds: Math.max(10, this.exposureSeconds),
      frameCount: Math.max(8, this.frameCount),
      intervalSeconds: Math.max(2, this.intervalSeconds),
      iso: Math.max(800, this.iso),
      aperture: 4.0,
      imageFormat: ImageFormat.RAW_JPEG,
      outputFps: 25,
      enablePlateSolve: true,
      enableDriftCorrection: true,
      enableLocalStack: true,
      enableCloudEnhancement: true,
      recommendationReason: '数字孪生演练使用冻结参数展示完整观测状态机。',
      warnings: ['演练计划不会发送到赤道仪、相机或 Linux 网关']
    };
  }

  private applyDigitalTwinSnapshot(snapshot: DigitalTwinSnapshot): void {
    if (!this.simulationActive()) return;
    if (this.digitalTwinSnapshot !== undefined &&
      snapshot.sequence < this.digitalTwinSnapshot.sequence) {
      return;
    }
    this.digitalTwinSnapshot = snapshot;
    this.digitalTwinPhaseText = snapshot.note;
    this.digitalTwinSourceText = snapshot.dataSource === ReplayAssetSource.REAL_CAPTURE_REPLAY ?
      '真实设备历史素材 · 非实时' : '模拟素材 · 非现场实拍';
    this.deviceConnectionCoordinator.applySimulationSnapshot(snapshot);
    this.taskSessionCoordinator.applySimulationSnapshot(snapshot.session);
    if (snapshot.phase === DigitalTwinPhase.COMPLETE ||
      snapshot.phase === DigitalTwinPhase.STOPPED) {
      this.digitalTwinPlaying = false;
    }
  }

  /**
   * 启动时仅恢复用户上次明确保存的地址。此过程不连接 Socket、不查询网关，
   * 因此应用重启后不会因为地址恢复而改变赤道仪或相机状态。
   */
  private async initializeDeviceConnectionSettings(): Promise<void> {
    await this.deviceConnectionCoordinator.initialize(this.getUIContext().getHostContext());
  }

  private connectionSettingsLocked(): boolean {
    return this.deviceConnectionCoordinator.connectionSettingsLocked();
  }

  private toggleConnectionSettings(): void {
    this.deviceConnectionCoordinator.toggleConnectionSettings();
  }

  private restoreDeviceConnectionDefaults(): void {
    this.deviceConnectionCoordinator.restoreDefaults();
  }

  /**
   * 调起 Scan Kit 后只生成安全预览。二维码原文可能含 token，因此只在本方法的局部变量中
   * 短暂存在，不写入 @State、不记录日志，也不会因为扫码成功而自动连接任何设备。
   */
  private async scanDevicePairingCode(): Promise<void> {
    await this.deviceConnectionCoordinator.scanPairingCode(
      this.getUIContext().getHostContext(), this.harmonyFeatureSnapshot.scanKit.available);
  }

  private cancelDevicePairing(): void {
    this.deviceConnectionCoordinator.cancelPairing();
  }

  /**
   * 用户确认后才原子写入 Preferences。保存成功仅更新客户端终点，仍需要用户手动点击
   * “连接并自检/检测网关”，从而保证扫码不会触发 GOTO、同步、跟踪或拍摄。
   */
  private async confirmDevicePairing(): Promise<void> {
    await this.deviceConnectionCoordinator.confirmPairing(this.getUIContext().getHostContext());
  }

  private async saveDeviceConnectionSettings(): Promise<void> {
    await this.deviceConnectionCoordinator.saveSettings(this.getUIContext().getHostContext());
  }

  private async toggleMountConnection(): Promise<void> {
    this.taskSessionCoordinator.clearEmergencyMessage();
    await this.deviceConnectionCoordinator.toggleMountConnection();
  }

  private async toggleGatewayConnection(): Promise<void> {
    await this.deviceConnectionCoordinator.toggleGatewayConnection();
  }

  private startMountPolling(): void {
    this.deviceConnectionCoordinator.startPolling();
  }

  private clearMountPolling(): void {
    this.deviceConnectionCoordinator.stopPolling();
  }

  private startGatewayPolling(): void {
    this.deviceConnectionCoordinator.startPolling();
  }

  private clearGatewayPolling(): void {
    this.deviceConnectionCoordinator.stopPolling();
  }

  private reportDeviceOperation(message: string): void {
    this.deviceConnectionCoordinator.reportExternalMessage(message);
  }

  private async homeMount(): Promise<void> {
    await this.deviceConnectionCoordinator.homeMount();
  }

  private async syncObserverToMount(): Promise<void> {
    await this.deviceConnectionCoordinator.syncObserver(
      this.observer, this.simulatedDeviceTimeBlocked());
  }

  private async toggleTracking(): Promise<void> {
    await this.deviceConnectionCoordinator.toggleTracking();
  }

  private async parkMount(): Promise<void> {
    await this.deviceConnectionCoordinator.parkMount();
  }

  /** 将连接协调器快照一次性映射到 ArkUI，避免页面拼装互相矛盾的安全状态。 */
  private applyDeviceConnectionCoordinatorState(state: DeviceConnectionCoordinatorState): void {
    this.mountConnection = state.mountConnection;
    this.gatewayServiceConnection = state.gatewayServiceConnection;
    this.gatewayConnection = state.gatewayConnection;
    this.mountHomed = state.mountHomed;
    this.mountCoordinatesTopocentric = state.mountCoordinatesTopocentric;
    this.locationSynced = state.locationSynced;
    this.tracking = state.tracking;
    this.deviceOperationBusy = state.operationBusy;
    this.mountRaHours = state.mountRaHours;
    this.mountDecDegrees = state.mountDecDegrees;
    this.mountSlewing = state.mountSlewing;
    this.mountUpdatedAtMs = state.mountUpdatedAtMs;
    this.gatewayUpdatedAtMs = state.gatewayUpdatedAtMs;
    this.mountDetail = state.mountDetail;
    this.gatewayDetail = state.gatewayDetail;
    this.connectionSettingsOpen = state.connectionSettingsOpen;
    this.mountHostInput = state.mountHostInput;
    this.mountPortInput = state.mountPortInput;
    this.gatewayHostInput = state.gatewayHostInput;
    this.gatewayPortInput = state.gatewayPortInput;
    this.pairingBusy = state.pairingBusy;
    this.pairingPreview = state.pairingPreview;
    this.gatewayServiceVersion = state.gatewayServiceVersion;
    this.deviceOperationMessage = state.deviceOperationMessage;
    this.refreshCombinedOperationBusy();
  }

  private async initializeTaskSessions(): Promise<void> {
    await this.taskSessionCoordinator.initialize(this.getUIContext().getHostContext());
  }

  private async startCaptureTask(): Promise<void> {
    await this.taskSessionCoordinator.startCapture();
  }

  private applyAiConfiguration(): void {
    this.taskSessionCoordinator.applyAiConfiguration();
  }

  private clearTaskPolling(): void {
    this.taskSessionCoordinator.clearPolling();
  }

  private async refreshActiveTaskSession(): Promise<void> {
    await this.taskSessionCoordinator.refreshActiveSession();
  }

  private async continueActiveTaskSession(): Promise<void> {
    await this.taskSessionCoordinator.continueActiveSession();
  }

  private async endObservationSession(): Promise<void> {
    await this.taskSessionCoordinator.endObservationSession();
  }

  private async archiveInterruptedTaskSession(): Promise<void> {
    await this.taskSessionCoordinator.archiveInterruptedSession();
  }

  private async cancelActiveTask(): Promise<void> {
    await this.taskSessionCoordinator.cancelActiveTask();
  }

  private async triggerEmergencyStop(): Promise<void> {
    if (this.simulationActive()) {
      // 演练急停只终止内存回放；协调器收到的也是模拟终态，不会访问真实客户端。
      this.digitalTwinReplayService.stop();
      this.digitalTwinPlaying = false;
      this.deviceConnectionCoordinator.markTrackingState(false);
      const message: string = '演练回放已停止；未向赤道仪、相机或网关发送急停指令';
      this.taskSessionCoordinator.stopSimulation(message);
      return;
    }
    await this.taskSessionCoordinator.emergencyStopReal();
  }

  /** 将任务协调器快照映射到页面；会话、检查点和轮询状态不再由 Index 拼装。 */
  private applyTaskSessionCoordinatorState(state: TaskSessionCoordinatorState): void {
    this.captureMode = state.captureMode;
    this.exposureSeconds = state.exposureSeconds;
    this.frameCount = state.frameCount;
    this.iso = state.iso;
    this.intervalSeconds = state.intervalSeconds;
    this.taskStatus = state.taskStatus;
    this.taskProgress = state.taskProgress;
    this.completedFrames = state.completedFrames;
    this.activeTaskSession = state.activeTaskSession;
    this.taskHistory = state.taskHistory;
    this.taskStoreReady = state.taskStoreReady;
    this.taskStoreWarning = state.taskStoreWarning;
    this.taskStopRequested = state.taskStopRequested;
    this.cameraPreflightResult = state.cameraPreflightResult;
    this.taskStage = state.taskStage;
    this.activeTaskId = state.activeTaskId;
    this.plateSolveCount = state.plateSolveCount;
    this.correctionCount = state.correctionCount;
    this.stackFileUrl = state.stackFileUrl;
    this.timelapseFileUrl = state.timelapseFileUrl;
    this.workflowWarningText = state.workflowWarningText;
    this.aiEndpoint = state.aiEndpoint;
    this.aiToken = state.aiToken;
    this.aiStatus = state.aiStatus;
    this.aiFileUrl = state.aiFileUrl;
    this.aiModelVersion = state.aiModelVersion;
    this.aiConfiguredValue = state.aiConfigured;
    this.taskOperationBusy = state.operationBusy;
    this.emergencyMessage = state.emergencyMessage;
    this.refreshCombinedOperationBusy();
  }

  private refreshCombinedOperationBusy(): void {
    this.operationBusy = this.deviceOperationBusy || this.taskOperationBusy;
  }

  private formatRa(raHours: number): string {
    const totalSeconds: number = Math.round(AstronomyService.normalizeHours(raHours) * 3600.0);
    const hours: number = Math.floor(totalSeconds / 3600) % 24;
    const minutes: number = Math.floor((totalSeconds % 3600) / 60);
    const seconds: number = totalSeconds % 60;
    return `${this.pad2(hours)}h ${this.pad2(minutes)}m ${this.pad2(seconds)}s`;
  }

  private formatDec(decDegrees: number): string {
    const sign: string = decDegrees >= 0 ? '+' : '-';
    const absolute: number = Math.abs(decDegrees);
    const degrees: number = Math.floor(absolute);
    const minutes: number = Math.floor((absolute - degrees) * 60.0);
    const seconds: number = Math.round((((absolute - degrees) * 60.0) - minutes) * 60.0);
    return `${sign}${degrees.toString()}° ${this.pad2(minutes)}′ ${this.pad2(seconds)}″`;
  }

  private taskStatusText(): string {
    if (this.taskStatus === TaskStatus.RUNNING) return '运行中';
    if (this.taskStatus === TaskStatus.SUCCEEDED) return '已完成';
    if (this.taskStatus === TaskStatus.FAILED) return '失败';
    if (this.taskStatus === TaskStatus.CANCELLED) return '已取消';
    return '等待创建';
  }

  private captureModeText(): string {
    if (this.captureMode === 2) return '延时摄影';
    if (this.captureMode === 1) return '智能长曝光';
    return '仅观测';
  }

  private taskStatusColor(): ResourceColor {
    if (this.taskStatus === TaskStatus.RUNNING) return $r('app.color.app_brand');
    if (this.taskStatus === TaskStatus.SUCCEEDED) return $r('app.color.app_success');
    if (this.taskStatus === TaskStatus.FAILED || this.taskStatus === TaskStatus.CANCELLED) {
      return $r('app.color.app_error');
    }
    return $r('app.color.app_text_secondary');
  }
}
