import {
  NormalSkyScene,
  NormalSkyViewState
} from '../models/NormalSkyModels';
import { SkyGpuRendererPhase } from '../models/SkyRenderModels';
import { SkyBackdropMode } from '../services/SkySurveyBackdropService';
import { MotionTokens } from '../utils/MotionTokens';
import { NativeSkyMapView } from './NativeSkyMapView';
import { NormalSkyMap } from './NormalSkyMap';

/**
 * 普通星图画布边界。组件只负责图层组合和把 ArkUI 手势事件转为稳定的数字参数；
 * 四元数计算、惯性以及 NAPI 帧提交分别交给控制器和渲染协调器。
 */
@Component
export struct NormalSkyWorkspace {
  @Prop scene: NormalSkyScene;
  @Prop viewState: NormalSkyViewState;
  @Prop widthPixels: number = 1.0;
  @Prop heightPixels: number = 1.0;
  @Prop snapshotRevision: number = 0;
  @Prop timestampMs: number = 0.0;
  @Prop layerMask: number = 3;
  @Prop backdropMode: SkyBackdropMode = SkyBackdropMode.NAVIGATION;
  @Prop photographyBackdropVisible: boolean = false;
  @Prop gpuStaticCatalogVisible: boolean = false;
  @Prop interactionActive: boolean = false;
  @Prop observerLatitudeDegrees: number = 0.0;
  @Prop observerLongitudeDegrees: number = 0.0;
  @Prop observerAvailable: boolean = false;

  onPhaseChange: (phase: SkyGpuRendererPhase, message: string) => void =
    (_phase: SkyGpuRendererPhase, _message: string): void => {};
  onCatalogReadyChange: (ready: boolean) => void = (_ready: boolean): void => {};
  onObjectSelected: (objectId: string) => void = (_objectId: string): void => {};
  onPanStart: () => void = (): void => {};
  onPanUpdate: (offsetX: number, offsetY: number) => void =
    (_offsetX: number, _offsetY: number): void => {};
  onPanEnd: (velocityX: number, velocityY: number) => void =
    (_velocityX: number, _velocityY: number): void => {};
  onScaleStart: () => void = (): void => {};
  onScaleUpdate: (scale: number, anchorX: number, anchorY: number) => void =
    (_scale: number, _anchorX: number, _anchorY: number): void => {};
  onScaleEnd: () => void = (): void => {};
  onRotationStart: () => void = (): void => {};
  onRotationUpdate: (angle: number, anchorX: number, anchorY: number) => void =
    (_angle: number, _anchorX: number, _anchorY: number): void => {};
  onRotationEnd: () => void = (): void => {};

  build() {
    Stack() {
      if (this.backdropMode === SkyBackdropMode.VISIBLE_PHOTOGRAPHY) {
        NativeSkyMapView({
          widthPixels: this.widthPixels,
          heightPixels: this.heightPixels,
          snapshotRevision: this.snapshotRevision,
          quaternionX: this.viewState.viewQuaternion.x,
          quaternionY: this.viewState.viewQuaternion.y,
          quaternionZ: this.viewState.viewQuaternion.z,
          quaternionW: this.viewState.viewQuaternion.w,
          fieldOfViewDegrees: this.viewState.fieldOfViewDegrees,
          timestampMs: this.timestampMs,
          layerMask: this.layerMask,
          observerLatitudeDegrees: this.observerLatitudeDegrees,
          observerLongitudeDegrees: this.observerLongitudeDegrees,
          observerAvailable: this.observerAvailable,
          onPhaseChange: this.onPhaseChange,
          onCatalogReadyChange: this.onCatalogReadyChange
        })
      }
      NormalSkyMap({
        scene: this.scene,
        widthPixels: this.widthPixels,
        heightPixels: this.heightPixels,
        photographyBackdropVisible: this.photographyBackdropVisible,
        gpuStaticCatalogVisible: this.gpuStaticCatalogVisible,
        interactionActive: this.interactionActive,
        onObjectSelected: (objectId: string): void => {
          if (!this.interactionActive) this.onObjectSelected(objectId);
        }
      })
        .width('100%')
        .height('100%')
    }
      .width('100%')
      .height('100%')
      .transition(TransitionEffect.OPACITY.animation(MotionTokens.standard()))
      .gesture(
        GestureGroup(GestureMode.Parallel,
          PanGesture({ fingers: 1, direction: PanDirection.All })
            .onActionStart((): void => { this.onPanStart(); })
            .onActionUpdate((event: GestureEvent): void => {
              this.onPanUpdate(event.offsetX, event.offsetY);
            })
            .onActionEnd((event: GestureEvent): void => {
              this.onPanEnd(event.velocityX, event.velocityY);
            }),
          PinchGesture({ fingers: 2 })
            .onActionStart((): void => { this.onScaleStart(); })
            .onActionUpdate((event: GestureEvent): void => {
              this.onScaleUpdate(event.scale,
                this.safeAnchor(event.pinchCenterX, this.widthPixels),
                this.safeAnchor(event.pinchCenterY, this.heightPixels));
            })
            .onActionEnd((): void => { this.onScaleEnd(); }),
          RotationGesture({ fingers: 2 })
            .onActionStart((): void => { this.onRotationStart(); })
            .onActionUpdate((event: GestureEvent): void => {
              this.onRotationUpdate(event.angle,
                this.rotationAnchorX(event), this.rotationAnchorY(event));
            })
            .onActionEnd((): void => { this.onRotationEnd(); })
        )
      )
  }

  private rotationAnchorX(event: GestureEvent): number {
    let total: number = 0.0;
    let count: number = 0;
    for (let index: number = 0; index < event.fingerList.length; index++) {
      const value: number = event.fingerList[index].localX;
      if (!Number.isFinite(value)) continue;
      total += value;
      count++;
    }
    return count < 2 ? Math.max(1.0, this.widthPixels) / 2.0 :
      this.safeAnchor(total / count, this.widthPixels);
  }

  private rotationAnchorY(event: GestureEvent): number {
    let total: number = 0.0;
    let count: number = 0;
    for (let index: number = 0; index < event.fingerList.length; index++) {
      const value: number = event.fingerList[index].localY;
      if (!Number.isFinite(value)) continue;
      total += value;
      count++;
    }
    return count < 2 ? Math.max(1.0, this.heightPixels) / 2.0 :
      this.safeAnchor(total / count, this.heightPixels);
  }

  private safeAnchor(value: number, extent: number): number {
    const safeExtent: number = Math.max(1.0, extent);
    const safeValue: number = Number.isFinite(value) ? value : safeExtent / 2.0;
    return Math.max(0.0, Math.min(safeExtent, safeValue));
  }
}
