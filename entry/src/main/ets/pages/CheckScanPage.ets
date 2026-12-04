import { router } from '@kit.ArkUI';
import { promptAction } from '@kit.ArkUI';
import { Api, ApiResult, isOk, CODE_NEED_UPGRADE, showUpgradeConfirm } from '../common/Api';
import { Scanner } from '../common/Scanner';
import { ScanInput } from '../common/ScanInput';
import { SearchPicker } from '../common/SearchPicker';
import { Feedback } from '../common/Feedback';
import { LoadingDialog } from '../common/Loading';
import { Store, StoreKeys } from '../common/Store';

/**
 * 扫码核对页（对齐 Android CheckScanActivity / CheckScanProActivity / KaigongActivity）
 * 三者共用 PurchasePresenter，接口完全一致：
 *   basedata(FormCheck, typeCode) -> 选来源单据类型
 *   stockbill/split  data={qrCode,billType,sourceNo} -> 扫码解析成 PuechaseModel
 *   stockbill/savescan data={billType,sourceNo,Labels} -> 保存
 * 差异仅在 typeCode：材料-92 / 成品-93 / 生产-93(仅PRO) / 开工-99且billType固定M0020
 */
interface RouteParams {
  mode?: string;
  typeCode?: string;
  onlyPro?: string;
  billType?: string;
}

interface BaseOption {
  name: string;
  code: string;
  typeCode: string;
}

/** 扫码解析结果（对齐 Android PuechaseModel 关键字段 + 表格 10 列） */
interface ScanItem {
  raw: Record<string, Object>;
  pn: string;
  qty: number;
  unit: string;
  lotNo: string;
  sn: string;
  width: number;
  cap: number;
  customerCode: string;
  makeType: string;
  remark: string;
}

/** 暂存结构（对齐 Android TemPurchaseBean：sourceNo + scanFinishList） */
interface TemCheckJson {
  SourceNo: string;
  scanFinishList: ScanItem[];
}

@Entry
@Component
struct CheckScanPage {
  @State mode: string = 'check';
  @State typeCode: number = -92;
  @State onlyPro: boolean = false;
  @State titleText: string = '扫码核对';
  @State billTypes: BaseOption[] = [];
  @State billTypeIdx: number = -1;
  @State fixedBillType: string = '';
  @State sourceNo: string = '';
  @State barcode: string = '';
  @State items: ScanItem[] = [];
  @State totalQty: number = 0;
  @State scanning: boolean = false;
  @State ifNeedTemStorage: boolean = false; // 扫码后未暂存标记（对齐 Android）
  // PRO 数量编辑（对齐 Android CheckScanProActivity 点击数量列）
  @State editingRow: number = -1;
  @State qtyInput: string = '';

  loadingController: CustomDialogController = new CustomDialogController({
    builder: LoadingDialog(),
    autoCancel: false,
    alignment: DialogAlignment.Center
  });

  /** 暂存 key（对齐 Android userCode + HAWK_CheckScan_temBean） */
  async tempKey(): Promise<string> {
    return (await Store.getString(StoreKeys.USERNAME, '')) + 'HAWK_CheckScan_temBean';
  }

  /** 来源单类型缓存 key（对齐 Android HAWK_CheckScan_BillType） */
  async billTypeKey(): Promise<string> {
    return (await Store.getString(StoreKeys.USERNAME, '')) + 'HAWK_CheckScan_BillType';
  }

  async aboutToAppear(): Promise<void> {
    const p = router.getParams() as RouteParams;
    if (p !== null) {
      if (p.mode !== undefined) {
        this.mode = p.mode;
      }
      if (p.typeCode !== undefined) {
        this.typeCode = Number(p.typeCode);
      }
      if (p.onlyPro !== undefined) {
        this.onlyPro = p.onlyPro === '1';
      }
      if (p.billType !== undefined) {
        this.fixedBillType = p.billType; // 开工固定 M0020
      }
    }
    // 对齐 Android：CheckScanActivity/CheckScanProActivity/KaigongActivity 标题统一为「扫码核对」
    this.titleText = '扫码核对';
    await this.loadBillTypes();
    // 恢复默认单据类型（对齐 Android HAWK_CheckScan_BillType）
    const cachedBillType: string = await Store.getString(await this.billTypeKey(), '');
    if (cachedBillType.length > 0 && this.fixedBillType.length === 0) {
      for (let i: number = 0; i < this.billTypes.length; i++) {
        if (this.billTypes[i].code === cachedBillType) {
          this.billTypeIdx = i;
          break;
        }
      }
    }
    // 恢复暂存（对齐 Android initViews 倒序回填 scanFinishList）
    await this.restoreTemp();
  }

