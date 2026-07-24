import skyRenderer, { SkyNativeRendererStatus as NativeRendererStatus } from 'libsky_renderer.so';
import {
  SkyGpuRendererPhase,
  SkyNativeRendererStatus
} from '../models/SkyRenderModels';

/**
 * 页面访问原生天球渲染器的唯一入口。
 * 这里只查询小型状态对象，不传场景目录，也不在 UI 线程执行任何 OpenGL 调用。
 */
export class NativeSkyRenderBridge {
  static getRendererStatus(surfaceId: string): SkyNativeRendererStatus {
    // 当前 API 23 编译器尚不验证 NAPI 实现，必须在桥接边界显式固定返回类型。
    const nativeStatus: NativeRendererStatus = skyRenderer.getRendererStatus(surfaceId);
    return {
      phase: NativeSkyRenderBridge.toPhase(nativeStatus.phase),
      message: nativeStatus.message,
      surfaceId: nativeStatus.surfaceId,
      eglVendor: nativeStatus.eglVendor,
      eglVersion: nativeStatus.eglVersion,
      glVersion: nativeStatus.glVersion,
      glRenderer: nativeStatus.glRenderer,
      maxTextureSize: nativeStatus.maxTextureSize,
      renderedFrames: nativeStatus.renderedFrames
    };
  }

  static userMessage(status: SkyNativeRendererStatus): string {
    if (status.phase === SkyGpuRendererPhase.READY) {
      return `GPU 首帧已显示 · ${status.glRenderer}`;
    }
    if (status.phase === SkyGpuRendererPhase.FAILED || status.phase === SkyGpuRendererPhase.CONTEXT_LOST) {
      return status.message.length > 0 ? `GPU 天球渲染失败：${status.message}` : 'GPU 天球渲染失败';
    }
    if (status.phase === SkyGpuRendererPhase.CONTEXT_READY) {
      return 'GPU 上下文已建立，正在准备首帧';
    }
    if (status.phase === SkyGpuRendererPhase.ASSETS_LOADING) {
      return 'GPU 着色器已就绪，正在提交首帧';
    }
    return '正在创建 GPU 天球表面';
  }

  private static toPhase(value: number): SkyGpuRendererPhase {
    if (value >= SkyGpuRendererPhase.UNINITIALIZED && value <= SkyGpuRendererPhase.FALLBACK) {
      return value as SkyGpuRendererPhase;
    }
    return SkyGpuRendererPhase.FAILED;
  }
}
