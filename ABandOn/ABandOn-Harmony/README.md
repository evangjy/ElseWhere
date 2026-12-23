# ABandOn 鸿蒙版

ABandOn 是鸿蒙平板上的离线吉他乐谱工具。包名为 `com.abandon.harmony`，首发版本为 `1.0.0`（构建版本 `1000000`），最低 API 12，目标 API 26。

## 1. 构建 Release

使用正式版 DevEco Studio 26.0.0 或兼容版本打开本目录。Windows 命令行可在本目录按以下方式构建。

```powershell
$env:JAVA_HOME = 'C:/Development/DevEco Studio/jbr'
$env:DEVECO_SDK_HOME = 'C:/Development/DevEco Studio/sdk'
$env:Path = "C:\Development\DevEco Studio\tools\node;$env:Path"
& 'C:/Development/DevEco Studio/tools/hvigor/bin/hvigorw.bat' --no-daemon --offline assembleApp -p product=default -p buildMode=release
```

构建产物位于 `build/outputs/default/`。仓库的默认配置会生成未签名 APP，可用于核对版本、设备和资源。上传入口使用带发布签名的 APP，真机联调使用对应设备可安装的测试包。[DevEco Studio 发布指南](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/ide-publish-app/)

## 2. 真机验收

用实际发布版本在至少一台鸿蒙平板上执行下表。首发建议记录平板型号、系统版本、安装方式及每项结果，并用截图或录屏留存。当前已完成 Release 构建和浏览器回归，真机安装和音频链路待验收。

| 项目 | 操作与通过条件 |
| --- | --- |
| 全新安装 | 离线冷启动到资料库，能打开隐私说明。首次启动与仅打开录音面板时均不弹麦克风授权 |
| 导入与资料库 | 用系统文件选择器导入自有 GP、PDF 和音频，重启后能重开，重命名、保存、删除结果正确 |
| 播放与预备拍 | 普通谱和带内嵌伴奏的谱均可播放，打开预备拍后先响拍再播放。预备拍可被停止取消，调速和节拍器有效 |
| PDF | 多页与扫描件能显示，滚动页码正确，横竖屏和捏合缩放后保留阅读位置，损坏文件可退出 |
| 拒绝麦克风 | 选择拒绝后，录音面板提示如何去设置授权，读谱、播放、编辑依然可用 |
| 录音 | 在「检测输入」或「开始录音」时申请麦克风。记录、停止、放弃、保存后重播均有效；停止录音后系统麦克风指示消失 |
| 导出与分享 | 导出 GP、PDF，通过系统保存到指定目录，用另一阅读器打开导出文件。主动分享时核对文件名、内容和取消行为 |
| 布局与稳定性 | 横竖屏、分屏、前后台切换可恢复。大文件、连续打开多份谱、反复启停录音不会卡死 |

## 3. 准备商店详情

- 应用名 **ABandOn**。一句话简介 **离线读谱、练琴与记录演奏**。
- 应用介绍可用下文。**ABandOn 是面向鸿蒙平板的吉他乐谱工具。导入 Guitar Pro、MusicXML、MuseScore 或 PDF 乐谱并在本地资料库中整理。播放可使用预备拍、节拍器、循环和分档调速。编辑音符与音轨后，可导出 GP 或 PDF。你也可以录制演奏并保存到本机。**
- 首版特性 **资料库、乐谱编辑与播放、预备拍和 25%–200% 分档调速、PDF 乐谱阅读和本地录音。**
- 选用与应用功能一致的分类、标签及内容分级。图标复用当前 AppScope 图标。用真机截取资料库、乐谱播放和 PDF 阅读画面，尺寸及数量按开发者中心当前平板页签校验。[华为素材规范](https://developer.huawei.com/consumer/cn/doc/app/agc-help-app-visual-asset-spec-0000002277607976/)
- 核对 `release/隐私政策待确认.html` 中的发布主体、生效日期和联系方式。可用开发者中心的标准化隐私声明托管，也可提供公开的政策网址。权限用途如实填写，麦克风用于用户主动开启的电平检测与录音，网络权限用于 ArkWeb 容器加载应用资源。[华为隐私声明指南](https://developer.huawei.com/consumer/cn/doc/App/agc-help-release-app-privacy-state-0000002278878296/)
- 按开发者中心实际要求填申报与版权资料。应用核心功能离线运行，华为自检指南列出单机应用属于无需备案的类型。申报时按实际功能、权限表现及审核要求核对。[华为上架自检指南](https://developer.huawei.com/consumer/cn/doc/app/50170/)

## 4. 签名与上传

1. 登录已实名认证的华为开发者账号。在开发者中心创建或选中 `com.abandon.harmony`，确认显示名称和设备分发范围。
2. 在正式版 DevEco Studio 使用 **Distribute App**，选择应用及正式上架用途，并按账号支持情况选择华为云管理的发布证书或自己的发布签名。使用手工签名时，在 IDE 本地配置匹配包名的发布证书和发布 Profile，再构建 Release APP。签名文件和密码由开发者保管。
3. 在开发者中心核对包名、版本、签名和包体检测结果。填入商店详情、正式隐私声明、开发者联系方式，以及要求的版权和分发信息。完成真机验收和平台自检后，由开发者确认并提交审核。

[华为发布指南](https://developer.huawei.com/consumer/cn/app/submit/) · [软件包上传说明](https://developer.huawei.com/consumer/cn/doc/doccenter-submission/agc-help-release-app-upload-pkg-0000002277983368)

## 随包开源组件

alphaTab 的二进制基于 npm 的 1.9.0 版，ABandOn 的修改为内嵌伴奏预备拍。随包附带 MPL-2.0、集成库声明及 `licenses/alphaTab-1.9.0-ABandOn.patch`，用户也可在应用内隐私说明的开源组件区保存补丁。在上游 v1.9.0 源码根目录应用补丁，可取得对应的修改源码。[alphaTab 1.9.0 源码](https://github.com/CoderLine/alphaTab/tree/v1.9.0)

同时保留 fflate 0.8.3 的 MIT 声明、PDF.js 及 Sonivox 的 Apache-2.0 许可、Bravura 字体和 PDF 字体及字符映射的许可文件。

鸿蒙版入口 HTML 包含发布专用的隐私说明、权限入口和 WebView 资源策略。更新共用界面时，应合并变更并保留这些入口。更换 alphaTab 后应同步更新源码补丁及版本说明。