  /** 恢复暂存数据 */
  async restoreTemp(): Promise<void> {
    try {
      const raw: string = await Store.getString(await this.tempKey(), '');
      if (raw.length === 0) {
        return;
      }
      const t = JSON.parse(raw) as TemCheckJson;
      this.sourceNo = t.SourceNo ?? '';
      const list: ScanItem[] = t.scanFinishList ?? [];
      // Android 倒序遍历逐条 scanSuccessAddList（内部 add(0,...)），复原显示顺序
      for (let i: number = list.length - 1; i >= 0; i--) {
        const it = list[i];
        const full: ScanItem = {
          raw: it.raw ?? {}, pn: it.pn ?? '', qty: Number(it.qty ?? 0),
          unit: it.unit ?? '', lotNo: it.lotNo ?? '', sn: it.sn ?? '',
          width: Number(it.width ?? 0), cap: Number(it.cap ?? 0),
          customerCode: it.customerCode ?? '', makeType: it.makeType ?? '', remark: it.remark ?? ''
        };
        this.items = [full, ...this.items];
      }
      this.recalcTotalQty();
    } catch (e) {
      // 暂存损坏忽略
    }
  }

  /** 暂存（对齐 Android tv_temporary_storage） */
  async doTempSave(): Promise<void> {
    if (this.items.length === 0) {
      promptAction.showToast({ message: '暂无数据，暂存无效！' });
      Feedback.error();
      return;
    }
    this.loadingController.open();
    const t: TemCheckJson = { SourceNo: this.sourceNo, scanFinishList: this.items };
    await Store.setString(await this.tempKey(), JSON.stringify(t));
    if (this.fixedBillType.length === 0 && this.billTypeIdx >= 0) {
      await Store.setString(await this.billTypeKey(), this.currentBillType());
    }
    this.loadingController.close();
    this.ifNeedTemStorage = false;
    promptAction.showToast({ message: '已暂存！' });
  }

  /** 清空（对齐 Android clearView(true)：删暂存 bean + 单类型缓存） */
  async clearAll(): Promise<void> {
    await Store.remove(await this.tempKey());
    await Store.remove(await this.billTypeKey());
    // 对齐 Android clearView()：清空来源单号 + 条码输入框（避免下次扫码关联旧单号）
    this.sourceNo = '';
    this.barcode = '';
    this.items = [];
    this.totalQty = 0;
    this.ifNeedTemStorage = false;
    promptAction.showToast({ message: '已清除本次扫描！' });
  }

  /** 未暂存退出拦截（对齐 Android FinishView） */
  onBackPress(): boolean {
    if (this.items.length > 0 && this.ifNeedTemStorage) {
      promptAction.showDialog({
        title: '温馨提示',
        message: '扫码结果未暂存，确定退出吗？',
        buttons: [{ text: '确定', color: '#e64340' }]
      }).then((r: promptAction.ShowDialogSuccessResponse): void => {
        if (r.index === 0) {
          router.back();
        }
      });
      return true;
    }
    return false;
  }

  /** 重算数量合计（对齐 Android refreshHrecycler/clcaQtyCount） */
  recalcTotalQty(): void {
    let sum: number = 0;
    for (const it of this.items) {
      sum += it.qty;
    }
    this.totalQty = sum;
  }


  /** basedata(FormCheck, typeCode) 获取来源单据类型列表，返回选项文本数组 */
  async loadBillTypes(): Promise<string[]> {
    const res: ApiResult = await Api.basedata('FormCheck', this.typeCode);
    if (!isOk(res) || res.data === null) {
      promptAction.showToast({ message: res.msg.length > 0 ? res.msg : '获取单据类型失败' });
      return this.billTypes.map((o: BaseOption): string => o.name);
    }
    const list = res.data as Array<Record<string, Object>>;
    this.billTypes = [];
    for (const it of list) {
      const name: string = String(it['name'] ?? '');
      const code: string = String(it['code'] ?? '');
      const tc: string = String(it['typeCode'] ?? '');
      // 生产核对：Android CheckScanProActivity 只保留 typeCode == "PRO"
      if (this.onlyPro && tc !== 'PRO') {
        continue;
      }
      this.billTypes.push({ name: name, code: code, typeCode: tc });
    }
    return this.billTypes.map((o: BaseOption): string => o.name);
  }

