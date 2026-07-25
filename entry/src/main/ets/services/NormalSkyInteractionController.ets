import { ObserverState, SingleHandTransform } from '../models/DomainModels';
import {
  NormalSkyViewState,
  SkyMapOrientation,
  SkyMapSize
} from '../models/NormalSkyModels';
import {
  NormalSkyGestureController,
  NormalSkyGestureUpdate
} from './NormalSkyGestureController';
import { NormalSkyViewStateService } from './NormalSkyViewStateService';

export type NormalSkyViewStateListener = (viewState: NormalSkyViewState) => void;
export type NormalSkyInteractionListener = (active: boolean) => void;
export type NormalSkyFrameListener = () => void;

/**
 * 普通星图输入事务的唯一所有者。
 *
 * 页面只镜像最终四元数快照用于 ArkUI 渲染；拖动基准、双指累计量、惯性和搜索飞行
 * 都保存在控制器内，避免 Index 在多个 Builder 与生命周期方法之间拼装同一事务。
 */
export class NormalSkyInteractionController {
  private viewState: NormalSkyViewState;
  private readonly gestureController: NormalSkyGestureController = new NormalSkyGestureController();
  private readonly onViewStateChanged: NormalSkyViewStateListener;
  private readonly onInteractionChanged: NormalSkyInteractionListener;
  private readonly onInteractiveFrame: NormalSkyFrameListener;
  private readonly onSettled: NormalSkyFrameListener;

  private panActive: boolean = false;
  private pinchActive: boolean = false;
  private rotationActive: boolean = false;
  private handTransformActive: boolean = false;
  private lastPanOffsetX: number = 0.0;
  private lastPanOffsetY: number = 0.0;
  private inertiaTimer: number = -1;
  private flyTimer: number = -1;
  private settleTimer: number = -1;
  private interactive: boolean = false;

  constructor(initialState: NormalSkyViewState,
    onViewStateChanged: NormalSkyViewStateListener,
    onInteractionChanged: NormalSkyInteractionListener,
    onInteractiveFrame: NormalSkyFrameListener,
    onSettled: NormalSkyFrameListener) {
    this.viewState = NormalSkyViewStateService.normalizeState(initialState);
    this.onViewStateChanged = onViewStateChanged;
    this.onInteractionChanged = onInteractionChanged;
    this.onInteractiveFrame = onInteractiveFrame;
    this.onSettled = onSettled;
  }

  currentState(): NormalSkyViewState {
    return this.viewState;
  }

  setViewState(viewState: NormalSkyViewState): void {
    this.applyViewState(viewState);
  }

  beginPan(): void {
    this.stopInertia();
    this.stopFly();
    this.panActive = true;
    this.lastPanOffsetX = 0.0;
    this.lastPanOffsetY = 0.0;
    this.markInteractive();
  }

  updatePan(size: SkyMapSize, offsetX: number, offsetY: number): void {
    if (!this.panActive) return;
    const deltaX: number = offsetX - this.lastPanOffsetX;
    const deltaY: number = offsetY - this.lastPanOffsetY;
    this.lastPanOffsetX = offsetX;
    this.lastPanOffsetY = offsetY;
    this.applyViewState(NormalSkyViewStateService.pan(this.viewState, size, deltaX, deltaY));
    this.onInteractiveFrame();
  }

  endPan(size: SkyMapSize, velocityX: number, velocityY: number): void {
    this.panActive = false;
    this.startInertia(size, velocityX, velocityY);
  }

  beginPointerScale(): void {
    this.stopInertia();
    this.stopFly();
    this.pinchActive = true;
    this.gestureController.beginPointerScale();
    this.markInteractive();
  }

  updatePointerScale(size: SkyMapSize, totalScale: number,
    anchorX: number, anchorY: number): void {
    if (!this.pinchActive) return;
    const update: NormalSkyGestureUpdate = this.gestureController.updatePointerScale(
      this.viewState, size, totalScale, anchorX, anchorY);
    this.applyGestureUpdate(update);
  }

  endPointerScale(): void {
    this.pinchActive = false;
    this.gestureController.endPointerScale();
    this.requestSettle();
  }

  beginPointerRotation(): void {
    this.stopInertia();
    this.stopFly();
    this.rotationActive = true;
    this.gestureController.beginPointerRotation();
    this.markInteractive();
  }

  updatePointerRotation(size: SkyMapSize, totalDegrees: number,
    anchorX: number, anchorY: number): void {
    if (!this.rotationActive) return;
    const update: NormalSkyGestureUpdate = this.gestureController.updatePointerRotation(
      this.viewState, size, totalDegrees, anchorX, anchorY);
    this.applyGestureUpdate(update);
  }

  endPointerRotation(): void {
    this.rotationActive = false;
    this.gestureController.endPointerRotation();
    this.requestSettle();
  }

  updateSingleHandTransform(size: SkyMapSize,
    transform: SingleHandTransform): NormalSkyGestureUpdate {
    const update: NormalSkyGestureUpdate = this.gestureController.updateSingleHandTransform(
      this.viewState, size, transform);
    if (update.changed) {
      if (!this.handTransformActive) {
        this.stopInertia();
        this.stopFly();
        this.handTransformActive = true;
        this.markInteractive();
      }
      this.applyViewState(update.viewState);
      this.onInteractiveFrame();
    }
    return update;
  }

  endSingleHandTransform(): void {
    const wasActive: boolean = this.handTransformActive;
    this.handTransformActive = false;
    this.gestureController.endHandTransform();
    if (wasActive) this.requestSettle();
  }

