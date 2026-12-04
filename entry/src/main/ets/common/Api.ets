import { http, connection } from '@kit.NetworkKit';
import { promptAction, router } from '@kit.ArkUI';
import { Store, StoreKeys } from './Store';
import { DEFAULT_SERVER, ApiPath } from './Constants';
import { Feedback } from './Feedback';
import { showNoNetwork } from './Loading';

/**
 * 统一响应结构（对齐 Android BaseBean）
 * code: 1001 成功 / 1002 失败 / 1098 登录过期 / 1099 异常
 * data: 服务端返回的原始字符串（BaseBean.data 是 String）
 */
export interface ApiResult {
  code: number;
  msg: string;
  data: object | null;   // data 能解析为对象时填充
  rawData: string;       // 原始 data 字符串（登录返回 UUID、版本号等）
}

/** 成功码（Android AsyncUtils: bean.getCode() == 1001） */
export const CODE_SUCCESS: number = 1001;
/** 登录过期码 */
export const CODE_EXPIRED: number = 1098;
/** 权限不足需升级码（Android SiginCheckingActivity.barcInfofGetFail 的 1002 分支） */
export const CODE_NEED_UPGRADE: number = 1002;

/** 判断请求是否成功 */
export function isOk(res: ApiResult): boolean {
  return res.code === CODE_SUCCESS;
}

/**
 * 1002 权限升级确认（对齐 Android CustomDialog.openUpgradeDialog）
 * 唯一按钮「升级权限」，不可点外部关闭，点击后跳升级页；同时播放错误提示音
 */
export function showUpgradeConfirm(msg: string): void {
  Feedback.error();
  promptAction.showDialog({
    title: '提示',
    message: msg.length > 0 ? msg : '后续操作需进行权限升级！',
    buttons: [{ text: '升级权限', color: '#1677ff' }]
  }).then((): void => {
    router.pushUrl({ url: 'pages/RightUpgradePage' });
  });
}

/** 请求诊断日志：记录最近的请求/响应原文，供真机排查接口失败原因 */
export class ApiDiag {
  static lines: string[] = [];
  static push(line: string): void {
    ApiDiag.lines.unshift(line);
    if (ApiDiag.lines.length > 40) {
      ApiDiag.lines.pop();
    }
  }
  static clear(): void {
    ApiDiag.lines = [];
  }
}

/**
 * 网络层（对齐 Android AsyncUtils）
 * - URL = 协议 + 服务器地址 + path
 * - 所有 POST 自动注入 formName（缺省 FormScan）、onlineId（UUID）、userCode（账号）
 * - 成功码 1001，1098 登录过期
 */
export class Api {
  /** 取当前服务器地址（含协议，去掉尾部斜杠） */
  static async server(): Promise<string> {
    const agreement: string = await Store.getString(StoreKeys.AGREEMENT, 'http://');
    let s: string = await Store.getString(StoreKeys.SERVER, DEFAULT_SERVER);
    // 若地址已带协议，去掉重复的协议前缀
    if (s.indexOf('://') >= 0) {
      const idx: number = s.indexOf('://');
      const ag: string = s.substring(0, idx + 3);
      await Store.setString(StoreKeys.AGREEMENT, ag);
      s = s.substring(idx + 3);
    }
    while (s.length > 0 && s.charAt(s.length - 1) === '/') {
      s = s.substring(0, s.length - 1);
    }
    return agreement + s;
  }

  /** 注入公共参数（对齐 AsyncUtils.addComParams） */
  private static async addComParams(body: Record<string, Object>, addUserCode: boolean): Promise<Record<string, Object>> {
    const out: Record<string, Object> = body;
    if (out['formName'] === undefined) {
      out['formName'] = 'FormScan';
    }
    const uuid: string = await Store.getString(StoreKeys.UUID, '');
    if (uuid.length > 0) {
      out['onlineId'] = uuid;
    }
    if (addUserCode) {
      const userCode: string = await Store.getString(StoreKeys.USERNAME, '');
      if (userCode.length > 0) {
        out['userCode'] = userCode;
      }
    }
    return out;
  }

  /** 解析服务端字符串 data -> 对象（失败返回 null） */
  private static parseData(raw: string): object | null {
    if (raw.length === 0) {
      return null;
    }
    try {
      const v: Object = JSON.parse(raw);
      return v as object;
    } catch (e) {
      return null;
    }
  }

  /** 网络前置检查（对齐 Android AsyncUtils.post/get 的 NetUtils.isConnectInternet）
   *  无网络时弹「开启网络服务」提示并返回 false，避免发出注定失败的请求
   */
  private static lastNoNetTip: number = 0;
  static async hasNetwork(): Promise<boolean> {
    try {
      const online: boolean = await connection.hasDefaultNet();
      if (online) {
        return true;
      }
    } catch (e) {
      // 查询失败时放行，交由后续请求超时兜底（避免误拦截）
      return true;
    }
    const now: number = Date.now();
    if (now - Api.lastNoNetTip > 3000) {
      Api.lastNoNetTip = now;
      showNoNetwork();
    }
    return false;
  }

