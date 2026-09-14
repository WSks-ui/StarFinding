import { hdsMaterial } from '@kit.UIDesignKit';

/** API 23 HDS 系统材质选择结果，所有沉浸光感入口必须共用同一套设备能力判定。 */
export interface HdsImmersiveMaterialSelection {
  materialType: hdsMaterial.MaterialType;
  materialLevel: hdsMaterial.MaterialLevel;
  immersiveSupported: boolean;
}

export class HdsImmersiveMaterialService {
  /**
   * API 23 尚未向普通 ArkUI 组件开放 systemMaterial，沉浸材质只能由 HDS 组件承载。
   * 设备明确支持 IMMERSIVE 时使用精细级材质；否则交给系统自适应并降为平滑等级，
   * 避免在低算力或温控状态下强行启用高开销效果。
   */
  static resolve(): HdsImmersiveMaterialSelection {
    try {
      const supportedTypes: Array<hdsMaterial.MaterialType> = hdsMaterial.getSystemMaterialTypes();
      if (supportedTypes.indexOf(hdsMaterial.MaterialType.IMMERSIVE) >= 0) {
        return {
          materialType: hdsMaterial.MaterialType.IMMERSIVE,
          materialLevel: hdsMaterial.MaterialLevel.EXQUISITE,
          immersiveSupported: true
        };
      }
    } catch {
      // 能力查询失败时仍保持可用 UI；HDS 会按 ADAPTIVE 策略选择设备可承受的材质。
    }
    return {
      materialType: hdsMaterial.MaterialType.ADAPTIVE,
      materialLevel: hdsMaterial.MaterialLevel.SMOOTH,
      immersiveSupported: false
    };
  }
}
