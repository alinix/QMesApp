import { promptAction } from '@kit.ArkUI';

/**
 * 通用 loading 遮罩（对齐 Android BaseActivity.showLoadingDialog）
 * 安卓：LoadingDailog.Builder - 150x110 卡片 + 35vp 转圈 + 文案「加载中......」
 * 鸿蒙：半透明遮罩 + 居中卡片 + LoadingProgress + 同文案
 */
@CustomDialog
export struct LoadingDialog {
  controller?: CustomDialogController;
  message: string = '加载中......';

  build() {
    Column() {
      Column() {
        LoadingProgress().width(42).height(42).color('#ffffff')
        Text(this.message).fontSize(15).fontColor('#f0f0f0').margin({ top: 12 })
      }
      .width(150).height(110).borderRadius(12)
      .backgroundColor('#CC333333')
      .justifyContent(FlexAlign.Center)
    }
    .width('100%').height('100%')
    .backgroundColor('#66000000')
    .justifyContent(FlexAlign.Center)
  }
}

/** 无网络提示（对齐 Android NetUtils.IfNetOff_OpenSetUI） */
export function showNoNetwork(): void {
  promptAction.showDialog({
    title: '  开启网络服务',
    message: '您的WLAN和移动网络均未连接！',
    buttons: [{ text: '知道了', color: '#666666' }, { text: '设置', color: '#1677ff' }]
  }).then((r: promptAction.ShowDialogSuccessResponse): void => {
    if (r.index === 1) {
      promptAction.showToast({ message: '请到系统设置中开启 WLAN 或移动网络' });
    }
  });
}
