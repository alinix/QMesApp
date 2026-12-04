import { router } from '@kit.ArkUI';
import { promptAction } from '@kit.ArkUI';
import { Api, ApiResult, isOk } from '../common/Api';
import { Scanner } from '../common/Scanner';
import { ScanInput } from '../common/ScanInput';
import { SearchPicker } from '../common/SearchPicker';
import { Feedback } from '../common/Feedback';
import { LoadingDialog } from '../common/Loading';

/**
 * 设备保养页（对齐 Android DeviceCheckActivity）
 * basedata(FormPur, -89) -> 选择周期
 * /api/sys/machine       data=扫码原文 -> {machine, name}
 * /api/sys/machineitems  Data={Machine,ItemType}（大写 Data） -> 保养项目列表
 * /api/sys/savemachine   data={Machine,ItemType,Dtls} -> 保存
 */
interface WeekOption {
  name: string;
  id: number;
}

interface CheckItem {
  id: number;
  headId: number;
  itemType: number;
  sNo: string;
  itemCode: string;
  itemName: string;
  itemValue: string;
  specValue: string;
  min: number;
  max: number;
  remark: string;
  defaultValue: string;
}

@Entry
@Component
struct DeviceCheckPage {
  @State machine: string = '';
  @State deviceText: string = '';
  @State deviceName: string = '';
  @State deviceRemark: string = '';
  @State weeks: WeekOption[] = [];
  @State weekIdx: number = -1;
  @State items: CheckItem[] = [];
  @State scanning: boolean = false;
  @State saving: boolean = false;
  @State showEdit: boolean = false;
  @State editIdx: number = -1;
  @State editText: string = '';

  loadingController: CustomDialogController = new CustomDialogController({
    builder: LoadingDialog(),
    autoCancel: false,
    alignment: DialogAlignment.Center
  });

  async aboutToAppear(): Promise<void> {
    await this.loadWeeks();
  }

  async loadWeeks(): Promise<string[]> {
    const res: ApiResult = await Api.basedata('FormPur', -89);
    if (!isOk(res) || res.data === null) {
      return this.weeks.map((o: WeekOption): string => o.name);
    }
    const list = res.data as Array<Record<string, Object>>;
    this.weeks = [];
    for (const it of list) {
      this.weeks.push({ name: String(it['name'] ?? ''), id: Number(it['id'] ?? 0) });
    }
    return this.weeks.map((o: WeekOption): string => o.name);
  }

  async scanDevice(code?: string): Promise<void> {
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
    // /api/sys/machine data=扫码原文或手输设备编号
    this.loadingController.open();
    const res: ApiResult = await Api.machineScan('FormMachine', scanned);
    this.loadingController.close();
    if (!isOk(res) || res.data === null) {
      promptAction.showToast({ message: res.msg.length > 0 ? res.msg : '设备解析失败' });
      Feedback.error();
      return;
    }
    const o = res.data as Record<string, Object>;
    this.deviceText = ''; // Android: qr_deviceSNEt.setTextCt("", false)，machine 存 Hint
    this.machine = String(o['machine'] ?? scanned);
    this.deviceName = String(o['name'] ?? '');
    if (this.weekIdx >= 0) {
      await this.loadItems();
    }
    promptAction.showToast({ message: '设备识别成功：' + this.deviceName });
  }

  async loadItems(): Promise<void> {
    if (this.machine.length === 0 || this.weekIdx < 0) {
      return;
    }
    this.loadingController.open();
    const res: ApiResult = await Api.machineItems('FormMachine', this.machine, this.weeks[this.weekIdx].id);
    this.loadingController.close();
    if (!isOk(res) || res.data === null) {
      promptAction.showToast({ message: res.msg.length > 0 ? res.msg : '获取保养项目失败' });
      Feedback.error();
      return;
    }
    const list = res.data as Array<Record<string, Object>>;
    this.items = [];
    for (const it of list) {
      this.items.push({
        id: Number(it['id'] ?? 0),
        headId: Number(it['headId'] ?? 0),
        itemType: Number(it['itemType'] ?? 0),
        sNo: String(it['sNo'] ?? ''),
        itemCode: String(it['itemCode'] ?? ''),
        itemName: String(it['itemName'] ?? ''),
        itemValue: String(it['itemValue'] ?? ''),
        specValue: String(it['specValue'] ?? ''),
        min: Number(it['min'] ?? 0),
        max: Number(it['max'] ?? 0),
        remark: String(it['remark'] ?? ''),
        defaultValue: String(it['defaultValue'] ?? '')
      });
    }
  }

