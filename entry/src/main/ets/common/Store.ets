import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

const PREF_NAME: string = 'siginprint';

/**
 * 本地键值存储封装
 * 保存：服务器地址、用户名、token、设备编号等
 *
 * 所有读写前都会等待 ensureInit() 完成，避免 UIAbility.onCreate 的异步初始化
 * 与页面 aboutToAppear 之间的时序竞态（曾导致登录成功却读不到 UUID 跳回登录页）。
 */
export class Store {
  private static pref: preferences.Preferences | null = null;
  private static initTask: Promise<void> | null = null;

  /** 由 EntryAbility.onCreate 调用，启动异步初始化 */
  static init(context: common.UIAbilityContext): Promise<void> {
    if (Store.initTask === null) {
      Store.initTask = preferences.getPreferences(context, PREF_NAME).then((p: preferences.Preferences): void => {
        Store.pref = p;
      }).catch((): void => {
        // 初始化失败不抛出，读写会退化为默认值，避免整页崩溃
        Store.pref = null;
      });
    }
    return Store.initTask;
  }

  /** 读写前的屏障：未初始化时若已有 context 则兜底初始化 */
  private static async ensureInit(): Promise<void> {
    if (Store.initTask !== null) {
      await Store.initTask;
    }
  }

  static async getString(key: string, def: string): Promise<string> {
    await Store.ensureInit();
    if (Store.pref === null) {
      return def;
    }
    return await Store.pref.get(key, def) as string;
  }

  static async setString(key: string, value: string): Promise<void> {
    await Store.ensureInit();
    if (Store.pref === null) {
      return;
    }
    await Store.pref.put(key, value);
    await Store.pref.flush();
  }

  static async remove(key: string): Promise<void> {
    await Store.ensureInit();
    if (Store.pref === null) {
      return;
    }
    await Store.pref.delete(key);
    await Store.pref.flush();
  }
}

/** 常用键名（对齐 Android Tokens：agreement / server_address / save_login_bean / uuid） */
export class StoreKeys {
  static readonly AGREEMENT: string = 'agreement';       // 协议 http://
  static readonly SERVER: string = 'server_address';     // 服务器地址
  static readonly USERNAME: string = 'userCode';         // 登录账号（Android LoginBean.account）
  static readonly PASSWORD: string = 'password';         // 登录密码
  static readonly UUID: string = 'uuid';                 // 登录返回 data（Android Tokens.UUID）
  static readonly MACHINE_NO: string = 'machine_no';
  static readonly LAST_VERSION_CHECK: string = 'last_version_check';
  static readonly PRIVACY_AGREED: string = 'privacy_agreed';   // 隐私政策是否已同意
}
