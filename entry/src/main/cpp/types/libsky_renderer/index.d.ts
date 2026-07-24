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
}

interface SkyRendererNativeApi {
  getRendererStatus(surfaceId: string): SkyNativeRendererStatus;
}

declare const skyRenderer: SkyRendererNativeApi;
export default skyRenderer;
