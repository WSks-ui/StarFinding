import { common } from '@kit.AbilityKit';
import { NativeSkyRenderBridge } from './NativeSkyRenderBridge';

/**
 * 高清全天纹理只读取一次。压缩 PNG 在 NAPI 边界复制后由原生层持有，
 * ArkTS 不保留 25 MB 缓冲，也不会在拖动、旋转或缩放时重复访问资源。
 */
export class NativeSkyTextureAssetService {
  private static readonly RAW_FILE_NAME: string = 'sky_survey_eso_visible_6000x3000.png';
  private static uploadPromise: Promise<void> | undefined = undefined;
  private static uploaded: boolean = false;

  static async ensureUploaded(context: common.Context, surfaceId: string): Promise<void> {
    if (NativeSkyTextureAssetService.uploaded) {
      return;
    }
    if (NativeSkyTextureAssetService.uploadPromise !== undefined) {
      await NativeSkyTextureAssetService.uploadPromise;
      return;
    }
    NativeSkyTextureAssetService.uploadPromise = NativeSkyTextureAssetService.loadAndSubmit(
      context, surfaceId);
    try {
      await NativeSkyTextureAssetService.uploadPromise;
      NativeSkyTextureAssetService.uploaded = true;
    } finally {
      NativeSkyTextureAssetService.uploadPromise = undefined;
    }
  }

  private static async loadAndSubmit(context: common.Context, surfaceId: string): Promise<void> {
    const encodedBytes: Uint8Array = await context.resourceManager.getRawFileContent(
      NativeSkyTextureAssetService.RAW_FILE_NAME);
    if (encodedBytes.byteLength === 0 ||
      !NativeSkyRenderBridge.submitTextureData(surfaceId, encodedBytes)) {
      throw new Error('原生渲染器未接受银河纹理资源');
    }
  }
}
