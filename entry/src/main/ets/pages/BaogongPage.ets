import { router, promptAction } from '@kit.ArkUI';
import { Api, ApiResult, isOk } from '../common/Api';
import { Scanner } from '../common/Scanner';
import { ScanInput } from '../common/ScanInput';
import { SearchPicker } from '../common/SearchPicker';
import { Feedback } from '../common/Feedback';
import { LoadingDialog } from '../common/Loading';

/**
 * 报工页（逐行对齐 Android BaogongActivity + activity_baogong.xml）
 * formName 全部 FormCheck，billType 固定 M0021，billTypeName=报工
 * basedata codes: -1工序 / -83,-82,-81不良项目 / -86作业员 / -85机修 / -87机台 / -84品管
 * 布局与安卓一致：两列并排（作业员+机台、品管+机修、良品数+不良总数、正箔长+周期），
 * 不良项+不良数同一行，底部 保存 / 清空 两个按钮。
 *
 * 注意：所有控件必须在 build() 内直接内联，不用 @Builder 传值包装。
 * ArkUI @Builder 基本类型参数按值传递，状态变化不会刷新内部 UI，
 * 会导致下拉选了不显示、输入框回退（历史 bug：只有工序能用）。
 */
interface Option {
  name: string;
  code: string;
  typeCode: string;
}

@Entry
@Component
struct BaogongPage {
  @State processIdx: number = -1;
  @State machineIdx: number = -1;
  @State workerIdx: number = -1;
  @State qcIdx: number = -1;
  @State machanicIdx: number = -1;
  @State reason1Idx: number = -1;
  @State reason2Idx: number = -1;
  @State reason3Idx: number = -1;

  @State processes: Option[] = [];
  @State machines: Option[] = [];
  @State workers: Option[] = [];
  @State qcs: Option[] = [];
  @State machanics: Option[] = [];
  @State reasons1: Option[] = [];
  @State reasons2: Option[] = [];
  @State reasons3: Option[] = [];

  // 未经工序过滤的原始列表（Android filterDataByTypeCode 每次都基于原始数据重排）
  @State rawMachines: Option[] = [];
  @State rawWorkers: Option[] = [];
  @State rawQcs: Option[] = [];
  @State rawMachanics: Option[] = [];
  @State rawReasons1: Option[] = [];
  @State rawReasons2: Option[] = [];
  @State rawReasons3: Option[] = [];

  @State goodQty: string = '';
  @State badQty: string = '';
  @State badQty1: string = '';
  @State badQty2: string = '';
  @State badQty3: string = '';
  @State sourceNo: string = '';
  @State dateCode: string = '';
  @State foilLength: string = '';
  @State foilPieceQty: string = '';
  @State times: string = '1';
  @State remark: string = '';
  @State isRework: boolean = false;
  @State saving: boolean = false;

  loadingController: CustomDialogController = new CustomDialogController({
    builder: LoadingDialog(),
    autoCancel: false,
    alignment: DialogAlignment.Center
  });

  async aboutToAppear(): Promise<void> {
    // 并行加载 8 组基础数据：串行 await 时任意一组异常会中断后续全部加载，
    // 造成「工序有数据、其他全空」。load() 内部已兜底返回空数组，Promise.all 不会 reject。
    const lists: Option[][] = await Promise.all([
      this.load(-1), this.load(-87), this.load(-86), this.load(-84),
      this.load(-85), this.load(-83), this.load(-82), this.load(-81)
    ]);
    this.processes = lists[0];
    this.rawMachines = lists[1];
    this.rawWorkers = lists[2];
    this.rawQcs = lists[3];
    this.rawMachanics = lists[4];
    this.rawReasons1 = lists[5];
    this.rawReasons2 = lists[6];
    this.rawReasons3 = lists[7];
    this.applyProcessFilter();
  }

