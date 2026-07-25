import { CelestialCatalog } from '../data';
import {
  CelestialObject,
  CelestialType,
  EquatorialCoordinate
} from '../models/DomainModels';
import { EphemerisService } from './EphemerisService';

export const NATIVE_SKY_DYNAMIC_OBJECT_STRIDE: number = 7;

export interface NativeSkyDynamicObjectBuffer {
  values: Float32Array;
  objectCount: number;
  timestampBucket: number;
}

/**
 * 纯 ArkTS 的太阳系 GPU 目录构建器，独立于 NAPI 和页面生命周期，便于回归固定缓冲契约。
 */
export class NativeSkyDynamicObjectCatalog {
  static build(timestampMs: number, selectedTargetId: string): NativeSkyDynamicObjectBuffer {
    const timestampBucket: number = Math.floor(timestampMs / 60000.0);
    const objects: CelestialObject[] = CelestialCatalog.solarSystem();
    const values: Float32Array = new Float32Array(
      objects.length * NATIVE_SKY_DYNAMIC_OBJECT_STRIDE);
    let offset: number = 0;
    let objectCount: number = 0;
    const bucketTimestampMs: number = timestampBucket * 60000.0;
    for (let index: number = 0; index < objects.length; index++) {
      const object: CelestialObject = objects[index];
      const coordinate: EquatorialCoordinate | undefined =
        EphemerisService.skyCoordinate(object, bucketTimestampMs);
      if (coordinate === undefined) continue;
      const direction: number[] = NativeSkyDynamicObjectCatalog.direction(coordinate);
      values[offset++] = direction[0];
      values[offset++] = direction[1];
      values[offset++] = direction[2];
      values[offset++] = NativeSkyDynamicObjectCatalog.glyphKind(object);
      values[offset++] = NativeSkyDynamicObjectCatalog.baseSizePixels(object);
      values[offset++] = object.id === selectedTargetId ? 1.0 : 0.0;
      values[offset++] = object.magnitude === undefined ? 1.0 : object.magnitude;
      objectCount++;
    }
    return {
      values: objectCount === objects.length ? values : values.slice(0, offset),
      objectCount: objectCount,
      timestampBucket: timestampBucket
    };
  }

  private static direction(coordinate: EquatorialCoordinate): number[] {
    const raRadians: number = coordinate.raHours * Math.PI / 12.0;
    const decRadians: number = coordinate.decDegrees * Math.PI / 180.0;
    const decCosine: number = Math.cos(decRadians);
    return [
      decCosine * Math.cos(raRadians),
      decCosine * Math.sin(raRadians),
      Math.sin(decRadians)
    ];
  }

  /** 数值与原生 Shader 的固定颜色表一一对应，避免跨 NAPI 传递字符串。 */
  private static glyphKind(object: CelestialObject): number {
    if (object.type === CelestialType.SUN) return 0;
    if (object.type === CelestialType.MOON) return 1;
    if (object.id === 'planet-mercury') return 2;
    if (object.id === 'planet-venus') return 3;
    if (object.id === 'planet-mars') return 4;
    if (object.id === 'planet-jupiter') return 5;
    if (object.id === 'planet-saturn') return 6;
    if (object.id === 'planet-uranus') return 7;
    return 8;
  }

  private static baseSizePixels(object: CelestialObject): number {
    if (object.type === CelestialType.SUN) return 18.0;
    if (object.type === CelestialType.MOON) return 17.0;
    if (object.id === 'planet-jupiter' || object.id === 'planet-saturn') return 14.0;
    return 12.0;
  }
}
