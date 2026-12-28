# 一键改定位 V6（ADB + Shizuku + Nrfr）

Windows 批处理工具：通过 ADB 连接本人 Android 手机，完成 **模拟定位（gps / network / fused）**、**调用 Shizuku + Nrfr 覆写 SIM 运营商/国家码**，并提供坐标预设、前台/后台持续刷新、设备绑定、多语言界面与改卡前预检。

---

## ⚠️ 使用警告（先读）

1. **仅限本人设备与合法用途**：开发调试、兼容性测试、隐私保护、单机娱乐。**严禁**用于考勤打卡、校园跑、网约车/配送刷单、游戏作弊、骗取补贴、伪造位置/归属地实施欺诈，或任何违反法律、平台规则、运营商条款的行为。
2. **账号风险**：Android 12+ 应用可用 `Location.isMock()` 识别模拟定位，伪造运营商/国家码也可能被检测；目标 App 可能限制功能或**封禁账号**，后果自负。
3. **运营商覆写可能影响通信**：Nrfr 改的是系统对 SIM 国家码/运营商名的读取，可能影响 APN、移动数据、VoLTE/通话短信、漫游等。异常时立即用菜单 `[5]` 或 `carrier-restore` 还原；还原后若 `sim_alpha` 仍显示旧名，可开关飞行模式或重启。
4. **模拟定位生命周期**：测试 provider 位于 `system_server` 内，**重启手机**（或系统重启定位服务）才会清除；拔插数据线、adb 断开、adbd 重启一般不会清除。若被清掉，重跑脚本即可。
5. **配置含真实设备序列号**：`一键改定位.device.ini` 保存完整 `SERIAL`（界面/日志均打码）。**不要把该文件发给别人或提交到仓库**；换手机请删除配置或选 `[7]` 重新绑定。
6. **绑定保护**：只认配置里绑定的设备（USB/无线都校验型号+序列号，不符立即断开跳过），不会自动绑定 mDNS/无线发现的设备，避免误绑局域网里的其他手机。
7. **不要同时用其它工具**修改同一台手机的模拟位置或运营商配置，可能互相覆盖。
8. 本工具按现状提供，作者不对账号封禁、通信异常、数据丢失等任何直接或间接损失负责。

---

## 文件说明

| 文件 | 说明 |
|---|---|
| `一键改定位.bat` | 主程序（Windows 批处理，GBK/CP936 编码，双击运行） |
| `setup_adb.ps1` | 没找到 ADB 且选择 `D` 时，从 Google 下载 Platform-Tools、解压并验证 `adb version` |
| `nrfr_auto.sh` | 设备端自动化脚本（**必须与 bat 同目录**，每次 `adb push` 到 `/data/local/tmp/` 执行） |
| `nrfr.apk` | Nrfr v1.0.6 安装包；改运营商时若设备未安装，会通过 ADB 自动安装并核验包名 |
| `一键改定位.device.ini` | 运行后生成：绑定设备、运营商目标、语言、`ADB_PATH` 等 |
| `一键改定位.device.ini.example` | 示例配置（占位值，勿直接当真实配置用） |
| `LICENSE-Nrfr-Apache-2.0.txt` | Nrfr 上游 Apache-2.0 许可文本 |
| `.gitignore` | 排除本地设备配置和临时文件 |
| `SHA256SUMS.txt` | 发布文件的 SHA256 校验值；不包含本地 `.device.ini` |

配套设备端应用：**Shizuku** 需自行安装、启动并授权 Nrfr；**Nrfr**（`com.github.nrfr`，随包 v1.0.6）在改运营商前会自动检测，缺失时通过 ADB 安装同目录 `nrfr.apk`。安装失败会中止改卡并显示 ADB 错误。

## 环境要求

- Windows 10/11（自带 cmd、PowerShell 5.1：watch 输入监听与后台刷新使用）
- Android 手机，已开 USB 调试；首次连接在手机上允许（建议勾选始终允许）
- **ADB platform-tools 无需固定位置**，V6 按以下顺序查找，每个候选都用 `adb version` 验证，首个成功即采用且不覆盖前面的结果：
  1. 配置文件 `ADB_PATH`
  2. 脚本同目录：`adb.exe` / `platform-tools\adb.exe` / `ADB\platform-tools\adb.exe`
  3. 系统 `PATH`（`where adb` 第一个）
  4. `%LOCALAPPDATA%\Android\Sdk\platform-tools`、`%USERPROFILE%\platform-tools`、`%USERPROFILE%\Downloads\platform-tools`、`%LOCALAPPDATA%\EasyMockLocator\platform-tools`、`C:\platform-tools`、`C:\Android\platform-tools`
  5. 桌面通配兜底（`桌面\*\ADB\platform-tools\adb.exe`，取第一个命中）
  - 全部找不到时：按 `D` 可从 Google 官方地址 `https://dl.google.com/android/repository/platform-tools-latest-windows.zip` 下载到 `%LOCALAPPDATA%\EasyMockLocator\platform-tools`，解压后运行 `adb version` 验证并写回 `ADB_PATH`；按 `M` 可粘贴已有 ADB 路径，直接回车退出。下载仅在用户选择 `D` 后发生，脚本不会上传设备数据。
