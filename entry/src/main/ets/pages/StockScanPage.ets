import { router } from '@kit.ArkUI';
import { promptAction } from '@kit.ArkUI';
import { Api, ApiResult, isOk } from '../common/Api';
import { Scanner } from '../common/Scanner';
import { ScanInput } from '../common/ScanInput';
import { SearchPicker } from '../common/SearchPicker';
import { Feedback } from '../common/Feedback';
import { LoadingDialog } from '../common/Loading';
import { Store, StoreKeys } from '../common/Store';

/**
 * 单据扫码入库页（对齐 Android PurchaseInReturnActivity / CutInventoryActivity）
 * 采购进退货(材料收货)：basedata FormPur(2供应商/-23仓库)
 *   解析/保存 formName = FormPur / FormPurReturn（退货勾选时）
 *   split data={qrCode,isReturn,loc,supplierCode,storage,sourceNo}
 *   save  data={isReturn,loc,supplierCode,storage,sourceNo,Labels}
 * 分切出入库：basedata FormPur(-90单据类型/-23仓库)
 *   解析/保存 formName = FormCut
 *   split data={qrCode,loc,billType,storage,sourceNo,remark}
 *   save  data={billType,loc,sourceNo,storage,remark,Labels}
 */
interface RouteParams {
  type: string;
}

interface Option {
  name: string;
  code: string;
}

interface ScanItem {
  raw: Record<string, Object>;
  pn: string;
  qty: number;
  unit: string;
  lotNo: string;
  sn: string;
  width: number;
  cap: number;
  storage: string;
  loc: string;
  remark: string;
}

/** 暂存结构（对齐 Android TemPurchaseBean / CutCacheBean） */
interface TemPurJson {
  supplierCode: string;
  supplierName: string;
  salesReturn: number;
  loc: string;
  SourceNo: string;
  scanFinishList: ScanItem[];
  // 分切专用（对齐 Android CutCacheBean）
  billType?: string;
  billTypeName?: string;
  Remark?: string;
}

@Entry
@Component
struct StockScanPage {
  @State billType: string = 'purchase';
  @State isReturn: boolean = false;
  @State supplier: string = '';
  @State supplierCode: string = '';
  @State storage: string = '';
  @State storageCode: string = '';
  @State billTypeOpt: string = '';
  @State billTypeCode: string = '';
  @State sourceNo: string = '';
  @State loc: string = '';
  @State barcode: string = '';
  @State remark: string = '';
  @State suppliers: Option[] = [];
  @State storages: Option[] = [];
  @State docTypes: Option[] = [];
  @State items: ScanItem[] = [];
  @State totalQty: number = 0;
  @State scanning: boolean = false;
  @State saving: boolean = false;
  @State ifNeedTemStorage: boolean = false;
  private userCodeCache: string = '';

  userCode(): string {
    return this.userCodeCache;
  }

  loadingController: CustomDialogController = new CustomDialogController({
    builder: LoadingDialog(),
    autoCancel: false,
    alignment: DialogAlignment.Center
  });

  /** 分切与采购使用独立暂存键（对齐 Android HAWK_cut_* vs HAWK_pur_*），避免互相覆盖 */
  async tempKey(): Promise<string> {
    return this.userCodeCache + (this.billType === 'cut' ? 'HAWK_cut_temBean' : 'HAWK_pur_temBean');
  }
  async storageCodeKey(): Promise<string> {
    return this.userCodeCache + (this.billType === 'cut' ? 'HAWK_cut_storageCode' : 'HAWK_pur_storageCode');
  }
  async storageNameKey(): Promise<string> {
    return this.userCodeCache + (this.billType === 'cut' ? 'HAWK_cut_storageName' : 'HAWK_pur_storageName');
  }

  async aboutToAppear(): Promise<void> {
    this.userCodeCache = await Store.getString(StoreKeys.USERNAME, '');
    const p = router.getParams() as RouteParams;
    if (p !== null && p.type !== undefined) {
      this.billType = p.type;
    }
    // 恢复默认仓库缓存（对齐 Android HAWK_pur_storageCode/Name）
    const sc: string = await Store.getString(await this.storageCodeKey(), '');
    const sn: string = await Store.getString(await this.storageNameKey(), '');
    if (sc.length > 0) {
      this.storageCode = sc;
      this.storage = sn;
    }
    await this.loadBaseData();
    await this.restoreTemp();
  }

