import { router } from '@kit.ArkUI';
import { promptAction } from '@kit.ArkUI';
import { MODULE_LIST, ModuleDef, APP_NAME } from '../common/Constants';
import { Api, ApiResult, isOk, CODE_EXPIRED, ApiDiag } from '../common/Api';
import { Store, StoreKeys } from '../common/Store';

/**
 * 主页：模块宫格（对应 Android MainActivity）
 */
@Entry
@Component
struct Index {
  @State userName: string = '个人';

  async aboutToAppear(): Promise<void> {
    // 公开发布合规：首次启动先展示隐私政策，同意前不触发任何业务网络请求
    const agreed: string = await Store.getString(StoreKeys.PRIVACY_AGREED, '');
    if (agreed !== '1') {
      router.replaceUrl({ url: 'pages/PrivacyPage', params: { 'from': 'gate' } });
      return;
    }
    // 未登录时跳转登录页（对齐 Android：以 UUID 为登录态）
    const uuid = await Store.getString(StoreKeys.UUID, '');
    if (uuid.length === 0) {
      router.replaceUrl({ url: 'pages/LoginPage' });
      return;
    }
    const userCode = await Store.getString(StoreKeys.USERNAME, '');
    if (userCode.length > 0) {
      this.userName = userCode;
    }
    // 静默检查版本更新
    this.checkUpdate();
  }

  /** 版本号比较：本地 < 服务端 返回 true */
  private static isNewer(local: string, server: string): boolean {
    const ls: string[] = local.split('.');
    const ss: string[] = server.split('.');
    const n: number = Math.min(ls.length, ss.length);
    for (let i: number = 0; i < n; i++) {
      const lv: number = Number(ls[i]);
      const sv: number = Number(ss[i]);
      if (sv > lv) {
        return true;
      }
      if (sv < lv) {
        return false;
      }
    }
    return ss.length > ls.length;
  }

  async checkUpdate(): Promise<void> {
    const res: ApiResult = await Api.checkVersion();
    if (isOk(res) && res.rawData.length > 0) {
      if (Index.isNewer('1.0.1.20', res.rawData)) {
        promptAction.showToast({ message: '发现新版本 ' + res.rawData + '，请到华为应用市场更新' });
      }
    }
  }

  /** 诊断：查看最近接口请求与返回原文（右上角长按"诊断"文字触发） */
  showDiag(): void {
    const logs: string[] = ApiDiag.lines.slice(0, 12);
    const text: string = logs.length === 0
      ? '暂无请求记录。请先进入任一功能模块触发一次请求。'
      : logs.join('\n====\n');
    promptAction.showDialog({
      title: '接口诊断（最近12条）',
      message: text.length > 3000 ? text.substring(0, 3000) : text,
      buttons: [{ text: '关闭', color: '#666666' }, { text: '清空', color: '#e64340' }]
    }).then((res: promptAction.ShowDialogSuccessResponse) => {
      if (res.index === 1) {
        ApiDiag.clear();
      }
    });
  }

  open(m: ModuleDef): void {
    if (m.empty || m.page.length === 0) {
      return;
    }
    if (m.params !== undefined) {
      router.pushUrl({ url: m.page, params: m.params });
    } else {
      router.pushUrl({ url: m.page });
    }
  }

  @Builder
  GridItemBuilder(m: ModuleDef, idx: number) {
    Column() {
      Image(m.icon)
        .width(44)
        .height(44)
        .opacity(m.empty ? 0 : 1)
      Text(m.title)
        .fontSize(14)
        .fontColor($r('app.color.text_main'))
        .margin({ top: 10 })
        .textAlign(TextAlign.Center)
        .maxLines(1)
        .opacity(m.empty ? 0 : 1)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.page_bg'))
    .onClick(() => {
      this.open(m);
    })
  }

  build() {
    Column() {
      // 顶栏
      Row() {
        Text(APP_NAME)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#fff')
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text('诊断')
          .fontSize(13)
          .fontColor('#fff')
          .margin({ right: 10 })
          .onClick(() => { this.showDiag(); })
        Text('注销')
          .fontSize(14)
          .fontColor('#fff')
          .onClick(() => {
            promptAction.showDialog({
              title: '提示',
              message: '确定登出当前登录吗？',
              buttons: [{ text: '取消', color: '#666666' }, { text: '确定', color: '#e64340' }]
            }).then((res: promptAction.ShowDialogSuccessResponse) => {
              if (res.index === 1) {
                Store.remove(StoreKeys.UUID);
                router.replaceUrl({ url: 'pages/LoginPage' });
              }
            });
          })
      }
      .width('100%')
      .height(52)
      .padding({ left: 16, right: 16 })
      .backgroundColor($r('app.color.primary'))

      Scroll() {
        Grid() {
          ForEach(MODULE_LIST, (m: ModuleDef, idx: number) => {
            GridItem() {
              this.GridItemBuilder(m, idx)
            }
            .height(104)
          }, (m: ModuleDef) => m.title + m.ident)
        }
        .columnsTemplate('1fr 1fr 1fr')
        .columnsGap(10)
        .rowsGap(10)
        .padding(12)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }
}
