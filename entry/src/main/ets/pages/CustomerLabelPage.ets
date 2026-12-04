import { router } from '@kit.ArkUI';
import { promptAction } from '@kit.ArkUI';
import { Api, ApiResult, isOk, CODE_NEED_UPGRADE, showUpgradeConfirm } from '../common/Api';
import { Scanner } from '../common/Scanner';
import { ScanInput } from '../common/ScanInput';
import { Feedback } from '../common/Feedback';
import { LoadingDialog } from '../common/Loading';
import { Store, StoreKeys } from '../common/Store';

/**
 * 客户标签核对页（对齐 Android SiginCheckingActivity）
 * 接口族与"扫码核对"完全不同：
 *   /api/stockbill/billno  data=出库单号 -> BillInfoBean
 *   /api/label/split       data={billNo,customerCode,isInnerLabel,scanData} -> BarcodeBean
 *   /api/label/savescan    data={SourceNo,CustomerCode,CustomerName,Labels}
 */
interface BarcodeItem {
  sn: string;
  pn: string;
  customerPn: string;
  qty: number;
  lotNo: string;
  dateCode: string;
  scanData: string;
}

interface BillDetail {
  customerPn: string;
  pn: string;
  qty: number;
}

/** 暂存结构（对齐 Android TemStorageBean，序列化为 JSON 字符串存 userCode+"_scan"） */
interface TemStorageJson {
  bill: Record<string, Object> | null;
  codeList: BarcodeItem[];
  bList: BarcodeItem[];
  ones: string[];
  isInterSigin: number;
  count: number;
}

@Entry
@Component
struct CustomerLabelPage {
  @State billNo: string = '';
  @State barcode: string = '';
  @State customerCode: string = '';
  @State customerName: string = '';
  @State scanCount: number = 0; // 安卓初始 0/N=0/0，加载出库单后设为应扫数
  @State isInnerLabel: number = 0; // 0 客户标签 / 1 内部标签
  @State loaded: boolean = false;
  @State details: BillDetail[] = [];
  @State codes: BarcodeItem[] = [];       // 合并后的显示列表
  @State rawCodes: BarcodeItem[] = [];    // 每条原始扫码记录（Android codeList，保存用它）
  @State oneBarcodes: string[] = [];
  @State totalQty: number = 0;
  @State scanning: boolean = false;
  @State ifNeedTemStorage: boolean = false; // 扫码后未暂存标记（对齐 Android）

  loadingController: CustomDialogController = new CustomDialogController({
    builder: LoadingDialog(),
    autoCancel: false,
    alignment: DialogAlignment.Center
  });

  /** 暂存 key：Android 硬编码 userCode + "_scan" */
  async tempKey(): Promise<string> {
    return (await Store.getString(StoreKeys.USERNAME, '')) + '_scan';
  }

  async aboutToAppear(): Promise<void> {
    // 恢复暂存（对齐 Android initViews 的 Gson.fromJson 回填）
    try {
      const raw: string = await Store.getString(await this.tempKey(), '');
      if (raw.length === 0) {
        return;
      }
      const t = JSON.parse(raw) as TemStorageJson;
      if (t.bill !== null && t.bill !== undefined) {
        this.billNo = String(t.bill['billNo'] ?? '');
        this.customerCode = String(t.bill['customerCode'] ?? '');
        this.customerName = String(t.bill['customerName'] ?? '');
        this.scanCount = Number(t.bill['scanCount'] ?? 1);
        const dtls = t.bill['dtls'] as Array<Record<string, Object>> | undefined;
        this.details = [];
        if (dtls !== undefined && dtls !== null) {
          for (const it of dtls) {
            this.details.push({
              customerPn: String(it['customerPn'] ?? ''),
              pn: String(it['pn'] ?? ''),
              qty: Number(it['qty'] ?? 0)
            });
          }
        }
        this.loaded = true;
      }
      this.codes = t.bList ?? [];
      this.rawCodes = t.codeList ?? [];
      this.oneBarcodes = t.ones ?? [];
      this.isInnerLabel = t.isInterSigin ?? 0;
      this.totalQty = t.count ?? 0;
    } catch (e) {
      // 暂存数据损坏时忽略，从空白页开始
    }
  }

