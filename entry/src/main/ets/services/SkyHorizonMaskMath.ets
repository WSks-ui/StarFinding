/** GPU 地平遮罩所需的纯数学数据，保持与 native SkyShaderProgram 的 GMST 公式逐项一致。 */
export interface SkyHorizonDirection {
  x: number;
  y: number;
  z: number;
}

/**
 * 该服务不参与高频渲染；它用于单元回归并为 ArkTS/Native 两端提供同一份可读公式。
 * 真正逐像素判断仍留在 GPU，避免交互热路径反复构造 Canvas 地平网格。
 */
export class SkyHorizonMaskMath {
  private static readonly DEG_TO_RAD: number = Math.PI / 180.0;

  static greenwichSiderealDegrees(timestampMs: number): number {
    const julianDay: number = timestampMs / 86400000.0 + 2440587.5;
    const centuries: number = (julianDay - 2451545.0) / 36525.0;
    return SkyHorizonMaskMath.normalizeDegrees(280.46061837 +
      360.98564736629 * (julianDay - 2451545.0) + 0.000387933 * centuries * centuries -
      centuries * centuries * centuries / 38710000.0);
  }

  /** 将站点本地天顶转换为赤道 J2000/ICRS 单位向量，供点积高度判断使用。 */
  static observerZenithIcrs(latitudeDegrees: number, longitudeDegrees: number,
    timestampMs: number): SkyHorizonDirection {
    const latitude: number = SkyHorizonMaskMath.clamp(latitudeDegrees, -90.0, 90.0) *
      SkyHorizonMaskMath.DEG_TO_RAD;
    const rightAscension: number = SkyHorizonMaskMath.normalizeDegrees(
      SkyHorizonMaskMath.greenwichSiderealDegrees(timestampMs) + longitudeDegrees) *
      SkyHorizonMaskMath.DEG_TO_RAD;
    const cosineLatitude: number = Math.cos(latitude);
    return {
      x: cosineLatitude * Math.cos(rightAscension),
      y: cosineLatitude * Math.sin(rightAscension),
      z: Math.sin(latitude)
    };
  }

  static equatorialDirection(raHours: number, decDegrees: number): SkyHorizonDirection {
    const rightAscension: number = SkyHorizonMaskMath.normalizeHours(raHours) * Math.PI / 12.0;
    const declination: number = SkyHorizonMaskMath.clamp(decDegrees, -90.0, 90.0) *
      SkyHorizonMaskMath.DEG_TO_RAD;
    const cosineDeclination: number = Math.cos(declination);
    return {
      x: cosineDeclination * Math.cos(rightAscension),
      y: cosineDeclination * Math.sin(rightAscension),
      z: Math.sin(declination)
    };
  }

  /**
   * 返回 [-1, 1] 的高度正弦；正数在地平线上方、零为几何地平线、负数在地平线下方。
   * GPU 以此值做平滑过渡，所以此处避免计算昂贵且不必要的 asin 高度角。
   */
  static altitudeSine(direction: SkyHorizonDirection, zenith: SkyHorizonDirection): number {
    return direction.x * zenith.x + direction.y * zenith.y + direction.z * zenith.z;
  }

  private static normalizeHours(hours: number): number {
    const value: number = Number.isFinite(hours) ? hours : 0.0;
    const result: number = value % 24.0;
    return result < 0.0 ? result + 24.0 : result;
  }

  private static normalizeDegrees(degrees: number): number {
    const value: number = Number.isFinite(degrees) ? degrees : 0.0;
    const result: number = value % 360.0;
    return result < 0.0 ? result + 360.0 : result;
  }

  private static clamp(value: number, minimum: number, maximum: number): number {
    const safeValue: number = Number.isFinite(value) ? value : 0.0;
    return Math.max(minimum, Math.min(maximum, safeValue));
  }
}