  /** 当前 billType（开工固定 M0020，其余取所选单据类型 code） */
  currentBillType(): string {
    if (this.fixedBillType.length > 0) {
      return this.fixedBillType;
    }
    if (this.billTypeIdx >= 0 && this.billTypeIdx < this.billTypes.length) {
      return this.billTypes[this.billTypeIdx].code;
    }
    return '';
  }

  /** 来源单号录入（Android etId=1）：相机扫码或 PDA 键盘输入，结果写入输入框，不触发接口 */
  async scanSourceNo(code?: string): Promise<void> {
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
    this.sourceNo = scanned;
    // 对齐 Android CheckScanActivity:377-386：500ms 后聚焦条码框
    setTimeout((): void => { focusControl.requestFocus('csBarcode'); }, 500);
  }

  /** 条码录入（Android etId=3）：相机扫码或 PDA 键盘输入，结果不写入输入框，直接触发 split */
  async scanBarcode(code?: string): Promise<void> {
    const billType: string = this.currentBillType();
    if (billType.length === 0) {
      promptAction.showToast({ message: '请选择来源单据类型!' });
      Feedback.error();
      return;
    }
    if (this.sourceNo.trim().length === 0) {
      promptAction.showToast({ message: '请输入来源单号!' });
      Feedback.error();
      return;
    }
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
    this.barcode = ''; // Android: qrCodeEt.setTextCt("", false)
    const data: Record<string, Object> = {
      'qrCode': scanned,
      'billType': billType,
      'sourceNo': this.sourceNo.trim()
    };
    this.loadingController.open();
    const res: ApiResult = await Api.stockSplit('FormCheck', data);
    this.loadingController.close();
    if (!isOk(res) || res.data === null) {
      if (res.code === CODE_NEED_UPGRADE) {
        showUpgradeConfirm(res.msg);
        return;
      }
      promptAction.showToast({ message: res.msg.length > 0 ? res.msg : '解析失败' });
      Feedback.error();
      return;
    }
    const obj = res.data as Record<string, Object>;
    const sn: string = String(obj['sn'] ?? '');
    // 判重（Android: 按 sn 无条件比较）
    for (const it of this.items) {
      if (sn === it.sn) {
        promptAction.showToast({ message: '流水号重复，流水号为[' + sn + ']' });
        Feedback.error();
        return;
      }
    }
    const qty: number = Number(obj['qty'] ?? 0);
    const item: ScanItem = {
      raw: obj,
      pn: String(obj['pn'] ?? ''),
      qty: qty,
      unit: String(obj['unit'] ?? ''),
      lotNo: String(obj['lotNo'] ?? ''),
      sn: sn,
      width: Number(obj['width'] ?? 0),
      cap: Number(obj['cap'] ?? 0),
      customerCode: String(obj['customerCode'] ?? ''),
      makeType: String(obj['makeType'] ?? ''),
      remark: String(obj['remark'] ?? '')
    };
    this.items = [item, ...this.items]; // 新扫放最前（Android scanFinishList.add(0, model)）
    this.ifNeedTemStorage = true;
    this.recalcTotalQty();
    promptAction.showToast({ message: '扫码成功' });
  }

  /** PRO 数量编辑弹窗（对齐 Android CheckScanProActivity 点击数量列 -> InputDialog） */
  editQty(row: number): void {
    if (!this.onlyPro) {
      return; // 仅生产核对数量列可编辑
    }
    this.editingRow = row;
    this.qtyInput = this.items[row].qty.toString();
  }