  /** 暂存（对齐 Android tv_temporary_storage -> Hawk.put(userCode+"_scan", json)） */
  async doTempSave(): Promise<void> {
    if (this.rawCodes.length === 0) {
      promptAction.showToast({ message: '暂无数据，暂存无效!' });
      Feedback.error();
      return;
    }
    this.loadingController.open();
    const bill: Record<string, Object> = {
      'billNo': this.billNo, 'customerCode': this.customerCode, 'customerName': this.customerName,
      'scanCount': this.scanCount, 'dtls': this.details
    };
    const t: TemStorageJson = {
      bill: bill, codeList: this.rawCodes, bList: this.codes,
      ones: this.oneBarcodes, isInterSigin: this.isInnerLabel, count: this.totalQty
    };
    await Store.setString(await this.tempKey(), JSON.stringify(t));
    this.loadingController.close();
    this.ifNeedTemStorage = false;
    promptAction.showToast({ message: '已暂存！' });
  }

  /** 清空（对齐 Android clearView：删暂存 + 清 UI） */
  async clearAll(): Promise<void> {
    await Store.remove(await this.tempKey());
    this.billNo = '';
    this.barcode = '';
    this.customerCode = '';
    this.customerName = '';
    this.scanCount = 0; // 对齐 Android 清零置 0/0
    this.loaded = false;
    this.details = [];
    this.codes = [];
    this.rawCodes = [];
    this.oneBarcodes = [];
    this.totalQty = 0;
    this.ifNeedTemStorage = false;
    promptAction.showToast({ message: '已清零' });
  }

  /** 重扫（对齐 Android tv_rescan：清除本次一维码扫描） */
  rescan(): void {
    this.oneBarcodes = [];
    promptAction.showToast({ message: '已清除本次一维码扫描！' });
  }

  /** 未暂存退出拦截（对齐 Android FinishView） */
  onBackPress(): boolean {
    if (this.rawCodes.length > 0 && this.ifNeedTemStorage) {
      promptAction.showDialog({
        title: '温馨提示',
        message: '扫码结果未暂存，确定退出吗？',
        buttons: [{ text: '确定', color: '#e64340' }]
      }).then((r: promptAction.ShowDialogSuccessResponse): void => {
        if (r.index === 0) {
          router.back();
        }
      });
      return true; // 拦截返回
    }
    return false;
  }

  /** 录入：et=1 出库单号 / et=2 条码；支持相机扫码或 PDA 键盘输入 */
  async scan(et: number, code?: string): Promise<void> {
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
    if (et === 1) {
      this.billNo = scanned;
      await this.loadBill();
      // 对齐 Android：500ms 后聚焦条码框
      setTimeout((): void => { focusControl.requestFocus('clBarcode'); }, 500);
    } else {
      if (!this.loaded) {
        promptAction.showToast({ message: '请先扫描或输入出库单号！' });
        return;
      }
      this.barcode = ''; // Android: etBarcode.setTextCt("", false)
      await this.scanBarcode(scanned);
    }
  }

  /** /api/stockbill/billno data=出库单号 */
  async loadBill(): Promise<void> {
    if (this.billNo.trim().length === 0) {
      promptAction.showToast({ message: '请先扫描或输入出库单号！' });
      return;
    }
    const res: ApiResult = await Api.getBillNo(this.billNo.trim());
    if (!isOk(res) || res.data === null) {
      promptAction.showToast({ message: res.msg.length > 0 ? res.msg : '获取出库单信息失败' });
      return;
    }
    const d = res.data as Record<string, Object>;
    this.customerCode = String(d['customerCode'] ?? '');
    this.customerName = String(d['customerName'] ?? '');
    this.scanCount = Number(d['scanCount'] ?? 1);
    if (this.scanCount < 1) {
      this.scanCount = 1;
    }
    this.details = [];
    const dtls = d['dtls'] as Array<Record<string, Object>> | undefined;
    if (dtls !== undefined && dtls !== null) {
      for (const it of dtls) {
        this.details.push({
          customerPn: String(it['customerPn'] ?? ''),
          pn: String(it['pn'] ?? ''),
          qty: Number(it['qty'] ?? 0)
        });
      }
    }
    this.loaded = true;
    this.oneBarcodes = [];
    promptAction.showToast({ message: '出库单加载完成' });
  }

