import { EquatorialCoordinate } from '../models/DomainModels';
import { ConstellationLineGroup, NormalSkyCatalogService } from './NormalSkyCatalogService';
import { NativeSkyRenderBridge } from './NativeSkyRenderBridge';
import { VisibleStar, VisibleStarCatalogService } from './VisibleStarCatalogService';

const STAR_STRIDE: number = 6;
const LINE_VERTEX_STRIDE: number = 6;
const MAX_GPU_STAR_MAGNITUDE: number = 6.5;
const MAX_GPU_STAR_COUNT: number = 10000;

export interface NativeSkyCatalogUploadStats {
  starCount: number;
  lineSegmentCount: number;
  bufferBytes: number;
}

/**
 * 把已经通过 ArkTS 校验的离线星表压成原生渲染器的固定 Float32 布局。
 *
 * 该服务只在两个目录首次加载完成后执行一次。NAPI 会立即复制数据，随后释放这里的
 * TypedArray；拖动、旋转、缩放和时间播放都不会再次遍历 8,921 颗恒星。
 */
export class NativeSkyCatalogAssetService {
  private static uploaded: boolean = false;
  private static uploadStats: NativeSkyCatalogUploadStats | undefined = undefined;

  static ensureUploaded(surfaceId: string, stars: VisibleStarCatalogService,
    lines: NormalSkyCatalogService): NativeSkyCatalogUploadStats | undefined {
    if (NativeSkyCatalogAssetService.uploaded) {
      return NativeSkyCatalogAssetService.copyStats(NativeSkyCatalogAssetService.uploadStats);
    }
    if (!stars.isLoaded() || !lines.isLoaded()) {
      return undefined;
    }
    const starBuffer: Float32Array = NativeSkyCatalogAssetService.buildStarBuffer(stars);
    const lineBuffer: Float32Array = NativeSkyCatalogAssetService.buildLineBuffer(lines);
    if (!NativeSkyRenderBridge.submitStaticCatalog(surfaceId, starBuffer)) {
      throw new Error('原生渲染器未接受恒星目录');
    }
    if (!NativeSkyRenderBridge.submitLineCatalog(surfaceId, lineBuffer)) {
      throw new Error('原生渲染器未接受星座线目录');
    }
    const stats: NativeSkyCatalogUploadStats = {
      starCount: starBuffer.length / STAR_STRIDE,
      lineSegmentCount: lineBuffer.length / (LINE_VERTEX_STRIDE * 2),
      bufferBytes: starBuffer.byteLength + lineBuffer.byteLength
    };
    NativeSkyCatalogAssetService.uploadStats = stats;
    NativeSkyCatalogAssetService.uploaded = true;
    return NativeSkyCatalogAssetService.copyStats(stats);
  }

  private static buildStarBuffer(service: VisibleStarCatalogService): Float32Array {
    const stars: VisibleStar[] = service.filterByMagnitude(
      MAX_GPU_STAR_MAGNITUDE, MAX_GPU_STAR_COUNT);
    const values: Float32Array = new Float32Array(stars.length * STAR_STRIDE);
    let offset: number = 0;
    for (let index: number = 0; index < stars.length; index++) {
      const star: VisibleStar = stars[index];
      values[offset++] = star.sourceDirectionX;
      values[offset++] = star.sourceDirectionY;
      values[offset++] = star.sourceDirectionZ;
      values[offset++] = star.magnitude;
      values[offset++] = NativeSkyCatalogAssetService.spectralColorIndex(star.spectralType);
      values[offset++] = index;
    }
    return values;
  }

  private static buildLineBuffer(service: NormalSkyCatalogService): Float32Array {
    const groups: ConstellationLineGroup[] = service.getLineGroups();
    let segmentCount: number = 0;
    for (let groupIndex: number = 0; groupIndex < groups.length; groupIndex++) {
      const group: ConstellationLineGroup = groups[groupIndex];
      for (let lineIndex: number = 0; lineIndex < group.lines.length; lineIndex++) {
        segmentCount += Math.max(0, group.lines[lineIndex].length - 1);
      }
    }
    const values: Float32Array = new Float32Array(
      segmentCount * 2 * LINE_VERTEX_STRIDE);
    let offset: number = 0;
    for (let groupIndex: number = 0; groupIndex < groups.length; groupIndex++) {
      const group: ConstellationLineGroup = groups[groupIndex];
      for (let lineIndex: number = 0; lineIndex < group.lines.length; lineIndex++) {
        const line: EquatorialCoordinate[] = group.lines[lineIndex];
        for (let pointIndex: number = 1; pointIndex < line.length; pointIndex++) {
          const first: number[] = NativeSkyCatalogAssetService.direction(line[pointIndex - 1]);
          const second: number[] = NativeSkyCatalogAssetService.direction(line[pointIndex]);
          offset = NativeSkyCatalogAssetService.appendLineVertex(values, offset, first, second);
          offset = NativeSkyCatalogAssetService.appendLineVertex(values, offset, second, first);
        }
      }
    }
    return values;
  }

  private static appendLineVertex(values: Float32Array, offset: number,
    direction: number[], otherDirection: number[]): number {
    values[offset++] = direction[0];
    values[offset++] = direction[1];
    values[offset++] = direction[2];
    values[offset++] = otherDirection[0];
    values[offset++] = otherDirection[1];
    values[offset++] = otherDirection[2];
    return offset;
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

  private static spectralColorIndex(spectralType: string): number {
    const category: string = spectralType.length > 0 ? spectralType.charAt(0).toUpperCase() : '';
    if (category === 'O') return 0;
    if (category === 'B') return 1;
    if (category === 'A') return 2;
    if (category === 'F') return 3;
    if (category === 'G') return 4;
    if (category === 'K') return 5;
    if (category === 'M') return 6;
    return 7;
  }

  private static copyStats(stats: NativeSkyCatalogUploadStats | undefined):
    NativeSkyCatalogUploadStats | undefined {
    if (stats === undefined) return undefined;
    return {
      starCount: stats.starCount,
      lineSegmentCount: stats.lineSegmentCount,
      bufferBytes: stats.bufferBytes
    };
  }
}
