export enum SkyRenderBackend {
  CANVAS_FALLBACK = 0,
  NATIVE_GPU = 1
}

export enum SkyGpuRendererPhase {
  UNINITIALIZED = 0,
  SURFACE_WAITING = 1,
  CONTEXT_READY = 2,
  ASSETS_LOADING = 3,
  READY = 4,
  PAUSED = 5,
  CONTEXT_LOST = 6,
  FAILED = 7,
  FALLBACK = 8
}

export interface SkyGpuCapabilities {
  glVendor: string;
  glRenderer: string;
  glVersion: string;
  maxTextureSize: number;
  astcSupported: boolean;
  etc2Supported: boolean;
  selectedTextureFormat: string;
}

/** 原生状态查询只暴露 Gate 判定需要的窄字段，避免 ArkTS 依赖 EGL/GL 动态类型。 */
export interface SkyNativeRendererStatus {
  phase: SkyGpuRendererPhase;
  message: string;
  surfaceId: string;
  eglVendor: string;
  eglVersion: string;
  glVersion: string;
  glRenderer: string;
  maxTextureSize: number;
  renderedFrames: number;
  textureWidth: number;
  textureHeight: number;
  textureMemoryBytes: number;
  staticCatalogReady: boolean;
  starCount: number;
  lineVertexCount: number;
  dynamicObjectCount: number;
  deepSkyObjectCount: number;
  bufferMemoryBytes: number;
}

export interface SkyRenderSnapshot {
  revision: number;
  quaternionX: number;
  quaternionY: number;
  quaternionZ: number;
  quaternionW: number;
  fieldOfViewDegrees: number;
  viewportWidthPixels: number;
  viewportHeightPixels: number;
  layerMask: number;
  timestampMs: number;
  selectedObjectIndex: number;
  observerLatitudeDegrees: number;
  observerLongitudeDegrees: number;
  observerAvailable: boolean;
}

export interface SkyGpuMetrics {
  renderedFrames: number;
  droppedSnapshots: number;
  averageCpuFrameMs: number;
  p95CpuFrameMs: number;
  averageGpuFrameMs: number;
  p95GpuFrameMs: number;
  renderFps: number;
  textureMemoryBytes: number;
  bufferMemoryBytes: number;
  contextLossCount: number;
}
