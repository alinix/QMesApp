import { router } from '@kit.ArkUI';

/**
 * 开工页（兼容保留）
 * Android 端 KaigongActivity 实际是扫码核对流程（FormCheck / billType M0020），
 * 已合并进 CheckScanPage 的 kaigong 模式。此页仅作兼容跳转。
 */
@Entry
@Component
struct KaigongPage {
  aboutToAppear(): void {
    router.replaceUrl({
      url: 'pages/CheckScanPage',
      params: { 'mode': 'kaigong', 'typeCode': '-99', 'billType': 'M0020' }
    });
  }

  build() {
    Column() {
      Text('正在进入开工...')
        .fontSize(16)
        .fontColor($r('app.color.text_sub'))
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.page_bg'))
  }
}
