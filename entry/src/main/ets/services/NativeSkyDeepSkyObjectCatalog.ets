import { CelestialCatalog } from '../data';
import { CelestialObject, CelestialType, EquatorialCoordinate } from '../models/DomainModels';
import { SkyObjectGlyphKind } from '../models/NormalSkyModels';
import { NormalSkySceneService } from './NormalSkySceneService';

export const NATIVE_SKY_DEEP_SKY_OBJECT_STRIDE: number = 7;

export interface NativeSkyDeepSkyObjectBuffer {
  values: Float32Array;
  objectCount: number;
  selectedObjectId: string;
}

/**
 * 构建全天 Messier GPU 目录。目录使用 ICRS 单位向量，不按当前视口裁剪；因此长距离拖动时
 * 新进入视口的目标可以直接由 Vertex Shader 投影，不需要等待 ArkTS 重建场景。
 */
export class NativeSkyDeepSkyObjectCatalog {
  static build(selectedTargetId: string): NativeSkyDeepSkyObjectBuffer {
    const selectedObjectId: string = NativeSkyDeepSkyObjectCatalog.selectionKey(selectedTargetId);
    const objects: CelestialObject[] = CelestialCatalog.messierObjects();
    const values: Float32Array = new Float32Array(
      objects.length * NATIVE_SKY_DEEP_SKY_OBJECT_STRIDE);
    let offset: number = 0;
    let objectCount: number = 0;
    for (let index: number = 0; index < objects.length; index++) {
      const object: CelestialObject = objects[index];
      const coordinate: EquatorialCoordinate | undefined = object.coordinate;
      if (coordinate === undefined) continue;
      const direction: number[] = NativeSkyDeepSkyObjectCatalog.direction(coordinate);
      values[offset++] = direction[0];
      values[offset++] = direction[1];
      values[offset++] = direction[2];
      values[offset++] = NativeSkyDeepSkyObjectCatalog.glyphKind(object);
      values[offset++] = 10.0;
      values[offset++] = object.id === selectedObjectId ? 1.0 : 0.0;
      values[offset++] = object.magnitude === undefined ? 8.0 : object.magnitude;
      objectCount++;
    }
    return {
      values: objectCount === objects.length ? values : values.slice(0, offset),
      objectCount: objectCount,
      selectedObjectId: selectedObjectId
    };
  }

  /** 非 Messier 选择不会改变该缓冲，归一为空键可避免无意义的 NAPI 与 VBO 重传。 */
  static selectionKey(selectedTargetId: string): string {
    const selected: CelestialObject | undefined = CelestialCatalog.getById(selectedTargetId);
    return selected !== undefined && selected.type === CelestialType.MESSIER ? selected.id : '';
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

  /** 数值 9–15 与原生 Fragment Shader 的深空图符表保持固定对应。 */
  private static glyphKind(object: CelestialObject): number {
    const kind: SkyObjectGlyphKind = NormalSkySceneService.glyphKindFor(object);
    if (kind === SkyObjectGlyphKind.GALAXY) return 9;
    if (kind === SkyObjectGlyphKind.OPEN_CLUSTER) return 10;
    if (kind === SkyObjectGlyphKind.GLOBULAR_CLUSTER) return 11;
    if (kind === SkyObjectGlyphKind.PLANETARY_NEBULA) return 12;
    if (kind === SkyObjectGlyphKind.SUPERNOVA_REMNANT) return 13;
    if (kind === SkyObjectGlyphKind.NEBULA || kind === SkyObjectGlyphKind.DARK_NEBULA) return 14;
    return 15;
  }
}
