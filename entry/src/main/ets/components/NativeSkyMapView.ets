import { common } from '@kit.AbilityKit';
import { SkyGpuRendererPhase, SkyNativeRendererStatus } from '../models/SkyRenderModels';
import { NATIVE_SKY_COMPONENT_ID } from '../services/NativeSkyRenderCoordinator';
import { NativeSkyRenderBridge } from '../services/NativeSkyRenderBridge';
import { NativeSkyTextureAssetService } from '../services/NativeSkyTextureAssetService';

const NATIVE_STATUS_POLL_INTERVAL_MS: number = 80;

/**
 * API 23 Native XComponent 只承载 GPU 像素输出；触控仍由外层普通星图统一解释。
 * 这样 Canvas fallback 与 GPU 后端始终共享同一套四元数、命中和安全边界。
 */
@Component
export struct NativeSkyMapView {
  @Prop widthPixels: number = 1.0;
  @Prop heightPixels: number = 1.0;
  @Prop @Watch('onFrameInputChanged') snapshotRevision: number = 0;
  @Prop quaternionX: number = 0.0;
  @Prop quaternionY: number = 0.0;
  @Prop quaternionZ: number = 0.0;
  @Prop quaternionW: number = 1.0;
  @Prop fieldOfViewDegrees: number = 100.0;
  @Prop timestampMs: number = 0.0;
  @Prop @Watch('onFrameInputChanged') layerMask: number = 3;
  @Prop @Watch('onFrameInputChanged') observerLatitudeDegrees: number = 0.0;
  @Prop @Watch('onFrameInputChanged') observerLongitudeDegrees: number = 0.0;
  @Prop @Watch('onFrameInputChanged') observerAvailable: boolean = false;
  onPhaseChange: (phase: SkyGpuRendererPhase, message: string) => void =
    (_phase: SkyGpuRendererPhase, _message: string): void => {};
  onCatalogReadyChange: (ready: boolean) => void = (_ready: boolean): void => {};
  private statusTimerId: number = -1;
  private lastPublishedPhase: SkyGpuRendererPhase = SkyGpuRendererPhase.UNINITIALIZED;
  private lastPublishedCatalogReady: boolean = false;
  private surfaceReady: boolean = false;
  private assetLoadGeneration: number = 0;
  /** 固定复用 13 个数字，包含地点可用性；拖动期间不为每一帧重新分配 ArrayBuffer。 */
  private frameBuffer: Float64Array = new Float64Array(13);

  aboutToAppear(): void {
    this.onPhaseChange(SkyGpuRendererPhase.SURFACE_WAITING, '正在创建 GPU 天球表面');
  }

  aboutToDisappear(): void {
    this.surfaceReady = false;
    this.assetLoadGeneration++;
    this.stopStatusPolling();
    this.publishCatalogReady(false);
    this.onPhaseChange(SkyGpuRendererPhase.PAUSED, 'GPU 天球表面已暂停');
  }

  build() {
    XComponent({
      id: 'starfinding-native-sky',
      type: XComponentType.SURFACE,
      libraryname: 'sky_renderer'
    })
      .width(Math.max(1.0, this.widthPixels))
      .height(Math.max(1.0, this.heightPixels))
      .hitTestBehavior(HitTestMode.None)
      .onLoad(() => {
        this.surfaceReady = true;
        const generation: number = ++this.assetLoadGeneration;
        this.publishPhase(SkyGpuRendererPhase.SURFACE_WAITING, 'GPU 天球表面已创建，正在加载银河纹理');
        this.startStatusPolling();
        this.submitCurrentFrame();
        this.loadTexture(generation);
      })
      .onDestroy(() => {
        this.surfaceReady = false;
        this.assetLoadGeneration++;
        this.stopStatusPolling();
        this.publishCatalogReady(false);
        this.onPhaseChange(SkyGpuRendererPhase.PAUSED, 'GPU 天球表面已销毁');
      })
  }

  private onFrameInputChanged(): void {
    if (this.surfaceReady) {
      this.submitCurrentFrame();
    }
  }

  private submitCurrentFrame(): void {
    this.frameBuffer[0] = this.snapshotRevision;
    this.frameBuffer[1] = this.quaternionX;
    this.frameBuffer[2] = this.quaternionY;
    this.frameBuffer[3] = this.quaternionZ;
    this.frameBuffer[4] = this.quaternionW;
    this.frameBuffer[5] = this.fieldOfViewDegrees;
    this.frameBuffer[6] = this.widthPixels;
    this.frameBuffer[7] = this.heightPixels;
    this.frameBuffer[8] = this.timestampMs;
    this.frameBuffer[9] = this.layerMask;
    this.frameBuffer[10] = this.observerLatitudeDegrees;
    this.frameBuffer[11] = this.observerLongitudeDegrees;
    this.frameBuffer[12] = this.observerAvailable ? 1.0 : 0.0;
    NativeSkyRenderBridge.submitFrame(NATIVE_SKY_COMPONENT_ID, this.frameBuffer);
  }

  private async loadTexture(generation: number): Promise<void> {
    const context: common.UIAbilityContext | undefined =
      AppStorage.get<common.UIAbilityContext>('uiAbilityContext');
    if (context === undefined) {
      this.stopStatusPolling();
      this.publishPhase(SkyGpuRendererPhase.FAILED, '应用资源上下文未就绪，已保留导航星图');
      return;
    }
    try {
      await NativeSkyTextureAssetService.ensureUploaded(context, NATIVE_SKY_COMPONENT_ID);
      if (generation === this.assetLoadGeneration && this.surfaceReady) {
        this.submitCurrentFrame();
      }
    } catch (error) {
      if (generation !== this.assetLoadGeneration) {
        return;
      }
      this.stopStatusPolling();
      const failure: Error = error as Error;
      this.publishPhase(SkyGpuRendererPhase.FAILED,
        `银河纹理加载失败：${failure.message.length > 0 ? failure.message : failure}`);
    }
  }

  private startStatusPolling(): void {
    this.stopStatusPolling();
    this.pollNativeStatus();
    this.statusTimerId = setInterval((): void => {
      this.pollNativeStatus();
    }, NATIVE_STATUS_POLL_INTERVAL_MS);
  }

  private stopStatusPolling(): void {
    if (this.statusTimerId >= 0) {
      clearInterval(this.statusTimerId);
      this.statusTimerId = -1;
    }
  }

  private pollNativeStatus(): void {
    const status: SkyNativeRendererStatus =
      NativeSkyRenderBridge.getRendererStatus(NATIVE_SKY_COMPONENT_ID);
    this.publishPhase(status.phase, NativeSkyRenderBridge.userMessage(status));
    this.publishCatalogReady(status.staticCatalogReady);
    if ((status.phase === SkyGpuRendererPhase.READY && status.staticCatalogReady) ||
      status.phase === SkyGpuRendererPhase.FAILED ||
      status.phase === SkyGpuRendererPhase.CONTEXT_LOST || status.phase === SkyGpuRendererPhase.FALLBACK) {
      this.stopStatusPolling();
    }
  }

  private publishPhase(phase: SkyGpuRendererPhase, message: string): void {
    if (phase === this.lastPublishedPhase) {
      return;
    }
    this.lastPublishedPhase = phase;
    this.onPhaseChange(phase, message);
  }

  private publishCatalogReady(ready: boolean): void {
    if (ready === this.lastPublishedCatalogReady) return;
    this.lastPublishedCatalogReady = ready;
    this.onCatalogReadyChange(ready);
  }
}