  home(observer: ObserverState | undefined, orientation: SkyMapOrientation): void {
    this.clearMotion();
    this.applyViewState(NormalSkyViewStateService.home(observer, orientation));
  }

  resetNorth(observer: ObserverState | undefined): void {
    this.clearMotion();
    this.applyViewState(NormalSkyViewStateService.resetNorth(this.viewState, observer));
  }

  zoom(size: SkyMapSize, scale: number, anchorX: number, anchorY: number): void {
    this.clearMotion();
    this.applyViewState(NormalSkyViewStateService.zoomAt(
      this.viewState, size, scale, anchorX, anchorY));
  }

  setFieldOfView(size: SkyMapSize, fieldOfViewDegrees: number,
    anchorX: number, anchorY: number): void {
    this.clearMotion();
    const scale: number = this.viewState.fieldOfViewDegrees / Math.max(0.001, fieldOfViewDegrees);
    this.markInteractive();
    this.applyViewState(NormalSkyViewStateService.zoomAt(
      this.viewState, size, scale, anchorX, anchorY));
    this.onInteractiveFrame();
    // Slider 没有独立的结束事件，以最后一次回调后 90ms 作为事务边界。
    this.requestSettle();
  }

  startFly(destination: NormalSkyViewState): void {
    this.clearMotion();
    this.markInteractive();
    const source: NormalSkyViewState = this.viewState;
    const startedAtMs: number = Date.now();
    this.flyTimer = setInterval((): void => {
      const elapsed: number = Date.now() - startedAtMs;
      const linearProgress: number = Math.min(1.0, elapsed / 350.0);
      const easedProgress: number = 1.0 - Math.pow(1.0 - linearProgress, 3.0);
      this.applyViewState(NormalSkyViewStateService.interpolate(
        source, destination, easedProgress));
      this.onInteractiveFrame();
      if (linearProgress >= 1.0) {
        this.stopFly();
        this.requestSettle();
      }
    }, 16);
  }

  clearMotion(): void {
    this.stopInertia();
    this.stopFly();
    this.gestureController.reset();
    if (this.settleTimer >= 0) {
      clearTimeout(this.settleTimer);
      this.settleTimer = -1;
    }
    this.panActive = false;
    this.pinchActive = false;
    this.rotationActive = false;
    this.handTransformActive = false;
    this.publishInteractive(false);
  }

  finish(): void {
    this.clearMotion();
  }

  private startInertia(size: SkyMapSize, velocityX: number, velocityY: number): void {
    this.stopInertia();
    const initialVelocityX: number = Number.isFinite(velocityX) ? velocityX : 0.0;
    const initialVelocityY: number = Number.isFinite(velocityY) ? velocityY : 0.0;
    if (Math.abs(initialVelocityX) + Math.abs(initialVelocityY) < 120.0) {
      this.requestSettle();
      return;
    }
    this.markInteractive();
    const durationMs: number = 320.0;
    const startedAtMs: number = Date.now();
    let previousAtMs: number = startedAtMs;
    this.inertiaTimer = setInterval((): void => {
      const currentAtMs: number = Date.now();
      const elapsedMs: number = currentAtMs - startedAtMs;
      const deltaSeconds: number = Math.max(0.0, currentAtMs - previousAtMs) / 1000.0;
      previousAtMs = currentAtMs;
      const progress: number = this.clamp(elapsedMs / durationMs, 0.0, 1.0);
      const decay: number = (1.0 - progress) * (1.0 - progress);
      this.applyViewState(NormalSkyViewStateService.panWithVelocity(
        this.viewState, size, initialVelocityX * decay, initialVelocityY * decay, deltaSeconds));
      this.onInteractiveFrame();
      if (progress >= 1.0) {
        this.stopInertia();
        this.requestSettle();
      }
    }, 16);
  }

  private stopInertia(): void {
    if (this.inertiaTimer >= 0) {
      clearInterval(this.inertiaTimer);
      this.inertiaTimer = -1;
    }
  }

  private stopFly(): void {
    if (this.flyTimer >= 0) {
      clearInterval(this.flyTimer);
      this.flyTimer = -1;
    }
  }

  private applyGestureUpdate(update: NormalSkyGestureUpdate): void {
    if (!update.changed) return;
    this.applyViewState(update.viewState);
    this.onInteractiveFrame();
  }

  private applyViewState(viewState: NormalSkyViewState): void {
    this.viewState = NormalSkyViewStateService.normalizeState(viewState);
    this.onViewStateChanged(this.viewState);
  }

  private markInteractive(): void {
    if (this.settleTimer >= 0) {
      clearTimeout(this.settleTimer);
      this.settleTimer = -1;
    }
    this.publishInteractive(true);
  }

  private requestSettle(): void {
    if (this.hasActiveInput()) return;
    if (this.settleTimer >= 0) clearTimeout(this.settleTimer);
    this.settleTimer = setTimeout((): void => {
      this.settleTimer = -1;
      if (this.hasActiveInput()) return;
      this.publishInteractive(false);
      this.onSettled();
    }, 90);
  }

  private hasActiveInput(): boolean {
    return this.panActive || this.pinchActive || this.rotationActive ||
      this.inertiaTimer >= 0 || this.flyTimer >= 0 || this.handTransformActive;
  }

  private publishInteractive(active: boolean): void {
    if (this.interactive === active) return;
    this.interactive = active;
    this.onInteractionChanged(active);
  }

  private clamp(value: number, minimum: number, maximum: number): number {
    return Math.max(minimum, Math.min(maximum, value));
  }
}
