import {
  NativeSkyDynamicObjectBuffer,
  NativeSkyDynamicObjectCatalog
} from './NativeSkyDynamicObjectCatalog';
import { NativeSkyRenderBridge } from './NativeSkyRenderBridge';

/**
 * 为原生渲染器生成全天太阳系小目录。
 *
 * 这里不能复用 NormalSkyScene.dynamicObjects：它只包含当前视口内的目标，长距离拖动时
 * 新进入视口的行星会缺失。缓冲固定包含全部太阳系目标，只在时间分钟桶或选择项变化后
 * 重算；触摸热路径始终只提交四元数，不执行星历也不分配目录数组。
 */
export class NativeSkyDynamicObjectService {
  private static lastKey: string = '';
  private static lastObjectCount: number = 0;

  static ensureSubmitted(surfaceId: string, timestampMs: number,
    selectedTargetId: string): number {
    const timestampBucket: number = Math.floor(timestampMs / 60000.0);
    const key: string = `${timestampBucket}|${selectedTargetId}`;
    if (key === NativeSkyDynamicObjectService.lastKey) {
      return NativeSkyDynamicObjectService.lastObjectCount;
    }
    const buffer: NativeSkyDynamicObjectBuffer =
      NativeSkyDynamicObjectCatalog.build(timestampMs, selectedTargetId);
    if (!NativeSkyRenderBridge.submitDynamicObjects(surfaceId, buffer.values)) {
      throw new Error('原生渲染器未接受太阳系动态目录');
    }
    NativeSkyDynamicObjectService.lastKey = key;
    NativeSkyDynamicObjectService.lastObjectCount = buffer.objectCount;
    return buffer.objectCount;
  }
}
