import { SkyGpuRendererPhase } from '../models/SkyRenderModels';
import { NativeSkyRenderBridge } from '../services/NativeSkyRenderBridge';

const NATIVE_SKY_COMPONENT_ID: string = 'starfinding-native-sky';
const NATIVE_STATUS_POLL_INTERVAL_MS: number = 80;

/**
 * API 23 Native XComponent 只承载 GPU 像素输出；触控仍由外层普通星图统一解释。
 * 这样 Canvas fallback 与 GPU 后端始终共享同一套四元数、命中和安全边界。
 */
@Component
export struct NativeSkyMapView {
  @Prop widthPixels: number = 1.0;
  @Prop heightPixels: number = 1.0;
  onPhaseChange: (phase: SkyGpuRendererPhase, message: string) => void =
    (_phase: SkyGpuRendererPhase, _message: string): void => {};
  private statusTimerId: number = -1;
  private lastPublishedPhase: SkyGpuRendererPhase = SkyGpuRendererPhase.UNINITIALIZED;

  aboutToAppear(): void {
    this.onPhaseChange(SkyGpuRendererPhase.SURFACE_WAITING, '正在创建 GPU 天球表面');
  }

  aboutToDisappear(): void {
    this.stopStatusPolling();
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
        this.publishPhase(SkyGpuRendererPhase.SURFACE_WAITING, 'GPU 天球表面已创建，正在验证首帧');
        this.startStatusPolling();
      })
      .onDestroy(() => {
        this.stopStatusPolling();
        this.onPhaseChange(SkyGpuRendererPhase.PAUSED, 'GPU 天球表面已销毁');
      })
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
    const status = NativeSkyRenderBridge.getRendererStatus(NATIVE_SKY_COMPONENT_ID);
    this.publishPhase(status.phase, NativeSkyRenderBridge.userMessage(status));
    if (status.phase === SkyGpuRendererPhase.READY || status.phase === SkyGpuRendererPhase.FAILED ||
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
}
