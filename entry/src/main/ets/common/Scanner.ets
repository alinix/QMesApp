import { scanBarcode, scanCore } from '@kit.ScanKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';

/**
 * 扫码工具：使用系统 ScanKit 默认扫码界面
 * 对应 Android 端 ZXing CaptureActivity
 * 默认界面扫码无需申请相机权限（系统已预授权）
 */
export class Scanner {
  /**
   * 调起系统扫码界面并返回码值；取消或失败返回空串
   * @param context 页面上下文，传 getContext(this)
   */
  static async start(context: common.Context): Promise<string> {
    const opt: scanBarcode.ScanOptions = {
      scanTypes: [scanCore.ScanType.ALL],
      enableMultiMode: false,
      enableAlbum: true
    };
    try {
      const result: scanBarcode.ScanResult = await scanBarcode.startScanForResult(context, opt);
      return result.originalValue;
    } catch (e) {
      const err = e as BusinessError;
      if (err.code === 1000500001 || err.code === 1000501001 || err.code === 1000500004) {
        // 用户取消/未获得相机授权等，返回空
        return '';
      }
      throw err as Error;
    }
  }
}