  async load(code: number): Promise<Option[]> {
    try {
      const res: ApiResult = await Api.basedata('FormCheck', code);
      if (!isOk(res) || res.data === null) {
        return [];
      }
      const list = res.data as Array<Record<string, Object>>;
      const out: Option[] = [];
      for (const it of list) {
        out.push({
          name: String(it['name'] ?? ''),
          code: String(it['code'] ?? ''),
          typeCode: String(it['typeCode'] ?? '')
        });
      }
      return out;
    } catch (e) {
      return [];
    }
  }

  /** 对齐安卓：点击某个下拉时按需重新请求该组数据，返回选项文本数组供弹窗展示 */
  async refreshList(code: number): Promise<string[]> {
    const list: Option[] = await this.load(code);
    if (code === -1) {
      this.processes = list;
      return this.processes.map((o: Option): string => o.name);
    } else if (code === -87) {
      this.rawMachines = list; this.machines = this.reorder(list, -87);
      return this.machines.map((o: Option): string => o.name);
    } else if (code === -86) {
      this.rawWorkers = list; this.workers = this.reorder(list, -86);
      return this.workers.map((o: Option): string => o.name);
    } else if (code === -84) {
      this.rawQcs = list; this.qcs = this.reorder(list, -84);
      return this.qcs.map((o: Option): string => o.name);
    } else if (code === -85) {
      this.rawMachanics = list; this.machanics = this.reorder(list, -85);
      return this.machanics.map((o: Option): string => o.name);
    } else if (code === -83) {
      this.rawReasons1 = list; this.reasons1 = this.reorder(list, -83);
      return this.reasons1.map((o: Option): string => o.name);
    } else if (code === -82) {
      this.rawReasons2 = list; this.reasons2 = this.reorder(list, -82);
      return this.reasons2.map((o: Option): string => o.name);
    } else if (code === -81) {
      this.rawReasons3 = list; this.reasons3 = this.reorder(list, -81);
      return this.reasons3.map((o: Option): string => o.name);
    }
    return [];
  }

  /** Android BaogongActivity.filterDataByTypeCode：按当前工序 code 把匹配项排到前面 */
  procCode(): string {
    return this.processIdx >= 0 && this.processIdx < this.processes.length ? this.processes[this.processIdx].code : '';
  }

  isMatched(proc: string, code: number, p: string): boolean {
    if (code === -83 || code === -82 || code === -81) {
      if (proc === 'P010') { return p === 'P17'; }
      if (proc === 'P030') { return p === 'P20'; }
      if (proc === 'P090') { return p === 'P21'; }
      if (proc === 'P050' || proc === 'P110') { return p === 'P65'; }
      if (proc === 'P200' || proc === 'P060') { return p === 'P99'; }
      return true;
    }
    if ((proc === 'P101' || proc === 'P110' || proc === 'P050') && (code === -86 || code === -85 || code === -84)) {
      return p === 'P050' || p === 'P101' || p === 'P110';
    }
    if ((proc === 'P101' || proc === 'P110') && code === -87) {
      return p === 'P101' || p === 'P110';
    }
    if ((proc === 'P030' || proc === 'P090') && (code === -85 || code === -84)) {
      return p === 'P030' || p === 'P090';
    }
    return proc === p;
  }

  reorder(list: Option[], code: number): Option[] {
    const proc: string = this.procCode();
    if (proc.length === 0) {
      return list;
    }
    const matched: Option[] = [];
    const unmatched: Option[] = [];
    for (const it of list) {
      if (this.isMatched(proc, code, it.typeCode)) {
        matched.push(it);
      } else {
        unmatched.push(it);
      }
    }
    const out: Option[] = [];
    for (const it of matched) { out.push(it); }
    if (code !== -87 && code !== -83 && code !== -82 && code !== -81) {
      for (const it of unmatched) { out.push(it); }
    }
    if (out.length === 0) {
      for (const it of unmatched) { out.push(it); }
    }
    return out;
  }

  /** 切换工序后清空关联字段（Android clearRelatedFields） */
  clearRelatedFields(): void {
    this.workerIdx = -1;
    this.qcIdx = -1;
    this.machanicIdx = -1;
    this.machineIdx = -1;
  }

