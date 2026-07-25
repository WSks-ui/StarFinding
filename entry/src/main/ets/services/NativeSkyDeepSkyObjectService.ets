import {
  NativeSkyDeepSkyObjectBuffer,
  NativeSkyDeepSkyObjectCatalog
} from './NativeSkyDeepSkyObjectCatalog';
import { NativeSkyRenderBridge } from './NativeSkyRenderBridge';

/**
 * 管理固定 Messier GPU 目录的提交频率。只有 Messier 选中环变化时才重建缓冲；普通恒星、
 * 行星或自定义目标之间切换不会触发重传。原生 NAPI 另有全局缓存负责 Surface 重建恢复。
 */
export class NativeSkyDeepSkyObjectService {
  private static lastKey: string = '';
  private static lastObjectCount: number = 0;

  static ensureSubmitted(surfaceId: string, selectedTargetId: string): number {
    const selectedObjectId: string = NativeSkyDeepSkyObjectCatalog.selectionKey(selectedTargetId);
    const key: string = `${surfaceId}|${selectedObjectId}`;
    if (key === NativeSkyDeepSkyObjectService.lastKey) {
      return NativeSkyDeepSkyObjectService.lastObjectCount;
    }
    const buffer: NativeSkyDeepSkyObjectBuffer =
      NativeSkyDeepSkyObjectCatalog.build(selectedTargetId);
    if (!NativeSkyRenderBridge.submitDeepSkyObjects(surfaceId, buffer.values)) {
      throw new Error('原生渲染器未接受 Messier 深空目录');
    }
    NativeSkyDeepSkyObjectService.lastKey = key;
    NativeSkyDeepSkyObjectService.lastObjectCount = buffer.objectCount;
    return buffer.objectCount;
  }
}