  /** 恢复暂存（对齐 Android initViews 倒序回填） */
  async restoreTemp(): Promise<void> {
    try {
      const raw: string = await Store.getString(await this.tempKey(), '');
      if (raw.length === 0) {
        return;
      }
      const t = JSON.parse(raw) as TemPurJson;
      this.supplierCode = t.supplierCode ?? '';
      this.supplier = t.supplierName ?? '';
      this.loc = t.loc ?? '';
      this.sourceNo = t.SourceNo ?? '';
      // 对齐 Android salesReturn==1 ? 0 : 1 取反逻辑
      this.isReturn = (t.salesReturn ?? 0) === 1;
      // 分切：回填单据类型 + 备注（对齐 Android CutInventoryActivity:157-169）
      if (this.billType === 'cut') {
        this.billTypeCode = t.billType ?? '';
        this.billTypeOpt = t.billTypeName ?? '';
        this.remark = t.Remark ?? '';
      }
      const list: ScanItem[] = t.scanFinishList ?? [];
      for (let i: number = list.length - 1; i >= 0; i--) {
        const it = list[i];
        const full: ScanItem = {
          raw: it.raw ?? {}, pn: it.pn ?? '', qty: Number(it.qty ?? 0),
          unit: it.unit ?? '', lotNo: it.lotNo ?? '', sn: it.sn ?? '',
          width: Number(it.width ?? 0), cap: Number(it.cap ?? 0),
          storage: it.storage ?? '', loc: it.loc ?? '', remark: it.remark ?? ''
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
    const t: TemPurJson = {
      supplierCode: this.supplierCode, supplierName: this.supplier,
      salesReturn: this.isReturn ? 1 : 0, loc: this.loc,
      SourceNo: this.sourceNo, scanFinishList: this.items,
      // 分切：写单据类型 + 备注（对齐 Android CutCacheBean）
      billType: this.billTypeCode, billTypeName: this.billTypeOpt, Remark: this.remark
    };
    await Store.setString(await this.tempKey(), JSON.stringify(t));
    this.loadingController.close();
    this.ifNeedTemStorage = false;
    promptAction.showToast({ message: '已暂存！' });
  }

  /** 清空（对齐 Android PurchaseInReturnActivity.clearView(true) / CutInventoryActivity.clearView(true)） */
  async clearAll(): Promise<void> {
    await Store.remove(await this.tempKey());
    // 采购：清供应商/仓库/库位/退货勾选 + 仓库缓存
    this.supplierCode = '';
    this.supplier = '';
    this.storageCode = '';
    this.storage = '';
    this.loc = '';
    this.isReturn = false;
    await Store.remove(await this.storageCodeKey());
    await Store.remove(await this.storageNameKey());
    // 分切：清单据类型/备注
    this.billTypeOpt = '';
    this.billTypeCode = '';
    this.remark = '';
    // 两模式共用：清单号/条码/明细/暂存
    this.sourceNo = '';
    this.barcode = '';
    this.items = [];
    this.totalQty = 0;
    this.ifNeedTemStorage = false;
    promptAction.showToast({ message: '已清除本次扫描！' });
  }

  /** 保存成功后清空（对齐 Android clearView(false)：清输入字段，保留仓库选择） */
  clearAfterSave(): void {
    this.supplierCode = '';
    this.supplier = '';
    this.isReturn = false;
    this.loc = '';
    this.billTypeOpt = '';
    this.billTypeCode = '';
    this.remark = '';
    this.sourceNo = '';
    this.barcode = '';
    this.items = [];
    this.totalQty = 0;
    this.ifNeedTemStorage = false;
  }

  /** 删除最新一行（对齐 Android tv_deleteRow：scanFinishList.remove(0)） */
  deleteRow(): void {
    if (this.items.length > 0) {
      this.items = this.items.slice(1);
      this.recalcTotalQty();
    }
  }

  /** 未暂存退出拦截 */
  onBackPress(): boolean {
    if (this.items.length > 0 && this.ifNeedTemStorage) {
      promptAction.showDialog({
        title: '温馨提示', message: '扫码结果未暂存，确定退出吗？',
        buttons: [{ text: '确定', color: '#e64340' }]
      }).then((r: promptAction.ShowDialogSuccessResponse): void => {
        if (r.index === 0) { router.back(); }
      });
      return true;
    }
    return false;
  }

  recalcTotalQty(): void {
    let sum: number = 0;
    for (const it of this.items) { sum += it.qty; }
    this.totalQty = sum;
  }

  title(): string {
    return this.billType === 'cut' ? '分切出入库' : '采购进退货';
  }

  /** 解析/保存使用的 formName */
  formName(): string {
    if (this.billType === 'cut') {
      return 'FormCut';
    }
    return this.isReturn ? 'FormPurReturn' : 'FormPur';
  }

  async loadBaseData(): Promise<void> {
    if (this.billType === 'cut') {
      await this.refreshDocTypes();
    } else {
      await this.refreshSuppliers();
    }
    await this.refreshStorages();
  }

  /** 点击供应商下拉时按需重新拉取（对齐安卓 requestBaseInfo("FormPur",2)） */
  async refreshSuppliers(): Promise<string[]> {
    const s = await Api.basedata('FormPur', 2);
    if (isOk(s) && s.data !== null) {
      this.suppliers = this.toOptions(s.data as Array<Record<string, Object>>);
    }
    return this.suppliers.map((o: Option): string => o.name);
  }

  /** 点击仓库下拉时按需重新拉取（对齐安卓 requestBaseInfo("FormPur",-23)） */
  async refreshStorages(): Promise<string[]> {
    const w = await Api.basedata('FormPur', -23);
    if (isOk(w) && w.data !== null) {
      this.storages = this.toOptions(w.data as Array<Record<string, Object>>);
    }
    return this.storages.map((o: Option): string => o.name);
  }

  /** 点击单据类型下拉时按需重新拉取（对齐安卓 requestBaseInfo("FormPur",-90)） */
  async refreshDocTypes(): Promise<string[]> {
    const t = await Api.basedata('FormPur', -90);
    if (isOk(t) && t.data !== null) {
      this.docTypes = this.toOptions(t.data as Array<Record<string, Object>>);
    }
    return this.docTypes.map((o: Option): string => o.name);
  }

  toOptions(list: Array<Record<string, Object>>): Option[] {
    const out: Option[] = [];
    for (const it of list) {
      out.push({ name: String(it['name'] ?? ''), code: String(it['code'] ?? '') });
    }
    return out;
  }

  @Builder
  PickerRow(label: string, value: string, options: Option[], onPick: (i: number) => void) {
    Row() {
      Text(label).fontSize(15).fontColor($r('app.color.text_main')).width(90)
      Text(value.length > 0 ? value : '请选择')
        .fontSize(15).fontColor(value.length > 0 ? $r('app.color.text_main') : $r('app.color.text_hint'))
        .layoutWeight(1)
        .onClick(() => {
          if (options.length === 0) {
            promptAction.showToast({ message: '暂无可选项，请检查服务器配置' });
            return;
          }
          const shown: Option[] = options.slice(0, 5);
          const buttons: [promptAction.Button, promptAction.Button?, promptAction.Button?, promptAction.Button?, promptAction.Button?] = [
            { text: shown[0].name, color: '#1677ff' },
            shown.length > 1 ? { text: shown[1].name, color: '#1677ff' } : undefined,
            shown.length > 2 ? { text: shown[2].name, color: '#1677ff' } : undefined,
            shown.length > 3 ? { text: shown[3].name, color: '#1677ff' } : undefined,
            shown.length > 4 ? { text: shown[4].name, color: '#1677ff' } : undefined
          ];
          promptAction.showActionMenu({ title: label, buttons: buttons }).then((r: promptAction.ActionMenuSuccessResponse) => {
            if (r.index >= 0 && r.index < Math.min(options.length, 5)) {
              onPick(r.index);
            }
          });
        })
      Image($rawfile('xiangxia.png')).width(16).height(16).objectFit(ImageFit.Contain).margin({ left: 4 })
    }
    .width('94%').height(50).padding({ left: 14, right: 14 })
    .backgroundColor($r('app.color.card_bg')).borderRadius(10).margin({ bottom: 10 })
  }

  /** 字段级录入（Android etId: 1=库位 2=采购单/分切单 3=条码），支持相机扫码或 PDA 键盘输入 */
  async scanField(field: string, code?: string): Promise<void> {
    if (field === 'barcode') {
      // 采购：对齐 Android PurchaseInReturnActivity:411-413 单条提示
      if (this.billType === 'purchase' && (this.supplierCode.length === 0 || this.storageCode.length === 0)) {
        promptAction.showToast({ message: '请先选择供应商和仓库' });
        return;
      }
      // 分切：对齐 Android CutInventoryActivity:388-392 仅校验单据类型
      if (this.billType === 'cut' && this.billTypeCode.length === 0) {
        promptAction.showToast({ message: '请先选择单据类型' });
        return;
      }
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
    if (field === 'loc') {
      this.loc = scanned;
      return;
    }
    if (field === 'source') {
      this.sourceNo = scanned;
      // 对齐 Android：500ms 后聚焦条码框
      setTimeout((): void => { focusControl.requestFocus('ssBarcode'); }, 500);
      return;
    }
    this.barcode = ''; // Android: qrCodeEt.setTextCt("", false)
    const data: Record<string, Object> = this.billType === 'cut'
      ? {
          'qrCode': scanned, 'loc': this.loc, 'billType': this.billTypeCode,
          'storage': this.storageCode, 'sourceNo': this.sourceNo, 'remark': this.remark
        }
      : {
          'qrCode': scanned, 'isReturn': this.isReturn ? 1 : 0, 'loc': this.loc,
          'supplierCode': this.supplierCode, 'storage': this.storageCode, 'sourceNo': this.sourceNo
        };
    this.loadingController.open();
    const res: ApiResult = await Api.stockSplit(this.formName(), data);
    this.loadingController.close();
    if (!isOk(res) || res.data === null) {
      promptAction.showToast({ message: res.msg.length > 0 ? res.msg : '解析失败' });
      Feedback.error();
      return;
    }
    const o = res.data as Record<string, Object>;
    const sn: string = String(o['sn'] ?? '');
    for (const it of this.items) {
      if (sn === it.sn) {
        promptAction.showToast({ message: '流水号重复，流水号为[' + sn + ']' });
        Feedback.error();
        return;
      }
    }
    const qty: number = Number(o['qty'] ?? 0);
    this.items = [{
      raw: o, pn: String(o['pn'] ?? ''), qty: qty,
      unit: String(o['unit'] ?? ''), lotNo: String(o['lotNo'] ?? ''), sn: sn,
      width: Number(o['width'] ?? 0), cap: Number(o['cap'] ?? 0),
      storage: String(o['storage'] ?? ''), loc: String(o['loc'] ?? ''), remark: String(o['remark'] ?? '')
    }, ...this.items];
    this.ifNeedTemStorage = true;
    this.recalcTotalQty();
    promptAction.showToast({ message: '扫码成功' });
  }

  async submit(): Promise<void> {
    if (this.items.length === 0) {
      promptAction.showToast({ message: '暂无数据，保存无效！' });
      return;
    }
    if (this.saving) {
      return;
    }
    this.saving = true;
    const labels: Array<Record<string, Object>> = [];
    for (const it of this.items) {
      labels.push(it.raw);
    }
    const data: Record<string, Object> = this.billType === 'cut'
      ? {
          'billType': this.billTypeCode, 'loc': this.loc, 'sourceNo': this.sourceNo,
          'storage': this.storageCode, 'remark': this.remark, 'Labels': labels
        }
      : {
          'isReturn': this.isReturn ? 1 : 0, 'loc': this.loc,
          'supplierCode': this.supplierCode, 'storage': this.storageCode,
          'sourceNo': this.sourceNo, 'Labels': labels
        };
    this.loadingController.open();
    const res: ApiResult = await Api.stockSaveScan(this.formName(), data);
    this.loadingController.close();
    this.saving = false;
    if (isOk(res)) {
      promptAction.showToast({ message: res.msg.length > 0 ? res.msg : '保存成功！' });
      await Store.remove(await this.tempKey());
      this.clearAfterSave();
    } else {
      promptAction.showToast({ message: res.msg.length > 0 ? res.msg : '保存失败' });
      Feedback.error();
    }
  }

  /** 安卓风格表头单元格（灰底深字加粗） */
  /** 对齐 Android String.valueOf(double)：整数补 .0 */
  fmtNum(v: number): string {
    return Number.isInteger(v) ? v.toFixed(1) : v.toString();
  }

  @Builder
  THead(t: string, w: number) {
    Text(t).width(w).fontSize(12).fontColor($r('app.color.table_head_text'))
      .fontWeight(FontWeight.Bold).textAlign(TextAlign.Center)
      .padding({ top: 6, bottom: 6 })
      .backgroundColor($r('app.color.table_head_bg'))
      .border({ width: 0.5, color: $r('app.color.box_border') })
  }

  /** 安卓风格数据单元格 */
  @Builder
  TData(t: string, w: number) {
    Text(t).width(w).fontSize(12).fontColor($r('app.color.text_main'))
      .textAlign(TextAlign.Center).maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .padding({ top: 6, bottom: 6 })
      .border({ width: 0.5, color: $r('app.color.box_border') })
  }

  build() {
    Column() {
      Row() {
        Text('< 返回').fontSize(16).fontColor('#ffffff').onClick(() => { if (!this.onBackPress()) { router.back(); } })
        Text(this.title()).fontSize(18).fontColor('#ffffff').layoutWeight(1).textAlign(TextAlign.Center)
        Text('　　').fontSize(16)
      }
      .width('100%').height(52).padding({ left: 12, right: 12 }).backgroundColor($r('app.color.primary'))

      Scroll() {
        Column() {
          if (this.billType === 'purchase') {
            SearchPicker({
              label: '*供应商：', value: this.supplier,
              labelWidth: 100,
              options: this.suppliers.map((o: Option): string => o.name),
              onRefresh: async (): Promise<string[]> => await this.refreshSuppliers(),
              onPick: (i: number) => {
                this.supplier = this.suppliers[i].name;
                this.supplierCode = this.suppliers[i].code;
              }
            })
          } else {
            SearchPicker({
              label: '*单据类型：', value: this.billTypeOpt,
              labelWidth: 100,
              options: this.docTypes.map((o: Option): string => o.name),
              onRefresh: async (): Promise<string[]> => await this.refreshDocTypes(),
              onPick: (i: number) => {
                this.billTypeOpt = this.docTypes[i].name;
                this.billTypeCode = this.docTypes[i].code;
              }
            })
          }

          // 安卓采购页：*仓库 选择框 与 [退货]勾选框 同一行并排
          Row() {
            Column() {
              SearchPicker({
                label: this.billType === 'purchase' ? '*仓库：' : '仓库：', value: this.storage,
                options: this.storages.map((o: Option): string => o.name),
                labelWidth: 66, fontSize: 14, rowHeight: 46,
                widthPercent: '100%', marginBottom: 0,
                onRefresh: async (): Promise<string[]> => await this.refreshStorages(),
                onPick: (i: number) => {
                  this.storage = this.storages[i].name;
                  this.storageCode = this.storages[i].code;
                  Store.setString(this.userCode() + 'HAWK_pur_storageCode', this.storageCode);
                  Store.setString(this.userCode() + 'HAWK_pur_storageName', this.storage);
                }
              })
            }.layoutWeight(1)
            if (this.billType === 'purchase') {
              Row() {
                Checkbox({ name: 'isReturn' })
                  .select(this.isReturn)
                  .selectedColor($r('app.color.primary'))
                  .width(20).height(20)
                  .onChange((v: boolean) => { this.isReturn = v; })
                Text('退货').fontSize(14).fontColor($r('app.color.text_main'))
              }
              .width(90).justifyContent(FlexAlign.Start)
            }
          }
          .width('94%').margin({ bottom: 10 })

          if (this.billType === 'purchase') {
            ScanInput({
              label: '库位：', placeholder: '请输入或扫码库位', value: $loc,
              labelWidth: 88,
              onScan: () => { this.scanField('loc'); },
              onSubmit: (v: string) => { this.scanField('loc', v); }
            })
            ScanInput({
              label: '采购单号：', placeholder: '请输入或扫码采购单号', value: $sourceNo,
              labelWidth: 100,
              onScan: () => { this.scanField('source'); },
              onSubmit: (v: string) => { this.scanField('source', v); }
            })
          } else {
            ScanInput({
              label: '分切单：', placeholder: '请输入或扫码分切单', value: $sourceNo,
              labelWidth: 88,
              onScan: () => { this.scanField('source'); },
              onSubmit: (v: string) => { this.scanField('source', v); }
            })
            ScanInput({
              label: '库位：', placeholder: '请输入或扫码库位', value: $loc,
              labelWidth: 88,
              onScan: () => { this.scanField('loc'); },
              onSubmit: (v: string) => { this.scanField('loc', v); }
            })
          }

          if (this.billType === 'cut') {
            Row() {
              Text('备注：').fontSize(15).fontColor($r('app.color.text_main')).width(88)
              TextInput({ placeholder: '备注（可选）', text: this.remark })
                .fontColor($r('app.color.text_main')).placeholderColor($r('app.color.text_hint'))
                .caretColor('#1677ff').backgroundColor($r('app.color.card_bg'))
                .layoutWeight(1).height(40).fontSize(15)
                .onChange((v: string) => { this.remark = v; })
            }
            .width('94%').height(52).padding({ left: 14, right: 14 })
            .backgroundColor($r('app.color.card_bg')).borderRadius(10).margin({ bottom: 10 })
          }

          ScanInput({
            label: '*条码：', placeholder: '请扫码条码', value: $barcode,
            inputId: 'ssBarcode', labelWidth: 88,
            onScan: () => { this.scanField('barcode'); },
            onSubmit: (v: string) => { this.scanField('barcode', v); }
          })

          // 安卓 activity_purchase_retutn / activity_cut_inventory：总箱数行(值框+保存/清空)、数量合计行(值框+暂存/删除行)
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
          .width('94%').height(42).margin({ top: 8, bottom: 4 })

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

          // 表格：对齐 Android 采购10列 / 分切8列
          Scroll() {
            Column() {
              Row() {
                this.THead('料号', 120)
                this.THead('数量', 56)
                this.THead('单位', 44)
                this.THead('批号', 120)
                this.THead('宽度', 52)
                this.THead('容量', 52)
                if (this.billType === 'purchase') {
                  this.THead('仓库', 80)
                  this.THead('库位', 80)
                }
                this.THead('备注', 100)
                this.THead('流水号', 150)
              }
              ForEach(this.items, (it: ScanItem, i: number) => {
                Row() {
                  this.TData(it.pn, 120)
                  this.TData(it.qty.toString(), 56)
                  this.TData(it.unit, 44)
                  this.TData(it.lotNo, 120)
                  this.TData(this.fmtNum(it.width), 52)
                  this.TData(this.fmtNum(it.cap), 52)
                  if (this.billType === 'purchase') {
                    this.TData(it.storage, 80)
                    this.TData(it.loc, 80)
                  }
                  this.TData(it.remark, 100)
                  this.TData(it.sn, 150)
                }
              }, (it: ScanItem, i: number) => i.toString() + it.sn)
            }
            .width(this.billType === 'purchase' ? 854 : 694)
          }
          .scrollable(ScrollDirection.Horizontal)
          .layoutWeight(1).width('94%').height(240)

          Row().height(8)
        }
        .width('100%')
      }
      .layoutWeight(1).scrollBar(BarState.Off)
    }
    .width('100%').height('100%').backgroundColor($r('app.color.page_bg'))
  }
}
