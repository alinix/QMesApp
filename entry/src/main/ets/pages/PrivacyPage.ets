import { common } from '@kit.AbilityKit';
import { promptAction, router } from '@kit.ArkUI';
import { APP_NAME } from '../common/Constants';
import { Store, StoreKeys } from '../common/Store';

/**
 * 隐私政策页
 * - 首次启动时作为隐私确认页展示，同意后才进入业务页面。
 * - 登录页可再次进入查看。
 */
@Entry
@Component
struct PrivacyPage {
  @State private from: string = '';

  private policySections: string[] = [
    '隐私政策\n\n更新版本：v1.0\n生效日期：2026年12月1日\n\n' + APP_NAME + '（以下简称“本应用”）由淺笑（个人开发者）（以下简称“我们”）运营。本隐私政策说明您在使用本应用时，我们如何收集、使用、存储和保护您的个人信息。请在使用前仔细阅读并理解本政策。',
    '一、我们收集和使用哪些信息\n\n1. 账号与登录信息：您主动输入的账号（userCode）和密码用于登录认证。该信息会提交到您配置的业务服务器进行校验；为方便下次使用，账号和密码会保存在本机应用数据中。\n\n2. 业务数据：您在使用扫码核对、开工、报工、出入库、分切、设备保养等功能时，会输入或扫描条码、单据号、物料/成品信息、数量、设备编号、备注等内容。这些数据用于完成相应业务提交，并可能临时保存在本机应用数据中。\n\n3. 服务器配置：您设置的服务器地址会保存在本机应用数据中，用于连接业务系统。\n\n4. 网络与设备状态：应用会检查网络连接状态，并在部分操作中提供震动反馈。扫码通过系统扫码能力完成，本应用不主动采集或存储摄像头画面。\n\n5. 我们目前未接入第三方广告、统计或用户画像 SDK，不会因广告目的收集您的个人信息。',
    '二、信息使用目的\n\n我们使用上述信息用于：\n1. 完成登录身份认证；\n2. 完成扫码、核对、报工、出入库、设备保养等业务操作；\n3. 在本机暂存未提交内容，避免数据丢失；\n4. 排查应用故障、改进产品体验；\n5. 履行法律法规或监管要求。',
    '三、信息存储与保护\n\n1. 您的账号、密码、服务器地址和业务暂存数据主要保存在本机应用数据中。您卸载应用或清除应用数据后，本机数据将被删除。\n\n2. 业务数据会提交至您配置的业务服务器，其存储期限和保护措施由服务器运营方按照内部管理制度执行。\n\n3. 我们采用合理的技术和管理措施保护信息安全，但互联网环境并非绝对安全，请您妥善保管账号和密码。\n\n4. 建议使用 HTTPS 地址连接业务服务器，以降低信息传输风险。',
    '四、信息共享、转让与公开披露\n\n除以下情形外，我们不会向第三方提供您的个人信息：\n1. 获得您的明确同意；\n2. 根据法律法规、司法机关或行政机关的强制性要求；\n3. 为保护我们或用户的合法权益、财产安全所必需；\n4. 向为我们提供必要技术服务的主体共享，且该等主体仅在授权范围内处理信息。\n\n我们不会出售您的个人信息。',
    '五、应用权限说明\n\n1. INTERNET：用于连接您配置的业务服务器并完成登录、数据查询和业务提交。\n\n2. GET_NETWORK_INFO：用于判断当前是否有可用网络，避免无网络时提交失败。\n\n3. VIBRATE：用于在操作成功或失败时提供震动提醒。\n\n扫码功能使用系统扫码能力，由系统按需拉起，应用不在后台持续调用摄像头。',
    '六、您的权利\n\n您可以依法行使以下权利：\n1. 查询、更正本机保存的账号和业务暂存信息；\n2. 退出登录，清除本机登录态；\n3. 卸载应用或清除应用数据，删除本机保存的信息；\n4. 通过下方联系方式联系我们，提出访问、更正、删除、撤回同意等请求。\n\n如果您撤回同意，我们将不再基于该同意处理相关信息；但撤回同意不影响撤回前已进行的信息处理。',
    '七、未成年人保护\n\n本应用面向企业/组织内部业务人员使用，不面向不满十四周岁的儿童。若您为未成年人，请在监护人陪同下阅读并决定是否使用本应用。',
    '八、政策更新\n\n因功能调整、法律法规变化或业务系统升级，我们可能更新本隐私政策。更新后的政策将在本应用内展示，并在应用市场配置的隐私政策地址同步更新。请您定期查看最新版本。',
    '九、联系我们\n\n运营主体：淺笑（个人开发者）\n主体类型：个人开发者\n联系邮箱：alinix@163.com\n\n如您对本隐私政策有任何疑问、意见或投诉，请通过上述方式联系我们。'
  ];

  async aboutToAppear(): Promise<void> {
    const params: Record<string, string> = router.getParams() as Record<string, string>;
    if (params !== undefined && params['from'] !== undefined) {
      this.from = params['from'];
    }
  }

  private async agree(): Promise<void> {
    await Store.setString(StoreKeys.PRIVACY_AGREED, '1');
    if (this.from === 'login') {
      router.back();
    } else {
      router.replaceUrl({ url: 'pages/Index' });
    }
  }

  private refuse(): void {
    promptAction.showDialog({
      title: '提示',
      message: '不同意隐私政策将无法使用本应用。是否退出？',
      buttons: [{ text: '继续查看', color: '#666666' }, { text: '退出', color: '#e64340' }]
    }).then((res: promptAction.ShowDialogSuccessResponse): void => {
      if (res.index === 1) {
        if (this.from === 'login') {
          router.back();
        } else {
          const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
          context.terminateSelf();
        }
      }
    });
  }

  build() {
    Column() {
      Row() {
        Text(this.from === 'login' ? '< 返回' : '　　')
          .fontSize(15)
          .fontColor('#ffffff')
          .width(64)
          .onClick(() => {
            if (this.from === 'login') {
              router.back();
            }
          })
        Text('隐私政策')
          .fontSize(18)
          .fontColor('#ffffff')
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text('　　').fontSize(15).width(64)
      }
      .width('100%')
      .height(52)
      .padding({ left: 16, right: 16 })
      .backgroundColor($r('app.color.primary'))

      Scroll() {
        Column() {
          ForEach(this.policySections, (section: string): void => {
            Text(section)
              .width('100%')
              .fontSize(13)
              .lineHeight(21)
              .fontColor($r('app.color.text_main'))
              .margin({ bottom: 16 })
          }, (section: string): string => section.substring(0, 20))
        }
        .width('100%')
        .padding(16)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)

      Row() {
        Button('不同意')
          .width('43%')
          .height(44)
          .backgroundColor($r('app.color.card_bg'))
          .fontColor($r('app.color.text_main'))
          .onClick(() => { this.refuse(); })
        Blank().width('14%')
        Button('同意并继续')
          .width('43%')
          .height(44)
          .backgroundColor($r('app.color.primary'))
          .onClick(() => { this.agree(); })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 20 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }
}