  /** 记录诊断日志（截断原文，避免过长） */
  private static log(tag: string, url: string, payload: string, respCode: number, raw: string): void {
    const shortUrl: string = url.length > 120 ? url.substring(url.length - 120) : url;
    const shortPayload: string = payload.length > 400 ? payload.substring(0, 400) + '…' : payload;
    const shortRaw: string = raw.length > 400 ? raw.substring(0, 400) + '…' : raw;
    ApiDiag.push(tag + ' ' + shortUrl + '\n  请求:' + shortPayload + '\n  HTTP:' + respCode + ' 返回:' + shortRaw);
  }

  /** 通用 POST（注入公共参数） */
  static async post(path: string, body: Record<string, Object>, addUserCode: boolean = true): Promise<ApiResult> {
    if (!await Api.hasNetwork()) {
      return { code: -1, msg: '您的WLAN和移动网络均未连接！', data: null, rawData: '' };
    }
    const base: string = await Api.server();
    const url: string = base + path;
    const payload: Record<string, Object> = await Api.addComParams(body, addUserCode);
    const payloadStr: string = JSON.stringify(payload);
    const req: http.HttpRequest = http.createHttp();
    let respCode: number = 0;
    let raw: string = '';
    try {
      const opt: http.HttpRequestOptions = {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' },
        extraData: payloadStr,
        connectTimeout: 30000,
        readTimeout: 60000,
        expectDataType: http.HttpDataType.STRING
      };
      const resp: http.HttpResponse = await req.request(url, opt);
      respCode = resp.responseCode;
      raw = resp.result as string;
      if (respCode === 500) {
        Api.log('POST', url, payloadStr, respCode, raw);
        return { code: -1, msg: '服务器内部错误（500）', data: null, rawData: '' };
      }
      if (respCode !== 200) {
        Api.log('POST', url, payloadStr, respCode, raw);
        return { code: respCode, msg: '请求出错！(' + respCode + ')', data: null, rawData: '' };
      }
      try {
        const obj: Record<string, Object> = JSON.parse(raw) as Record<string, Object>;
        const code: number = Number(obj['code']);
        const msg: string = (obj['msg'] as string) ?? '';
        let dataRaw: string = '';
        const dv: Object | undefined = obj['data'] as Object | undefined;
        if (typeof dv === 'string') {
          dataRaw = dv as string;
        } else if (dv !== undefined && dv !== null) {
          dataRaw = JSON.stringify(dv);
        }
        Api.log('POST', url, payloadStr, respCode, raw);
        if (code === CODE_EXPIRED) {
          // Android AsyncUtils.logOut：清登录态 + Toast + 跳登录页
          await Store.remove(StoreKeys.UUID);
          await Store.remove(StoreKeys.USERNAME);
          await Store.remove(StoreKeys.PASSWORD);
          const tip: string = msg.length > 0 ? msg : '登录过期，请重新登录！';
          promptAction.showToast({ message: tip });
          router.replaceUrl({ url: 'pages/LoginPage' });
          return { code: CODE_EXPIRED, msg: tip, data: null, rawData: '' };
        }
        return { code: code, msg: msg, data: Api.parseData(dataRaw), rawData: dataRaw };
      } catch (e) {
        Api.log('POST解析失败', url, payloadStr, respCode, raw);
        return { code: -1, msg: '返回数据解析失败', data: null, rawData: raw };
      }
    } catch (e) {
      Api.log('POST网络异常', url, payloadStr, respCode, raw);
      return { code: -2, msg: '无法连接服务器', data: null, rawData: '' };
    } finally {
      req.destroy();
    }
  }

