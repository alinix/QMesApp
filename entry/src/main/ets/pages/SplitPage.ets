import { router } from '@kit.ArkUI';
import { promptAction } from '@kit.ArkUI';
import { Api, ApiResult, isOk } from '../common/Api';
import { Scanner } from '../common/Scanner';
import { ScanInput } from '../common/ScanInput';
import { SearchPicker } from '../common/SearchPicker';
import { Feedback } from '../common/Feedback';
import { LoadingDialog } from '../common/Loading';

/**
 * 拆标签页（对齐 Android StockbillSplitActivity）
 * formName 全部 FormpPortPrint（注意源码大小写）
 * basedata(FormpPortPrint, -88) -> 选打印机
 * /api/stockbill/split data={qrCode} -> PuechaseModel（含 qty/qty1/qty2）
 * /api/sys/print data=整模型 + printerCode/qrCode/qty1/qty2（qty1/2 为字符串）
 * 拆 2 箱：新箱2 = 原数量 - 新箱1
 */
interface PrinterOption {
  name: string;
  code: string;
}

@Entry
@Component
struct SplitPage {
  @State printers: PrinterOption[] = [];
  @State printerIdx: number = -1;
  @State labelCode: string = '';
  @State originalQty: number = 0;
  @State qty1: string = '';
  @State qty2: string = '';
  @State splitModel: Record<string, Object> | null = null;
  @State scanning: boolean = false;
  @State saving: boolean = false;

  loadingController: CustomDialogController = new CustomDialogController({
    builder: LoadingDialog(),
    autoCancel: false,
    alignment: DialogAlignment.Center
  });

  async aboutToAppear(): Promise<void> {
    await this.loadPrinters();
  }

  async loadPrinters(): Promise<string[]> {
    const res: ApiResult = await Api.basedata('FormpPortPrint', -88);
    if (!isOk(res) || res.data === null) {
      return this.printers.map((o: PrinterOption): string => o.name);
    }
    const list = res.data as Array<Record<string, Object>>;
    this.printers = [];
    for (const it of list) {
      this.printers.push({ name: String(it['name'] ?? ''), code: String(it['code'] ?? '') });
    }
    return this.printers.map((o: PrinterOption): string => o.name);
  }

  pickPrinter(): void {
    if (this.printers.length === 0) {
      promptAction.showToast({ message: '暂无打印机数据' });
      return;
    }
    const shown: PrinterOption[] = this.printers.slice(0, 5);
    const buttons: [promptAction.Button, promptAction.Button?, promptAction.Button?, promptAction.Button?, promptAction.Button?] = [
      { text: shown[0].name, color: '#1677ff' },
      shown.length > 1 ? { text: shown[1].name, color: '#1677ff' } : undefined,
      shown.length > 2 ? { text: shown[2].name, color: '#1677ff' } : undefined,
      shown.length > 3 ? { text: shown[3].name, color: '#1677ff' } : undefined,
      shown.length > 4 ? { text: shown[4].name, color: '#1677ff' } : undefined
    ];
    promptAction.showActionMenu({ title: '选择打印机', buttons: buttons }).then((r: promptAction.ActionMenuSuccessResponse) => {
      if (r.index >= 0 && r.index < Math.min(this.printers.length, 5)) {
        this.printerIdx = r.index;
      }
    });
  }

  async scanLabel(code?: string): Promise<void> {
    let scanned: string = code ?? '';
    if (scanned.length === 0) {
      if (this.scanning) {
        return;
      }
      this.scanning = true;
      try {
        scanned = await Scanner.start(getContext(this));
      } catch (e) {
        promptAction.showToast({ message: '请允许访问摄像头后重试' });
        this.scanning = false;
        return;
      }
      this.scanning = false;
    }
    if (scanned.length === 0) {
      return;
    }
    // 对齐 Android StockbillSplitActivity:164：扫码后立即清空条码框（解析值存 splitModel）
    this.labelCode = '';
    const res: ApiResult = await Api.stockSplit('FormpPortPrint', { 'qrCode': scanned });
    if (!isOk(res) || res.data === null) {
      promptAction.showToast({ message: res.msg.length > 0 ? res.msg : '暂无数据，打印无效！' });
      return;
    }
    this.splitModel = res.data as Record<string, Object>;
    this.originalQty = Number(this.splitModel['qty'] ?? 0);
    const q1: number = Number(this.splitModel['qty1'] ?? 0);
    const q2: number = Number(this.splitModel['qty2'] ?? 0);
    this.qty1 = q1 === 0 ? '' : q1.toString();
    this.qty2 = q2 === 0 ? '' : q2.toString();
    promptAction.showToast({ message: '解析成功，原数量 ' + this.originalQty });
  }

  /** 数量输入过滤（对齐 Android MyEditText：允许负号、最多4位小数） */
  filterQty(v: string): string {
    const m: RegExpMatchArray | null = v.match(/^-?\d*\.?\d{0,4}/);
    return m === null ? '' : m[0];
  }

  /** 新箱1变化：只赋值。Android 在回车 confirm 时才重算新箱2，避免中间态冲掉用户输入的新箱2 */
  onQty1Change(v: string): void {
    this.qty1 = v;
  }

  /** 新箱1输入完成（回车）后计算 新箱2 = 原数量 - 新箱1 */
  calcQty2(): void {
    if (this.qty1.length > 0) {
      const n: number = Number(this.qty1);
      if (!isNaN(n)) {
        this.qty2 = String(this.originalQty - n);
      }
    }
  }

  /** 清空（对齐 Android tv_clearing） */
  clearAll(): void {
    this.labelCode = '';
    this.originalQty = 0;
    this.qty1 = '';
    this.qty2 = '';
    this.splitModel = null;
    promptAction.showToast({ message: '已清空' });
  }