  pickWeek(): void {
    if (this.weeks.length === 0) {
      promptAction.showToast({ message: '暂无周期数据' });
      return;
    }
    const shown: WeekOption[] = this.weeks.slice(0, 5);
    const buttons: [promptAction.Button, promptAction.Button?, promptAction.Button?, promptAction.Button?, promptAction.Button?] = [
      { text: shown[0].name, color: '#1677ff' },
      shown.length > 1 ? { text: shown[1].name, color: '#1677ff' } : undefined,
      shown.length > 2 ? { text: shown[2].name, color: '#1677ff' } : undefined,
      shown.length > 3 ? { text: shown[3].name, color: '#1677ff' } : undefined,
      shown.length > 4 ? { text: shown[4].name, color: '#1677ff' } : undefined
    ];
    promptAction.showActionMenu({ title: '选择周期', buttons: buttons }).then((r: promptAction.ActionMenuSuccessResponse) => {
      if (r.index >= 0 && r.index < Math.min(this.weeks.length, 5)) {
        this.weekIdx = r.index;
        this.items = [];
        if (this.machine.length > 0) {
          this.loadItems();
        }
      }
    });
  }

  /** 点击记录值弹输入框（对齐 Android InputDialog 修改 itemValue） */
  editValue(idx: number): void {
    if (idx < 0 || idx >= this.items.length) {
      return;
    }
    this.editIdx = idx;
    this.editText = this.items[idx].itemValue;
    this.showEdit = true;
  }

  /** 确定修改：把输入值写回对应项目（对齐 Android callback.finish(true, inputContent)） */
  confirmEdit(): void {
    if (this.editIdx < 0 || this.editIdx >= this.items.length) {
      this.showEdit = false;
      return;
    }
    const old: CheckItem = this.items[this.editIdx];
    const updated: CheckItem = {
      id: old.id, headId: old.headId, itemType: old.itemType, sNo: old.sNo,
      itemCode: old.itemCode,
      itemName: old.itemName,
      itemValue: this.editText,
      specValue: old.specValue,
      min: old.min,
      max: old.max,
      remark: old.remark, defaultValue: old.defaultValue
    };
    this.items.splice(this.editIdx, 1, updated);
    this.showEdit = false;
    promptAction.showToast({ message: '记录值已更新' });
  }

  /** 输入弹窗 UI（半透明遮罩 + 居中卡片，跟随深浅色） */
  @Builder
  EditValueDialog() {
    Column() {
      Column() {
        Text('修改第' + (this.editIdx + 1) + '行记录值')
          .fontSize(18).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_main'))
          .margin({ bottom: 6 })
        if (this.editIdx >= 0 && this.editIdx < this.items.length) {
          Text(this.items[this.editIdx].itemName)
            .fontSize(15).fontColor($r('app.color.text_sub'))
            .margin({ bottom: 10 })
          Text('规格 ' + this.items[this.editIdx].specValue +
            '　下限 ' + this.items[this.editIdx].min.toString() +
            '　上限 ' + this.items[this.editIdx].max.toString())
            .fontSize(12).fontColor($r('app.color.text_hint'))
            .margin({ bottom: 4 })
          if (this.items[this.editIdx].remark.length > 0) {
            Text('备注：' + this.items[this.editIdx].remark)
              .fontSize(12).fontColor($r('app.color.text_hint'))
              .margin({ bottom: 10 })
          }
        }
        TextInput({ text: this.editText, placeholder: '请输入记录值' })
          .fontSize(16)
          .fontColor($r('app.color.text_main'))
          .placeholderColor($r('app.color.text_hint'))
          .caretColor('#1677ff')
          .backgroundColor($r('app.color.page_bg'))
          .textAlign(TextAlign.Center)
          .width('100%').height(46)
          .onChange((v: string) => { this.editText = v; })
        Row() {
          Button('取消')
            .fontSize(15).layoutWeight(1).height(42)
            .backgroundColor($r('app.color.primary_container'))
            .fontColor($r('app.color.text_main'))
            .margin({ right: 8 })
            .onClick(() => { this.showEdit = false; })
          Button('确定')
            .fontSize(15).layoutWeight(1).height(42)
            .backgroundColor($r('app.color.primary'))
            .fontColor('#ffffff')
            .onClick(() => { this.confirmEdit(); })
        }
        .width('100%').margin({ top: 16 })
      }
      .width('86%')
      .padding(20)
      .backgroundColor($r('app.color.card_bg'))
      .borderRadius(16)
      .onClick(() => { /* 拦截冒泡，点卡片内部不关闭 */ })
    }
    .width('100%').height('100%')
    .backgroundColor('#99000000')
    .justifyContent(FlexAlign.Center)
    .position({ x: 0, y: 0 })
    .zIndex(100)
    .onClick(() => { this.showEdit = false; })
  }