  /** 该客户料号在出库单中的总数（对齐 BillInfoBean.getCustPnQty） */
  custPnQty(customerPn: string): number {
    for (const d of this.details) {
      if (d.customerPn === customerPn) {
        return d.qty;
      }
    }
    return 0;
  }

  /** /api/label/split data={billNo,customerCode,isInnerLabel,scanData} */
  async scanBarcode(code: string): Promise<void> {
    if (!this.loaded) {
      promptAction.showToast({ message: '请先扫描或输入出库单号！' });
      return;
    }
    let scanData: string = code;
    if (this.scanCount > 1) {
      // 一维码：累积 N 次后按扫描顺序分号拼接，去掉末尾分号
      for (const b of this.oneBarcodes) {
        if (b === code) {
          promptAction.showToast({ message: '条码重复扫描!' });
          return;
        }
      }
      this.oneBarcodes.push(code);
      if (this.oneBarcodes.length < this.scanCount) {
        promptAction.showToast({ message: this.oneBarcodes.length + '/' + this.scanCount });
        return;
      }
      scanData = this.oneBarcodes.join(';');
      this.oneBarcodes = [];
    }
    this.loadingController.open();
    const res: ApiResult = await Api.labelSplit(this.billNo.trim(), this.customerCode, this.isInnerLabel, scanData);
    this.loadingController.close();
    if (!isOk(res) || res.data === null) {
      // Android SiginCheckingActivity.barcInfofGetFail：1002 触发权限升级弹窗
      if (res.code === CODE_NEED_UPGRADE) {
        showUpgradeConfirm(res.msg);
        return;
      }
      promptAction.showToast({ message: res.msg.length > 0 ? res.msg : '获取条码信息失败' });
      Feedback.error();
      return;
    }
    const o = res.data as Record<string, Object>;
    const item: BarcodeItem = {
      sn: String(o['sn'] ?? ''),
      pn: String(o['pn'] ?? ''),
      customerPn: String(o['customerPn'] ?? ''),
      qty: Number(o['qty'] ?? 0),
      lotNo: String(o['lotNo'] ?? ''),
      dateCode: String(o['dateCode'] ?? ''),
      scanData: String(o['scanData'] ?? '')
    };
    // 判重 sn：Android SiginCheckingPresenter 遍历 codeList（每条原始记录）
    for (const c of this.rawCodes) {
      if (item.sn.length > 0 && item.sn === c.sn) {
        promptAction.showToast({ message: '签重复扫描！' });
        return;
      }
    }
    // 超量校验：按原始记录累计，合并后首条 sn 会丢失被合并标签的 sn
    let cpnQty: number = item.qty;
    for (const c of this.rawCodes) {
      if (c.customerPn === item.customerPn) {
        cpnQty += c.qty;
      }
    }
    const outQty: number = this.custPnQty(item.customerPn);
    if (cpnQty > outQty) {
      promptAction.showToast({
        message: '客户料号【' + item.customerPn + '】的扫描总数量( ' + Math.floor(cpnQty) + ' )超过出库单总数量( ' + Math.floor(outQty) + ' ),本次扫描无效'
      });
      return;
    }
    // 相同料号/批号/周期合并数量
    let merged: boolean = false;
    for (let i: number = 0; i < this.codes.length; i++) {
      const c = this.codes[i];
      if (c.customerPn === item.customerPn && c.pn === item.pn && c.lotNo === item.lotNo && c.dateCode === item.dateCode) {
        c.qty += item.qty;
        merged = true;
        break;
      }
    }
    if (!merged) {
      this.codes.push(item);
    }
    this.rawCodes.push(item); // Android codeList：逐条原始记录，保存用
    this.totalQty += item.qty;
    this.ifNeedTemStorage = true;
    promptAction.showToast({ message: '核对成功' });
  }

