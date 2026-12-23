# ABandOn Android

安装同目录的 `ABandOn-Android-1.0.apk`。支持 Android 8.0（API 26）及以上，使用设备上的 Android System WebView。支持平板横竖屏。谱面渲染、音色库和 PDF 阅读资源随 APK 提供。

谱面界面由 iPad 版的 `ABandOn.swiftpm/web` 提供。Android 外壳负责本地资料库、系统文件选择与保存、分享和麦克风录音。

## 重新构建

Windows 上使用 JDK 17、Android SDK Platform 35 和 Build Tools 35.0.0。在项目根目录运行以下命令。

```powershell
./ABandOn-Android/build.ps1 -SdkRoot '<Android SDK 路径>' -JdkRoot '<JDK 17 路径>'
```

脚本生成并验证本地安装用的调试签名 APK。保留 `.signing/debug.keystore` 以便用同一签名覆盖安装后续构建。