  /** 清空（对齐 Android tv_clearing） */
  clearAll(): void {
    this.deviceText = '';
    this.machine = '';
    this.deviceName = '';
    this.deviceRemark = '';
    this.weekIdx = -1;
    this.items = [];
    promptAction.showToast({ message: '已清空' });
  }

  async submit(): Promise<void> {
    if (this.items.length === 0) {
      promptAction.showToast({ message: '暂无数据，保存无效！' });
      Feedback.error();
      return;
    }
    if (this.machine.length === 0) {
      promptAction.showToast({ message: '请扫描设备编号!' });
      Feedback.error();
      return;
    }
    if (this.weekIdx < 0) {
      promptAction.showToast({ message: '请先选择周期!' });
      Feedback.error();
      return;
    }
    if (this.saving) {
      return;
    }
    this.saving = true;
    const dtls: Array<Record<string, Object>> = [];
    for (const it of this.items) {
      // Android DeviceCheckBean 完整 12 字段，缺字段服务端可能解析失败
      dtls.push({
        'id': it.id, 'headId': it.headId, 'itemType': it.itemType, 'sNo': it.sNo,
        'itemCode': it.itemCode, 'itemName': it.itemName, 'itemValue': it.itemValue,
        'specValue': it.specValue, 'min': it.min, 'max': it.max,
        'remark': it.remark, 'defaultValue': it.defaultValue
      });
    }
    const data: Record<string, Object> = {
      'Machine': this.machine,
      'ItemType': this.weeks[this.weekIdx].id,
      'Dtls': dtls
    };
    this.loadingController.open();
    const res: ApiResult = await Api.saveMachine('FormMachine', data);
    this.loadingController.close();
    this.saving = false;
    promptAction.showToast({ message: isOk(res) ? (res.msg.length > 0 ? res.msg : '保存成功！') : res.msg });
    if (!isOk(res)) {
      Feedback.error();
    } else {
      // 对齐 Android saveQrCodeSuccess → clearView(false)：清设备编号/名称/备注/列表，保留周期
      this.deviceText = '';
      this.machine = '';
      this.deviceName = '';
      this.deviceRemark = '';
      this.items = [];
    }
  }