  /** 应用编辑后的数量：同步写回 raw.qty 保证 submit 使用新值 */
  applyQty(): void {
    const row: number = this.editingRow;
    if (row < 0 || row >= this.items.length) {
      this.editingRow = -1;
      return;
    }
    const num: number = Number(this.qtyInput);
    // 对齐 Android Double.parseDouble：非法输入静默返回
    if (this.qtyInput.trim().length === 0 || isNaN(num)) {
      this.editingRow = -1;
      return;
    }
    const it = this.items[row];
    it.qty = num;
    // 同步 raw 与显示镜像（Android setQty 直接改 model，submit 用 scanFinishList）
    if (it.raw !== undefined) {
      it.raw['qty'] = num;
    }
    this.recalcTotalQty();
    this.editingRow = -1;
    promptAction.showToast({ message: '数量已修改' });
  }

  /** 删除行（对齐 Android tv_deleteRow：固定删第 0 行 = 最新扫描行） */
  deleteRow(): void {
    if (this.items.length === 0) {
      return;
    }
    this.items = this.items.slice(1);
    this.recalcTotalQty();
    promptAction.showToast({ message: '已删除最新一条' });
  }

  /** 保存：data={billType,sourceNo,Labels} */
  async submit(): Promise<void> {
    // 对齐 Android CheckScanActivity:327-334 保存前置校验
    if (this.currentBillType().length === 0) {
      promptAction.showToast({ message: '请选择来源单据类型!' });
      return;
    }
    if (this.sourceNo.trim().length === 0) {
      promptAction.showToast({ message: '请输入来源单号!' });
      return;
    }
    if (this.items.length === 0) {
      promptAction.showToast({ message: '暂无数据，保存无效！' });
      return;
    }
    const labels: Array<Record<string, Object>> = [];
    for (const it of this.items) {
      labels.push(it.raw);
    }
    const data: Record<string, Object> = {
      'billType': this.currentBillType(),
      'sourceNo': this.sourceNo.trim(),
      'Labels': labels
    };
    this.loadingController.open();
    const res: ApiResult = await Api.stockSaveScan('FormCheck', data);
    this.loadingController.close();
    if (isOk(res)) {
      promptAction.showToast({ message: res.msg.length > 0 ? res.msg : '保存成功！' });
      await Store.remove(await this.tempKey());
      // 对齐 Android saveQrCodeSuccess → clearView(false)：清空两个输入框
      this.sourceNo = '';
      this.barcode = '';
      this.items = [];
      this.totalQty = 0;
      this.ifNeedTemStorage = false;
    } else if (res.code === CODE_NEED_UPGRADE) {
      showUpgradeConfirm(res.msg);
    } else {
      promptAction.showToast({ message: res.msg.length > 0 ? res.msg : '保存失败' });
      Feedback.error();
    }
  }

  @Builder
  PickerRow(label: string) {
    Row() {
      Text(label).fontSize(15).fontColor($r('app.color.text_main')).width(90)
      Text(this.billTypeIdx >= 0 && this.billTypeIdx < this.billTypes.length ? this.billTypes[this.billTypeIdx].name : '请选择单据类型')
        .fontSize(15)
        .fontColor(this.billTypeIdx >= 0 ? $r('app.color.text_main') : $r('app.color.text_hint'))
        .layoutWeight(1)
        .onClick(() => {
          if (this.billTypes.length === 0) {
            promptAction.showToast({ message: '暂无可选项，请检查服务器配置' });
            return;
          }
          const shown: BaseOption[] = this.billTypes.slice(0, 5);
          const buttons: [promptAction.Button, promptAction.Button?, promptAction.Button?, promptAction.Button?, promptAction.Button?] = [
            { text: shown[0].name, color: '#1677ff' },
            shown.length > 1 ? { text: shown[1].name, color: '#1677ff' } : undefined,
            shown.length > 2 ? { text: shown[2].name, color: '#1677ff' } : undefined,
            shown.length > 3 ? { text: shown[3].name, color: '#1677ff' } : undefined,
            shown.length > 4 ? { text: shown[4].name, color: '#1677ff' } : undefined
          ];
          promptAction.showActionMenu({ title: label, buttons: buttons }).then((r: promptAction.ActionMenuSuccessResponse) => {
            if (r.index >= 0 && r.index < Math.min(this.billTypes.length, 5)) {
              this.billTypeIdx = r.index;
            }
          });
        })
      Text('▾').fontSize(14).fontColor($r('app.color.text_hint'))
    }
    .width('94%').height(52).padding({ left: 14, right: 14 })
    .backgroundColor($r('app.color.card_bg')).borderRadius(10).margin({ top: 12, bottom: 10 })
  }