  applyProcessFilter(): void {
    this.machines = this.reorder(this.rawMachines, -87);
    this.workers = this.reorder(this.rawWorkers, -86);
    this.qcs = this.reorder(this.rawQcs, -84);
    this.machanics = this.reorder(this.rawMachanics, -85);
    this.reasons1 = this.reorder(this.rawReasons1, -83);
    this.reasons2 = this.reorder(this.rawReasons2, -82);
    this.reasons3 = this.reorder(this.rawReasons3, -81);
  }

  picked(opts: Option[], idx: number): string {
    if (idx >= 0 && idx < opts.length) {
      return opts[idx].name;
    }
    return '请选择';
  }

  /** 流转单号录入（Android BaogongActivity etId=1）：相机扫码或 PDA 键盘输入，不触发接口 */
  async scanSourceNo(code?: string): Promise<void> {
    let scanned: string = code ?? '';
    if (scanned.length === 0) {
      try {
        scanned = await Scanner.start(getContext(this));
      } catch (e) {
        promptAction.showToast({ message: '请允许访问摄像头后重试' });
        return;
      }
    }
    if (scanned.length === 0) {
      return;
    }
    this.sourceNo = scanned;
    // 对齐 Android BaogongActivity:578-584：500ms 后聚焦良品数
    setTimeout((): void => { focusControl.requestFocus('bgGoodQty'); }, 500);
  }

  /** Android clearView(true)：清空界面恢复初始状态 */
  clearAll(): void {
    this.sourceNo = '';
    this.goodQty = '';
    this.badQty = '';
    this.badQty1 = '';
    this.badQty2 = '';
    this.badQty3 = '';
    this.reason1Idx = -1;
    this.reason2Idx = -1;
    this.reason3Idx = -1;
    this.dateCode = '';
    this.foilLength = '';
    this.foilPieceQty = '';
    this.times = '1';
    this.remark = '';
    this.isRework = false;
    this.machineIdx = -1;
    promptAction.showToast({ message: '已清空' });
  }

  async submit(): Promise<void> {
    // Android BaogongActivity 保存前五重校验
    const proc: string = this.picked(this.processes, this.processIdx);
    if (proc === '请选择') {
      promptAction.showToast({ message: '请选择工序!' });
      return;
    }
    if (this.picked(this.workers, this.workerIdx) === '请选择') {
      promptAction.showToast({ message: '请选择作业员!' });
      return;
    }
    if (proc !== '包装' && proc !== '外观' && proc !== '清洗' && this.machineIdx < 0) {
      promptAction.showToast({ message: proc + '工序需要选择机台!' });
      return;
    }
    if (proc === '钉卷' && (this.foilLength.length === 0 || Number(this.foilLength) === 0)) {
      promptAction.showToast({ message: '请输入正箔长度!' });
      return;
    }
    if (Number(this.foilPieceQty || '0') < 0) {
      promptAction.showToast({ message: '一片箔的数量不能小于0!' });
      return;
    }
    // 对齐 Android BaogongActivity:500-509：良品数空按 0 解析，无必填/大于0校验
    if (this.saving) {
      return;
    }
    this.saving = true;
    const badQty: number = Number(this.badQty || '0');
    const data: Record<string, Object> = {
      'goodQty': Number(this.goodQty || '0'),
      'badQty': badQty,
      'badQty1': Number(this.badQty1 || '0'),
      'badQty2': Number(this.badQty2 || '0'),
      'badQty3': Number(this.badQty3 || '0'),
      'badReason1': this.picked(this.reasons1, this.reason1Idx) === '请选择' ? '' : this.picked(this.reasons1, this.reason1Idx),
      'badReason2': this.picked(this.reasons2, this.reason2Idx) === '请选择' ? '' : this.picked(this.reasons2, this.reason2Idx),
      'badReason3': this.picked(this.reasons3, this.reason3Idx) === '请选择' ? '' : this.picked(this.reasons3, this.reason3Idx),
      'billType': 'M0021',
      'sourceNo': this.sourceNo,
      'ProcessCode': proc,
      'machine': this.machineIdx >= 0 ? this.machines[this.machineIdx].code : '',
      'worker': this.workerIdx >= 0 ? this.workers[this.workerIdx].name : '',
      'qc': this.qcIdx >= 0 ? this.qcs[this.qcIdx].name : '',
      'machanic': this.machanicIdx >= 0 ? this.machanics[this.machanicIdx].name : '',
      'dateCode': this.dateCode,
      'foilLength': Number(this.foilLength || '0'),
      'foilPieceQty': Number(this.foilPieceQty || '0'),
      'times': Number(this.times || '1'),
      'remark': this.remark,
      'IsRework': this.isRework,
      'Labels': []
    };
    this.loadingController.open();
    const res: ApiResult = await Api.stockSaveScan('FormCheck', data);
    this.loadingController.close();
    this.saving = false;
    if (isOk(res)) {
      promptAction.showToast({ message: res.msg.length > 0 ? res.msg : '保存成功！' });
      this.clearAll();
    } else {
      promptAction.showToast({ message: res.msg.length > 0 ? res.msg : '保存失败' });
      Feedback.error();
    }
  }

