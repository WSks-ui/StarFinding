/**
 * 摄影星图的中央观察区规则。
 *
 * 该规则刻意只作用于星座线与普通标签：银河纹理和恒星目录仍使用完整天球，因而不会
 * 牺牲摄影底图的可见细节，也不会改变投影、命中或真实坐标。GPU shader 使用相同常量，
 * Canvas fallback 才能在两个后端之间保持一致的阅读重心。
 */
export class SkyPhotographyFocusService {
  /** 屏幕归一化坐标中，中央完全清晰矩形的一半宽度：即总宽度为 60%。 */
  static readonly CORE_HALF_WIDTH: number = 0.30;
  /** 屏幕归一化坐标中，中央完全清晰矩形的一半高度：即总高度为 64%。 */
  static readonly CORE_HALF_HEIGHT: number = 0.32;
  /** 渐隐结束矩形的一半宽度：即总宽度为 84%。 */
  static readonly OUTER_HALF_WIDTH: number = 0.42;
  /** 渐隐结束矩形的一半高度：即总高度为 90%。 */
  static readonly OUTER_HALF_HEIGHT: number = 0.45;
  /** 外围星座线保留当前不透明度的比例，提供方位上下文但不抢视觉焦点。 */
  static readonly PERIPHERAL_LINE_OPACITY: number = 0.15;
  /** 普通标签低于此系数时不进入布局桶，避免不可读标签挤占中央标签位置。 */
  static readonly MINIMUM_LABEL_OPACITY: number = 0.28;

  /**
   * 返回中央观察区的平滑权重：核心为 1，外围为 0，中间按 smoothstep 曲线连续过渡。
   * 参数始终是实际像素坐标，因此横竖屏与分屏都会自然适配，无需单独配置尺寸阈值。
   */
  static focusWeightAt(xPixels: number, yPixels: number, widthPixels: number,
    heightPixels: number): number {
    const safeWidth: number = Math.max(1.0, widthPixels);
    const safeHeight: number = Math.max(1.0, heightPixels);
    const horizontalDistance: number = Math.abs(xPixels / safeWidth - 0.5);
    const verticalDistance: number = Math.abs(yPixels / safeHeight - 0.5);
    const transition: number = Math.max(
      (horizontalDistance - SkyPhotographyFocusService.CORE_HALF_WIDTH) /
        (SkyPhotographyFocusService.OUTER_HALF_WIDTH - SkyPhotographyFocusService.CORE_HALF_WIDTH),
      (verticalDistance - SkyPhotographyFocusService.CORE_HALF_HEIGHT) /
        (SkyPhotographyFocusService.OUTER_HALF_HEIGHT - SkyPhotographyFocusService.CORE_HALF_HEIGHT));
    const clamped: number = Math.max(0.0, Math.min(1.0, transition));
    const smooth: number = clamped * clamped * (3.0 - 2.0 * clamped);
    return 1.0 - smooth;
  }

  /** 线条外围仍保留 15% 可见度；中央观察区则保持调用方给出的完整样式。 */
  static lineOpacityFactorAt(xPixels: number, yPixels: number, widthPixels: number,
    heightPixels: number): number {
    const weight: number = SkyPhotographyFocusService.focusWeightAt(
      xPixels, yPixels, widthPixels, heightPixels);
    return SkyPhotographyFocusService.PERIPHERAL_LINE_OPACITY +
      (1.0 - SkyPhotographyFocusService.PERIPHERAL_LINE_OPACITY) * weight;
  }
}
