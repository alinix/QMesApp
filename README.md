# QMesApp（HarmonyOS 版）

企业内部生产管理工具：扫码核对、开工、报工、出入库、分切拆标、设备保养。

基于 Android 端 `com.dyg.siginprint` v1.0.1.20 移植，HarmonyOS NEXT / API 26 原生 ArkTS 实现。

## 来源与版权声明

| 项目 | 内容 |
| --- | --- |
| Android 安装包 | `app-release.apk`，包名 `com.dyg.siginprint`，版本 `1.0.1.20`（由项目方提供） |
| Android 源码 | https://gitee.com/linsoner/lcrmesapp_hz.git |
| 原作者 | linsoner `<linsoner@163.com>` |
| 参照提交 | `5a3253d`（2026-12-01「加一片箔的数量」），已逐页对照业务字段与提交逻辑 |
| 上游许可证 | 原仓库未提供 LICENSE 文件 |
| HarmonyOS 移植 | alinix（淺笑），2026-12 起 |

本仓库**只记录 HarmonyOS 端的移植实现**，不包含原 Android 工程源码、安装包及服务端程序。业务逻辑、接口协议、界面设计版权归原作者及项目方所有。移植工作仅用于企业内部既有业务系统的 HarmonyOS 端适配与技术学习，不得用于商业分发或侵犯原权利人的合法权益。如原作者希望本仓库下架，请通过 Issues 联系。

移植对照方式：Android APK 逆向分析 + Gitee 源码逐页/逐字段对照（Activity → ArkTS Page、XML 布局 → ArkUI、Java 请求参数 → `Api.ets` 封装）。

## 功能对照

| Android Activity | HarmonyOS 页面 | 说明 |
| --- | --- | --- |
| LoginActivity | `pages/LoginPage` | 登录、记住密码、版本号、隐私政策入口 |
| ServerSetActivity | `pages/ServerSetPage` | 服务器地址设置 |
| MainActivity | `pages/Index` | 功能宫格、版本检查、登出、隐私确认 |
| CheckScanActivity / CheckScanProActivity | `pages/CheckScanPage` | 扫码核对（材料/成品/生产），含开工 `kaigong` 模式 |
| BaogongActivity | `pages/BaogongPage` | 报工：工序/作业员/机台/品管/机修/不良项、一片箔数量 |
| PurchaseInReturnActivity / CutInventoryActivity | `pages/StockScanPage` | 采购进退货、分切出入库（仓库与退货同行、暂存隔离） |
| StockbillSplitActivity | `pages/SplitPage` | 拆标签、新箱数量、提交打印 |
| DeviceCheckActivity | `pages/DeviceCheckPage` | 设备保养，7 列保养项目表 |
| SiginCheckingActivity | `pages/CustomerLabelPage` | 客户标签核对，5 列条码表 |
| RightUpgradeActivity | `pages/UpdatePage` | 版本检查，跳转华为应用市场详情页 |
| — | `pages/PrivacyPage` | 隐私政策展示与首次启动确认 |

Android 端的「材料其他入库、成品其他入库、材料调拨、产品调拨」四个页面尚未移植，HarmonyOS 首页未放置入口。

## Release 安装包

| 文件 | 用途 | 下载 |
| --- | --- | --- |
| `QMesApp-release-1.0.1.20.app.zip` | Release App Pack，用于 AppGallery Connect 上架（解压后为 `.app`） | [下载](https://github.com/alinix/QMesApp/releases/download/v1.0.1.20/QMesApp-release-1.0.1.20.app.zip) |
| `QMesApp-debug-signed.hap` | debug 签名 HAP，仅绑定本机调试设备可安装 | [下载](https://github.com/alinix/QMesApp/releases/download/v1.0.1.20/QMesApp-debug-signed.hap) |
| `privacy-policy.html` | 隐私政策托管页，需部署到公网后再填入 AGC | [下载](https://github.com/alinix/QMesApp/releases/download/v1.0.1.20/privacy-policy.html) |

版本：`1.0.1.20`（versionCode `10120`），包名 `com.dyg.siginprint`，设备类型 phone，API 26。

SHA256（`QMesApp-release-1.0.1.20.app` 为 zip 解压后的文件）：

```
96630dd96328e1a26d1ac0c846004128eb6456b4074d7b6f3c6883b386de1eeb  QMesApp-release-1.0.1.20.app
f1cdb031447119db248bcfe1c06836b9fd98e78ed32e97265f45c726ecba8a8f  QMesApp-debug-signed.hap
```

- GitHub 不允许上传 `.app` 扩展名（与 macOS 应用包冲突），故 Release App Pack 以 zip 提供，解压后得到 `QMesApp-release-1.0.1.20.app`。
- debug HAP 不能直接分发或上架；正式发布请用解压出的 `.app` 在 AGC 上传（API 26 由 DevEco/AGC 自动重新签名）。
- 服务端接口为 HTTP 明文，需在应用内「设置服务器地址」中配置实际地址，默认 `http://114.66.28.185:37116`。
- 隐私政策运营主体：淺笑（个人开发者），联系邮箱 `alinix@163.com`。

## 构建

环境：DevEco Studio 26.0.0+（HarmonyOS 7 / API 26）。

1. 克隆本仓库并用 DevEco Studio 打开。
2. `File > Project Structure > Signing Configs` 勾选 **Automatically generate signature**（登录华为账号）。本仓库已移除本机的签名路径与密钥配置，需自行生成。
3. `Build > Build Hap(s)/APP(s) > Build Hap(s)` 得到 HAP；`Build APP(s)` 得到 `.app`。
4. 真机安装：`hdc install entry/build/default/outputs/default/entry-default-signed.hap`。

命令行（使用 Studio 自带工具链）：

```bash
devecocli build --build-mode debug
# 或打 Release App Pack
export DEVECO_SDK_HOME="<DevEco Studio>/sdk"
export JAVA_HOME="<DevEco Studio>/jbr"
<DevEco Studio>/tools/hvigor/bin/hvigorw.bat assembleApp --mode project -p product=default -p buildMode=release
```

## 工程结构

```
AppScope/                  应用级配置与资源
entry/src/main/ets/
  common/Api.ets           HTTP 层：1001 成功 / 1098 登录过期 / 1002 权限升级
  common/Store.ets         Preferences 封装（含初始化屏障）
  common/ScanInput.ets     字段级扫码输入框（左图标 + 输入 + 清空 + 扫码）
  common/SearchPicker.ets  全量可搜索下拉（模态弹窗，点击按需拉取）
  common/Constants.ets     接口常量、应用名、隐私政策 URL、首页宫格
  pages/                   业务页面
entry/src/main/resources/
  base/dark/element/       深浅色主题
  rawfile/                 安卓端原图资源（扫码/清空/用户/密码/下拉箭头）
```

## 已知差异

- 版本更新不再提供外部安装包下载，改为拉起应用市场详情页。
- 首次启动需确认隐私政策，未同意前不发起业务网络请求。
- 下拉弹窗对齐 Android `ListDialog`：全屏宽、60% 屏高、点击即时反馈 + 后台刷新。
- 扫码使用系统 ScanKit 默认界面，无需申请相机权限。
