import { router, promptAction } from '@kit.ArkUI';
import { Api, ApiResult, isOk, CODE_NEED_UPGRADE } from '../common/Api';
import { Store, StoreKeys } from '../common/Store';
import { ScanInput } from '../common/ScanInput';
import { Scanner } from '../common/Scanner';
import { Feedback } from '../common/Feedback';

/**
 * 权限升级页（对齐 Android RightUpgradeActivity）
 * - 触发：/api/label/split 返回 code=1002 -> 提示「后续操作需进行权限升级！」-> 点「升级权限」进入本页
 * - 接口：POST /api/user/upgrade  {userCode, password, data:"Approve"}（不注入当前登录人 userCode）
 * - 成功码：1001，且 data 字符串 == "true"（安卓 data.equalsIgnoreCase("true")）
 * - 成功后 Toast「升级成功」，延迟 1200ms 返回上一页
 */
@Entry
@Component
struct RightUpgradePage {
  @State account: string = '';
  @State password: string = '';
  @State accountScanning: boolean = false;
  @State saving: boolean = false;

  aboutToAppear(): void {
    // 对齐安卓：账号框为空，需管理员手动输入
  }

  async scanAccount(code?: string): Promise<void> {
    let scanned: string = code ?? '';
    if (scanned.length === 0) {
      if (this.accountScanning) {
        return;
      }
      this.accountScanning = true;
      try {
        scanned = await Scanner.start(getContext(this));
      } catch (e) {
        promptAction.showToast({ message: '请允许访问摄像头后重试' });
        this.accountScanning = false;
        return;
      }
      this.accountScanning = false;
    }
    if (scanned.length > 0) {
      this.account = scanned;
    }
  }

  async upgrade(): Promise<void> {
    if (this.account.trim().length === 0) {
      promptAction.showToast({ message: '请输入用户名！' });
      Feedback.error();
      return;
    }
    if (this.password.length === 0) {
      promptAction.showToast({ message: '请输入密码！' });
      Feedback.error();
      return;
    }
    if (this.saving) {
      return;
    }
    this.saving = true;
    const res: ApiResult = await Api.upgrade(this.account.trim(), this.password);
    this.saving = false;
    // 安卓 data.equalsIgnoreCase("true")；鸿蒙 parseData("true") 返回 null，故读 rawData
    if (isOk(res) && res.rawData.trim().toLowerCase() === 'true') {
      promptAction.showToast({ message: '升级成功' });
      setTimeout((): void => {
        router.back();
      }, 1200);
    } else {
      promptAction.showToast({ message: '升级失败' });
      Feedback.error();
    }
  }

  build() {
    Column() {
      // 对齐 Android activity_right_upgrade.xml：内容区居中大标题，无顶部返回栏
      Text('权限升级').fontSize(18).fontColor($r('app.color.text_main'))
        .fontWeight(FontWeight.Bold).margin({ top: 40, bottom: 40 })

      // 账号框：Android 无文字标签、hint「请输入用户名」、左侧 user 图标 + 扫码 + 清空
      ScanInput({
        label: '', placeholder: '请输入用户名', value: $account,
        leftIcon: 'user_icon1.png',
        onScan: () => { this.scanAccount(); },
        onSubmit: (v: string) => { this.scanAccount(v); }
      })
      .margin({ bottom: 4 })

      // 密码框：Android 左侧 password 图标 + 清空，密码掩码，无扫码
      ScanInput({
        label: '', placeholder: '请输入密码', value: $password,
        leftIcon: 'password_icon1.png', scanActive: false, password: true,
        onValueChange: (v: string) => { this.password = v; }
      })
      .margin({ bottom: 20 })

      // 确定按钮：Android Button 固定文字「确定」、高36dp、蓝底白字
      Button('确定')
        .width('94%').height(36).backgroundColor($r('app.color.primary'))
        .onClick(() => { this.upgrade(); })
    }
    .width('100%').height('100%').padding({ left: 16, right: 16 }).backgroundColor($r('app.color.page_bg'))
  }
}
