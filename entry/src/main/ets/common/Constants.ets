/**
 * 全局常量：API 路径、业务模块定义
 * 对齐 Android 端 com.dyg.siginprint（v1.0.1.20）的接口清单
 */
export class ApiPath {
  static readonly LOGIN: string = '/api/user/login';
  static readonly UPGRADE: string = '/api/user/upgrade';
  static readonly BASEDATA: string = '/api/sys/basedata';
  static readonly MACHINE: string = '/api/sys/machine';
  static readonly MACHINE_ITEMS: string = '/api/sys/machineitems';
  static readonly PRINT: string = '/api/sys/print';
  static readonly SAVE_MACHINE: string = '/api/sys/savemachine';
  static readonly VERSION: string = '/api/sys/version';
  static readonly STOCK_BILL_NO: string = '/api/stockbill/billno';
  static readonly STOCK_SAVE_SCAN: string = '/api/stockbill/savescan';
  static readonly STOCK_SPLIT: string = '/api/stockbill/split';
  static readonly LABEL_SAVE_SCAN: string = '/api/label/savescan';
  static readonly LABEL_SPLIT: string = '/api/label/split';
  static readonly FILES_APP: string = '/api/files/app';
}

/** 默认服务器地址（公开发布测试环境；协议另存 agreement） */
export const DEFAULT_SERVER: string = '114.66.28.185:37116';

/** 应用显示名（与 Android 端一致） */
export const APP_NAME: string = 'QMesApp';

/** 应用市场包名，用于应用内跳转应用市场详情页 */
export const APP_BUNDLE_NAME: string = 'com.dyg.siginprint';

/** 应用市场公开隐私政策地址（需将 privacy-policy.html 部署到该地址） */
export const PRIVACY_POLICY_URL: string = 'http://114.66.28.185:37116/privacy-policy.html';

/** 主页模块定义（对应 Android MainActivity funList，ident 与安卓端一致） */
export interface ModuleDef {
  title: string;
  /** 安卓端 FunItemBean ident：1 材料收货 / 2 材料核对 / 4 客户标签核对 / 6 分切出入库 / 7 设备保养 / 8 成品核对 / 9 生产核对 / 17 开工 / 18 报工 */
  ident: string;
  /** 目标页面路径 */
  page: string;
  /** 页面参数（如扫码核对类型） */
  params?: Record<string, string>;
  icon: Resource;
  /** 占位空格子 */
  empty?: boolean;
}

// 与 Android 端 funList 逐项对齐（含空占位，3 列网格）
// formName / typeCode / billType 均取自 Android 源码实测值
export const MODULE_LIST: ModuleDef[] = [
  { title: '材料收货', ident: '1', page: 'pages/StockScanPage', params: { 'type': 'purchase' }, icon: $r('app.media.caigoujinhuo') },
  { title: '材料核对', ident: '2', page: 'pages/CheckScanPage', params: { 'mode': 'check', 'typeCode': '-92' }, icon: $r('app.media.heduisaoma') },
  { title: '', ident: '-1', page: '', icon: $r('app.media.empty'), empty: true },

  { title: '成品核对', ident: '8', page: 'pages/CheckScanPage', params: { 'mode': 'check', 'typeCode': '-93' }, icon: $r('app.media.heduisaomared') },
  { title: '客户标签核对', ident: '4', page: 'pages/CustomerLabelPage', icon: $r('app.media.hehubiaoqianhedui') },
  { title: '', ident: '-1', page: '', icon: $r('app.media.empty'), empty: true },

  { title: '生产核对', ident: '9', page: 'pages/CheckScanPage', params: { 'mode': 'check', 'typeCode': '-93', 'onlyPro': '1' }, icon: $r('app.media.heduisaoma') },
  { title: '开工', ident: '17', page: 'pages/CheckScanPage', params: { 'mode': 'kaigong', 'typeCode': '-91', 'billType': 'M0020' }, icon: $r('app.media.kaigong') },
  { title: '报工', ident: '18', page: 'pages/BaogongPage', icon: $r('app.media.baogong') },

  { title: '分切出入库', ident: '6', page: 'pages/StockScanPage', params: { 'type': 'cut' }, icon: $r('app.media.shengchanruku') },
  { title: '设备保养', ident: '7', page: 'pages/DeviceCheckPage', icon: $r('app.media.shebeibaoyang') }
];
