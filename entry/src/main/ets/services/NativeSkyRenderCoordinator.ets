import {
  NormalSkyViewState,
  SkyLayerVisibility
} from '../models/NormalSkyModels';
import { ObserverState } from '../models/DomainModels';
import { SkyGpuRendererPhase } from '../models/SkyRenderModels';
import { NativeSkyCatalogAssetService } from './NativeSkyCatalogAssetService';
import { NativeSkyDeepSkyObjectService } from './NativeSkyDeepSkyObjectService';
import { NativeSkyDynamicObjectService } from './NativeSkyDynamicObjectService';
import { NativeSkyRenderBridge } from './NativeSkyRenderBridge';
import { NormalSkyCatalogService } from './NormalSkyCatalogService';
import {
  SkySurveyBackdropService,
  SkySurveyBackdropStatus
} from './SkySurveyBackdropService';
import { VisibleStarCatalogService } from './VisibleStarCatalogService';

export const NATIVE_SKY_COMPONENT_ID: string = 'starfinding-native-sky';

const NATIVE_SKY_LAYER_CONSTELLATION_LINES: number = 1;
const NATIVE_SKY_LAYER_STARS: number = 2;
const NATIVE_SKY_LAYER_SOLAR_SYSTEM: number = 4;
const NATIVE_SKY_LAYER_DEEP_SKY: number = 8;
const NATIVE_SKY_LAYER_HORIZON: number = 16;
/** 仅在摄影银河与星座连线同时可见时启用中央观察区，不改变导航星图。 */
const NATIVE_SKY_LAYER_PHOTOGRAPHY_FOCUS: number = 32;

export type NativeSkyRenderStateListener = (backdropStatus: SkySurveyBackdropStatus,
  catalogSubmitted: boolean, staticCatalogReady: boolean, message: string) => void;

/**
 * Native GPU 天球的 ArkTS 协调边界。
 *
 * 目录上传、图层掩码和固定帧缓冲都集中在这里；页面只传入当前天球快照，
 * 不再了解 NAPI 数据顺序，也不会在 120Hz 触控路径中分配临时数组。
 */
export class NativeSkyRenderCoordinator {
  private backdropStatus: SkySurveyBackdropStatus = SkySurveyBackdropStatus.DISABLED;
  private catalogSubmitted: boolean = false;
  private staticCatalogReady: boolean = false;
  private readonly frameBuffer: Float64Array = new Float64Array(13);
  private readonly onStateChanged: NativeSkyRenderStateListener;

  constructor(onStateChanged: NativeSkyRenderStateListener) {
    this.onStateChanged = onStateChanged;
  }

  ensureCatalogUploaded(visibleStars: VisibleStarCatalogService,
    lineCatalog: NormalSkyCatalogService): string {
    try {
      const stats = NativeSkyCatalogAssetService.ensureUploaded(
        NATIVE_SKY_COMPONENT_ID, visibleStars, lineCatalog);
      if (stats !== undefined) {
        this.catalogSubmitted = true;
        this.staticCatalogReady = NativeSkyRenderBridge.getRendererStatus(
          NATIVE_SKY_COMPONENT_ID).staticCatalogReady;
        this.publish('');
      }
      return '';
    } catch (error) {
      this.catalogSubmitted = false;
      this.staticCatalogReady = false;
      this.publish('');
      return `GPU 天球目录准备失败，已保留导航星图：${error}`;
    }
  }

  ensureDynamicObjects(timestampMs: number, selectedTargetId: string): string {
    try {
      NativeSkyDynamicObjectService.ensureSubmitted(
        NATIVE_SKY_COMPONENT_ID, timestampMs, selectedTargetId);
      return '';
    } catch (error) {
      return `GPU 太阳系图层准备失败，已保留普通图符：${error}`;
    }
  }

  ensureDeepSkyObjects(selectedTargetId: string): string {
    try {
      NativeSkyDeepSkyObjectService.ensureSubmitted(NATIVE_SKY_COMPONENT_ID, selectedTargetId);
      return '';
    } catch (error) {
      return `GPU 深空图层准备失败，已保留普通图符：${error}`;
    }
  }

