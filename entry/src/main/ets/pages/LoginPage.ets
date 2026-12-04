import { router } from '@kit.ArkUI';
import { promptAction } from '@kit.ArkUI';
import { Api, ApiResult, isOk } from '../common/Api';
import { APP_NAME } from '../common/Constants';
import { Store, StoreKeys } from '../common/Store';
import { Scanner } from '../common/Scanner';
import { ScanInput } from '../common/ScanInput';

/**
 * 登录页（对应 Android LoginActivity）
 * 对齐安卓：标题栏「登录」+右上「服务器设置」；账号框(user_icon1+扫码+清空)、密码框(password_icon1+清空)；记住密码回填；登录/更新按钮；版本号
 */
@Entry
@Component
struct LoginPage {
  @State username: string = '';
  @State password: string = '';
  @State loading: boolean = false;

  async aboutToAppear(): Promise<void> {
    // 对齐 Android LoginActivity:115-121：回填账号 + 密码
    this.username = await Store.getString(StoreKeys.USERNAME, '');
    this.password = await Store.getString(StoreKeys.PASSWORD, '');
  }

  /** 账号框扫码（Android onActivityResult.resultSuccess → viewAccount.setTextCt(barcode,true)） */
  async scanAccount(): Promise<void> {
    const code: string = await Scanner.start(getContext(this));
    if (code.length > 0) {
      this.username = code;
    }
  }

  async doLogin(): Promise<void> {
    if (this.username.length === 0) {
      promptAction.showToast({ message: '请输入用户名！' });
      return;
    }
    if (this.password.length === 0) {
      promptAction.showToast({ message: '请输入密码！' });
      return;
    }
    if (this.loading) {
      return;
    }
    this.loading = true;
    const res: ApiResult = await Api.login(this.username, this.password);
    this.loading = false;
    if (!isOk(res)) {
      promptAction.showToast({ message: res.msg.length > 0 ? res.msg : '登录失败' });
      return;
    }
    // 对齐 Android：登录返回 data 就是 UUID（onlineId），账号密码存本地
    await Store.setString(StoreKeys.USERNAME, this.username);
    await Store.setString(StoreKeys.PASSWORD, this.password);
    await Store.setString(StoreKeys.UUID, res.rawData);
    router.replaceUrl({ url: 'pages/Index' });
  }

  build() {
    Column() {
      // 标题栏（Android initTitle(false,"登录","服务器设置",...)）
      Row() {
        Text('　　').fontSize(16).width(48)
        Text('登录').fontSize(18).fontColor('#ffffff').layoutWeight(1).textAlign(TextAlign.Center)
        Text('服务器设置').fontSize(14).fontColor('#ffffff').width(90).textAlign(TextAlign.End)
          .onClick(() => { router.pushUrl({ url: 'pages/ServerSetPage', params: { 'from_login': '1' } }); })
      }
      .width('100%').height(52).padding({ left: 16, right: 16 })
      .backgroundColor($r('app.color.primary'))

      Column() {
        Blank().height(50)
        Image($r('app.media.logo'))
          .width(60)
          .height(60)
        Text(APP_NAME)
          .fontSize(16)
          .fontColor($r('app.color.text_main'))
          .margin({ top: 12, bottom: 40 })

        Column() {
          // 账号框：user_icon1 + 扫码 + 一键清空（Android initEditText(user_icon1,...,true,this)）
          ScanInput({
            label: '', placeholder: '请输入用户名', value: $username,
            leftIcon: 'user_icon1.png', labelWidth: 0,
            onScan: () => { this.scanAccount(); },
            onSubmit: (v: string) => { this.password !== '' ? this.doLogin() : undefined; }
          })

          // 密码框：password_icon1 + 一键清空，无扫码（Android initEditText(password_icon1,...,2,2,false,this)）
          ScanInput({
            label: '', placeholder: '请输入密码', value: $password,
            leftIcon: 'password_icon1.png', labelWidth: 0,
            scanActive: false, password: true,
            onSubmit: (v: string) => { this.doLogin(); }
          })
          .margin({ top: 12 })

          Button(this.loading ? '登录中...' : '登录')
            .width('100%')
            .height(48)
            .margin({ top: 28 })
            .backgroundColor($r('app.color.primary'))
            .onClick(() => { this.doLogin(); })

          Button('更新')
            .width('100%')
            .height(48)
            .margin({ top: 16 })
            .backgroundColor($r('app.color.primary'))
            .onClick(() => { router.pushUrl({ url: 'pages/UpdatePage' }); })
        }
        .width('100%')

        Blank()
        Row() {
          // 版本号（Android setVersionInfo：版本号：%s (Build %d)）
          Text('版本号：1.0.1.20 (Build 20)')
            .fontSize(12).fontColor($r('app.color.text_hint'))
          Blank()
          Text('隐私政策')
            .fontSize(12)
            .fontColor($r('app.color.primary'))
            .onClick(() => {
              router.pushUrl({ url: 'pages/PrivacyPage', params: { 'from': 'login' } });
            })
        }
        .width('100%')
        .margin({ bottom: 20 })
      }
      .width('86%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }
}
