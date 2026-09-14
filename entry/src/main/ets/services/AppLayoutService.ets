import {
  AppDestination,
  AppLayoutClass,
  AppWorkspaceLayout
} from '../models/AppWorkspaceModels';

/** 统一管理导航索引和响应式尺寸，业务页面不再各自猜测手机、分屏或 Pad 的边界。 */
export class AppLayoutService {
  static resolve(viewportWidth: number, safeBottom: number = 0): AppWorkspaceLayout {
    const width: number = Math.max(0, viewportWidth);
    const safeInset: number = Math.max(0, safeBottom);
    if (width < 600) {
      return {
        layoutClass: AppLayoutClass.COMPACT,
        pageMargin: 16,
        headerHeight: 72,
        tabBarWidth: 320,
        tabBarBottomMargin: safeInset + 16,
        contentBottomInset: safeInset + 104
      };
    }
    if (width < 900) {
      return {
        layoutClass: AppLayoutClass.MEDIUM,
        pageMargin: 24,
        headerHeight: 80,
        tabBarWidth: 400,
        tabBarBottomMargin: safeInset + 16,
        contentBottomInset: safeInset + 104
      };
    }
    return {
      layoutClass: AppLayoutClass.EXPANDED,
      pageMargin: 32,
      headerHeight: 80,
      // 真机 HdsTabs 的竖向 TabBar 为约 58vp；加上 16vp 外边距和少量光感留白后占位为 78vp。
      tabBarWidth: 78,
      tabBarBottomMargin: safeInset + 16,
      contentBottomInset: safeInset + 32
    };
  }

  static destinationFromIndex(index: number): AppDestination {
    if (index === 1) return AppDestination.PLANNING;
    if (index === 2) return AppDestination.DEVICE;
    if (index === 3) return AppDestination.TASK;
    if (index === 4) return AppDestination.RESULTS;
    return AppDestination.SKY;
  }

  static indexOf(destination: AppDestination): number {
    return destination;
  }
}