  /** 数量编辑弹窗（对齐 Android InputDialog：标题「修改第N行数量」） */
  @Builder
  QtyEditDialog() {
    Column() {
      Column() {
        Text('修改第' + (this.editingRow + 1) + '行数量')
          .fontSize(17).fontColor($r('app.color.text_main')).margin({ bottom: 16 })
        TextInput({ placeholder: '请输入数量', text: this.qtyInput })
          .fontSize(16).fontColor($r('app.color.text_main')).placeholderColor($r('app.color.text_hint'))
          .backgroundColor($r('app.color.card_bg')).height(42).width('100%')
          .onChange((v: string) => { this.qtyInput = v; })
        Row() {
          Button('取消').layoutWeight(1).height(40).margin({ right: 8 })
            .backgroundColor($r('app.color.primary_container'))
            .fontColor($r('app.color.text_main'))
            .onClick(() => { this.editingRow = -1; })
          Button('确定').layoutWeight(1).height(40).margin({ left: 8 })
            .backgroundColor($r('app.color.primary'))
            .onClick(() => { this.applyQty(); })
        }.width('100%').margin({ top: 18 })
      }
      .width('86%').padding(20).borderRadius(14).backgroundColor($r('app.color.card_bg'))
    }
    .width('100%').height('100%').backgroundColor('#99000000')
    .justifyContent(FlexAlign.Center)
    .onClick(() => { this.editingRow = -1; })
    .zIndex(100)
  }

  /** 安卓风格表头单元格（灰底深字加粗，对齐 bg_itembox_gray） */
  @Builder
  THead(t: string, w: number) {
    Text(t).width(w).fontSize(12).fontColor($r('app.color.table_head_text'))
      .fontWeight(FontWeight.Bold).textAlign(TextAlign.Center)
      .padding({ top: 6, bottom: 6 })
      .backgroundColor($r('app.color.table_head_bg'))
      .border({ width: 0.5, color: $r('app.color.box_border') })
  }

  /** 安卓风格数据单元格 */
  /** 对齐 Android String.valueOf(double)：整数补 .0，否则原值 */
  fmtNum(v: number): string {
    return Number.isInteger(v) ? v.toFixed(1) : v.toString();
  }

  @Builder
  TData(t: string, w: number, action?: () => void) {
    Text(t).width(w).fontSize(12).fontColor($r('app.color.text_main'))
      .textAlign(TextAlign.Center).maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .padding({ top: 6, bottom: 6 })
      .border({ width: 0.5, color: $r('app.color.box_border') })
      .onClick(() => { if (action !== undefined) { action(); } })
  }

