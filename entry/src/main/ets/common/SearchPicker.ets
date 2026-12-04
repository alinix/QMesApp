import { promptAction } from '@kit.ArkUI';

/**
 * 可搜索的全量选择弹窗（对齐 Android wiget/dialog/ListDialog.java + view_dialog_list.xml）
 * - 独立 Dialog，宽度满屏、高度 60% 屏高、居中，脱离父布局
 * - 顶部标题「请选择」+ 搜索框 + 全量列表 + 底部「取消」按钮
 * 用真正的 @CustomDialog 而非内联浮层：内联浮层会撑开父容器、把后续控件挤到屏幕外。
 */
@CustomDialog
struct SearchPickerDialog {
  controller?: CustomDialogController;
  @Link options: string[];
  @Link keyword: string;
  @Link loading: boolean;
  onPick: (i: number) => void = () => {};

  /** 按关键字过滤后的原始索引 */
  filteredIndices(): number[] {
    const out: number[] = [];
    for (let i: number = 0; i < this.options.length; i++) {
      if (this.options[i].includes(this.keyword)) {
        out.push(i);
      }
    }
    return out;
  }

  build() {
    Column() {
      Text('请选择')
        .fontSize(17).fontColor($r('app.color.text_main'))
        .width('100%').textAlign(TextAlign.Center)
        .padding({ top: 12, bottom: 12 })

      TextInput({ placeholder: '请输入名称搜索', text: this.keyword })
        .fontColor($r('app.color.text_main'))
        .placeholderColor($r('app.color.text_hint'))
        .caretColor('#1677ff')
        .backgroundColor($r('app.color.page_bg'))
        .width('94%').height(40).fontSize(15)
        .padding({ left: 10, right: 10 })
        .margin({ left: 8, right: 8 })
        .onChange((v: string) => { this.keyword = v; })

      if (this.loading) {
        Row() {
          Text('正在加载...')
            .fontSize(15).fontColor($r('app.color.text_hint'))
        }
        .width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
      } else if (this.options.length === 0) {
        Row() {
          Text('暂无可选项，请检查服务器配置')
            .fontSize(15).fontColor($r('app.color.text_hint'))
        }
        .width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this.filteredIndices(), (idx: number) => {
            ListItem() {
              Text(this.options[idx])
                .fontSize(15).fontColor($r('app.color.text_main'))
                .width('100%').padding({ left: 16, top: 12, bottom: 12 })
                .onClick(() => {
                  this.onPick(idx);
                  if (this.controller) {
                    this.controller.close();
                  }
                })
            }
          }, (idx: number): string => idx.toString())
        }
        .width('100%').layoutWeight(1).scrollBar(BarState.Auto)
        .margin({ top: 8 })
      }

      Row() {
        Button('取消')
          .fontSize(14).height(40).width('94%')
          .backgroundColor($r('app.color.primary'))
          .fontColor($r('app.color.btn_text'))
          .onClick(() => {
            if (this.controller) {
              this.controller.close();
            }
          })
      }
      .width('100%').justifyContent(FlexAlign.Center).margin({ top: 4, bottom: 8 })
    }
    .width('94%').height('60%')
    .padding({ left: 8, right: 8 })
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(14)
  }
}

/**
 * 可搜索的全量选择控件
 * 对齐 Android ListDialog：点击「立即弹出」弹窗（有缓存显示缓存、无缓存显示“正在加载”），
 * 同时在后台调用 onRefresh 拉取最新数据，返回后刷新弹窗列表。
 * 这样点击零等待、不会因 await 网络卡住界面，也不会因反复点击堆积请求。
 */
@Component
export struct SearchPicker {
  @Prop label: string = '';
  @Prop value: string = '';
  /** 监听外部 options 变化（进页面异步加载完成后回填） */
  @Watch('onOptionsChanged')
  @Prop options: string[] = [];
  @Prop placeholder: string = '请选择';
  @Prop labelWidth: number = 90;
  @Prop fontSize: number = 15;
  @Prop rowHeight: number = 52;
  /** 紧凑模式：供两列并排布局使用（默认保持原样，不影响其他页面） */
  @Prop widthPercent: string = '94%';
  @Prop marginBottom: number = 10;
  @Prop labelColor: Resource = $r('app.color.text_main');
  /** 弹窗内的搜索关键字（@Link 传给 Dialog，输入实时过滤） */
  @State keyword: string = '';
  onPick: (i: number) => void = () => {};
  /** 点击展开时拉取最新选项并返回文本数组；返回空数组时保留现有缓存 */
  onRefresh: () => Promise<string[]> = async (): Promise<string[]> => [];

  /** 把数据同步到 @State，供 @Link 传给 Dialog（@Prop 不能直接 @Link） */
  @State dialogOptions: string[] = [];
  /** 弹窗内是否正在加载（后台拉取数据时显示） */
  @State dialogLoading: boolean = false;
  /** 防止弹窗打开期间重复点击堆积请求 */
  private opening: boolean = false;

  aboutToAppear(): void {
    this.dialogOptions = this.options.slice();
  }
  onOptionsChanged(): void {
    if (this.options.length > 0 && JSON.stringify(this.dialogOptions) !== JSON.stringify(this.options)) {
      this.dialogOptions = this.options.slice();
    }
  }

  dialogController: CustomDialogController = new CustomDialogController({
    builder: SearchPickerDialog({
      options: $dialogOptions,
      keyword: $keyword,
      loading: $dialogLoading,
      onPick: (i: number): void => { this.onPick(i); }
    }),
    alignment: DialogAlignment.Center,
    autoCancel: true
  });

  openPicker(): void {
    if (this.opening) {
      return;
    }
    this.opening = true;

    // 1) 立即弹窗：有缓存先显示缓存，无缓存显示“正在加载”，点击零等待
    if (this.options.length > 0) {
      this.dialogOptions = this.options.slice();
      this.dialogLoading = false;
    } else {
      this.dialogOptions = [];
      this.dialogLoading = true;
    }
    this.keyword = '';
    this.dialogController.open();

    // 2) 后台拉取最新数据，返回后刷新弹窗列表（对齐安卓点一次请求一次）
    //    8 秒兜底：请求悬挂时也能解锁，避免这个下拉永久点不动
    let settled: boolean = false;
    const finish = (fresh: string[]): void => {
      if (settled) {
        return;
      }
      settled = true;
      if (fresh.length > 0) {
        this.dialogOptions = fresh;
      }
      this.dialogLoading = false;
      this.opening = false;
    };
    setTimeout((): void => { finish([]); }, 8000);
    this.onRefresh().then((fresh: string[]): void => { finish(fresh); })
      .catch((): void => { finish([]); });
  }

  build() {
    Column() {
      Row() {
        if (this.label.length > 0) {
          // 必填星号单独用 Span 放大，更醒目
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
        Text(this.value.length > 0 ? this.value : this.placeholder)
          .fontSize(this.fontSize)
          .fontColor(this.value.length > 0 ? $r('app.color.text_main') : $r('app.color.text_hint'))
          .layoutWeight(1)
        // 安卓 @mipmap/xiangxia 下拉箭头图片（对齐安卓 30dp×30dp，整行可点）
        Image($rawfile('xiangxia.png'))
          .width(30).height(30).objectFit(ImageFit.Contain)
          .margin({ left: 4 })
      }
      .width(this.widthPercent).height(this.rowHeight).padding({ left: 10, right: 10 })
      .backgroundColor($r('app.color.card_bg')).borderRadius(10).margin({ bottom: this.marginBottom })
      .onClick(() => { this.openPicker(); })
    }
  }
}