  applyRendererPhase(phase: SkyGpuRendererPhase, message: string): void {
    if (phase === SkyGpuRendererPhase.SURFACE_WAITING ||
      phase === SkyGpuRendererPhase.CONTEXT_READY ||
      phase === SkyGpuRendererPhase.ASSETS_LOADING ||
      phase === SkyGpuRendererPhase.UNINITIALIZED) {
      this.backdropStatus = SkySurveyBackdropStatus.LOADING;
      this.publish(message);
      return;
    }
    if (phase === SkyGpuRendererPhase.READY) {
      this.backdropStatus = SkySurveyBackdropStatus.READY;
      this.publish(message);
      return;
    }
    if (phase === SkyGpuRendererPhase.FAILED || phase === SkyGpuRendererPhase.FALLBACK ||
      phase === SkyGpuRendererPhase.CONTEXT_LOST) {
      this.staticCatalogReady = false;
      this.backdropStatus = SkySurveyBackdropStatus.FAILED;
      this.publish(message);
      return;
    }
    if (phase === SkyGpuRendererPhase.PAUSED) {
      this.staticCatalogReady = false;
      this.backdropStatus = SkySurveyBackdropStatus.DISABLED;
      this.publish(message);
    }
  }

  applyCatalogReady(ready: boolean): void {
    this.staticCatalogReady = ready && this.catalogSubmitted;
    this.publish('');
  }

  disable(message: string = ''): void {
    this.staticCatalogReady = false;
    this.backdropStatus = SkySurveyBackdropStatus.DISABLED;
    this.publish(message);
  }

  layerMask(layers: SkyLayerVisibility, interactionActive: boolean,
    staticCatalogVisible: boolean, observerAvailable: boolean,
    photographyFocusEnabled: boolean = false): number {
    let mask: number = NATIVE_SKY_LAYER_STARS;
    if (layers.constellationLines) mask |= NATIVE_SKY_LAYER_CONSTELLATION_LINES;
    if (layers.solarSystem && interactionActive && staticCatalogVisible) {
      mask |= NATIVE_SKY_LAYER_SOLAR_SYSTEM;
    }
    if (layers.deepSky && interactionActive && staticCatalogVisible) {
      mask |= NATIVE_SKY_LAYER_DEEP_SKY;
    }
    if (layers.horizon && observerAvailable) mask |= NATIVE_SKY_LAYER_HORIZON;
    if (layers.constellationLines && photographyFocusEnabled) {
      mask |= NATIVE_SKY_LAYER_PHOTOGRAPHY_FOCUS;
    }
    return mask;
  }

  hasVisibleBackdrop(active: boolean, fieldOfViewDegrees: number): boolean {
    return active && this.backdropStatus === SkySurveyBackdropStatus.READY &&
      SkySurveyBackdropService.opacityForFieldOfView(fieldOfViewDegrees) > 0.0;
  }

  hasVisibleStaticCatalog(active: boolean, fieldOfViewDegrees: number): boolean {
    return this.hasVisibleBackdrop(active, fieldOfViewDegrees) && this.staticCatalogReady;
  }

  submitFrame(active: boolean, revision: number, viewState: NormalSkyViewState,
    widthPixels: number, heightPixels: number, timestampMs: number, layerMask: number,
    observer: ObserverState | undefined): void {
    if (!active) return;
    this.frameBuffer[0] = revision;
    this.frameBuffer[1] = viewState.viewQuaternion.x;
    this.frameBuffer[2] = viewState.viewQuaternion.y;
    this.frameBuffer[3] = viewState.viewQuaternion.z;
    this.frameBuffer[4] = viewState.viewQuaternion.w;
    this.frameBuffer[5] = viewState.fieldOfViewDegrees;
    this.frameBuffer[6] = widthPixels;
    this.frameBuffer[7] = heightPixels;
    this.frameBuffer[8] = timestampMs;
    this.frameBuffer[9] = layerMask;
    this.frameBuffer[10] = observer === undefined ? 0.0 : observer.latitudeDegrees;
    this.frameBuffer[11] = observer === undefined ? 0.0 : observer.longitudeDegrees;
    this.frameBuffer[12] = observer === undefined ? 0.0 : 1.0;
    NativeSkyRenderBridge.submitFrame(NATIVE_SKY_COMPONENT_ID, this.frameBuffer);
  }

  private publish(message: string): void {
    this.onStateChanged(this.backdropStatus, this.catalogSubmitted,
      this.staticCatalogReady, message);
  }
}