  /** /api/label/savescan data={SourceNo,CustomerCode,CustomerName,Labels} */
  async submit(): Promise<void> {
    if (this.rawCodes.length === 0) {
      promptAction.showToast({ message: '暂无数据，保存无效！' });
      return;
    }
    const labels: Array<Record<string, Object>> = [];
    for (const c of this.rawCodes) {
      labels.push({
        'sn': c.sn, 'pn': c.pn, 'customerPn': c.customerPn, 'qty': c.qty,
        'lotNo': c.lotNo, 'dateCode': c.dateCode, 'scanData': c.scanData
      });
    }
    const data: Record<string, Object> = {
      'SourceNo': this.billNo.trim(),
      'CustomerCode': this.customerCode,
      'CustomerName': this.customerName,
      'Labels': labels
    };
    this.loadingController.open();
    const res: ApiResult = await Api.labelSaveScan(data);
    this.loadingController.close();
    promptAction.showToast({ message: isOk(res) ? (res.msg.length > 0 ? res.msg : '保存成功！') : res.msg });
    if (isOk(res)) {
      await Store.remove(await this.tempKey());
      this.codes = [];
      this.rawCodes = [];
      this.totalQty = 0;
      this.loaded = false;
      this.oneBarcodes = [];
      this.ifNeedTemStorage = false;
    } else {
      Feedback.error();
      if (res.code === CODE_NEED_UPGRADE) {
        showUpgradeConfirm(res.msg);
      }
    }
  }

  /** 安卓风格表头单元格（灰底深字加粗） */
  @Builder
  THead(t: string, weight: number) {
    Text(t).layoutWeight(weight).fontSize(13).fontColor($r('app.color.table_head_text'))
      .fontWeight(FontWeight.Bold).textAlign(TextAlign.Center)
      .padding({ top: 6, bottom: 6 })
      .backgroundColor($r('app.color.table_head_bg'))
      .border({ width: 0.5, color: $r('app.color.box_border') })
  }

  /** 安卓风格数据单元格（居中） */
  @Builder
  TData(t: string, weight: number) {
    Text(t).layoutWeight(weight).fontSize(12).fontColor($r('app.color.text_main'))
      .textAlign(TextAlign.Center).maxLines(2)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .padding({ top: 6, bottom: 6 })
      .border({ width: 0.5, color: $r('app.color.box_border') })
  }