  build() {
    Column() {
      Row() {
        Text('< 返回').fontSize(16).fontColor('#ffffff').onClick(() => { router.back(); })
        Text('报工').fontSize(18).fontColor('#ffffff').layoutWeight(1).textAlign(TextAlign.Center)
        Text('　　').fontSize(16)
      }
      .width('100%').height(52).padding({ left: 16, right: 16 }).backgroundColor($r('app.color.primary'))

      Scroll() {
        Column() {
          // 流传单号（对齐安卓 android:text="流传单号"，蓝色标签）
          ScanInput({
            label: '流传单号', placeholder: '', value: $sourceNo,
            labelWidth: 78, fontSize: 13, labelColor: $r('app.color.primary'),
            onScan: () => { this.scanSourceNo(); },
            onSubmit: (v: string) => { this.scanSourceNo(v); }
          })

          // 工序（独占一行，蓝色标签）
          SearchPicker({
            label: '工序',
            labelColor: $r('app.color.primary'),
            value: this.picked(this.processes, this.processIdx) === '请选择' ? '' : this.picked(this.processes, this.processIdx),
            options: this.processes.map((o: Option): string => o.name),
            labelWidth: 78, fontSize: 13, rowHeight: 42,
            onRefresh: async (): Promise<string[]> => await this.refreshList(-1),
            onPick: (i: number) => {
              if (i !== this.processIdx) {
                this.processIdx = i;
                this.clearRelatedFields();
                this.applyProcessFilter();
              }
            }
          })

          // 作业员（蓝） | 机台（黑）
          Row() {
            Column() {
              SearchPicker({
                label: '作业员', labelColor: $r('app.color.primary'),
                value: this.picked(this.workers, this.workerIdx) === '请选择' ? '' : this.picked(this.workers, this.workerIdx),
                options: this.workers.map((o: Option): string => o.name),
                labelWidth: 58, fontSize: 13, rowHeight: 42,
                widthPercent: '100%', marginBottom: 0,
                onRefresh: async (): Promise<string[]> => await this.refreshList(-86),
                onPick: (i: number) => { this.workerIdx = i; }
              })
            }.layoutWeight(1)
            Column() {
              SearchPicker({
                label: '机台', labelColor: $r('app.color.text_main'),
                value: this.picked(this.machines, this.machineIdx) === '请选择' ? '' : this.picked(this.machines, this.machineIdx),
                options: this.machines.map((o: Option): string => o.name),
                labelWidth: 58, fontSize: 13, rowHeight: 42,
                widthPercent: '100%', marginBottom: 0,
                onRefresh: async (): Promise<string[]> => await this.refreshList(-87),
                onPick: (i: number) => { this.machineIdx = i; }
              })
            }.layoutWeight(1)
          }
          .width('94%').margin({ bottom: 8 })

          // 品管 | 机修
          Row() {
            Column() {
              SearchPicker({
                label: '品管', labelColor: $r('app.color.text_main'),
                value: this.picked(this.qcs, this.qcIdx) === '请选择' ? '' : this.picked(this.qcs, this.qcIdx),
                options: this.qcs.map((o: Option): string => o.name),
                labelWidth: 58, fontSize: 13, rowHeight: 42,
                widthPercent: '100%', marginBottom: 0,
                onRefresh: async (): Promise<string[]> => await this.refreshList(-84),
                onPick: (i: number) => { this.qcIdx = i; }
              })
            }.layoutWeight(1)
            Column() {
              SearchPicker({
                label: '机修', labelColor: $r('app.color.text_main'),
                value: this.picked(this.machanics, this.machanicIdx) === '请选择' ? '' : this.picked(this.machanics, this.machanicIdx),
                options: this.machanics.map((o: Option): string => o.name),
                labelWidth: 58, fontSize: 13, rowHeight: 42,
                widthPercent: '100%', marginBottom: 0,
                onRefresh: async (): Promise<string[]> => await this.refreshList(-85),
                onPick: (i: number) => { this.machanicIdx = i; }
              })
            }.layoutWeight(1)
          }
          .width('94%').margin({ bottom: 8 })

          // 良品数（蓝） | 不良总数（黑）
          Row() {
            Column() {
              Row() {
                Text('良品数').fontSize(13).fontColor($r('app.color.primary')).width(58)
                TextInput({ placeholder: '', text: this.goodQty })
                  .id('bgGoodQty')
                  .fontColor($r('app.color.text_main')).placeholderColor($r('app.color.text_hint'))
                  .caretColor('#1677ff').backgroundColor($r('app.color.card_bg'))
                  .fontSize(13).height(40).layoutWeight(1)
                  .padding({ left: 8, right: 8 })
                  .onChange((v: string) => { this.goodQty = v.replace(/[^0-9.]/g, ''); })
              }
              .width('100%').height(42).padding({ left: 10, right: 10 })
              .backgroundColor($r('app.color.card_bg')).borderRadius(10)
            }.layoutWeight(1)
            Column() {
              Row() {
                Text(' 不良总数').fontSize(13).fontColor($r('app.color.text_main')).width(58)
                TextInput({ placeholder: '', text: this.badQty })
                  .fontColor($r('app.color.text_main')).placeholderColor($r('app.color.text_hint'))
                  .caretColor('#1677ff').backgroundColor($r('app.color.card_bg'))
                  .fontSize(13).height(40).layoutWeight(1)
                  .padding({ left: 8, right: 8 })
                  .onChange((v: string) => { this.badQty = v.replace(/[^0-9.]/g, ''); })
              }
              .width('100%').height(42).padding({ left: 10, right: 10 })
              .backgroundColor($r('app.color.card_bg')).borderRadius(10)
            }.layoutWeight(1)
          }
          .width('94%').margin({ bottom: 8 })

          // 不良项1 + 不良数1
          Row() {
            Column() {
              SearchPicker({
                label: '不良项1', labelColor: $r('app.color.text_main'),
                value: this.picked(this.reasons1, this.reason1Idx) === '请选择' ? '' : this.picked(this.reasons1, this.reason1Idx),
                options: this.reasons1.map((o: Option): string => o.name),
                labelWidth: 58, fontSize: 13, rowHeight: 42,
                widthPercent: '100%', marginBottom: 0,
                onRefresh: async (): Promise<string[]> => await this.refreshList(-83),
                onPick: (i: number) => { this.reason1Idx = i; }
              })
            }.layoutWeight(6)
            Column() {
              Row() {
                TextInput({ placeholder: '不良数1', text: this.badQty1 })
                  .fontColor($r('app.color.text_main')).placeholderColor($r('app.color.text_hint'))
                  .caretColor('#1677ff').backgroundColor($r('app.color.card_bg'))
                  .fontSize(13).height(40).layoutWeight(1)
                  .padding({ left: 8, right: 8 })
                  .onChange((v: string) => { this.badQty1 = v.replace(/[^0-9.]/g, ''); })
              }
              .width('100%').height(42).padding({ left: 10, right: 10 })
              .backgroundColor($r('app.color.card_bg')).borderRadius(10)
            }.layoutWeight(4)
          }
          .width('94%').margin({ bottom: 8 })

          // 不良项2 + 不良数2
          Row() {
            Column() {
              SearchPicker({
                label: '不良项2', labelColor: $r('app.color.text_main'),
                value: this.picked(this.reasons2, this.reason2Idx) === '请选择' ? '' : this.picked(this.reasons2, this.reason2Idx),
                options: this.reasons2.map((o: Option): string => o.name),
                labelWidth: 58, fontSize: 13, rowHeight: 42,
                widthPercent: '100%', marginBottom: 0,
                onRefresh: async (): Promise<string[]> => await this.refreshList(-82),
                onPick: (i: number) => { this.reason2Idx = i; }
              })
            }.layoutWeight(6)
            Column() {
              Row() {
                TextInput({ placeholder: '不良数2', text: this.badQty2 })
                  .fontColor($r('app.color.text_main')).placeholderColor($r('app.color.text_hint'))
                  .caretColor('#1677ff').backgroundColor($r('app.color.card_bg'))
                  .fontSize(13).height(40).layoutWeight(1)
                  .padding({ left: 8, right: 8 })
                  .onChange((v: string) => { this.badQty2 = v.replace(/[^0-9.]/g, ''); })
              }
              .width('100%').height(42).padding({ left: 10, right: 10 })
              .backgroundColor($r('app.color.card_bg')).borderRadius(10)
            }.layoutWeight(4)
          }
          .width('94%').margin({ bottom: 8 })

          // 不良项3 + 不良数3
          Row() {
            Column() {
              SearchPicker({
                label: '不良项3', labelColor: $r('app.color.text_main'),
                value: this.picked(this.reasons3, this.reason3Idx) === '请选择' ? '' : this.picked(this.reasons3, this.reason3Idx),
                options: this.reasons3.map((o: Option): string => o.name),
                labelWidth: 58, fontSize: 13, rowHeight: 42,
                widthPercent: '100%', marginBottom: 0,
                onRefresh: async (): Promise<string[]> => await this.refreshList(-81),
                onPick: (i: number) => { this.reason3Idx = i; }
              })
            }.layoutWeight(6)
            Column() {
              Row() {
                TextInput({ placeholder: '不良数3', text: this.badQty3 })
                  .fontColor($r('app.color.text_main')).placeholderColor($r('app.color.text_hint'))
                  .caretColor('#1677ff').backgroundColor($r('app.color.card_bg'))
                  .fontSize(13).height(40).layoutWeight(1)
                  .padding({ left: 8, right: 8 })
                  .onChange((v: string) => { this.badQty3 = v.replace(/[^0-9.]/g, ''); })
              }
              .width('100%').height(42).padding({ left: 10, right: 10 })
              .backgroundColor($r('app.color.card_bg')).borderRadius(10)
            }.layoutWeight(4)
          }
          .width('94%').margin({ bottom: 8 })

          // 正箔长 | 周期
          Row() {
            Column() {
              Row() {
                Text('正箔长').fontSize(13).fontColor($r('app.color.text_main')).width(58)
                TextInput({ placeholder: '', text: this.foilLength })
                  .fontColor($r('app.color.text_main')).placeholderColor($r('app.color.text_hint'))
                  .caretColor('#1677ff').backgroundColor($r('app.color.card_bg'))
                  .fontSize(13).height(40).layoutWeight(1)
                  .padding({ left: 8, right: 8 })
                  .onChange((v: string) => { this.foilLength = v.replace(/[^0-9.]/g, ''); })
              }
              .width('100%').height(42).padding({ left: 10, right: 10 })
              .backgroundColor($r('app.color.card_bg')).borderRadius(10)
            }.layoutWeight(1)
            Column() {
              Row() {
                Text('周期').fontSize(13).fontColor($r('app.color.text_main')).width(58)
                TextInput({ placeholder: '', text: this.dateCode })
                  .fontColor($r('app.color.text_main')).placeholderColor($r('app.color.text_hint'))
                  .caretColor('#1677ff').backgroundColor($r('app.color.card_bg'))
                  .fontSize(13).height(40).layoutWeight(1)
                  .padding({ left: 8, right: 8 })
                  .onChange((v: string) => { this.dateCode = v.replace(/[^0-9.]/g, ''); })
              }
              .width('100%').height(42).padding({ left: 10, right: 10 })
              .backgroundColor($r('app.color.card_bg')).borderRadius(10)
            }.layoutWeight(1)
          }
          .width('94%').margin({ bottom: 8 })

          // 一片箔数量
          Row() {
            Text('一片箔数量').fontSize(13).fontColor($r('app.color.text_main')).width(120)
            TextInput({ placeholder: '', text: this.foilPieceQty })
              .fontColor($r('app.color.text_main')).placeholderColor($r('app.color.text_hint'))
              .caretColor('#1677ff').backgroundColor($r('app.color.card_bg'))
              .fontSize(13).height(40).layoutWeight(1)
              .padding({ left: 8, right: 8 })
              .onChange((v: string) => { this.foilPieceQty = v.replace(/[^0-9.]/g, ''); })
          }
          .width('94%').height(42).padding({ left: 10, right: 10 })
          .backgroundColor($r('app.color.card_bg')).borderRadius(10).margin({ bottom: 8 })

          // 老化/分选/外观 次数
          Row() {
            Text('老化/分选/外观 次数').fontSize(13).fontColor($r('app.color.text_main')).width(120)
            TextInput({ placeholder: '', text: this.times })
              .fontColor($r('app.color.text_main')).placeholderColor($r('app.color.text_hint'))
              .caretColor('#1677ff').backgroundColor($r('app.color.card_bg'))
              .fontSize(13).height(40).layoutWeight(1)
              .padding({ left: 8, right: 8 })
              .onChange((v: string) => { this.times = v.replace(/[^0-9.]/g, ''); })
          }
          .width('94%').height(42).padding({ left: 10, right: 10 })
          .backgroundColor($r('app.color.card_bg')).borderRadius(10).margin({ bottom: 8 })

          // 重工（CheckBox）
          Row() {
            Checkbox({ name: 'isRework' })
              .select(this.isRework)
              .selectedColor($r('app.color.primary'))
              .onChange((v: boolean) => { this.isRework = v; })
            Text('重工').fontSize(13).fontColor($r('app.color.primary'))
          }
          .width('94%').height(42).margin({ bottom: 8 })

          // 备注（安卓多行文本域）
          Column() {
            Text('备注').fontSize(13).fontColor($r('app.color.text_main')).width('100%')
            TextArea({ text: this.remark })
              .fontSize(13).fontColor($r('app.color.text_main'))
              .placeholderColor($r('app.color.text_hint'))
              .caretColor('#1677ff').backgroundColor($r('app.color.card_bg'))
              .width('100%').height(120)
              .border({ width: 1, color: $r('app.color.box_border') }).borderRadius(4)
              .onChange((v: string) => { this.remark = v; })
          }
          .width('94%').margin({ bottom: 8 })

          // 保存 / 清空：对齐安卓左对齐、浅蓝底黑字圆角2
          Row() {
            Text('保存').fontSize(14).fontColor($r('app.color.btn_text'))
              .backgroundColor($r('app.color.btn_blue')).borderRadius(2)
              .padding({ left: 24, right: 24, top: 6, bottom: 6 })
              .margin({ left: 80, right: 16 })
              .onClick(() => { this.submit(); })
            Text('清空').fontSize(14).fontColor($r('app.color.btn_text'))
              .backgroundColor($r('app.color.btn_blue')).borderRadius(2)
              .padding({ left: 24, right: 24, top: 6, bottom: 6 })
              .onClick(() => { this.clearAll(); })
          }
          .width('100%').justifyContent(FlexAlign.Start).margin({ top: 8, bottom: 20 })
        }
        .width('100%')
      }
      .layoutWeight(1).scrollBar(BarState.Off)
    }
    .width('100%').height('100%').backgroundColor($r('app.color.page_bg'))
  }
}
