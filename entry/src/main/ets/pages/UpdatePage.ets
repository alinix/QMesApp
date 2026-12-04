import { common, Want } from '@kit.AbilityKit';
import { promptAction, router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { Api, ApiResult, isOk } from '../common/Api';
import { APP_BUNDLE_NAME, APP_NAME } from '../common/Constants';

/**
 * 软件更新页（对应 Android RightUpgradeActivity）
 * 公开发布合规：仅检查版本并跳转华为应用市场详情页，不提供外部安装包下载/安装引导。
 */
@Entry
@Component
struct UpdatePage {
  @State versionName: string = '1.0.1.20';
  @State remoteVersion: string = '';
  @State hasNew: boolean = false;
  @State msg: string = '';
  @State checking: boolean = false;

  async aboutToAppear(): Promise<void> {
    await this.check();
  }

  async check(): Promise<void> {
    if (this.checking) {
      return;
    }
    this.checking = true;
    this.msg = '正在检查更新...';
    const res: ApiResult = await Api.checkVersion();
    this.checking = false;
    if (isOk(res)) {
      // Android: /api/sys/version 的 data 是字符串版本号
      this.remoteVersion = res.rawData;
      this.hasNew = this.remoteVersion.length > 0 && this.remoteVersion !== this.versionName;
      this.msg = this.hasNew
        ? '发现新版本 ' + this.remoteVersion + '，请前往华为应用市场更新'
        : '已是最新版本（当前版本：' + this.versionName + '）';
    } else {
      this.hasNew = false;
      this.msg = res.msg.length > 0 ? res.msg : '无法连接服务器';
    }
  }

  /** 拉起华为应用市场中本应用的详情页，由应用市场统一完成更新 */
  private openAppGallery(): void {
    const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    const want: Want = {
      action: 'ohos.want.action.appdetail',
      uri: 'store://appgallery.huawei.com/app/detail?id=' + APP_BUNDLE_NAME
    };
    context.startAbility(want).catch((err: BusinessError): void => {
      this.msg = '无法打开应用市场：' + err.message;
    });
  }

  private showTip(): void {
    promptAction.showToast({ message: '公开版更新由华为应用市场统一管理' });
  }

  build() {
    Column() {
      Row() {
        Text('< 返回').fontSize(16).fontColor('#fff')
          .onClick(() => { router.back(); })
        Text('软件更新').fontSize(18).fontColor('#fff')
          .layoutWeight(1).textAlign(TextAlign.Center)
        Text('　　').fontSize(16)
      }
      .width('100%').height(52).padding({ left: 16, right: 16 })
      .backgroundColor($r('app.color.primary'))

      Column() {
        Blank().height(60)
        Image($r('app.media.startIcon'))
          .width(88).height(88).borderRadius(20)
        Text(APP_NAME)
          .fontSize(22).fontWeight(FontWeight.Bold).margin({ top: 16 })
        Text('版本号：' + this.versionName)
          .fontSize(14).fontColor($r('app.color.text_hint')).margin({ top: 8 })

        Text(this.msg)
          .fontSize(14)
          .fontColor(this.hasNew ? $r('app.color.warning') : $r('app.color.text_hint'))
          .margin({ top: 24 })
          .textAlign(TextAlign.Center)

        Button(this.checking ? '检查中...' : '检查更新')
          .width('60%').height(44).margin({ top: 32 })
          .backgroundColor($r('app.color.primary'))
          .onClick(() => { this.check(); })

        if (this.hasNew) {
          Button('前往应用市场更新')
            .width('60%').height(44).margin({ top: 16 })
            .backgroundColor($r('app.color.success'))
            .onClick(() => { this.openAppGallery(); })
        }

        Text('公开版更新由华为应用市场统一管理，不会在应用内下载或安装外部包。')
          .fontSize(12)
          .fontColor($r('app.color.text_hint'))
          .textAlign(TextAlign.Center)
          .margin({ top: 24, left: 24, right: 24 })
          .onClick(() => { this.showTip(); })
      }
      .width('100%')
    }
    .width('100%').height('100%').backgroundColor($r('app.color.page_bg'))
  }
}