  build() {
    Column() {
      Row() {
        Text('< 返回').fontSize(16).fontColor('#ffffff').onClick(() => { this.onBackPress() ? undefined : router.back(); })
        Text('客户标签核对').fontSize(18).fontColor('#ffffff').layoutWeight(1).textAlign(TextAlign.Center)
        Text('　　').fontSize(16)
      }
      .width('100%').height(52).padding({ left: 16, right: 16 }).backgroundColor($r('app.color.primary'))

      Scroll() {
        Column() {
          // 安卓 activity_sigin_checking.xml：出库单 + [内]勾选框 同一行
          Row() {
            Column() {
              ScanInput({
                label: '出库单：', placeholder: '', value: $billNo,
                labelWidth: 72,
                onScan: () => { this.scan(1); },
                onSubmit: (v: string) => { this.scan(1, v); }
              })
            }.layoutWeight(1)
            Row() {
              Checkbox({ name: 'isInner' })
                .select(this.isInnerLabel === 1)
                .selectedColor($r('app.color.primary'))
                .width(20).height(20)
                .onChange((v: boolean) => { this.isInnerLabel = v ? 1 : 0; })
              Text('内').fontSize(14).fontColor($r('app.color.text_main'))
            }
            .width(64).justifyContent(FlexAlign.Start).margin({ bottom: 10 })
          }
          .width('94%')

          // 安卓：客户值框行
          Row() {
            Text('客户：').fontSize(14).fontColor($r('app.color.text_main')).width(72)
            Text(this.customerName)
              .fontSize(14).fontColor($r('app.color.text_main'))
              .layoutWeight(1).height(34).padding({ left: 10, right: 10 })
              .backgroundColor($r('app.color.card_bg')).borderRadius(4)
              .border({ width: 1, color: $r('app.color.box_border') })
          }
          .width('94%').height(42).margin({ bottom: 4 })

          // 安卓：条码 + 一维码计数 0/N
          Row() {
            Column() {
              ScanInput({
                label: '条码：', placeholder: '', value: $barcode,
                inputId: 'clBarcode', labelWidth: 72,
                onScan: () => { this.scan(2); },
                onSubmit: (v: string) => { this.scan(2, v); }
              })
            }.layoutWeight(1)
            Text(this.oneBarcodes.length + '/' + this.scanCount)
              .fontSize(14).fontColor($r('app.color.text_main')).width(56)
              .margin({ bottom: 10 })
          }
          .width('94%')

          // 安卓：条码张数行（值框 + 保存/暂存）
          Row() {
            Text('条码张数：').fontSize(14).fontColor($r('app.color.text_main')).width(88)
            Text(this.rawCodes.length === 0 ? '' : this.rawCodes.length + '')
              .fontSize(14).fontColor($r('app.color.text_main'))
              .width(60).height(34).padding({ left: 6, right: 6 })
              .backgroundColor($r('app.color.card_bg')).borderRadius(4)
              .border({ width: 1, color: $r('app.color.box_border') })
            Blank()
            Text('保存').fontSize(13).fontColor($r('app.color.btn_text')).backgroundColor($r('app.color.btn_blue'))
              .borderRadius(6).padding({ left: 14, right: 14, top: 6, bottom: 6 })
              .onClick(() => { this.submit(); })
            Text('暂存').fontSize(13).fontColor($r('app.color.btn_text')).backgroundColor($r('app.color.btn_blue'))
              .borderRadius(6).padding({ left: 14, right: 14, top: 6, bottom: 6 })
              .margin({ left: 8 })
              .onClick(() => { this.doTempSave(); })
          }
          .width('94%').height(42).margin({ bottom: 4 })

          // 安卓：数量合计行（值框 + 清零/重扫）
          Row() {
            Text('数量合计：').fontSize(14).fontColor($r('app.color.text_main')).width(88)
            Text(this.totalQty === 0 ? '' : Math.floor(this.totalQty) + '')
              .fontSize(14).fontColor($r('app.color.text_main'))
              .width(60).height(34).padding({ left: 6, right: 6 })
              .backgroundColor($r('app.color.card_bg')).borderRadius(4)
              .border({ width: 1, color: $r('app.color.box_border') })
            Blank()
            Text('清零').fontSize(13).fontColor($r('app.color.btn_text')).backgroundColor($r('app.color.btn_blue'))
              .borderRadius(6).padding({ left: 14, right: 14, top: 6, bottom: 6 })
              .onClick(() => { this.clearAll(); })
            Text('重扫').fontSize(13).fontColor($r('app.color.btn_text')).backgroundColor($r('app.color.btn_blue'))
              .borderRadius(6).padding({ left: 14, right: 14, top: 6, bottom: 6 })
              .margin({ left: 8 })
              .onClick(() => { this.rescan(); })
          }
          .width('94%').height(42).margin({ bottom: 4 })

          // 表头：对齐 Android activity_sigin_checking.xml 5 列（客户料号/数量/周期/批号/公司料号）
          Row() {
            this.THead('客户料号', 1.3)
            this.THead('数量', 0.8)
            this.THead('周期', 0.8)
            this.THead('批号', 0.8)
            this.THead('公司料号', 1.3)
          }
          .width('94%').margin({ top: 4 })

          List() {
            ForEach(this.codes, (c: BarcodeItem, i: number) => {
              ListItem() {
                Row() {
                  this.TData(c.customerPn, 1.3)
                  this.TData(Math.floor(c.qty) + '', 0.8)
                  this.TData(c.dateCode, 0.8)
                  this.TData(c.lotNo, 0.8)
                  this.TData(c.pn, 1.3)
                }
                .width('94%')
              }
            }, (c: BarcodeItem, i: number) => i.toString() + c.customerPn)
          }
          .layoutWeight(1).width('94%').height(260)

          Row().height(8)
        }
        .width('100%')
      }
      .layoutWeight(1).scrollBar(BarState.Off)
    }
    .width('100%').height('100%').backgroundColor($r('app.color.page_bg'))
  }
}