  build() {
    Stack() {
      Column() {
        Row() {
          Text('< 返回').fontSize(16).fontColor('#ffffff')
            .onClick(() => { if (!this.onBackPress()) { router.back(); } })
          Text(this.titleText).fontSize(18).fontColor('#ffffff')
            .layoutWeight(1).textAlign(TextAlign.Center)
          Text('　　').fontSize(16)
        }
        .width('100%').height(52).padding({ left: 12, right: 12 })
        .backgroundColor($r('app.color.primary'))

        if (this.fixedBillType.length === 0) {
          SearchPicker({
            label: '*来源单类型：',
            value: this.billTypeIdx >= 0 && this.billTypeIdx < this.billTypes.length
              ? this.billTypes[this.billTypeIdx].name : '',
            placeholder: '请选择单据类型',
            labelWidth: 100,
            options: this.billTypes.map((o: BaseOption): string => o.name),
            onRefresh: async (): Promise<string[]> => await this.loadBillTypes(),
            onPick: (i: number) => { this.billTypeIdx = i; }
          })
        }

        ScanInput({
          // 对齐 Android：开工页 KaigongActivity 标签为「*流传单号：」，其余核对页为「*来源单号：」
          label: this.mode === 'kaigong' ? '*流传单号：' : '*来源单号：',
          placeholder: '', value: $sourceNo,
          labelWidth: 100,
          onScan: () => { this.scanSourceNo(); },
          onSubmit: (v: string) => { this.scanSourceNo(v); }
        })

        ScanInput({
          label: '*条码：', placeholder: '', value: $barcode,
          inputId: 'csBarcode', labelWidth: 100,
          onScan: () => { this.scanBarcode(); },
          onSubmit: (v: string) => { this.scanBarcode(v); }
        })

        // 安卓 activity_check_scan.xml：总箱数行(值框+保存/清空)、数量合计行(值框+暂存/删除行)
        Row() {
          Text('总箱数：').fontSize(14).fontColor($r('app.color.text_main')).width(72)
          Text(this.items.length + '')
            .fontSize(14).fontColor($r('app.color.text_main'))
            .width(70).height(34).padding({ left: 6, right: 6 })
            .backgroundColor($r('app.color.card_bg')).borderRadius(4)
            .border({ width: 1, color: $r('app.color.box_border') })
          Blank()
          Text('保存').fontSize(13).fontColor($r('app.color.btn_text')).backgroundColor($r('app.color.btn_blue'))
            .borderRadius(6).padding({ left: 14, right: 14, top: 6, bottom: 6 })
            .onClick(() => { this.submit(); })
          Text('清空').fontSize(13).fontColor($r('app.color.btn_text')).backgroundColor($r('app.color.btn_blue'))
            .borderRadius(6).padding({ left: 14, right: 14, top: 6, bottom: 6 })
            .margin({ left: 8 })
            .onClick(() => { this.clearAll(); })
        }
        .width('94%').height(42).margin({ top: 4, bottom: 4 })

        Row() {
          Text('数量合计：').fontSize(14).fontColor($r('app.color.text_main')).width(72)
          Text(this.totalQty === 0 ? '' : this.totalQty.toFixed(4))
            .fontSize(14).fontColor($r('app.color.text_main'))
            .width(70).height(34).padding({ left: 6, right: 6 })
            .backgroundColor($r('app.color.card_bg')).borderRadius(4)
            .border({ width: 1, color: $r('app.color.box_border') })
          Blank()
          Text('暂存').fontSize(13).fontColor($r('app.color.btn_text')).backgroundColor($r('app.color.btn_blue'))
            .borderRadius(6).padding({ left: 14, right: 14, top: 6, bottom: 6 })
            .onClick(() => { this.doTempSave(); })
          Text('删除行').fontSize(13).fontColor($r('app.color.btn_text')).backgroundColor($r('app.color.btn_blue'))
            .borderRadius(6).padding({ left: 14, right: 14, top: 6, bottom: 6 })
            .margin({ left: 8 })
            .onClick(() => { this.deleteRow(); })
        }
        .width('94%').height(42).margin({ bottom: 4 })

        // 表格：对齐 Android CheckScanActivity 10 列（料号/数量/单位/批号/宽度/容量/客户/成型方式/备注/流水号）
        Scroll() {
          Column() {
            Row() {
              this.THead('料号', 120)
              this.THead('数量', 56)
              this.THead('单位', 44)
              this.THead('批号', 120)
              this.THead('宽度', 52)
              this.THead('容量', 52)
              this.THead('客户', 80)
              this.THead('成型方式', 80)
              this.THead('备注', 100)
              this.THead('流水号', 150)
            }
            ForEach(this.items, (it: ScanItem, i: number) => {
              Row() {
                this.TData(it.pn, 120)
                this.TData(it.qty.toString(), 56, this.onlyPro ? (): void => { this.editQty(i); } : undefined)
                this.TData(it.unit, 44)
                this.TData(it.lotNo, 120)
                this.TData(this.fmtNum(it.width), 52)
                this.TData(this.fmtNum(it.cap), 52)
                this.TData(it.customerCode, 80)
                this.TData(it.makeType, 80)
                this.TData(it.remark, 100)
                this.TData(it.sn, 150)
              }
            }, (it: ScanItem, i: number) => i.toString() + it.sn)
          }
          .width(854)
        }
        .scrollable(ScrollDirection.Horizontal)
        .layoutWeight(1).width('94%').margin({ top: 4 })

        Row().height(8)
      }
      .width('100%').height('100%').backgroundColor($r('app.color.page_bg'))

      // 数量编辑弹窗（仅 PRO 模式且有编辑行时）
      if (this.editingRow >= 0) {
        this.QtyEditDialog()
      }
    }
    .width('100%').height('100%')
  }
}