  async submit(): Promise<void> {
    if (this.printerIdx < 0) {
      promptAction.showToast({ message: '请先选择打印机！' });
      return;
    }
    if (this.splitModel === null) {
      promptAction.showToast({ message: '暂无数据，打印无效！' });
      return;
    }
    if (this.qty1.length === 0) {
      promptAction.showToast({ message: '请输入新箱1数量！' });
      return;
    }
    if (this.qty2.length === 0) {
      promptAction.showToast({ message: '请输入新箱2数量！' });
      return;
    }
    if (this.saving) {
      return;
    }
    this.saving = true;
    // 整模型展开后再覆盖 qty1/qty2（字符串）
    const data: Record<string, Object> = {};
    const keys: string[] = Object.keys(this.splitModel as object);
    for (const k of keys) {
      data[k] = (this.splitModel as Record<string, Object>)[k];
    }
    data['printerCode'] = this.printers[this.printerIdx].code;
    data['qrCode'] = this.labelCode;
    data['qty1'] = this.qty1;
    data['qty2'] = this.qty2;
    this.loadingController.open();
    const res: ApiResult = await Api.print('FormpPortPrint', data);
    this.loadingController.close();
    this.saving = false;
    if (isOk(res)) {
      promptAction.showToast({ message: res.msg.length > 0 ? res.msg : '已提交打印请求' });
      this.labelCode = '';
      this.qty1 = '';
      this.qty2 = '';
      this.splitModel = null;
    } else {
      promptAction.showToast({ message: res.msg.length > 0 ? res.msg : '打印失败' });
      Feedback.error();
    }
  }

  build() {
    Column() {
      Row() {
        Text('< 返回').fontSize(16).fontColor('#ffffff').onClick(() => { router.back(); })
        Text('拆标签').fontSize(18).fontColor('#ffffff').layoutWeight(1).textAlign(TextAlign.Center)
        Text('　　').fontSize(16)
      }
      .width('100%').height(52).padding({ left: 16, right: 16 }).backgroundColor($r('app.color.primary'))

      Scroll() {
        Column() {
          SearchPicker({
            label: '*打印机：',
            labelWidth: 100,
            value: this.printerIdx >= 0 ? this.printers[this.printerIdx].name : '',
            placeholder: '请选择打印机',
            options: this.printers.map((o: PrinterOption): string => o.name),
            onRefresh: async (): Promise<string[]> => await this.loadPrinters(),
            onPick: (i: number) => { this.printerIdx = i; }
          })

          ScanInput({
            label: '*原条码：', placeholder: '请扫码标签条码', value: $labelCode,
            labelWidth: 100,
            onScan: () => { this.scanLabel(); },
            onSubmit: (v: string) => { this.scanLabel(v); }
          })

          Row() {
            Text('原数量：').fontSize(15).fontColor($r('app.color.text_main')).width(90)
            Text(this.originalQty > 0 ? this.originalQty.toString() : '—')
              .fontSize(15).fontColor($r('app.color.text_main')).layoutWeight(1)
          }
          .width('94%').height(52).padding({ left: 14, right: 14 })
          .backgroundColor($r('app.color.card_bg')).borderRadius(10).margin({ bottom: 10 })

          Row() {
            Text('新箱1数量：').fontSize(15).fontColor($r('app.color.text_main')).width(90)
            TextInput({ placeholder: '请输入新箱1数量！', text: this.qty1 })
              .fontColor($r('app.color.text_main')).placeholderColor($r('app.color.text_hint'))
              .caretColor('#1677ff').backgroundColor($r('app.color.card_bg'))
              .layoutWeight(1).height(40).fontSize(15)
              .onChange((v: string) => { this.onQty1Change(this.filterQty(v)); })
              .onSubmit(() => { this.calcQty2(); })
              .onBlur(() => { this.calcQty2(); }) // 对齐 Android MyEditText：失焦也触发计算
          }
          .width('94%').height(52).padding({ left: 14, right: 14 })
          .backgroundColor($r('app.color.card_bg')).borderRadius(10).margin({ bottom: 10 })

          Row() {
            Text('新箱2数量：').fontSize(15).fontColor($r('app.color.text_main')).width(90)
            TextInput({ placeholder: '请输入新箱2数量！', text: this.qty2 })
              .fontColor($r('app.color.text_main')).placeholderColor($r('app.color.text_hint'))
              .caretColor('#1677ff').backgroundColor($r('app.color.card_bg'))
              .layoutWeight(1).height(40).fontSize(15)
              .onChange((v: string) => { this.qty2 = this.filterQty(v); })
          }
          .width('94%').height(52).padding({ left: 14, right: 14 })
          .backgroundColor($r('app.color.card_bg')).borderRadius(10).margin({ bottom: 24 })

          // 安卓：打印/清空左对齐、浅蓝底黑字圆角2
          Row() {
            Text('打印').fontSize(14).fontColor($r('app.color.btn_text'))
              .backgroundColor($r('app.color.btn_blue')).borderRadius(2)
              .padding({ left: 30, right: 30, top: 6, bottom: 6 })
              .margin({ right: 16 })
              .onClick(() => { this.submit(); })
            Text('清空').fontSize(14).fontColor($r('app.color.btn_text'))
              .backgroundColor($r('app.color.btn_blue')).borderRadius(2)
              .padding({ left: 30, right: 30, top: 6, bottom: 6 })
              .onClick(() => { this.clearAll(); })
          }
          .width('94%').justifyContent(FlexAlign.Start).margin({ bottom: 20 })
        }
        .width('100%')
      }
      .layoutWeight(1).scrollBar(BarState.Off)
    }
    .width('100%').height('100%').backgroundColor($r('app.color.page_bg'))
  }
}