- **编码说明**：bat 为 GBK(CP936)，面向中文 Windows；非中文系统区域设置下中文界面可能乱码，请把「非 Unicode 程序的语言」设为中文(简体，中国) 或将控制台代码页切到 936。

## 快速开始

1. 将 `一键改定位.bat`、`nrfr_auto.sh`、`nrfr.apk` 与 `setup_adb.ps1` 放在同一目录（如 `桌面\一键改定位\`）。
2. 数据线连接手机，确认 USB 调试已授权。
3. 双击 `一键改定位.bat`；无 `.device.ini` 时会走首次绑定：只读取 **USB** 设备，显示型号与打码序列号（如 `****1234`），输入 `Y` 确认后写配置。
4. 菜单操作完成后短暂停顿并**自动回到主菜单**；只有选 `[9]` 才退出（命令行带参数运行则执行完即退出）。

## 菜单说明

| 选项 | 功能 |
|---|---|
| `[1]` | 用当前坐标注入一次（gps + network + fused） |
| `[2]` | 前台持续刷新（每 2 秒）：**输入 `stop` 或 `q` 并回车**才停止并恢复真实定位；其他按键忽略继续刷新；Ctrl+C 直接中断不恢复。若 PowerShell 输入监听被安全软件/组策略拦截，会自动退回「任意键停止」并给出提示 |
| `[3]` | 恢复真实定位（移除 provider、还原 appops，并停止后台定位） |
| `[4]` | 改运营商子菜单：回车=应用当前目标；`1~6` 预设（中华电信 / 台湾大哥大 / 远传电信 / 中国移动香港 / NTT docomo / T-Mobile）；`C` 自定义（国家名、运营商名、ISO 两位小写字母；任一项留空取消；输入中的单双引号会被过滤）；`0` 返回 |
| `[5]` | 恢复运营商（Nrfr 还原设定） |
| `[6]` | 改卡 + 前台持续定位 combo（当前目标取自配置）；**改卡阶段失败会自动撤销定位注入并明确提示失败环节** |
| `[7]` | 重新绑定设备（仅 USB；覆盖 MODEL/SERIAL，保留运营商目标、语言、ADB_PATH 等） |
| `[8]` | 位置预设 / 自定义位置：`1~10` 预设（彰化/台北/高雄/香港/东京/纽约/新加坡/伦敦/上海/首尔）；`C` 一行输入 `纬度 经度 [精度]`；选中即设为当前坐标并注入一次 |
| `[B]` | 启动后台持续定位：注入一次后启动独立 PowerShell 刷新进程（每 2 秒读坐标文件），主菜单立即返回可继续操作；后台运行中切坐标会自动生效 |
| `[S]` | 停止后台定位并恢复真实定位 |
| `[L]` | 语言切换：`1` 简体中文 / `2` 繁體中文 / `3` English，立即生效并保存 `LANG` |
| `[9]` | 退出（建议先 `[S]` 停止后台定位） |

> 直接回车默认等于 `1`；菜单、子菜单执行完/取消后自动回到主菜单（失败路径也是）。

### 改卡前预检

选 `[4]` 应用或 `[6]` 改卡、CLI `carrier` 前，脚本依次检查并**直接报出缺失项**：
1. 手机已安装 Nrfr（`pm list packages com.github.nrfr`）；未安装时脚本自动安装同目录 `nrfr.apk`，并确认包名后继续
2. Shizuku 服务运行中（`pidof shizuku_server`）
3. 屏幕已唤醒且未锁屏（`mDreamingLockscreen` / `mShowingLockscreen`）

任一项不满足立即中止，不会进入 Nrfr 界面自动化。首次使用还需在手机上允许 Nrfr 使用 Shizuku。

### 后台定位与状态文件

- 每次后台启动生成随机后缀的临时文件（`%TEMP%\yb_bg_*_<tag>.flag/.txt/.ps1`），活动实例记录写入 `%TEMP%\yb_bg_active.txt`（`PID|RUN|COORD|PIDF|LOG|PS1`）；读取状态时用 `tasklist /FI "PID eq ..." /FI "IMAGENAME eq powershell.exe"` 校验进程真存活，残留或已退出记录自动清理并显示未运行。
- 停止时 `taskkill` 带 `IMAGENAME eq powershell.exe` 过滤，避免 PID 回收误杀其它程序。
- 后台进程依附当前控制台窗口；退出脚本窗口可能一并结束，建议先 `[S]` 停止并恢复。

## 命令行用法（带参数运行，不进入菜单）

```bat
一键改定位.bat 25.0330 121.5654 5        :: 注入一次（纬度 经度 精度）
一键改定位.bat watch 25.0330 121.5654 5  :: 前台持续刷新（stop/q + 回车停止）
一键改定位.bat restore                   :: 恢复真实定位
一键改定位.bat carrier                   :: 按配置当前目标调用 Nrfr 改运营商
一键改定位.bat carrier-restore           :: 恢复运营商
一键改定位.bat combo                     :: 改卡 + 前台持续刷新
一键改定位.bat rebind                    :: 重新绑定设备（仅 USB）
```

坐标范围：|纬度| ≤ 90、|经度| ≤ 180、0 < 精度 ≤ 1000（米），支持负数。成功退出码 0、失败 1。

## 配置文件 `一键改定位.device.ini`

```ini
MODEL=YOUR_MODEL
SERIAL=XXXXXXXXXXXXXXXX
CARRIER_COUNTRY=中国台湾
CARRIER_NAME=中华电信
CARRIER_ISO=tw
LANG=zh-CN
ADB_PATH=C:\path\to\platform-tools\adb.exe
```

- `MODEL` / `SERIAL`：绑定设备（仅首次 USB 绑定生成，或 `[7]`/`rebind`）；手改错一位会被判身份不符并拒绝执行，不会自动覆盖绑定。
- `CARRIER_COUNTRY` / `CARRIER_NAME` / `CARRIER_ISO`：当前运营商目标，缺失默认 `中国台湾 / 中华电信 / tw`。
- `LANG`：`zh-CN`（默认）/ `zh-TW` / `en`。
- `ADB_PATH`：可选，手动指定/粘贴 adb 路径后写入；写错会被跳过并继续按顺序查找。
- 写配置时只重写上述已知字段，**原文件中的未知自定义字段会原样保留**；每次写入后都会回读校验，失败则提示且不误报成功。

## 坐标预设

内置：彰化（23.9606667, 120.4611111）、台北（默认 25.0330, 121.5654）、高雄、香港、东京、纽约、新加坡、伦敦、上海、首尔。新增：在 bat 顶部 `LOCn=序号|纬度|经度|精度` 加一行并调整 `LOC_N`，再在语言目录 `M_CITYn` 三语里补城市名。

## 运营商预设与核对

预设在 Nrfr v1.0.6 实际列表核对：`中华电信`、`台湾大哥大`、`远传电信`（界面用「远传电信」而非「远传电讯」）、`中国移动香港`、`NTT docomo`、`T-Mobile`。自定义运营商名按输入文字**精确匹配**列表，找不到报 `FAIL: carrier not found in Nrfr list`，不会点其他条目；新目标应用失败会自动回滚配置。

## 常见问题与还原

| 现象 | 处理 |
|---|---|
| 模拟定位失效 | 通常因重启手机/定位服务；重跑 `[1]`/`[2]`/`[B]`；拔插线/重启 adb 一般不影响 |
| 还原真实定位 | 菜单 `[3]` 或 CLI `restore`；后台运行先 `[S]` |
| 运营商异常 | `[5]` / `carrier-restore`；若 `sim_alpha` 未变可开关飞行模式或重启；必要时检查 APN/数据 |
| 找不到 adb | 依次自动查找；仍未找到时按 `D` 下载官方 Platform-Tools，或按 `M` 手动指定路径 |
| 改卡失败 | 看预检提示缺 Nrfr / Shizuku / 解锁；确认国家名与运营商名在 Nrfr 列表正确；期间不要动手机 |
| watch 无法用 stop/q | 可能 PowerShell 监听被拦截，脚本会提示并自动退回「任意键停止」 |
| 多语言 | 菜单 `[L]` 切换，立即生效并记忆；非中文系统编码限制见「环境要求」 |
| 换手机/换电脑 | 删 `.device.ini` 重新首次绑定，或 `[7]`；不要复制旧 ini 给新机 |

## 开源与许可

- 本仓库主程序采用 **MIT License**（见 `LICENSE`），再分发时请保留版权与许可声明。
- 随包 `nrfr.apk` 是第三方 APK，包名 `com.github.nrfr`、版本 `1.0.6`；该二进制不由本仓库构建，也不受本仓库 MIT License 覆盖。Nrfr 上游仓库标注 Apache-2.0，许可文本见 `LICENSE-Nrfr-Apache-2.0.txt`；项目地址：[Ackites/Nrfr](https://github.com/Ackites/Nrfr)。当前 APK 的具体构建来源未绑定到仓库 tag/commit，发布者应核对 APK 来源与许可。
- `SHA256SUMS.txt` 列出发布文件的 SHA256，不包含本机 `.device.ini`。**不要提交** `一键改定位.device.ini`（含真实序列号）；`.gitignore` 已排除 `*.device.ini`（保留 `.example`）、`*.tmp`、`*.log`、`*.bak`、`tmp/`。
- 本工具不上传设备数据；用户选择 `D` 时会从 Google 下载 Platform-Tools。使用前请阅读「使用警告」，合规与账号风险由使用者自行承担。

## 语言与系统编码

- 菜单 `[L]` 可切换 简体中文 / 繁體中文 / English，立即生效并写入 `.device.ini` 的 `LANG`。
- 脚本为 GBK(CP936) 编码，面向中文 Windows；非中文系统区域设置下中文界面可能乱码，请将“非 Unicode 程序语言”设为中文(简体，中国) 或控制台代码页设为 936。
