/**
 * 内嵌扫码图标的输入框 —— 完整对齐 Android ClearEditText（view_clear_edittext.xml）
 * 四件套：iv_left_img（左图标，可选）+ et_input（输入）+ rl_clear（一键清空，文本非空显示）+ rl_scan（扫码图标）
 *  - 图标全部使用 Android 原生图片资源（rawfile）
 *  - 点击扫码图标触发该字段专属回调，由调用方决定扫码结果写入还是直接解析
 */
@Component
export struct ScanInput {
  @Prop label: string = '';
  @Prop placeholder: string = '';
  @Link value: string;
  @Prop labelWidth: number = 90;
  @Prop labelColor: Resource = $r('app.color.text_main');
  @Prop editable: boolean = true;
  @Prop scanActive: boolean = true;
  @Prop fontSize: number = 15;
  /** 对齐 Android showClear 默认 true：文本非空显示一键清空图标 */
  @Prop showClear: boolean = true;
  /** 密码掩码（Android inputType=textPassword） */
  @Prop password: boolean = false;
  /** 组件 id，用于扫码后 focusControl.requestFocus 转移焦点（对齐 Android 500ms 聚焦下一框） */
  @Prop inputId: string = '';
  /** 左侧图标 rawfile 名（如 user_icon1.png / password_icon1.png），对应 Android iv_left_img */
  @Prop leftIcon: string = '';
  onScan: () => void = () => {};
  /** 手动输入后回车（PDA 扫描枪键盘模式）：Android ClearEditText 的 confirm(etId, result) */
  onSubmit: (v: string) => void = () => {};
  onValueChange: (v: string) => void = () => {};
  /** 一键清空回调：Android clear(etId) */
  onClear: () => void = () => {};

  build() {
    Row() {
      if (this.label.length > 0) {
        // 必填星号单独用 Span 放大，更醒目（对齐安卓必填标注意图）
        Text() {
          if (this.label.startsWith('*')) {
            Span('*')
              .fontSize(this.fontSize + 6)
              .fontColor($r('app.color.primary'))
            Span(this.label.substring(1))
              .fontSize(this.fontSize)
              .fontColor(this.labelColor)
          } else {
            Span(this.label)
              .fontSize(this.fontSize)
              .fontColor(this.labelColor)
          }
        }
        .width(this.labelWidth)
      }
      Row() {
        // 左图标（Android iv_left_img）
        if (this.leftIcon.length > 0) {
          Image($rawfile(this.leftIcon))
            .width(18)
            .height(18)
            .objectFit(ImageFit.Contain)
            .margin({ left: 10, right: 2 })
        }
        TextInput({ placeholder: this.placeholder, text: this.value })
          .id(this.inputId)
          .fontColor($r('app.color.text_main'))
          .placeholderColor($r('app.color.text_hint'))
          .caretColor('#1677ff')
          .backgroundColor(Color.Transparent)
          .height(40)
          .fontSize(this.fontSize)
          .layoutWeight(1)
          .padding({ left: 6, right: 4 })
          .type(this.password ? InputType.Password : InputType.Normal)
          .enabled(this.editable)
          .onChange((v: string) => {
            this.value = v;
            this.onValueChange(v);
          })
          .onSubmit(() => {
            this.onSubmit(this.value);
          })

        // 一键清空图标（Android rl_clear：文本非空即显示，点击清空并回调 clear）
        if (this.showClear && this.value.length > 0 && this.editable) {
          Image($rawfile('clear_button.png'))
            .width(22)
            .height(22)
            .objectFit(ImageFit.Contain)
            .margin({ left: 2 })
            .onClick(() => {
              this.value = '';
              this.onValueChange('');
              this.onClear();
            })
        }
        // 扫码图标（Android rl_scan：原生 icon_scan.png）
        if (this.scanActive) {
          Row() {
            Image($rawfile('icon_scan.png'))
              .width(30)
              .height(28)
              .objectFit(ImageFit.Contain)
              .opacity(this.editable ? 1 : 0.4)
          }
          .width(36)
          .height(40)
          .justifyContent(FlexAlign.Center)
          .onClick(() => {
            if (this.editable) {
              this.onScan();
            }
          })
        }
      }
      .layoutWeight(1)
      .height(40)
    }
    .width('94%')
    .height(52)
    .padding({ left: 14, right: 14 })
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(10)
    .margin({ bottom: 10 })
  }
}
