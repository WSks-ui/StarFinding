export interface SkyNativeRendererStatus {
  phase: number;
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

interface SkyRendererNativeApi {
  getRendererStatus(surfaceId: string): SkyNativeRendererStatus;
  submitFrame(surfaceId: string, frame: Float64Array): boolean;
  submitTextureData(surfaceId: string, encodedBytes: Uint8Array): boolean;
  submitStaticCatalog(surfaceId: string, catalog: Float32Array): boolean;
  submitLineCatalog(surfaceId: string, catalog: Float32Array): boolean;
  submitDynamicObjects(surfaceId: string, objects: Float32Array): boolean;
  submitDeepSkyObjects(surfaceId: string, objects: Float32Array): boolean;
}

declare const skyRenderer: SkyRendererNativeApi;
export default skyRenderer;
