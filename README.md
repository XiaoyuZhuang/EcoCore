# EcoCore

EcoCore 是面向已取得 Root 权限的 Android 设备的调度与省电工具。项目由 **xyzhuang** 维护。目前在荣耀 AAP-AN00（骁龙 8 Elite Gen 5 / SM8850）和 KernelSU 环境实测。

**[下载 EcoCore v1.10.0 APK](https://github.com/XiaoyuZhuang/EcoCore/releases/download/v1.10.0/EcoCore-1.10.0.apk)** · [查看最新版本与校验信息](https://github.com/XiaoyuZhuang/EcoCore/releases/latest)

适用于 Android 10 及以上的 ARM64 设备，需要 Root 和 KernelSU BusyBox。APK 已内置调度引擎，无需另装模块。

## 功能

| 页面 | 功能 |
| --- | --- |
| 线程 | 用户应用和预装应用的 CPU 核心分配，支持逐应用例外和纯文本编辑。核心系统服务交给系统。 |
| 限频 | 设置大核、超大核和 GPU 的频率上限，以及 GPU 起步档位。 |
| 动态 | 按触摸状态切换活动与闲置刷新率上限，等待时间最低可设为 0.2 秒。 |
| 后台 | 可选间歇限制联网或冻结缓存进程。亮屏和息屏可独立配置，共用 Doze 白名单。 |
| 待机 | 息屏 CPU 和 GPU 限频、Doze 状态和模式、触摸提速持续时间、唤醒锁诊断、夜间息屏显示。 |

夜间息屏显示按手机本地时间运行。23:00 将 `aod_display_mode` 设为 0，次日 09:00 恢复为 1。关闭功能会恢复为 1，也可手动恢复。设备深睡时不会为了切换主动唤醒，错过的切换会在自然唤醒后补做。

后台冻结只处理符合条件的缓存进程。进入前台、进入开放窗口或关闭策略时，EcoCore 会解除自己施加的冻结。系统原有的后台限制仍有效，推送和同步可能延迟。

## 使用

1. 在已 Root 的兼容设备安装上方的 APK，并在 KernelSU 授予 Root。设备需要 KernelSU BusyBox。
2. 如果此前启用了 AppOpt 或 EcoCore 的旧模块，先停用它，并确保旧调度进程已退出，再开启 APK 里的调度。
3. 右上角总开关可暂停 EcoCore 策略。卸载或撤回 Root 前，请先关闭总开关并确认恢复完成。

Android 10 是 APK 的最低安装版本。频率、动态刷新率等功能依赖厂商实现及设备提供的接口，其他机型的兼容性尚未验证。实机测试覆盖了主要开关的写入、回读和恢复，整机续航收益仍需要断电对照测试。

## 本地构建

需要 Windows、PowerShell 7、JDK 21、Android SDK Platform 35、Build Tools 35.0.0、Python 3 和 Node.js。请将 `JAVA_HOME` 指向 JDK，将 `ANDROID_SDK_ROOT` 指向 SDK，并让 `python.exe`、`node.exe` 在 PATH 中可用。

从自己合法取得的兼容 AppOpt 模块中提取 ARM64 可执行文件 `AppOpt`，放入 `android/engine-base/AppOpt`，或将环境变量 `ECOCORE_APPOPT_BINARY` 指向该文件。仓库中的规则和脚本可以直接阅读和修改。原生引擎的实现源码不在本仓库。

在仓库根目录运行：

```powershell
./android/build.ps1
```

APK 生成在 `dist/`。首次构建会在本地 `signing/` 生成签名，后续覆盖安装需沿用同一把密钥。用新密钥构建的 APK 无法覆盖由其他密钥签名的已安装版本。

## 致谢

感谢 **JZzz** 的 AppOpt。EcoCore 从 AppOpt 8E5 省电版起步，延续了逐应用核心分配的思路，并在此基础上重构了 APK、界面、动态策略和待机管理。

源码树未包含原生 AppOpt 二进制。发布版 APK 内置 JZzz 的 AppOpt v14 ARM64 引擎。仓库未对第三方组件授予额外许可。