  /** GET 请求（版本检查用，不注入公共参数） */
  static async get(path: string): Promise<ApiResult> {
    if (!await Api.hasNetwork()) {
      return { code: -1, msg: '您的WLAN和移动网络均未连接！', data: null, rawData: '' };
    }
    const base: string = await Api.server();
    const url: string = base + path;
    const req: http.HttpRequest = http.createHttp();
    try {
      const opt: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        header: { 'Content-Type': 'application/json' },
        connectTimeout: 6000,
        readTimeout: 10000,
        expectDataType: http.HttpDataType.STRING
      };
      const resp: http.HttpResponse = await req.request(url, opt);
      const raw: string = resp.result as string;
      Api.log('GET', url, '', resp.responseCode, raw);
      if (resp.responseCode !== 200) {
        return { code: resp.responseCode, msg: '请求出错！', data: null, rawData: '' };
      }
      const obj: Record<string, Object> = JSON.parse(raw) as Record<string, Object>;
      const code: number = Number(obj['code']);
      const msg: string = (obj['msg'] as string) ?? '';
      const dv: Object | undefined = obj['data'] as Object | undefined;
      const dataRaw: string = typeof dv === 'string' ? (dv as string) : (dv !== undefined && dv !== null ? JSON.stringify(dv) : '');
      return { code: code, msg: msg, data: Api.parseData(dataRaw), rawData: dataRaw };
    } catch (e) {
      Api.log('GET网络异常', url, '', 0, '');
      return { code: -2, msg: '无法连接服务器', data: null, rawData: '' };
    } finally {
      req.destroy();
    }
  }

  // ============ 登录 / 权限 ============

  /** 登录：{userCode, password}（Android LoginPresenter） */
  static async login(userCode: string, password: string): Promise<ApiResult> {
    return Api.post(ApiPath.LOGIN, { 'userCode': userCode, 'password': password });
  }

  /** 权限升级：{userCode, password, data:"Approve"}（不注入 userCode） */
  static async upgrade(userCode: string, password: string): Promise<ApiResult> {
    return Api.post(ApiPath.UPGRADE, { 'userCode': userCode, 'password': password, 'data': 'Approve' }, false);
  }

  // ============ 基础数据 / 版本 ============

  /** 基础数据：{formName, data: code}（code>10000 时减 100000 传给服务端） */
  static async basedata(formName: string, code: number): Promise<ApiResult> {
    const dataCode: number = code > 10000 ? code - 100000 : code;
    return Api.post(ApiPath.BASEDATA, { 'formName': formName, 'data': dataCode });
  }

  /** 版本检查：GET /api/sys/version（data 是字符串版本号） */
  static async checkVersion(): Promise<ApiResult> {
    return Api.get(ApiPath.VERSION);
  }

  /** 下载 APK 地址 */
  static async apkUrl(): Promise<string> {
    return (await Api.server()) + ApiPath.FILES_APP;
  }

  // ============ 单据类（stockbill） ============

  /** 扫码解析：{formName, data:{...}} -> /api/stockbill/split */
  static async stockSplit(formName: string, data: Record<string, Object>): Promise<ApiResult> {
    return Api.post(ApiPath.STOCK_SPLIT, { 'formName': formName, 'data': data });
  }

  /** 保存扫码：{formName, data:{...}} -> /api/stockbill/savescan */
  static async stockSaveScan(formName: string, data: Record<string, Object>): Promise<ApiResult> {
    return Api.post(ApiPath.STOCK_SAVE_SCAN, { 'formName': formName, 'data': data });
  }

  /** 按出库单号查单据：{data: billno} -> /api/stockbill/billno */
  static async getBillNo(billno: string): Promise<ApiResult> {
    return Api.post(ApiPath.STOCK_BILL_NO, { 'data': billno });
  }

  /** 打印：{formName, data:{...}} -> /api/sys/print */
  static async print(formName: string, data: Record<string, Object>): Promise<ApiResult> {
    return Api.post(ApiPath.PRINT, { 'formName': formName, 'data': data });
  }

  // ============ 标签类（label，客户标签核对） ============

  /** 扫码解析：{data:{billNo,customerCode,isInnerLabel,scanData}} -> /api/label/split */
  static async labelSplit(billNo: string, customerCode: string, isInnerLabel: number, scanData: string): Promise<ApiResult> {
    const data: Record<string, Object> = {
      'billNo': billNo,
      'customerCode': customerCode,
      'isInnerLabel': isInnerLabel,
      'scanData': scanData
    };
    return Api.post(ApiPath.LABEL_SPLIT, { 'data': data });
  }

  /** 保存标签：{data:{SourceNo,CustomerCode,CustomerName,Labels}} -> /api/label/savescan */
  static async labelSaveScan(data: Record<string, Object>): Promise<ApiResult> {
    return Api.post(ApiPath.LABEL_SAVE_SCAN, { 'data': data });
  }

  // ============ 设备保养（machine） ============

  /** 设备二维码解析：{formName, data: 扫码原文} -> /api/sys/machine */
  static async machineScan(formName: string, qrCode: string): Promise<ApiResult> {
    return Api.post(ApiPath.MACHINE, { 'formName': formName, 'data': qrCode });
  }

  /** 保养项目：{formName, Data:{Machine,ItemType}}（注意大写 Data） -> /api/sys/machineitems */
  static async machineItems(formName: string, machine: string, itemType: number): Promise<ApiResult> {
    const inner: Record<string, Object> = { 'Machine': machine, 'ItemType': itemType };
    return Api.post(ApiPath.MACHINE_ITEMS, { 'formName': formName, 'Data': inner });
  }

  /** 保存保养：{formName, data:{Machine,ItemType,Dtls}} -> /api/sys/savemachine */
  static async saveMachine(formName: string, data: Record<string, Object>): Promise<ApiResult> {
    return Api.post(ApiPath.SAVE_MACHINE, { 'formName': formName, 'data': data });
  }
}