  /** 安卓风格表头单元格（灰底深字加粗） */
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
        Text('< 返回').fontSize(16).fontColor('#ffffff').onClick(() => { router.back(); })
        Text('设备保养').fontSize(18).fontColor('#ffffff').layoutWeight(1).textAlign(TextAlign.Center)
        Text('　　').fontSize(16)
      }
      .width('100%').height(52).padding({ left: 16, right: 16 }).backgroundColor($r('app.color.primary'))

      Scroll() {
        Column() {
          ScanInput({
            label: '*设备编号：',
            labelWidth: 100,
            placeholder: this.machine.length > 0
              ? (this.deviceName.length > 0 ? this.deviceName + ' (' + this.machine + ')' : this.machine)
              : '请扫描设备编号',
            value: $deviceText,
            onScan: () => { this.scanDevice(); },
            onSubmit: (v: string) => { this.scanDevice(v); }
          })

          // 安卓 activity_device_check.xml：设备名称独立值框行
          Row() {
            Text('设备名称：').fontSize(15).fontColor($r('app.color.text_main')).width(100)
            Text(this.deviceName)
              .fontSize(15).fontColor($r('app.color.text_main'))
              .layoutWeight(1).height(40).padding({ left: 10, right: 10 })
              .backgroundColor($r('app.color.card_bg')).borderRadius(4)
              .border({ width: 1, color: $r('app.color.box_border') })
          }
          .width('94%').height(52).padding({ left: 14, right: 14 }).margin({ bottom: 10 })

          SearchPicker({
            label: '*周期：',
            labelWidth: 100,
            value: this.weekIdx >= 0 ? this.weeks[this.weekIdx].name : '',
            placeholder: '请选择周期',
            options: this.weeks.map((o: WeekOption): string => o.name),
            onRefresh: async (): Promise<string[]> => await this.loadWeeks(),
            onPick: (i: number) => {
              this.weekIdx = i;
              this.loadItems();
            }
          })

          // 安卓 activity_device_check.xml：备注输入行
          Row() {
            Text('备注：').fontSize(15).fontColor($r('app.color.text_main')).width(100)
            TextInput({ placeholder: '请输入备注', text: this.deviceRemark })
              .fontColor($r('app.color.text_main')).placeholderColor($r('app.color.text_hint'))
              .caretColor('#1677ff').backgroundColor($r('app.color.card_bg'))
              .layoutWeight(1).height(40).fontSize(15)
              .onChange((v: string) => { this.deviceRemark = v; })
          }
          .width('94%').height(52).padding({ left: 14, right: 14 })
          .backgroundColor($r('app.color.card_bg')).borderRadius(10).margin({ bottom: 10 })

          // 安卓 activity_device_check.xml：保存/清空按钮在表格之前
          Row() {
            Text(this.saving ? '提交中...' : '保存').fontSize(14).fontColor($r('app.color.btn_text'))
              .backgroundColor($r('app.color.btn_blue')).borderRadius(2)
              .padding({ left: 30, right: 30, top: 6, bottom: 6 })
              .margin({ right: 16 })
              .onClick(() => { this.submit(); })
            Text('清空').fontSize(14).fontColor($r('app.color.btn_text'))
              .backgroundColor($r('app.color.btn_blue')).borderRadius(2)
              .padding({ left: 30, right: 30, top: 6, bottom: 6 })
              .onClick(() => { this.clearAll(); })
          }
          .width('94%').justifyContent(FlexAlign.Start).margin({ top: 8, bottom: 8 })

          if (this.items.length === 0) {
            Text('扫描设备并选择周期后显示保养项目')
              .fontSize(13).fontColor($r('app.color.text_hint')).margin({ top: 40 })
          } else {
            // 表格：对齐 Android DeviceCheckActivity 7 列（记录值/项目/排序/规格值/下限/上限/备注）
            Scroll() {
              Column() {
                Row() {
                  this.THead('记录值', 80)
                  this.THead('项目', 130)
                  this.THead('排序', 50)
                  this.THead('规格值', 80)
                  this.THead('下限', 56)
                  this.THead('上限', 56)
                  this.THead('备注', 110)
                }
                ForEach(this.items, (it: CheckItem, i: number) => {
                  Row() {
                    Text(it.itemValue.length > 0 ? it.itemValue : '填写')
                      .width(80).fontSize(12)
                      .fontColor(it.itemValue.length > 0 ? $r('app.color.primary') : $r('app.color.text_hint'))
                      .textAlign(TextAlign.Center).padding({ top: 6, bottom: 6 })
                      .border({ width: 0.5, color: $r('app.color.box_border') })
                      .onClick(() => { this.editValue(i); })
                    this.TData(it.itemName, 130)
                    this.TData(it.sNo.toString(), 50)
                    this.TData(it.specValue, 80)
                    this.TData(it.min.toString(), 56)
                    this.TData(it.max.toString(), 56)
                    this.TData(it.remark, 110)
                  }
                }, (it: CheckItem, i: number) => it.itemCode + it.id.toString())
              }
              .width(562)
            }
            .scrollable(ScrollDirection.Horizontal)
            .width('94%')
          }
        }
        .width('100%')
      }
      .layoutWeight(1).scrollBar(BarState.Off)

      if (this.showEdit) {
        this.EditValueDialog()
      }
    }
    .width('100%').height('100%').backgroundColor($r('app.color.page_bg'))
  }
}
