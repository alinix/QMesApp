import { promptAction } from '@kit.ArkUI';
import { router } from '@kit.ArkUI';
import { Store, StoreKeys } from '../common/Store';
import { DEFAULT_SERVER } from '../common/Constants';
import { Scanner } from '../common/Scanner';
import { ScanInput } from '../common/ScanInput';

/**
 * 服务器设置页（对应 Android ServerSetActivity）
 * 对齐安卓：标题「设置服务器地址」；「服务器：」标签 + ClearEditText + 独立扫码图标；「保  存」按钮；严格 URL 校验
 */
@Entry
@Component
struct ServerSetPage {
  @State serverAddr: string = '';

  async aboutToAppear(): Promise<void> {
    // 对齐 Android：输入框回填 协议 + 地址
    const agreement: string = await Store.getString(StoreKeys.AGREEMENT, 'http://');
    const addr: string = await Store.getString(StoreKeys.SERVER, DEFAULT_SERVER);
    this.serverAddr = agreement + addr;
  }

  /** 扫码回填服务器地址（Android ibt_sj_scan → etServerAddress.setTextCt(barcode,true)） */
  async scanServer(): Promise<void> {
    const code: string = await Scanner.start(getContext(this));
    if (code.length > 0) {
      this.serverAddr = code;
    }
  }

  /** 对齐 Android NetUtils.isMatcheUrl：标准 URL 校验（host:port 或 IP:port） */
  private static isMatchUrl(url: string): boolean {
    const reg: RegExp = /^(https?:\/\/)?([a-zA-Z0-9.-]+|\[[\da-fA-F:]+\]):(\d{1,5})(\/.*)?$/;
    return reg.test(url);
  }

  async save(): Promise<void> {
    let input: string = this.serverAddr.trim().toLowerCase();
    if (input.length === 0) {
      promptAction.showToast({ message: '请输入服务器地址！' });
      return;
    }
    // 对齐 Android ServerSetActivity.saveAddress：拆出协议，地址单独存
    let agreement: string = 'http://';
    const schemeIdx: number = input.indexOf('://');
    if (schemeIdx >= 0) {
      agreement = input.substring(0, schemeIdx + 3);
      input = input.replace(agreement, '');
    }
    while (input.length > 0 && input.charAt(input.length - 1) === '/') {
      input = input.substring(0, input.length - 1);
    }
    if (input.length === 0 || !ServerSetPage.isMatchUrl(input)) {
      promptAction.showToast({ message: '请输入正确的服务器地址！' });
      return;
    }
    await Store.setString(StoreKeys.AGREEMENT, agreement);
    await Store.setString(StoreKeys.SERVER, input);
    promptAction.showToast({ message: '保存成功！' });
    router.back();
  }

  build() {
    Column() {
      // 标题栏（Android initTitle(true,"设置服务器地址",...)）
      Row() {
        Text('< 返回')
          .fontSize(16).fontColor('#ffffff')
          .onClick(() => { router.back(); })
        Text('设置服务器地址')
          .fontSize(18).fontColor('#ffffff').layoutWeight(1).textAlign(TextAlign.Center)
        Text('　　').fontSize(16)
      }
      .width('100%').height(52).padding({ left: 16, right: 16 })
      .backgroundColor($r('app.color.primary'))

      Column() {
        // 「服务器：」标签 + 输入框 + 独立扫码按钮（对齐 activity_server_set.xml）
        Row() {
          ScanInput({
            label: '服务器：', placeholder: '请输入服务器地址', value: $serverAddr,
            labelWidth: 76, scanActive: true,
            onScan: () => { this.scanServer(); }
          })
          .layoutWeight(1)
        }
        .width('100%')

        Button('保  存')
          .width('100%')
          .height(40)
          .margin({ top: 40 })
          .backgroundColor($r('app.color.primary'))
          .onClick(() => { this.save(); })
      }
      .width('86%')
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }
}
