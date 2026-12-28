@echo off
setlocal EnableExtensions EnableDelayedExpansion


rem ============================================================
rem  V6: 设备绑定外置到配置文件 一键改定位.device.ini (与脚本同目录)
rem   * 不再写死型号/序列号; 配置文件内容: MODEL=...  与 SERIAL=... 两行
rem   * 无配置时只允许 USB 设备绑定(读 getprop 显示后 Y/N 确认), 不自动绑定无线/mDNS 设备
rem   * 已绑定时每次按配置校验; 无线第二轮逐个尝试也必须过型号+序列号校验, 不符 disconnect
rem   * USB 设备不是绑定设备时不退出, 继续尝试无线连接已绑定设备; verify_device 先落文件、
rem     由 for /f 按行读取(吃掉行尾 CRLF, 已实测)再 :trim 去掉尾部空格/Tab
rem   * 新增 菜单[7]/rebind: 重新绑定设备(覆盖配置); 删除配置文件也可触发首次绑定
rem   * 输出只显示序列号后 4 位
rem  V4 评审修正:
rem   * mDNS 不再 connect 所有 _adb._tcp: 先按服务名 adb-<本机序列号> 过滤,
rem     连接后用 getprop ro.product.model / ro.serialno 校验是否本机
rem     (型号与序列号以同目录 .device.ini 为准, 不在脚本里写死), 不是就 disconnect 并跳过; 每次执行前再验一次身份
rem   * carrier 幂等: 已是 tw + Chunghwa 直接报已生效; SIM 标签不写死运营商名
rem   * 新增 carrier-restore 恢复运营商; 新增 combo 改卡 + 持续定位
rem   * 坐标校验支持负数并检查范围; 移除全部测试钩子
rem  V3 = V2 + 调用 Nrfr 把 SIM 卡改成 中国台湾 · 中华电信
rem  V2 改动:
rem   1) 所有 adb 命令统一带 -s 序列号, 优先 USB, 多设备不报错
rem   2) Shizuku 启动失败不阻断定位, 且等待重试 6 秒
rem   3) fused + gps + network 三 provider, 并打开定位总开关
rem   4) 支持 watch 模式每 REFRESH 秒重注入, 防止坐标过期
rem   5) 校验改为真实计数, 不再只看最后一条命令
rem   6) 新增 restore 恢复入口; 无线地址改为 mDNS 动态发现
rem 用法:
rem   双击                                     -> 菜单
rem   一键改定位.bat 23.96 120.46 5            -> 注入一次
rem   一键改定位.bat watch 23.96 120.46 5      -> 持续刷新
rem   一键改定位.bat restore                   -> 恢复真实定位
rem   一键改定位.bat carrier                   -> 按配置里当前目标(国家/运营商/ISO)调用 Nrfr 改卡
rem   一键改定位.bat carrier-restore           -> 恢复原运营商设定
rem   一键改定位.bat combo                     -> 改卡 + 持续定位(同菜单 6)
rem   一键改定位.bat rebind                    -> 重新绑定设备(仅 USB, 覆盖配置)
rem ============================================================

set "LAT=25.0330"
set "LON=121.5654"
set "ACC=5"
set "REFRESH=2"
set "WIRELESS="
set "START_SH=/storage/emulated/0/Android/data/moe.shizuku.privileged.api/start.sh"
set "SERIAL="
set "WL_SERIAL="
set "SHIZUKU_OK="
set "SHIZUKU_STATUS="
set "APPLY_FAIL="
set "BAD="
set "MOCK_N=0"
set "NRFR_RES="
set "CFG_FILE=%~dp0一键改定位.device.ini"
set "CFG_MODEL="
set "CFG_SERIAL="
set "CFG_OK="
set "CFG_DISP="
set "SKIP_SERIAL="
set "SER_DISP="
set "USB_COUNT=0"
set "USB_SER="
set "USB_UNAUTH="
set "IS_WL="
set "TRIM="
set "BIND_OK="
set "DEV_OK="
set "V_MODEL="
set "V_SERIAL="
set "CARRIER_FAIL="
set "DEF_COUNTRY=中国台湾"
set "DEF_NAME=中华电信"
set "DEF_ISO=tw"
set "CFG_COUNTRY="
set "CFG_NAME="
set "CFG_ISO="
set "CFG_KWS="
set "CFG_TARGET="
set "PPT="
set "P_COUNTRY="
set "P_NAME="
set "P_ISO="
set "U_COUNTRY="
set "U_NAME="
set "U_ISO="
set "SAVE_OK="
set "RB_COUNTRY="
set "RB_NAME="
set "RB_ISO="
set "S_MODEL="
set "S_SERIAL="
set "S_COUNTRY="
set "S_NAME="
set "S_ISO="
set "TR_OUT="
set "FROM_MENU="
set "BG_RUN="
set "BG_COORD="
set "BG_PIDF="
set "BG_PS1="
set "BG_LOG="
set "BG_ACTIVE=%TEMP%\yb_bg_active.txt"
set "BG_ALIVE="
set "BG_PID="
set "BG_SHOW="
set "P_LAT="
set "P_LON="
set "P_ACC="
set "P_NAME="
set "SEL_LOC="
set "NRFR_SH="
set "CFG_ADB_PATH="
set "S_ADB="
set "IN_ADB="
set "W_FALLBACK="
set "W_TAG="
rem ==== 多语言: 默认简体; 语言目录 S_<zhCN|zhTW|en>_<KEY> 由构建脚本生成 ====
set "LC=zhCN"
set "LANG="
set "CFG_LANG=zh-CN"
set "S_zhCN_M001=  一键改定位 V6  ADB + Shizuku + 模拟定位 + Nrfr 改卡"
set "S_zhTW_M001=  一鍵改定位 V6  ADB + Shizuku + 模擬定位 + Nrfr 改卡"
set "S_en_M001=EasyMockLocator V6  ADB + Shizuku + Location + Nrfr Carrier"
set "S_zhCN_M002=  当前坐标: 纬度 {1}  经度 {2}  精度 {3}m  (默认起点 中国台湾台北)"
set "S_zhTW_M002=  當前座標: 纬度 {1}  經度 {2}  精度 {3}m  (預設起点 中國臺灣臺北)"
set "S_en_M002=Current location: lat {1}  lon {2}  acc {3}m  (default: Taipei, Taiwan)"
set "S_zhCN_M003=  已绑定设备: {1} / {2}"
set "S_zhTW_M003=  已綁定裝置: {1} / {2}"
set "S_en_M003=Bound device: {1} / {2}"
set "S_zhCN_M004=  已绑定设备: 未绑定, 首次运行需 USB 连接并确认 (不会自动绑定无线设备)"
set "S_zhTW_M004=  已綁定裝置: 未綁定, 首次執行需 USB 連線並確認 (不會自動綁定無線裝置)"
set "S_en_M004=Bound device: none. First run needs USB connection + confirmation (wireless devices are never auto-bound)"
set "S_zhCN_M005=  后台定位: 运行中 (每 {1} 秒; 坐标 {2})"
set "S_zhTW_M005=  背景定位: 執行中 (每 {1} 秒; 座標 {2})"
set "S_en_M005=Background location: RUNNING (every {1}s; coords {2})"
set "S_zhCN_M006=  后台定位: 运行中"
set "S_zhTW_M006=  背景定位: 執行中"
set "S_en_M006=Background location: RUNNING"
set "S_zhCN_M007=  后台定位: 未运行"
set "S_zhTW_M007=  背景定位: 未執行"
set "S_en_M007=Background location: not running"
set "S_zhCN_M008=  [1] 注入一次模拟定位 (gps + network + fused)"
set "S_zhTW_M008=  [1] 注入一次模擬定位 (gps + network + fused)"
set "S_en_M008=   [1] Inject mock location once (gps + network + fused)"
set "S_zhCN_M009=  [2] 持续刷新模拟定位 (每 {1} 秒一次)"
set "S_zhTW_M009=  [2] 持續刷新模擬定位 (每 {1} 秒一次)"
set "S_en_M009=   [2] Continuous refresh in foreground (every {1}s)"
set "S_zhCN_M010=      刷新中输入 stop 或 q 后回车 = 停止并自动恢复真实定位; 其他按键/输入忽略"
set "S_zhTW_M010=      刷新中輸入 stop 或 q 後回車 = 停止並自動還原真實定位; 其他按鍵/輸入忽略"
set "S_en_M010=       Type stop or q + Enter = stop and restore real location; other keys/input ignored"
set "S_zhCN_M011=      Ctrl+C 直接中断批处理, 不会自动恢复, 需再选 3 恢复"
set "S_zhTW_M011=      Ctrl+C 直接中斷批处理, 不會自動還原, 需再選 3 還原"
set "S_en_M011=       Ctrl+C aborts the batch immediately without restoring; choose 3 to restore later"
set "S_zhCN_M012=  [3] 恢复真实定位"
set "S_zhTW_M012=  [3] 還原真實定位"
set "S_en_M012=   [3] Restore real location"
set "S_zhCN_M013=  [4] 改运营商 (当前目标: {1} · {2})"
set "S_zhTW_M013=  [4] 改電信業者 (當前目標: {1} · {2})"
set "S_en_M013=   [4] Change carrier (target: {1} / {2})"
set "S_zhCN_M014=  [5] 恢复运营商 (还原 SIM 卡设定)"
set "S_zhTW_M014=  [5] 還原電信業者 (還原 SIM 卡設定)"
set "S_en_M014=   [5] Restore carrier (reset SIM override)"
set "S_zhCN_M015=  [6] 改卡 + 持续定位 一步到位 (当前目标: {1} · {2})"
set "S_zhTW_M015=  [6] 改卡 + 持續定位 一步到位 (當前目標: {1} · {2})"
set "S_en_M015=   [6] Change carrier + watch location (target: {1} / {2})"
set "S_zhCN_M016=  [7] 重新绑定设备 (仅 USB, 读取型号/序列号后确认, 覆盖现有绑定)"
set "S_zhTW_M016=  [7] 重新綁定裝置 (僅 USB, 讀取型號/序列號後確認, 覆蓋現有綁定)"
set "S_en_M016=   [7] Re-bind device (USB only; read model/serial, confirm, overwrite)"
set "S_zhCN_M017=  [8] 位置预设 / 自定义位置 (选中即设为当前坐标并注入一次)"
set "S_zhTW_M017=  [8] 位置預設 / 自訂位置 (選中即設為當前座標並注入一次)"
set "S_en_M017=   [8] Location presets / custom (select = set current coords + inject once)"
set "S_zhCN_M018=  [B] 启动后台持续定位 (每 {1} 秒刷新, 主菜单立即返回, 可继续操作)"
set "S_zhTW_M018=  [B] 啟動背景持續定位 (每 {1} 秒刷新, 主選單立即返回, 可繼續操作)"
set "S_en_M018=   [B] Start background location refresh (every {1}s; returns to menu immediately)"
set "S_zhCN_M019=  [S] 停止后台定位并恢复真实定位"
set "S_zhTW_M019=  [S] 停止背景定位並還原真實定位"
set "S_en_M019=   [S] Stop background location and restore real location"
set "S_zhCN_M021=  [9] 退出"
set "S_zhTW_M021=  [9] 退出"
set "S_en_M021=   [9] Exit"
set "S_zhCN_M022=输入无效, 请重新选择。"
set "S_zhTW_M022=輸入無效, 請重新選擇。"
set "S_en_M022=Invalid input, please choose again."
set "S_zhCN_M023=[*] 后台定位已在运行 (坐标 {1})。如需停止并恢复请选 S。"
set "S_zhTW_M023=[*] 背景定位已在執行 (座標 {1})。如需停止並還原請選 S。"
set "S_en_M023=[*] Background location is already running (coords {1}). Choose S to stop and restore."
set "S_zhCN_M024=[*] 后台定位当前未运行, 无需停止。"
set "S_zhTW_M024=[*] 背景定位當前未執行, 無需停止。"
set "S_en_M024=[*] Background location is not running; nothing to stop."
set "S_zhCN_M025=[*] 正在停止后台定位并恢复真实定位..."
set "S_zhTW_M025=[*] 正在停止背景定位並還原真實定位..."
set "S_en_M025=[*] Stopping background location and restoring real location..."
set "S_zhCN_M026=  选择位置    当前坐标: {1}, {2}  (精度 {3}m)"
set "S_zhTW_M026=  選擇位置    當前座標: {1}, {2}  (精度 {3}m)"
set "S_en_M026=   Locations    Current: {1}, {2}  (acc {3}m)"
set "S_zhCN_M132=   [C] 自定义输入: 一行 纬度 经度 [精度]"
set "S_zhTW_M132=   [C] 自訂輸入: 一行 纬度 經度 [精度]"
set "S_en_M132=    [C] Custom input: one line  lat lon [acc]"
set "S_zhCN_M028=   [0] 返回主菜单"
set "S_zhTW_M028=   [0] 返回主選單"
set "S_en_M028=    [0] Back to main menu"
set "S_zhCN_M029=---- 自定义位置 ----"
set "S_zhTW_M029=---- 自訂位置 ----"
set "S_en_M029=---- Custom location ----"
set "S_zhCN_M030=请输入一行: 纬度 经度 [精度], 用空格分隔, 支持负数; 精度省略时默认 5"
set "S_zhTW_M030=請輸入一行: 纬度 經度 [精度], 用空格分隔, 支持負數; 精度省略時預設 5"
set "S_en_M030=Enter one line: lat lon [acc], space separated, negatives allowed; acc defaults to 5"
set "S_zhCN_M031=例如: 23.96 120.46   或   23.96 120.46 5"
set "S_zhTW_M031=例如: 23.96 120.46   或   23.96 120.46 5"
set "S_en_M031=Examples: 23.96 120.46   or   23.96 120.46 5"
set "S_zhCN_M032=[x] 未输入任何内容, 已取消, 未执行任何操作, 返回主菜单。"
set "S_zhTW_M032=[x] 未輸入任何内容, 已取消, 未執行任何操作, 返回主選單。"
set "S_en_M032=[x] Nothing entered; cancelled, no action taken, returning to main menu."
set "S_zhCN_M033=[x] 格式不对: 至少需要 纬度 和 经度 两个值 (如 23.96 120.46), 未执行任何操作, 返回主菜单。"
set "S_zhTW_M033=[x] 格式不對: 至少需要 纬度 和 經度 兩個值 (如 23.96 120.46), 未執行任何操作, 返回主選單。"
set "S_en_M033=[x] Bad format: need at least lat and lon (e.g. 23.96 120.46); no action taken, returning to main menu."
set "S_zhCN_M034=[x] 输入项过多: 只接受 纬度 经度 [精度] (如 23.96 120.46 5), 未执行任何操作, 返回主菜单。"
set "S_zhTW_M034=[x] 輸入項過多: 只接受 纬度 經度 [精度] (如 23.96 120.46 5), 未執行任何操作, 返回主選單。"
set "S_en_M034=[x] Too many values: only lat lon [acc] accepted (e.g. 23.96 120.46 5); no action taken, returning to main menu."
set "S_zhCN_M035=[x] 输入无效, 未执行任何操作, 返回主菜单。"
set "S_zhTW_M035=[x] 輸入無效, 未執行任何操作, 返回主選單。"
set "S_en_M035=[x] Invalid input; no action taken, returning to main menu."
set "S_zhCN_M036=当前坐标已设为: {1}  (纬度 {2}, 经度 {3}, 精度 {4}m)"
set "S_zhTW_M036=當前座標已設為: {1}  (纬度 {2}, 經度 {3}, 精度 {4}m)"
set "S_en_M036=Current location set to: {1}  (lat {2}, lon {3}, acc {4}m)"
set "S_zhCN_M037=开始注入一次, 完成后自动返回主菜单..."
set "S_zhTW_M037=開始注入一次, 完成後自動返回主選單..."
set "S_en_M037=Injecting once; returning to main menu when done..."
set "S_zhCN_M038=[x] 尚未绑定设备, 请先插 USB 完成绑定 (菜单 1 或 7)后再设置运营商。"
set "S_zhTW_M038=[x] 尚未綁定裝置, 請先插 USB 完成綁定 (選單 1 或 7)後再設定電信業者。"
set "S_en_M038=[x] No device bound yet. Plug in USB and finish binding (menu 1 or 7) before setting carrier."
set "S_zhCN_M039=  改运营商   当前目标: {1} · {2}  (ISO: {3})"
set "S_zhTW_M039=  改電信業者   當前目標: {1} · {2}  (ISO: {3})"
set "S_en_M039=   Change carrier   Target: {1} / {2}  (ISO: {3})"
set "S_zhCN_M040=   [直接回车] 应用当前目标"
set "S_zhTW_M040=   [直接回車] 套用當前目標"
set "S_en_M040=    [Enter] Apply current target"
set "S_zhCN_M041=   [1] 中国台湾 · 中华电信"
set "S_zhTW_M041=   [1] 中國臺灣 · 中華電信"
set "S_en_M041=    [1] Taiwan, China · Chunghwa Telecom"
set "S_zhCN_M042=   [2] 中国台湾 · 台湾大哥大"
set "S_zhTW_M042=   [2] 中國臺灣 · 臺灣大哥大"
set "S_en_M042=    [2] Taiwan, China · Taiwan Mobile"
set "S_zhCN_M043=   [3] 中国台湾 · 远传电信"
set "S_zhTW_M043=   [3] 中國臺灣 · 遠傳電信"
set "S_en_M043=    [3] Taiwan, China · FarEasTone"
set "S_zhCN_M044=   [4] 中国香港 · 中国移动香港"
set "S_zhTW_M044=   [4] 中國香港 · 中國移動香港"
set "S_en_M044=    [4] Hong Kong, China · China Mobile Hong Kong"
set "S_zhCN_M045=   [5] 日本 · NTT docomo"
set "S_zhTW_M045=   [5] 日本 · NTT docomo"
set "S_en_M045=    [5] Japan · NTT docomo"
set "S_zhCN_M046=   [6] 美国 · T-Mobile"
set "S_zhTW_M046=   [6] 美國 · T-Mobile"
set "S_en_M046=    [6] USA · T-Mobile"
set "S_zhCN_M047=   [C] 自定义输入 (国家名 / 运营商名 / ISO 代码)"
set "S_zhTW_M047=   [C] 自訂輸入 (國家名 / 電信業者名 / ISO 代碼)"
set "S_en_M047=    [C] Custom input (country / carrier / ISO code)"
set "S_zhCN_M048=[OK] 当前目标已设为 {1} · {2} (ISO {3}), 开始应用..."
set "S_zhTW_M048=[OK] 當前目標已設為 {1} · {2} (ISO {3}), 開始套用..."
set "S_en_M048=[OK] Target set to {1} / {2} (ISO {3}), applying..."
set "S_zhCN_M049=---- 自定义运营商 (任一项留空 = 取消, 不执行、不改配置) ----"
set "S_zhTW_M049=---- 自訂電信業者 (任一項留空 = 取消, 不執行、不改設定) ----"
set "S_en_M049=---- Custom carrier (leave any field empty = cancel, no action, config unchanged) ----"
set "S_zhCN_M050=[x] ISO 国家代码必须是 2 个小写字母 (如 tw / hk / jp / us), 已取消且不改配置。"
set "S_zhTW_M050=[x] ISO 國家代碼必須是 2 個小寫字母 (如 tw / hk / jp / us), 已取消且不改設定。"
set "S_en_M050=[x] ISO code must be 2 lowercase letters (e.g. tw / hk / jp / us); cancelled, config unchanged."
set "S_zhCN_M051=已取消, 不执行、不改配置。"
set "S_zhTW_M051=已取消, 不執行、不改設定。"
set "S_en_M051=Cancelled; nothing executed, config unchanged."
set "S_zhCN_M052=[x] 找不到 adb.exe, 应在 桌面\*\ADB\platform-tools\ 下"
set "S_zhTW_M052=[x] 找不到 adb.exe, 應在 桌面\*\ADB\platform-tools\ 下"
set "S_en_M052=[x] adb.exe not found. Expected under Desktop\*\ADB\platform-tools\"
set "S_zhCN_M053=[x] 没有可用设备: 请插好 USB 并确认 USB 调试已开"
set "S_zhTW_M053=[x] 沒有可用裝置: 請插好 USB 並確認 USB 偵錯已開"
set "S_en_M053=[x] No device available: plug in USB and make sure USB debugging is on"
set "S_zhCN_M054=    手机上弹出'允许 USB 调试'时记得点允许"
set "S_zhTW_M054=    手機上彈出'允許 USB 偵錯'時記得点允許"
set "S_en_M054=     Tap Allow when the phone asks to allow USB debugging"
set "S_zhCN_M055=[注意] 当前无线连接不是已绑定设备: model=[{1}] serial=[{2}], 断开它并继续查找..."
set "S_zhTW_M055=[注意] 當前無線連線不是已綁定裝置: model=[{1}] serial=[{2}], 斷開它並繼續查找..."
set "S_en_M055=[Note] Current wireless connection is not the bound device: model=[{1}] serial=[{2}]; disconnecting and searching..."
set "S_zhCN_M056=[x] 未找到已绑定设备 {1} / {2}, 拒绝执行。"
set "S_zhTW_M056=[x] 未找到已綁定裝置 {1} / {2}, 拒絕執行。"
set "S_en_M056=[x] Bound device {1} / {2} not found; refusing to run."
set "S_zhCN_M057=    如确为你的手机: 菜单 7 或命令行 rebind 重新绑定。"
set "S_zhTW_M057=    如確為你的手機: 選單 7 或命令行 rebind 重新綁定。"
set "S_en_M057=     If it is your phone: re-bind via menu 7 or command rebind."
set "S_zhCN_M058=[注意] 当前 USB 设备不是已绑定设备 (model=[{1}] serial=[{2}])"
set "S_zhTW_M058=[注意] 當前 USB 裝置不是已綁定裝置 (model=[{1}] serial=[{2}])"
set "S_en_M058=[Note] Current USB device is not the bound device (model=[{1}] serial=[{2}])"
set "S_zhCN_M059=    不退出, 继续尝试通过无线连接已绑定设备 {1} / {2} ..."
set "S_zhTW_M059=    不退出, 繼續尝試通過無線連線已綁定裝置 {1} / {2} ..."
set "S_en_M059=     Not exiting; trying to reach bound device {1} / {2} over wireless..."
set "S_zhCN_M060=[x] 未找到已绑定设备, 拒绝执行。"
set "S_zhTW_M060=[x] 未找到已綁定裝置, 拒絕執行。"
set "S_en_M060=[x] Bound device not found; refusing to run."
set "S_zhCN_M061=    请插回已绑定的 {1} / {2}, 或菜单 7 / rebind 重新绑定。"
set "S_zhTW_M061=    請插回已綁定的 {1} / {2}, 或選單 7 / rebind 重新綁定。"
set "S_en_M061=     Plug back bound device {1} / {2}, or re-bind via menu 7 / rebind."
set "S_zhCN_M062=[OK] 重新绑定完成, 之后统一按配置文件校验。"
set "S_zhTW_M062=[OK] 重新綁定完成, 之後統一按設定檔案驗證。"
set "S_en_M062=[OK] Re-bind complete; future runs verify against the config file."
set "S_zhCN_M063=[x] 设备校验异常, 拒绝执行。"
set "S_zhTW_M063=[x] 裝置驗證異常, 拒絕執行。"
set "S_en_M063=[x] Device verification anomaly; refusing to run."
set "S_zhCN_M064=[4/4] 注入模拟定位: {1}, {2}  acc={3}m"
set "S_zhTW_M064=[4/4] 注入模擬定位: {1}, {2}  acc={3}m"
set "S_en_M064=[4/4] Injecting mock location: {1}, {2}  acc={3}m"
set "S_zhCN_M065=[x] 有 provider 注入失败"
set "S_zhTW_M065=[x] 有 provider 注入失敗"
set "S_en_M065=[x] Some provider injection failed"
set "S_zhCN_M066=[OK] 完成。模拟定位是运行时状态: 重启手机或 adbd 重启 (如重插数据线、切换 USB/网络调试模式)后失效, 重跑本脚本即可恢复。"
set "S_zhTW_M066=[OK] 完成。模擬定位是執行時狀態: 重啟手機或 adbd 重啟 (如重插資料線、切換 USB/網路偵錯模式)後失效, 重跑本腳本即可還原。"
set "S_en_M066=[OK] Done. Mock location is runtime state: it is lost after reboot or adbd restart (e.g. replugging USB or switching USB/network debug mode); rerun this script to restore."
set "S_zhCN_M067=      等待 USB 设备 6 秒..."
set "S_zhTW_M067=      等待 USB 裝置 6 秒..."
set "S_en_M067=      Waiting 6 seconds for USB device..."
set "S_zhCN_M068=      未发现 USB 设备, 尝试无线调试地址..."
set "S_zhTW_M068=      未發現 USB 裝置, 尝試無線偵錯地址..."
set "S_en_M068=      No USB device found; trying wireless debug address..."
set "S_zhCN_M069=      mDNS 发现: {1}"
set "S_zhTW_M069=      mDNS 發現: {1}"
set "S_en_M069=      mDNS found: {1}"
set "S_zhCN_M070=      [跳过] {1} 身份不符: model=[{2}] serial=[{3}]"
set "S_zhTW_M070=      [略過] {1} 身份不符: model=[{2}] serial=[{3}]"
set "S_en_M070=      [Skip] {1} identity mismatch: model=[{2}] serial=[{3}]"
set "S_zhCN_M071=      [尝试已有无线连接] {1}"
set "S_zhTW_M071=      [尝試已有無線連線] {1}"
set "S_en_M071=      [Trying existing wireless] {1}"
set "S_zhCN_M072=      [ok] {1} 校验通过, 使用该无线连接"
set "S_zhTW_M072=      [ok] {1} 驗證通過, 使用該無線連線"
set "S_en_M072=      [ok] {1} verified, using this wireless connection"
set "S_zhCN_M073=      [跳过] {1} 身份不符: model=[{2}] serial=[{3}], 已断开"
set "S_zhTW_M073=      [略過] {1} 身份不符: model=[{2}] serial=[{3}], 已斷開"
set "S_en_M073=      [Skip] {1} identity mismatch: model=[{2}] serial=[{3}], disconnected"
set "S_zhCN_M074=[x] 写入配置文件失败或回读内容不一致: {1}"
set "S_zhTW_M074=[x] 寫入設定檔案失敗或回讀内容不一致: {1}"
set "S_en_M074=[x] Failed to write config or read-back mismatch: {1}"
set "S_zhCN_M075=    请检查该目录/文件是否可写, 本次修改未生效。"
set "S_zhTW_M075=    請檢查該目錄/檔案是否可寫, 本次修改未生效。"
set "S_en_M075=     Check whether the folder/file is writable; this change did not take effect."
set "S_zhCN_M076=[x] 保存运营商目标失败, 原配置未改。"
set "S_zhTW_M076=[x] 儲存電信業者目標失敗, 原設定未改。"
set "S_en_M076=[x] Saving carrier target failed; original config kept."
set "S_zhCN_M077=[OK] 配置已写入并回读校验: 运营商目标 {1} · {2} (ISO {3}), MODEL/SERIAL 保持不变。"
set "S_zhTW_M077=[OK] 設定已寫入並回讀驗證: 電信業者目標 {1} · {2} (ISO {3}), MODEL/SERIAL 保持不變。"
set "S_en_M077=[OK] Config written and verified: carrier target {1} / {2} (ISO {3}); MODEL/SERIAL unchanged."
set "S_zhCN_M079=[x] 未发现已授权的 USB 设备, 无法绑定。"
set "S_zhTW_M079=[x] 未發現已授權的 USB 裝置, 無法綁定。"
set "S_en_M079=[x] No authorized USB device found; cannot bind."
set "S_zhCN_M080=    请先插好你的手机并确认 USB 调试已开启, 再运行本脚本/选择重新绑定。"
set "S_zhTW_M080=    請先插好你的手機並確認 USB 偵錯已開啟, 再執行本腳本/選擇重新綁定。"
set "S_en_M080=     Plug in your phone, enable USB debugging, then run this script / choose re-bind."
set "S_zhCN_M081=    不会从无线/mDNS 发现的设备自动绑定, 以免绑到局域网里别人的手机。"
set "S_zhTW_M081=    不會從無線/mDNS 發現的裝置自動綁定, 以免綁到局域網裡别人的手機。"
set "S_en_M081=     Wireless/mDNS devices are never auto-bound, to avoid binding someone else's phone."
set "S_zhCN_M082=[x] 检测到多台 USB 设备, 请只保留要绑定的那一台后再试。"
set "S_zhTW_M082=[x] 檢測到多臺 USB 裝置, 請只保留要綁定的那一臺後再試。"
set "S_en_M082=[x] Multiple USB devices detected; keep only the one to bind and retry."
set "S_zhCN_M083=[*] 正在通过 USB 读取设备信息..."
set "S_zhTW_M083=[*] 正在通過 USB 讀取裝置訊息..."
set "S_en_M083=[*] Reading device info over USB..."
set "S_zhCN_M084=[x] 读取设备型号失败, 绑定取消。"
set "S_zhTW_M084=[x] 讀取裝置型號失敗, 綁定取消。"
set "S_en_M084=[x] Failed to read device model; binding cancelled."
set "S_zhCN_M085=[x] 读取设备序列号失败, 绑定取消。"
set "S_zhTW_M085=[x] 讀取裝置序列號失敗, 綁定取消。"
set "S_en_M085=[x] Failed to read device serial; binding cancelled."
set "S_zhCN_M086=    型号  : {1}"
set "S_zhTW_M086=    型號  : {1}"
set "S_en_M086=     Model : {1}"
set "S_zhCN_M087=    序列号: {1} (打码, 仅显示后 4 位)"
set "S_zhTW_M087=    序列號: {1} (打碼, 僅顯示後 4 位)"
set "S_en_M087=     Serial: {1} (masked, last 4 chars only)"
set "S_zhCN_M088=    完整序列号只会写入同目录配置文件 {1}"
set "S_zhTW_M088=    完整序列號只會寫入同目錄設定檔案 {1}"
set "S_en_M088=     Full serial is only written to config {1}"
set "S_zhCN_M089=已取消绑定, 未写入配置文件。"
set "S_zhTW_M089=已取消綁定, 未寫入設定檔案。"
set "S_en_M089=Binding cancelled; config not written."
set "S_zhCN_M090=[OK] 已绑定: {1} / {2}"
set "S_zhTW_M090=[OK] 已綁定: {1} / {2}"
set "S_en_M090=[OK] Bound: {1} / {2}"
set "S_zhCN_M091=     配置已写入并回读校验通过 (含当前运营商目标 {1} · {2}): {3}"
set "S_zhTW_M091=     設定已寫入並回讀驗證通過 (含當前電信業者目標 {1} · {2}): {3}"
set "S_en_M091=     Config written and verified (carrier target {1} / {2}): {3}"
set "S_zhCN_M092=      启动 Shizuku 服务..."
set "S_zhTW_M092=      啟動 Shizuku 服務..."
set "S_en_M092=      Starting Shizuku service..."
set "S_zhCN_M093=[x] {1} 不是合法数字: [{2}]"
set "S_zhTW_M093=[x] {1} 不是合法數字: [{2}]"
set "S_en_M093=[x] {1} is not a valid number: [{2}]"
set "S_zhCN_M094=[x] {1} 超出范围: [{2}], 绝对值须在 0 ^~ {3} 之间"
set "S_zhTW_M094=[x] {1} 超出範圍: [{2}], 絕對值須在 0 ^~ {3} 之間"
set "S_en_M094=[x] {1} out of range: [{2}], absolute value must be within 0 ~ {3}"
set "S_zhCN_M095=[x] 精度 不是合法数字: [{1}]"
set "S_zhTW_M095=[x] 精度 不是合法數字: [{1}]"
set "S_en_M095=[x] Accuracy is not a valid number: [{1}]"
set "S_zhCN_M096=[x] 精度 超出范围: [{1}], 须在 0 ^~ 1000m 之间"
set "S_zhTW_M096=[x] 精度 超出範圍: [{1}], 須在 0 ^~ 1000m 之間"
set "S_en_M096=[x] Accuracy out of range: [{1}], must be within 0 ~ 1000m"
set "S_zhCN_M097=[x] 精度 必须大于 0: [{1}]"
set "S_zhTW_M097=[x] 精度 必須大於 0: [{1}]"
set "S_en_M097=[x] Accuracy must be > 0: [{1}]"
set "S_zhCN_M098=      [注意] {1} 不可用, 已跳过"
set "S_zhTW_M098=      [注意] {1} 不可用, 已略過"
set "S_en_M098=      [Note] {1} unavailable, skipped"
set "S_zhCN_M099=      [x] {1} 设点失败"
set "S_zhTW_M099=      [x] {1} 設点失敗"
set "S_en_M099=      [x] {1} set-location failed"
set "S_zhCN_M100=      [ok] {1} 已注入"
set "S_zhTW_M100=      [ok] {1} 已注入"
set "S_en_M100=      [ok] {1} injected"
set "S_zhCN_M101=---------- 校验 ----------"
set "S_zhTW_M101=---------- 驗證 ----------"
set "S_en_M101=---------- Verification ----------"
set "S_zhCN_M102=[OK] 校验通过: 共 {1} 个 provider 返回 mock 位置"
set "S_zhTW_M102=[OK] 驗證通過: 共 {1} 個 provider 返回 mock 位置"
set "S_en_M102=[OK] Verified: {1} providers returning mock location"
set "S_zhCN_M103=[x] 校验失败: 只有 {1} 个 provider 生效"
set "S_zhTW_M103=[x] 驗證失敗: 只有 {1} 個 provider 生效"
set "S_en_M103=[x] Verification failed: only {1} providers active"
set "S_zhCN_M104=[*] 持续刷新中, 每 {1} 秒重注入一次"
set "S_zhTW_M104=[*] 持續刷新中, 每 {1} 秒重注入一次"
set "S_en_M104=[*] Continuous refresh active, re-injecting every {1}s"
set "S_zhCN_M105=    停止方法: 输入 stop 或 q 后按回车, 才会停止刷新并恢复真实定位"
set "S_zhTW_M105=    停止方法: 輸入 stop 或 q 後按回車, 才會停止刷新並還原真實定位"
set "S_en_M105=     To stop: type stop or q then Enter -> stops refresh and restores real location"
set "S_zhCN_M106=    其他按键/输入全部忽略并继续刷新; Ctrl+C 直接中断批处理, 不会自动恢复"
set "S_zhTW_M106=    其他按鍵/輸入全部忽略並繼續刷新; Ctrl+C 直接中斷批处理, 不會自動還原"
set "S_en_M106=     Other keys/input are ignored and refresh continues; Ctrl+C aborts batch without restoring"
set "S_zhCN_M107=    请在下方输入命令:"
set "S_zhTW_M107=    請在下方輸入命令:"
set "S_en_M107=     Type a command below:"
set "S_zhCN_M108=  [{1}] 第 {2} 次刷新"
set "S_zhTW_M108=  [{1}] 第 {2} 次刷新"
set "S_en_M108=  [{1}] refresh #{2}"
set "S_zhCN_M109=  [忽略] 输入 '{1}' 不是停止指令 (必须输入 stop 或 q 并回车), 继续刷新..."
set "S_zhTW_M109=  [忽略] 輸入 '{1}' 不是停止指令 (必須輸入 stop 或 q 並回車), 繼續刷新..."
set "S_en_M109=  [Ignored] '{1}' is not a stop command (must type stop or q + Enter); continuing..."
set "S_zhCN_M110=[*] 收到停止指令 '{1}', 停止刷新并恢复真实定位..."
set "S_zhTW_M110=[*] 收到停止指令 '{1}', 停止刷新並還原真實定位..."
set "S_en_M110=[*] Got stop command '{1}', stopping refresh and restoring real location..."
set "S_zhCN_M111=[OK] 已恢复真实定位。"
set "S_zhTW_M111=[OK] 已還原真實定位。"
set "S_en_M111=[OK] Real location restored."
set "S_zhCN_M112=[*] 应用失败, 回滚运营商目标为 {1} · {2} (ISO {3}) ..."
set "S_zhTW_M112=[*] 套用失敗, 回滚電信業者目標為 {1} · {2} (ISO {3}) ..."
set "S_en_M112=[*] Apply failed; rolling back carrier target to {1} / {2} (ISO {3})..."
set "S_zhCN_M113=[*] 调用 Nrfr 改卡: {1} · {2}  (ISO {3}; 期间不要动手机; 已生效会自动跳过)"
set "S_zhTW_M113=[*] 調用 Nrfr 改卡: {1} · {2}  (ISO {3}; 期間不要動手機; 已生效會自動略過)"
set "S_en_M113=[*] Calling Nrfr: {1} / {2}  (ISO {3}; do not touch the phone; skipped if already active)"
set "S_zhCN_M114=      [=] {1}"
set "S_zhTW_M114=      [=] {1}"
set "S_en_M114=      [=] {1}"
set "S_zhCN_M115=      [OK] 运营商已是 {1} · {2}, 无需重复操作。"
set "S_zhTW_M115=      [OK] 電信業者已是 {1} · {2}, 無需重複操作。"
set "S_en_M115=      [OK] Carrier is already {1} / {2}; nothing to do."
set "S_zhCN_M116=      [ok] {1}"
set "S_zhTW_M116=      [ok] {1}"
set "S_en_M116=      [ok] {1}"
set "S_zhCN_M117=      [OK] Nrfr 已把 SIM 卡覆写为 {1} · {2}。还原用菜单 5 或 carrier-restore。"
set "S_zhTW_M117=      [OK] Nrfr 已把 SIM 卡覆寫為 {1} · {2}。還原用選單 5 或 carrier-restore。"
set "S_en_M117=      [OK] Nrfr overrode SIM to {1} / {2}. Restore with menu 5 or carrier-restore."
set "S_zhCN_M118=      [x] {1}"
set "S_zhTW_M118=      [x] {1}"
set "S_en_M118=      [x] {1}"
set "S_zhCN_M119=      [x] 改卡失败 ({1} · {2})。请核对国家名/运营商名是否在 Nrfr 列表里; 首次使用还需在手机上允许 Nrfr 使用 Shizuku。"
set "S_zhTW_M119=      [x] 改卡失敗 ({1} · {2})。請核對國家名/電信業者名是否在 Nrfr 列表裡; 首次使用還需在手機上允許 Nrfr 使用 Shizuku。"
set "S_en_M119=      [x] Carrier change failed ({1} / {2}). Check the country/carrier names exist in Nrfr's list; first use also requires allowing Shizuku for Nrfr on the phone."
set "S_zhCN_M120=[*] 恢复运营商: 调用 Nrfr 還原設定..."
set "S_zhTW_M120=[*] 還原電信業者: 調用 Nrfr 還原設定..."
set "S_en_M120=[*] Restore carrier: invoking Nrfr restore..."
set "S_zhCN_M121=[x] 恢复运营商失败: {1}"
set "S_zhTW_M121=[x] 還原電信業者失敗: {1}"
set "S_en_M121=[x] Restore carrier failed: {1}"
set "S_zhCN_M122=[OK] 已还原运营商设定。若 sim_alpha 仍是旧名, 开关飞行模式或重启后刷新。"
set "S_zhTW_M122=[OK] 已還原電信業者設定。若 sim_alpha 仍是舊名, 開關飛行模式或重啟後刷新。"
set "S_en_M122=[OK] Carrier settings restored. If sim_alpha still shows the old name, toggle airplane mode or reboot to refresh."
set "S_zhCN_M123=[3/4] 恢复真实定位..."
set "S_zhTW_M123=[3/4] 還原真實定位..."
set "S_en_M123=[3/4] Restoring real location..."
set "S_zhCN_M124=[OK] 已移除测试 provider 并还原 appops。"
set "S_zhTW_M124=[OK] 已移除測試 provider 並還原 appops。"
set "S_en_M124=[OK] Test providers removed and appops restored."
set "S_zhCN_M125=提示: 如开发者选项里选过模拟位置信息应用, 需在手机上手动改回'无'。"
set "S_zhTW_M125=提示: 如開發者選項裡選過模擬位置訊息套用, 需在手機上手動改回'無'。"
set "S_en_M125=Note: if a mock location app was selected in Developer options, manually set it back to None on the phone."
set "S_zhCN_M126=[x] 后台定位启动失败, 正在恢复真实定位..."
set "S_zhTW_M126=[x] 背景定位啟動失敗, 正在還原真實定位..."
set "S_en_M126=[x] Background location failed to start; restoring real location..."
set "S_zhCN_M127=[OK] 后台定位已启动: PID {1}, 每 {2} 秒刷新坐标 {3}, {4} (精度 {5}m)"
set "S_zhTW_M127=[OK] 背景定位已啟動: PID {1}, 每 {2} 秒刷新座標 {3}, {4} (精度 {5}m)"
set "S_en_M127=[OK] Background location started: PID {1}, refreshing {3}, {4} every {2}s (acc {5}m)"
set "S_zhCN_M128=     主菜单已可继续操作 (改运营商、切换位置、注入等); 选 [S] 停止后台定位并恢复真实定位。"
set "S_zhTW_M128=     主選單已可繼續操作 (改電信業者、切換位置、注入等); 選 [S] 停止背景定位並還原真實定位。"
set "S_en_M128=     Main menu is ready (change carrier, switch location, etc.); choose [S] to stop background location and restore."
set "S_zhCN_M129=     最近一次刷新记录: {1}"
set "S_zhTW_M129=     最近一次刷新記錄: {1}"
set "S_en_M129=     Latest refresh log: {1}"
set "S_zhCN_M130=3 秒后自动返回主菜单, 可继续选择其他功能..."
set "S_zhTW_M130=3 秒後自動返回主選單, 可繼續選擇其他功能..."
set "S_en_M130=Returning to main menu in 3 seconds; choose another function..."
set "S_zhCN_M131=操作未完成或已取消, 3 秒后自动返回主菜单..."
set "S_zhTW_M131=操作未完成或已取消, 3 秒後自動返回主選單..."
set "S_en_M131=Operation incomplete or cancelled; returning to main menu in 3 seconds..."
set "S_zhCN_P001=请输入序号或字母后回车, 直接回车=1: "
set "S_zhTW_P001=請輸入序號或字母後回車, 直接回車=1: "
set "S_en_P001=Enter number/letter + Enter (Enter = 1): "
set "S_zhCN_P002=请输入地点序号 / C / 0 后回车: "
set "S_zhTW_P002=請輸入地点序號 / C / 0 後回車: "
set "S_en_P002=Enter location number / C / 0 + Enter: "
set "S_zhCN_P003=请输入 纬度 经度 [精度]: "
set "S_zhTW_P003=請輸入 纬度 經度 [精度]: "
set "S_en_P003=Enter lat lon [acc]: "
set "S_zhCN_P004=请输入选项后回车 (直接回车 = 应用当前目标): "
set "S_zhTW_P004=請輸入選項後回車 (直接回車 = 套用當前目標): "
set "S_en_P004=Enter option + Enter (Enter = apply current target): "
set "S_zhCN_P005=国家名 (如 中国台湾 / 中国香港 / 日本 / 美国): "
set "S_zhTW_P005=國家名 (如 中國臺灣 / 中國香港 / 日本 / 美國): "
set "S_en_P005=Country name (e.g. 中国台湾 / 中国香港 / 日本 / 美国): "
set "S_zhCN_P006=运营商名 (以 Nrfr 列表文字为准, 如 香港电讯 / Verizon / 中国移动): "
set "S_zhTW_P006=電信業者名 (以 Nrfr 列表文字為准, 如 香港電訊 / Verizon / 中國移動): "
set "S_en_P006=Carrier name (exactly as in Nrfr list, e.g. 香港电讯 / Verizon / 中国移动): "
set "S_zhCN_P007=ISO 国家代码 (2 个小写字母, 如 tw / hk / jp / us): "
set "S_zhTW_P007=ISO 國家代碼 (2 個小寫字母, 如 tw / hk / jp / us): "
set "S_en_P007=ISO country code (2 lowercase letters, e.g. tw / hk / jp / us): "
set "S_zhCN_P008=确认把这台设备绑定为脚本设备? 输入 Y 确认 / N 取消: "
set "S_zhTW_P008=確認把這臺裝置綁定為腳本裝置? 輸入 Y 確認 / N 取消: "
set "S_en_P008=Bind this device as the script device? Type Y to confirm / N to cancel: "
set "S_zhCN_M_TITLE=一键改定位 V6  ADB + Shizuku + 模拟定位 + Nrfr 改卡"
set "S_zhTW_M_TITLE=一鍵改定位 V6  ADB + Shizuku + 模擬定位 + Nrfr 改卡"
set "S_en_M_TITLE=EasyMockLocator V6  ADB + Shizuku + Location + Nrfr Carrier"
set "S_zhCN_M_STATUS_RUN=运行中"
set "S_zhTW_M_STATUS_RUN=執行中"
set "S_en_M_STATUS_RUN=running"
set "S_zhCN_M_STATUS_NA=未启动, 不影响改定位"
set "S_zhTW_M_STATUS_NA=未啟動, 不影响改定位"
set "S_en_M_STATUS_NA=not started (does not block location)"
set "S_zhCN_M_LABEL_LAT=纬度"
set "S_zhTW_M_LABEL_LAT=纬度"
set "S_en_M_LABEL_LAT=lat"
set "S_zhCN_M_LABEL_LON=经度"
set "S_zhTW_M_LABEL_LON=經度"
set "S_en_M_LABEL_LON=lon"
set "S_zhCN_M_CUSTOM_NAME=自定义"
set "S_zhTW_M_CUSTOM_NAME=自訂"
set "S_en_M_CUSTOM_NAME=Custom"
set "S_zhCN_M_CITY1=彰化"
set "S_zhTW_M_CITY1=彰化"
set "S_en_M_CITY1=Changhua"
set "S_zhCN_M_CITY2=台北"
set "S_zhTW_M_CITY2=臺北"
set "S_en_M_CITY2=Taipei"
set "S_zhCN_M_CITY3=高雄"
set "S_zhTW_M_CITY3=高雄"
set "S_en_M_CITY3=Kaohsiung"
set "S_zhCN_M_CITY4=香港"
set "S_zhTW_M_CITY4=香港"
set "S_en_M_CITY4=Hong Kong"
set "S_zhCN_M_CITY5=东京"
set "S_zhTW_M_CITY5=東京"
set "S_en_M_CITY5=Tokyo"
set "S_zhCN_M_CITY6=纽约"
set "S_zhTW_M_CITY6=纽约"
set "S_en_M_CITY6=New York"
set "S_zhCN_M_CITY7=新加坡"
set "S_zhTW_M_CITY7=新加坡"
set "S_en_M_CITY7=Singapore"
set "S_zhCN_M_CITY8=伦敦"
set "S_zhTW_M_CITY8=伦敦"
set "S_en_M_CITY8=London"
set "S_zhCN_M_CITY9=上海"
set "S_zhTW_M_CITY9=上海"
set "S_en_M_CITY9=Shanghai"
set "S_zhCN_M_CITY10=首尔"
set "S_zhTW_M_CITY10=首爾"
set "S_en_M_CITY10=Seoul"
set "S_zhCN_L_TITLE=语言 / Language"
set "S_zhTW_L_TITLE=語言 / Language"
set "S_en_L_TITLE=Language / 语言"
set "S_zhCN_L_CUR=当前语言: {1}"
set "S_zhTW_L_CUR=當前語言: {1}"
set "S_en_L_CUR=Current language: {1}"
set "S_zhCN_L_MENU1=[1] 简体中文"
set "S_zhTW_L_MENU1=[1] 簡體中文"
set "S_en_L_MENU1=[1] 简体中文 (Simplified Chinese)"
set "S_zhCN_L_MENU2=[2] 繁體中文"
set "S_zhTW_L_MENU2=[2] 繁體中文"
set "S_en_L_MENU2=[2] 繁體中文 (Traditional Chinese)"
set "S_zhCN_L_MENU3=[3] English"
set "S_zhTW_L_MENU3=[3] English"
set "S_en_L_MENU3=[3] English"
set "S_zhCN_L_MENU0=[0] 返回主菜单"
set "S_zhTW_L_MENU0=[0] 返回主選單"
set "S_en_L_MENU0=[0] Back to main menu"
set "S_zhCN_L_PROMPT=请输入语言序号 / 0 后回车: "
set "S_zhTW_L_PROMPT=請輸入語言序號 / 0 後回車: "
set "S_en_L_PROMPT=Enter language number / 0 + Enter: "
set "S_zhCN_L_CHANGED=语言已切换并保存到配置。"
set "S_zhTW_L_CHANGED=語言已切換並儲存到設定。"
set "S_en_L_CHANGED=Language switched and saved to config."
set "S_zhCN_L_BAD=输入无效, 请重新选择。"
set "S_zhTW_L_BAD=輸入無效, 請重新選擇。"
set "S_en_L_BAD=Invalid input, please choose again."
set "S_zhCN_L_SAVE_WARN=写入配置失败, 语言切换未保存。"
set "S_zhTW_L_SAVE_WARN=寫入設定失敗, 語言切換未儲存。"
set "S_en_L_SAVE_WARN=Failed to write config; language change not saved."
set "S_zhCN_L_NAME_ZHCN=简体中文"
set "S_zhTW_L_NAME_ZHCN=簡體中文"
set "S_en_L_NAME_ZHCN=简体中文"
set "S_zhCN_L_NAME_ZHTW=繁體中文"
set "S_zhTW_L_NAME_ZHTW=繁體中文"
set "S_en_L_NAME_ZHTW=繁體中文"
set "S_zhCN_L_NAME_EN=English"
set "S_zhTW_L_NAME_EN=English"
set "S_en_L_NAME_EN=English"
set "S_zhCN_M_LOC_ITEM=   [{1}] {2} ({3}, {4}, 精度 {5}m)"
set "S_zhTW_M_LOC_ITEM=   [{1}] {2} ({3}, {4}, 精度 {5}m)"
set "S_en_M_LOC_ITEM=   [{1}] {2} ({3}, {4}, acc {5}m)"
set "S_zhCN_M_REDIR_MSG=3 秒后自动返回主菜单, 可继续选择其他功能..."
set "S_zhTW_M_REDIR_MSG=3 秒後自動返回主選單, 可繼續選擇其他功能..."
set "S_en_M_REDIR_MSG=Returning to main menu in 3 seconds; choose another function..."
set "S_zhCN_M_FAIL_MSG=操作未完成或已取消, 3 秒后自动返回主菜单..."
set "S_zhTW_M_FAIL_MSG=操作未完成或已取消, 3 秒後自動返回主選單..."
set "S_en_M_FAIL_MSG=Operation incomplete or cancelled; returning to main menu in 3 seconds..."
set "S_zhCN_M_UNAUTH_MSG=     检测到 USB 设备但尚未授权: 请在手机上点'允许 USB 调试'后重试。"
set "S_zhTW_M_UNAUTH_MSG=     檢測到 USB 裝置但尚未授權: 請在手機上点'允許 USB 偵錯'後重試。"
set "S_en_M_UNAUTH_MSG=     USB device detected but not authorized yet: tap 'Allow USB debugging' on the phone and retry."
set "S_zhCN_L_LANGMENU_ITEM=   [L] 语言 / Language (简体中文 / 繁體中文 / English)"
set "S_zhTW_L_LANGMENU_ITEM=   [L] 語言 / Language (簡體中文 / 繁體中文 / English)"
set "S_en_L_LANGMENU_ITEM=   [L] Language (简体中文 / 繁體中文 / English)"
set "S_zhCN_M_DEV_LINE=[2/4] 设备: {1}"
set "S_zhTW_M_DEV_LINE=[2/4] 裝置: {1}"
set "S_en_M_DEV_LINE=[2/4] Device: {1}"
set "S_zhCN_M_BIND_TITLE=  设备绑定 (仅使用 USB 连接的设备, 不会绑定无线/mDNS 设备)"
set "S_zhTW_M_BIND_TITLE=  裝置綁定 (僅使用 USB 連線的裝置, 不會綁定無線/mDNS 裝置)"
set "S_en_M_BIND_TITLE=  Device binding (USB only; wireless/mDNS devices are never bound)"

goto :helpers_done

set "S_zhCN_M_ADB_NEED=[x] 未找到可用的 adb.exe。"
set "S_zhTW_M_ADB_NEED=[x] 找不到可用的 adb.exe。"
set "S_en_M_ADB_NEED=[x] No usable adb.exe was found."

set "S_zhCN_M_ADB_BAD=[x] 该路径无效或 adb version 验证失败，请重新输入（直接回车退出）。"
set "S_zhTW_M_ADB_BAD=[x] 該路径無效或 adb version 驗證失敗，請重新輸入（直接回車退出）。"
set "S_en_M_ADB_BAD=[x] Invalid path or adb version check failed; try again (press Enter empty to exit)."

set "S_zhCN_M_ADB_SAVED=[OK] 已找到有效 adb 并写入配置 ADB_PATH: {1}"
set "S_zhTW_M_ADB_SAVED=[OK] 已找到有效 adb 並寫入設定 ADB_PATH: {1}"
set "S_en_M_ADB_SAVED=[OK] Valid adb found and saved to config ADB_PATH: {1}"

set "S_zhCN_M_ADB_DL=已取消 ADB 设置。可从 Google 官方页获取 Platform-Tools：https://developer.android.com/tools/releases/platform-tools"
set "S_zhTW_M_ADB_DL=已取消 ADB 設定。可從 Google 官方頁取得 Platform-Tools：https://developer.android.com/tools/releases/platform-tools"
set "S_en_M_ADB_DL=ADB setup cancelled. Platform-Tools are available at https://developer.android.com/tools/releases/platform-tools"
set "S_zhCN_M_ADB_SETUP=没有找到 ADB。按 D 自动从 Google 下载，按 M 手动指定已有 ADB，直接回车退出："
set "S_zhTW_M_ADB_SETUP=找不到 ADB。按 D 自動從 Google 下載，按 M 手動指定現有 ADB，直接按 Enter 離開："
set "S_en_M_ADB_SETUP=ADB was not found. Press D to download it from Google, M to select an existing copy, or Enter to exit:"
set "S_zhCN_M_ADB_DL_START=[*] 正在从 Google 下载 Platform-Tools..."
set "S_zhTW_M_ADB_DL_START=[*] 正在從 Google 下載 Platform-Tools..."
set "S_en_M_ADB_DL_START=[*] Downloading Platform-Tools from Google..."
set "S_zhCN_M_ADB_DL_FAIL=[x] ADB 下载或验证失败；可重试，或按 M 手动指定已有 Platform-Tools。"
set "S_zhTW_M_ADB_DL_FAIL=[x] ADB 下載或驗證失敗；可重試，或按 M 手動指定現有 Platform-Tools。"
set "S_en_M_ADB_DL_FAIL=[x] ADB download or validation failed; retry or press M to select an existing Platform-Tools folder."
set "S_zhCN_M_ADB_DL_OK=[OK] ADB 已下载并验证：{1}"
set "S_zhTW_M_ADB_DL_OK=[OK] ADB 已下載並驗證：{1}"
set "S_en_M_ADB_DL_OK=[OK] ADB downloaded and validated: {1}"
set "S_zhCN_P010=输入 D 下载 / M 手动指定 / 回车退出: "
set "S_zhTW_P010=輸入 D 下載 / M 手動指定 / Enter 離開: "
set "S_en_P010=Enter D to download / M to select existing / Enter to exit: "

set "S_zhCN_P009=请输入 adb.exe 或 platform-tools 路径 (留空退出): "
set "S_zhTW_P009=請輸入 adb.exe 或 platform-tools 路径 (留空退出): "
set "S_en_P009=Enter adb.exe or platform-tools path (empty to exit): "

set "S_zhCN_M_COMBO_CARRIER_FAIL=[x] combo: 改卡阶段失败, 正在自动恢复真实定位..."
set "S_zhTW_M_COMBO_CARRIER_FAIL=[x] combo: 改卡階段失敗, 正在自動還原真實定位..."
set "S_en_M_COMBO_CARRIER_FAIL=[x] combo: carrier step failed; restoring real location automatically..."

set "S_zhCN_M_COMBO_RESTORED=[OK] 已自动恢复真实定位; 本次 combo 未完成 (改卡与定位均已撤销)。"
set "S_zhTW_M_COMBO_RESTORED=[OK] 已自動還原真實定位; 本次 combo 未完成 (改卡與定位均已撤销)。"
set "S_en_M_COMBO_RESTORED=[OK] Real location restored automatically; combo did not complete (both carrier and location changes undone)."

set "S_zhCN_M_PRE_NRFR=[x] 预检失败: 手机未安装 Nrfr (com.github.nrfr)。"
set "S_zhTW_M_PRE_NRFR=[x] 預檢失敗: 手機未安裝 Nrfr (com.github.nrfr)。"
set "S_en_M_PRE_NRFR=[x] Precheck failed: Nrfr (com.github.nrfr) is not installed on the phone."

set "S_zhCN_M_PRE_SHZ=[x] 预检失败: Shizuku 服务未运行, 请先启动 Shizuku 并授权 Nrfr。"
set "S_zhTW_M_PRE_SHZ=[x] 預檢失敗: Shizuku 服務未執行, 請先啟動 Shizuku 並授權 Nrfr。"
set "S_en_M_PRE_SHZ=[x] Precheck failed: Shizuku service is not running; start Shizuku and authorize Nrfr first."

set "S_zhCN_M_PRE_LOCK=[x] 预检失败: 手机屏幕未解锁, 请点亮并解锁屏幕后重试。"
set "S_zhTW_M_PRE_LOCK=[x] 預檢失敗: 手機屏幕未解锁, 請点亮並解锁屏幕後重試。"
set "S_en_M_PRE_LOCK=[x] Precheck failed: phone screen is locked; wake and unlock it and retry."
set "S_zhCN_M_NRFR_START=[*] 检测到未安装 Nrfr，正在自动安装..."
set "S_zhTW_M_NRFR_START=[*] 偵測到未安裝 Nrfr，正在自動安裝..."
set "S_en_M_NRFR_START=[*] Nrfr is missing; installing the bundled APK..."
set "S_zhCN_M_NRFR_MISSING=[x] 自动安装失败：脚本目录中找不到 nrfr.apk。"
set "S_zhTW_M_NRFR_MISSING=[x] 自動安裝失敗：腳本資料夾中找不到 nrfr.apk。"
set "S_en_M_NRFR_MISSING=[x] Automatic install failed: nrfr.apk was not found next to the script."
set "S_zhCN_M_NRFR_FAIL=[x] Nrfr 安装失败；请检查手机是否允许 USB 安装，并查看 ADB 输出。"
set "S_zhTW_M_NRFR_FAIL=[x] Nrfr 安裝失敗；請檢查手機是否允許 USB 安裝，並查看 ADB 輸出。"
set "S_en_M_NRFR_FAIL=[x] Nrfr installation failed; allow USB installs on the phone and review the ADB output."
set "S_zhCN_M_NRFR_OK=[OK] Nrfr 已自动安装。"
set "S_zhTW_M_NRFR_OK=[OK] Nrfr 已自動安裝。"
set "S_en_M_NRFR_OK=[OK] Nrfr installed successfully."

set "S_zhCN_M_WATCH_FB=[!] 输入监听不可用 (可能被安全软件/组策略拦截), 已退回任意键停止模式: 按任意键即停止并恢复真实定位。"
set "S_zhTW_M_WATCH_FB=[!] 輸入监聽不可用 (可能被安全軟件/組策略拦截), 已退回任意鍵停止模式: 按任意鍵即停止並還原真實定位。"
set "S_en_M_WATCH_FB=[!] Input listener unavailable (blocked by AV/Group Policy?); falling back to any-key stop: press any key to stop and restore real location."

:say
rem %1=消息键 %2..%6=占位符 {1}..{5} 的值; 按当前语言输出
call set "STXT=%%S_!LC!_%~1%%"
if not "%~2"=="" set "STXT=!STXT:{1}=%~2!"
if not "%~3"=="" set "STXT=!STXT:{2}=%~3!"
if not "%~4"=="" set "STXT=!STXT:{3}=%~4!"
if not "%~5"=="" set "STXT=!STXT:{4}=%~5!"
if not "%~6"=="" set "STXT=!STXT:{5}=%~6!"
echo(!STXT!
exit /b 0

:ask
rem %1=变量名 %2=消息键; 按当前语言提示并读入一行
call set "STXT=%%S_!LC!_%~2%%"
set "%~1="
set /p "%~1=!STXT!"
exit /b 0

:tr
rem %1=消息键 %2=目标变量名
call set "STXT=%%S_!LC!_%~1%%"
set "%~2=!STXT!"
exit /b 0

:helpers_done


rem ==== 坐标预设表 (菜单[8]); 新增地点只需加 LOCn 行并把 LOC_N 加 1 ====
rem 每行格式: 城市名|纬度|经度|精度
set "LOC_N=10"
set "LOC1=1|23.9606667|120.4611111|5"
set "LOC2=2|25.0330|121.5654|5"
set "LOC3=3|22.6273|120.3014|5"
set "LOC4=4|22.3193|114.1694|5"
set "LOC5=5|35.6762|139.6503|5"
set "LOC6=6|40.7128|-74.0060|5"
set "LOC7=7|1.3521|103.8198|5"
set "LOC8=8|51.5074|-0.1278|5"
set "LOC9=9|31.2304|121.4737|5"
set "LOC10=10|37.5665|126.9780|5"
set "R="

if "%~1"=="" goto :menu
if /i "%~1"=="restore" (
  set "MODE=restore"
  goto :run
)
if /i "%~1"=="carrier" (
  set "MODE=carrier"
  goto :run
)
if /i "%~1"=="carrier-restore" (
  set "MODE=carrier-restore"
  goto :run
)
if /i "%~1"=="combo" (
  set "MODE=combo"
  goto :run
)
if /i "%~1"=="rebind" (
  set "MODE=rebind"
  goto :run
)
if /i "%~1"=="watch" (
  set "MODE=watch"
  if not "%~2"=="" set "LAT=%~2"
  if not "%~3"=="" set "LON=%~3"
  if not "%~4"=="" set "ACC=%~4"
  goto :run
)
set "MODE=apply"
set "LAT=%~1"
if not "%~2"=="" set "LON=%~2"
if not "%~3"=="" set "ACC=%~3"
goto :run

:menu
set "FROM_MENU=1"
call :load_config
echo ============================================================
call :say M001
echo ============================================================
call :say M002 "!LAT!" "!LON!" "!ACC!"
if defined CFG_OK (
  call :say M003 "!CFG_MODEL!" "!CFG_DISP!"
) else (
  call :say M004
)
call :bg_load_active
set "BG_SHOW="
if defined BG_ALIVE if exist "!BG_COORD!" set /p BG_SHOW=<"!BG_COORD!"
if defined BG_ALIVE (
  if defined BG_SHOW (
    call :say M005 "!REFRESH!" "!BG_SHOW!"
  ) else (
    call :say M006
  )
) else (
  call :say M007
)
echo.
call :say M008
call :say M009 "!REFRESH!"
call :say M010
call :say M011
call :say M012
call :say M013 "!CFG_COUNTRY!" "!CFG_NAME!"
call :say M014
call :say M015 "!CFG_COUNTRY!" "!CFG_NAME!"
call :say M016
call :say M017
call :say M018 "!REFRESH!"
call :say M019
call :say L_LANGMENU_ITEM
call :say M021
echo.
set "CH="
call :ask CH P001
if not defined CH set "CH=1"
if "!CH!"=="1" (
  set "MODE=apply"
  goto :run
)
if "!CH!"=="2" (
  set "MODE=watch"
  goto :run
)
if "!CH!"=="3" (
  set "MODE=restore"
  goto :run
)
if "!CH!"=="4" goto :carrier_menu
if "!CH!"=="5" (
  set "MODE=carrier-restore"
  goto :run
)
if "!CH!"=="6" (
  set "MODE=combo"
  goto :run
)
if "!CH!"=="7" (
  set "MODE=rebind"
  goto :run
)
if "!CH!"=="8" goto :custom_input
if /i "!CH!"=="B" goto :bg_start_option
if /i "!CH!"=="S" goto :bg_stop_option
if /i "!CH!"=="L" goto :lang_menu
if "!CH!"=="9" exit /b 0
call :say M022
goto :menu

:lang_menu
echo.
call :say L_TITLE
echo   ------------------------------------------------------------
call :say L_CUR "!LANG!"
echo.
call :say L_MENU1
call :say L_MENU2
call :say L_MENU3
call :say L_MENU0
echo.
set "LCH="
call :ask LCH L_PROMPT
if not defined LCH goto :lang_menu
if "!LCH!"=="0" goto :menu
set "NEWLANG="
if "!LCH!"=="1" set "NEWLANG=zh-CN"
if "!LCH!"=="2" set "NEWLANG=zh-TW"
if "!LCH!"=="3" set "NEWLANG=en"
if not defined NEWLANG (
  call :say L_BAD
  goto :lang_menu
)
set "OLD_LANG=!CFG_LANG!"
set "CFG_LANG=!NEWLANG!"
call :save_config
if not defined SAVE_OK (
  set "CFG_LANG=!OLD_LANG!"
  call :load_config
  call :say L_SAVE_WARN
  ping -n 3 127.0.0.1 >nul
  goto :lang_menu
)
call :load_config
call :say L_CHANGED
ping -n 3 127.0.0.1 >nul
goto :menu

:bg_start_option
call :bg_load_active
if defined BG_ALIVE (
  set "BG_SHOW="
  if exist "!BG_COORD!" set /p BG_SHOW=<"!BG_COORD!"
  call :say M023 "!BG_SHOW!"
  ping -n 3 127.0.0.1 >nul
  goto :menu
)
call :bg_kill_silent
set "MODE=bgstart"
goto :run


:bg_stop_option
call :bg_load_active
if not defined BG_ALIVE (
  call :say M024
  ping -n 3 127.0.0.1 >nul
  goto :menu
)
call :say M025
call :bg_kill_silent
set "MODE=restore"
goto :run

:bg_load_active
rem 读取 active 记录并校验进程真存活; 残留/已退出的记录清理并视为未运行
set "BG_ALIVE="
set "BG_PID="
set "BG_RUN="
set "BG_COORD="
set "BG_PIDF="
set "BG_PS1="
set "BG_LOG="
if not exist "!BG_ACTIVE!" exit /b 0
set "BG_LINE="
set /p BG_LINE=<"!BG_ACTIVE!"
if not defined BG_LINE (
  del "!BG_ACTIVE!" >nul 2>&1
  exit /b 0
)
for /f "tokens=1-6 delims=|" %%A in ("!BG_LINE!") do (
  set "BG_PID=%%A"
  set "BG_RUN=%%B"
  set "BG_COORD=%%C"
  set "BG_PIDF=%%D"
  set "BG_LOG=%%E"
  set "BG_PS1=%%F"
)
if defined BG_PID if exist "!BG_RUN!" (
  tasklist /FI "PID eq !BG_PID!" /FI "IMAGENAME eq powershell.exe" 2>nul | findstr /i "powershell.exe" >nul
  if not errorlevel 1 set "BG_ALIVE=1"
)
if not defined BG_ALIVE (
  call :bg_clean_files
  del "!BG_ACTIVE!" >nul 2>&1
)
exit /b 0

:bg_clean_files
if defined BG_RUN if exist "!BG_RUN!" del "!BG_RUN!" >nul 2>&1
if defined BG_PIDF if exist "!BG_PIDF!" del "!BG_PIDF!" >nul 2>&1
if defined BG_PS1 if exist "!BG_PS1!" del "!BG_PS1!" >nul 2>&1
if defined BG_LOG if exist "!BG_LOG!" del "!BG_LOG!" >nul 2>&1
if defined BG_COORD if exist "!BG_COORD!" del "!BG_COORD!" >nul 2>&1
exit /b 0

:bg_kill_silent
call :bg_load_active
if defined BG_ALIVE if defined BG_PID taskkill /PID !BG_PID! /FI "IMAGENAME eq powershell.exe" /F >nul 2>&1
call :bg_clean_files
if exist "!BG_ACTIVE!" del "!BG_ACTIVE!" >nul 2>&1
del "%TEMP%\yb_bg_run.flag" "%TEMP%\yb_bg_pid.txt" "%TEMP%\yb_bg_refresh.ps1" "%TEMP%\yb_bg_last.txt" "%TEMP%\yb_bg_coord.txt" >nul 2>&1
set "BG_ALIVE="
set "BG_PID="
exit /b 0

:bg_update_coord
rem 若后台定位在运行, 把菜单选中的新坐标(P_LAT/P_LON/P_ACC)写入它的坐标文件
call :bg_load_active
if defined BG_ALIVE if exist "!BG_COORD!" call :bg_update_coord
exit /b 0


:custom_input
rem 位置子菜单: 坐标预设 + 自定义输入; 选中后设为当前坐标并注入一次, 完成后返回主菜单
:loc_show
echo.
echo ============================================================
call :say M026 "!LAT!" "!LON!" "!ACC!"
echo ============================================================
for /l %%I in (1,1,!LOC_N!) do (
  for /f "tokens=1-4 delims=|" %%A in ("!LOC%%I!") do call :loc_show_item "%%I" "%%B" "%%C" "%%D"
)
call :say M132
call :say M028
echo.
set "LOCCH="
call :ask LOCCH P002
if not defined LOCCH goto :loc_show
if "!LOCCH!"=="0" goto :menu
if /i "!LOCCH!"=="C" goto :loc_custom_line
echo(!LOCCH!| findstr /r /c:"^[1-9][0-9]*$" >nul
if errorlevel 1 (
  call :say M022
  goto :loc_show
)
if !LOCCH! GTR !LOC_N! (
  call :say M022
  goto :loc_show
)
call set "SEL_LOC=%%LOC!LOCCH!%%"
for /f "tokens=1-4 delims=|" %%A in ("!SEL_LOC!") do (
  set "P_CITY_IDX=%%A"
  set "P_LAT=%%B"
  set "P_LON=%%C"
  set "P_ACC=%%D"
)
call :tr M_CITY!P_CITY_IDX! P_NAME
goto :loc_confirm

:loc_show_item
rem %1=序号 %2=lat %3=lon %4=acc
call :tr M_CITY%~1 CNAME
call :say M_LOC_ITEM "%~1" "!CNAME!" "%~2" "%~3" "%~4"
exit /b 0

:loc_confirm

:loc_custom_line
echo.
call :say M029
call :say M030
call :say M031
rem 用临时变量接收输入, 取消/无效时不污染菜单默认坐标
set "C_LINE="
set "C_LAT="
set "C_LON="
set "C_ACC="
set "C_EXTRA="
call :ask C_LINE P003
if not defined C_LINE (
  call :say M032
  ping -n 3 127.0.0.1 >nul
  goto :menu
)
rem 逗号也当作分隔符处理, 其余按空格/Tab 拆分
set "C_LINE=!C_LINE:,= !"
for /f "tokens=1,2,3,4" %%A in ("!C_LINE!") do (
  set "C_LAT=%%A"
  set "C_LON=%%B"
  set "C_ACC=%%C"
  set "C_EXTRA=%%D"
)
if not defined C_LON (
  call :say M033
  ping -n 3 127.0.0.1 >nul
  goto :menu
)
if defined C_EXTRA (
  call :say M034
  ping -n 3 127.0.0.1 >nul
  goto :menu
)
if not defined C_ACC set "C_ACC=5"
call :tr M_CUSTOM_NAME P_NAME
set "P_LAT=!C_LAT!"
set "P_LON=!C_LON!"
set "P_ACC=!C_ACC!"
goto :loc_confirm

:loc_confirm
set "BAD="
call :tr M_LABEL_LAT LBL_LAT
call :check_coord "!P_LAT!" "!LBL_LAT!" 90
call :tr M_LABEL_LON LBL_LON
call :check_coord "!P_LON!" "!LBL_LON!" 180
call :check_acc "!P_ACC!"
if defined BAD (
  call :say M035
  ping -n 3 127.0.0.1 >nul
  goto :menu
)
call :say M036 "!P_NAME!" "!P_LAT!" "!P_LON!" "!P_ACC!"
call :say M037
> "!BG_COORD!" echo !P_LAT! !P_LON! !P_ACC!
set "LAT=!P_LAT!"
set "LON=!P_LON!"
set "ACC=!P_ACC!"
set "MODE=apply"
goto :run

rem ============================================================
rem  改运营商子菜单 (菜单 [4])
rem ============================================================
:carrier_menu
if not defined CFG_OK (
  call :say M038
  ping -n 3 127.0.0.1 >nul
  goto :menu
)
call :load_config
:cm_show
echo.
echo ============================================================
call :say M039 "!CFG_COUNTRY!" "!CFG_NAME!" "!CFG_ISO!"
echo ============================================================
call :say M040
call :say M041
call :say M042
call :say M043
call :say M044
call :say M045
call :say M046
call :say M047
call :say M028
echo.
set "PPT="
call :ask PPT P004
if not defined PPT goto :carrier_do_apply
if "!PPT!"=="0" goto :menu
if /i "!PPT!"=="C" goto :carrier_custom
if "!PPT!"=="1" (
  set "P_COUNTRY=中国台湾"
  set "P_NAME=中华电信"
  set "P_ISO=tw"
  goto :carrier_use_preset
)
if "!PPT!"=="2" (
  set "P_COUNTRY=中国台湾"
  set "P_NAME=台湾大哥大"
  set "P_ISO=tw"
  goto :carrier_use_preset
)
if "!PPT!"=="3" (
  set "P_COUNTRY=中国台湾"
  set "P_NAME=远传电信"
  set "P_ISO=tw"
  goto :carrier_use_preset
)
if "!PPT!"=="4" (
  set "P_COUNTRY=中国香港"
  set "P_NAME=中国移动香港"
  set "P_ISO=hk"
  goto :carrier_use_preset
)
if "!PPT!"=="5" (
  set "P_COUNTRY=日本"
  set "P_NAME=NTT docomo"
  set "P_ISO=jp"
  goto :carrier_use_preset
)
if "!PPT!"=="6" (
  set "P_COUNTRY=美国"
  set "P_NAME=T-Mobile"
  set "P_ISO=us"
  goto :carrier_use_preset
)
call :say M022
goto :cm_show

:carrier_use_preset
set "RB_COUNTRY=!CFG_COUNTRY!"
set "RB_NAME=!CFG_NAME!"
set "RB_ISO=!CFG_ISO!"
call :save_carrier "!P_COUNTRY!" "!P_NAME!" "!P_ISO!"
if not defined SAVE_OK (
  set "RB_COUNTRY="
  set "RB_NAME="
  set "RB_ISO="
  ping -n 3 127.0.0.1 >nul
  goto :cm_show
)
call :say M048 "!CFG_COUNTRY!" "!CFG_NAME!" "!CFG_ISO!"
goto :carrier_do_apply

:carrier_custom
echo.
call :say M049
set "U_COUNTRY="
set "U_NAME="
set "U_ISO="
call :ask U_COUNTRY P005
if not defined U_COUNTRY goto :custom_cancel
call :ask U_NAME P006
if not defined U_NAME goto :custom_cancel
call :ask U_ISO P007
if not defined U_ISO goto :custom_cancel
call :trim U_COUNTRY
call :trim U_NAME
call :trim U_ISO
set "U_COUNTRY=!U_COUNTRY:"=!"
set "U_COUNTRY=!U_COUNTRY:'=!"
set "U_NAME=!U_NAME:"=!"
set "U_NAME=!U_NAME:'=!"
echo(!U_ISO!| findstr /r /c:"^[a-z][a-z]$" >nul
if errorlevel 1 (
  call :say M050
  ping -n 3 127.0.0.1 >nul
  goto :cm_show
)
set "RB_COUNTRY=!CFG_COUNTRY!"
set "RB_NAME=!CFG_NAME!"
set "RB_ISO=!CFG_ISO!"
call :save_carrier "!U_COUNTRY!" "!U_NAME!" "!U_ISO!"
if not defined SAVE_OK (
  set "RB_COUNTRY="
  set "RB_NAME="
  set "RB_ISO="
  ping -n 3 127.0.0.1 >nul
  goto :cm_show
)
call :say M048 "!CFG_COUNTRY!" "!CFG_NAME!" "!CFG_ISO!"
goto :carrier_do_apply

:custom_cancel
call :say M051
ping -n 2 127.0.0.1 >nul
goto :cm_show

:carrier_do_apply
set "MODE=carrier"
goto :run

:run
call :load_config
call :find_adb
if not defined ADB (
  call :ask_adb_manual
  if not defined ADB goto :fail
)
echo [1/4] adb: !ADB!

rem ---- 未绑定 / 要求重新绑定: 只走 USB 绑定流程 ----
if not defined CFG_OK goto :run_bind
if /i "!MODE!"=="rebind" goto :run_bind

call :connect
if not defined SERIAL (
  call :say M053
  call :say M054
  goto :fail
)
rem 身份校验: 当前设备不符时, 断开/跳过它后继续找已绑定设备(先已有无线连接, 再 mDNS)
call :verify_device "!SERIAL!"
if defined DEV_OK goto :device_ok
echo(!SERIAL!| findstr ":" >nul
if not errorlevel 1 (
  call :say M055 "!V_MODEL!" "****!V_SERIAL:~-4!"
  "!ADB!" disconnect !SERIAL! >nul 2>&1
  set "SERIAL="
  call :find_bound_wireless
  if not defined SERIAL (
    call :say M056 "!CFG_MODEL!" "!CFG_DISP!"
    call :say M057
    goto :fail
  )
  goto :device_ok
)
call :say M058 "!V_MODEL!" "****!V_SERIAL:~-4!"
call :say M059 "!CFG_MODEL!" "!CFG_DISP!"
set "SKIP_SERIAL=!SERIAL!"
set "SERIAL="
call :find_bound_wireless
if not defined SERIAL (
  call :say M060
  call :say M061 "!CFG_MODEL!" "!CFG_DISP!"
  goto :fail
)
goto :device_ok

:run_bind
set "BIND_OK="
call :bind_device
if not defined BIND_OK goto :fail
if /i "!MODE!"=="rebind" (
  echo.
  call :say M062
  goto :end_ok
)
set "SERIAL=!USB_SER!"
call :verify_device "!SERIAL!"

:device_ok
echo(!SERIAL!| findstr ":" >nul
if errorlevel 1 (
  set "SER_DISP=****!SERIAL:~-4!"
) else (
  set "SER_DISP=!SERIAL!"
)
if not defined DEV_OK (
  call :say M063
  goto :fail
)
call :say M_DEV_LINE "!SER_DISP!"

if /i "!MODE!"=="restore" goto :do_restore

call :start_shizuku
echo [3/4] Shizuku: !SHIZUKU_STATUS!
if /i "!MODE!"=="carrier" goto :do_carrier
if /i "!MODE!"=="carrier-restore" goto :do_carrier_restore

call :validate
if defined BAD goto :fail

call :say M064 "!LAT!" "!LON!" "!ACC!"
call :apply_all
if defined APPLY_FAIL (
  call :say M065
  goto :fail
)
call :verify
if defined BAD goto :fail

if /i "!MODE!"=="watch" goto :watch_loop
if /i "!MODE!"=="combo" goto :combo_continue
if /i "!MODE!"=="bgstart" goto :do_bg_start

echo.
call :say M066
goto :end_ok

:combo_continue
call :carrier_apply_body
if defined CARRIER_FAIL (
  call :say M_COMBO_CARRIER_FAIL
  call :restore_now
  call :say M_COMBO_RESTORED
  goto :fail
)
echo.
goto :watch_loop

rem ============================================================
rem  子过程
rem ============================================================

:find_adb
rem 顺序查找 adb: 1 配置 ADB_PATH; 2 脚本同目录; 3 PATH(第一个); 4 常见目录; 5 桌面通配兜底
rem 每个候选都需 adb version 成功才采用; 一旦找到即停, 后面的不覆盖前面的
set "ADB="
if defined CFG_ADB_PATH call :try_adb_path "!CFG_ADB_PATH!"
if not defined ADB call :try_adb_file "%~dp0adb.exe"
if not defined ADB call :try_adb_file "%~dp0platform-tools\adb.exe"
if not defined ADB call :try_adb_file "%~dp0ADB\platform-tools\adb.exe"
if not defined ADB for /f "delims=" %%P in ('where adb 2^>nul') do if not defined ADB call :try_adb_file "%%~P"
if not defined ADB call :try_adb_file "%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe"
if not defined ADB call :try_adb_file "%USERPROFILE%\platform-tools\adb.exe"
if not defined ADB call :try_adb_file "%USERPROFILE%\Downloads\platform-tools\adb.exe"
if not defined ADB call :try_adb_file "%LOCALAPPDATA%\EasyMockLocator\platform-tools\adb.exe"
if not defined ADB call :try_adb_file "C:\platform-tools\adb.exe"
if not defined ADB call :try_adb_file "C:\Android\platform-tools\adb.exe"
if not defined ADB for /d %%D in ("%USERPROFILE%\Desktop\*") do if not defined ADB if exist "%%~fD\ADB\platform-tools\adb.exe" call :try_adb_file "%%~fD\ADB\platform-tools\adb.exe"
if not defined ADB for /d %%D in ("%USERPROFILE%\OneDrive\Desktop\*") do if not defined ADB if exist "%%~fD\ADB\platform-tools\adb.exe" call :try_adb_file "%%~fD\ADB\platform-tools\adb.exe"
exit /b 0

:try_adb_file
rem %1=adb.exe 完整路径; 通过 adb version 验证才采用, 不覆盖已有结果
if defined ADB exit /b 0
if not exist "%~1" exit /b 0
"%~1" version >nul 2>&1
if not errorlevel 1 set "ADB=%~1"
exit /b 0

:try_adb_path
rem %1=配置或用户输入, 可为 adb.exe / platform-tools 文件夹 / 包含 platform-tools 的上级文件夹
if defined ADB exit /b 0
set "_AP=%~1"
if not defined _AP exit /b 0
if exist "!_AP!\adb.exe" (
  call :try_adb_file "!_AP!\adb.exe"
  exit /b 0
)
if exist "!_AP!\platform-tools\adb.exe" (
  call :try_adb_file "!_AP!\platform-tools\adb.exe"
  exit /b 0
)
if exist "!_AP!" call :try_adb_file "!_AP!"
exit /b 0

:ask_adb_manual
call :say M_ADB_NEED
set "IN_ADB="
call :ask IN_ADB P010
if /i "!IN_ADB!"=="D" goto :adb_download
if /i "!IN_ADB!"=="M" goto :ask_adb_loop
call :say M_ADB_DL
exit /b 0
:adb_download
call :say M_ADB_DL_START
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup_adb.ps1"
if errorlevel 1 (
  call :say M_ADB_DL_FAIL
  exit /b 0
)
set "IN_ADB=%LOCALAPPDATA%\EasyMockLocator\platform-tools\adb.exe"
call :try_adb_file "!IN_ADB!"
if not defined ADB (
  call :say M_ADB_DL_FAIL
  exit /b 0
)
call :save_adb_only
call :say M_ADB_DL_OK "!ADB!"
exit /b 0
:ask_adb_loop
set "IN_ADB="
call :ask IN_ADB P009
if not defined IN_ADB (
  call :say M_ADB_DL
  exit /b 0
)
set "IN_ADB=!IN_ADB:"=!"
call :trim IN_ADB
call :try_adb_path "!IN_ADB!"
if not defined ADB (
  call :say M_ADB_BAD
  goto :ask_adb_loop
)
call :save_adb_only
call :say M_ADB_SAVED "!ADB!"
exit /b 0

:save_adb_only
rem 仅更新/追加 ADB_PATH, 保留配置其余所有行
set "CFG_ADB_PATH=!ADB!"
if not exist "!CFG_FILE!" (
  > "!CFG_FILE!" echo ADB_PATH=!ADB!
  exit /b 0
)
> "!CFG_FILE!.new" echo ADB_PATH=!ADB!
findstr /v /b /i /c:"ADB_PATH=" "!CFG_FILE!" >> "!CFG_FILE!.new"
move /y "!CFG_FILE!.new" "!CFG_FILE!" >nul 2>&1
exit /b 0


:connect
"!ADB!" start-server >nul 2>&1
call :find_device
if not defined SERIAL (
  call :say M067
  for /l %%I in (1,1,6) do (
    if not defined SERIAL (
      ping -n 2 127.0.0.1 >nul 2>&1
      call :find_device
    )
  )
)
if not defined SERIAL (
  call :say M068
  call :connect_wireless
)
exit /b 0

:find_device
set "SERIAL="
set "WL_SERIAL="
for /f "tokens=1,2" %%A in ('""!ADB!" devices 2^>nul"') do (
  if "%%B"=="device" if /i not "%%A"=="!SKIP_SERIAL!" (
    set "IS_WL="
    echo(%%A| findstr ":" >nul
    if not errorlevel 1 set "IS_WL=1"
    if not defined IS_WL (
      if not defined SERIAL set "SERIAL=%%A"
    ) else (
      if not defined WL_SERIAL set "WL_SERIAL=%%A"
    )
  )
)
if not defined SERIAL if defined WL_SERIAL set "SERIAL=!WL_SERIAL!"
exit /b 0

:connect_wireless
set "MDNS_FILE=%TEMP%\adb_mdns_%RANDOM%_%RANDOM%.txt"
"!ADB!" mdns services 2>nul | findstr /i "_adb._tcp" > "!MDNS_FILE!"
if exist "!MDNS_FILE!" (
  rem 第一轮: 只连接服务名 = adb-<本机序列号> 的条目
  for /f "tokens=1,3" %%A in ('type "!MDNS_FILE!" 2^>nul') do (
    if /i "%%A"=="adb-!CFG_SERIAL!" call :try_wireless "%%B"
  )
  rem 第二轮: 其余条目也尝试, 但连接后必须通过身份校验, 不是本机立刻 disconnect
  if not defined SERIAL (
    for /f "tokens=1,3" %%A in ('type "!MDNS_FILE!" 2^>nul') do (
      if /i not "%%A"=="adb-!CFG_SERIAL!" call :try_wireless "%%B"
    )
  )
  del "!MDNS_FILE!" >nul 2>&1
)
if defined WIRELESS if not defined SERIAL call :try_wireless "!WIRELESS!"
exit /b 0

:try_wireless
rem %1 = ip:port
if not defined SERIAL (
  call :say M069 "%~1"
  "!ADB!" connect %~1 >nul 2>&1
  call :verify_device "%~1"
  if defined DEV_OK (
    set "SERIAL=%~1"
  ) else (
    call :say M070 "%~1" "!V_MODEL!" "****!V_SERIAL:~-4!"
    "!ADB!" disconnect %~1 >nul 2>&1
  )
)
exit /b 0

:find_bound_wireless
rem 寻找已绑定无线设备: 先逐个校验 adb devices 里现成的无线连接(不符即断开), 再走 mDNS 发现
set "WL_FILE=%TEMP%\adb_wl_%RANDOM%_%RANDOM%.txt"
"!ADB!" devices 2>nul > "!WL_FILE!"
for /f "usebackq tokens=1,2" %%A in ("!WL_FILE!") do (
  if not defined SERIAL if "%%B"=="device" (
    set "IS_WL="
    echo(%%A| findstr ":" >nul
    if not errorlevel 1 set "IS_WL=1"
    if defined IS_WL if /i not "%%A"=="!SKIP_SERIAL!" call :try_existing "%%A"
  )
)
del "!WL_FILE!" >nul 2>&1
if not defined SERIAL call :connect_wireless
exit /b 0

:try_existing
rem %1 = 已在 adb devices 中的无线连接地址; 校验通过则采用, 不符则断开
call :say M071 "%~1"
call :verify_device "%~1"
if defined DEV_OK (
  call :say M072 "%~1"
  set "SERIAL=%~1"
) else (
  call :say M073 "%~1" "!V_MODEL!" "****!V_SERIAL:~-4!"
  "!ADB!" disconnect %~1 >nul 2>&1
)
exit /b 0

:verify_device
rem %1 = adb transport 序列号; 校验通过时设置 DEV_OK (对照配置文件 CFG_MODEL/CFG_SERIAL)
set "DEV_OK="
call :read_props "%~1"
if /i "!V_MODEL!"=="!CFG_MODEL!" if /i "!V_SERIAL!"=="!CFG_SERIAL!" set "DEV_OK=1"
exit /b 0

:read_props
rem %1 = adb transport 序列号; 读取型号/序列号到 V_MODEL / V_SERIAL
rem adb shell 输出为 CRLF, 先落文件再用 for /f usebackq 按行读取(行尾 CRLF 由 for /f 吃掉), 再 :trim 去尾部空格/Tab
set "V_MODEL="
set "V_SERIAL="
set "VF=%TEMP%\adb_prop_%RANDOM%_%RANDOM%.txt"
"!ADB!" -s %~1 shell "getprop ro.product.model" > "!VF!" 2>nul
for /f "usebackq delims=" %%M in ("!VF!") do if not defined V_MODEL set "V_MODEL=%%M"
"!ADB!" -s %~1 shell "getprop ro.serialno" > "!VF!" 2>nul
for /f "usebackq delims=" %%M in ("!VF!") do if not defined V_SERIAL set "V_SERIAL=%%M"
del "!VF!" >nul 2>&1
call :trim V_MODEL
call :trim V_SERIAL
exit /b 0

:trim
rem %1 = 变量名; 去掉末尾空格/Tab (回车由 for /f 读文件时已剥离, 见 tmp 实测)
:trim_l
set "_T=!%~1!"
if not defined _T exit /b 0
if "!_T:~-1!"==" " (
  set "%~1=!_T:~0,-1!"
  goto :trim_l
)
if "!_T:~-1!"=="	" (
  set "%~1=!_T:~0,-1!"
  goto :trim_l
)
exit /b 0

:load_config
rem 读取 同目录\一键改定位.device.ini: MODEL/SERIAL + CARRIER_COUNTRY/CARRIER_NAME/CARRIER_ISO
rem 后三项缺失时使用默认 中国台湾 / 中华电信 / tw, 且不影响 MODEL/SERIAL 的读写
set "CFG_MODEL="
set "CFG_SERIAL="
set "CFG_OK="
set "CFG_DISP="
set "CFG_COUNTRY="
set "CFG_NAME="
set "CFG_ISO="
set "CFG_LANG="
set "CFG_ADB_PATH="
if exist "!CFG_FILE!" (
  for /f "usebackq tokens=1,* delims==" %%A in ("!CFG_FILE!") do (
    if /i "%%A"=="MODEL" set "CFG_MODEL=%%B"
    if /i "%%A"=="SERIAL" set "CFG_SERIAL=%%B"
    if /i "%%A"=="CARRIER_COUNTRY" set "CFG_COUNTRY=%%B"
    if /i "%%A"=="CARRIER_NAME" set "CFG_NAME=%%B"
    if /i "%%A"=="CARRIER_ISO" set "CFG_ISO=%%B"
    if /i "%%A"=="LANG" set "CFG_LANG=%%B"
    if /i "%%A"=="ADB_PATH" set "CFG_ADB_PATH=%%B"
  )
)
call :trim CFG_MODEL
call :trim CFG_SERIAL
call :trim CFG_COUNTRY
call :trim CFG_NAME
call :trim CFG_ISO
if not defined CFG_COUNTRY set "CFG_COUNTRY=!DEF_COUNTRY!"
if not defined CFG_NAME set "CFG_NAME=!DEF_NAME!"
if not defined CFG_ISO set "CFG_ISO=!DEF_ISO!"
call :trim CFG_ADB_PATH
if not defined CFG_LANG set "CFG_LANG=zh-CN"
if /i "!CFG_LANG!"=="zh-TW" (set "LC=zhTW") else if /i "!CFG_LANG!"=="en" (set "LC=en") else (set "LC=zhCN" & set "CFG_LANG=zh-CN")
set "LANG=!CFG_LANG!"
call :tr M_TITLE APPTITLE
title !APPTITLE!
set "CFG_TARGET=!CFG_COUNTRY! · !CFG_NAME!"
if defined CFG_MODEL if defined CFG_SERIAL (
  set "CFG_OK=1"
  set "CFG_DISP=****!CFG_SERIAL:~-4!"
)
call :build_kws
exit /b 0

:build_kws
rem alpha 匹配关键词(以 | 分隔): 预设用实测 alpha 显式给出, 其他从运营商名派生并附简繁变体
set "CFG_KWS="
if /i "!CFG_NAME!"=="中华电信" set "CFG_KWS=Chunghwa Telecom|中華電信|中华电信"
if /i "!CFG_NAME!"=="台湾大哥大" set "CFG_KWS=Taiwan Mobile|台灣大哥大|台湾大哥大"
if /i "!CFG_NAME!"=="远传电信" set "CFG_KWS=FarEasTone|遠傳電信|远传电信|遠傳|远传"
if /i "!CFG_NAME!"=="中国移动香港" set "CFG_KWS=CMHK|中國移動香港|中国移动香港"
if /i "!CFG_NAME!"=="NTT docomo" set "CFG_KWS=NTT docomo|docomo|DOCOMO"
if /i "!CFG_NAME!"=="T-Mobile" set "CFG_KWS=T-Mobile|T-Mobile USA|TMO"
if not defined CFG_KWS (
  call :trad_name "!CFG_NAME!" TR_OUT
  set "CFG_KWS=!CFG_NAME!"
  if /i not "!TR_OUT!"=="!CFG_NAME!" set "CFG_KWS=!CFG_NAME!|!TR_OUT!"
)
exit /b 0

:trad_name
rem %1=原文本 %2=输出变量名; 常见简->繁字符替换
set "_TRA=%~1"
set "_TRA=!_TRA:电=電!"
set "_TRA=!_TRA:讯=訊!"
set "_TRA=!_TRA:远=遠!"
set "_TRA=!_TRA:传=傳!"
set "_TRA=!_TRA:国=國!"
set "_TRA=!_TRA:湾=灣!"
set "_TRA=!_TRA:门=門!"
set "_TRA=!_TRA:华=華!"
set "_TRA=!_TRA:动=動!"
set "_TRA=!_TRA:联=聯!"
set "_TRA=!_TRA:际=際!"
set "_TRA=!_TRA:马=馬!"
set "_TRA=!_TRA:来=來!"
set "_TRA=!_TRA:韩=韓!"
set "_TRA=!_TRA:亚=亞!"
set "_TRA=!_TRA:兰=蘭!"
set "_TRA=!_TRA:尔=爾!"
set "_TRA=!_TRA:爱=愛!"
set "_TRA=!_TRA:东=東!"
set "_TRA=!_TRA:车=車!"
set "_TRA=!_TRA:龙=龍!"
set "_TRA=!_TRA:广=廣!"
set "_TRA=!_TRA:兴=興!"
set "_TRA=!_TRA:业=業!"
set "_TRA=!_TRA:务=務!"
set "_TRA=!_TRA:网=網!"
set "_TRA=!_TRA:络=絡!"
set "_TRA=!_TRA:数=數!"
set "_TRA=!_TRA:码=碼!"
set "%~2=!_TRA!"
exit /b 0

:save_config
rem 写入已知字段并保留原文件未知行(含 ADB_PATH), 写后回读校验
set "SAVE_OK="
set "S_MODEL=!CFG_MODEL!"
set "S_SERIAL=!CFG_SERIAL!"
set "S_COUNTRY=!CFG_COUNTRY!"
set "S_NAME=!CFG_NAME!"
set "S_ISO=!CFG_ISO!"
set "S_LANG=!CFG_LANG!"
set "S_ADB=!CFG_ADB_PATH!"
> "!CFG_FILE!.new" echo MODEL=!S_MODEL!
>> "!CFG_FILE!.new" echo SERIAL=!S_SERIAL!
>> "!CFG_FILE!.new" echo CARRIER_COUNTRY=!S_COUNTRY!
>> "!CFG_FILE!.new" echo CARRIER_NAME=!S_NAME!
>> "!CFG_FILE!.new" echo CARRIER_ISO=!S_ISO!
>> "!CFG_FILE!.new" echo LANG=!S_LANG!
if defined S_ADB >> "!CFG_FILE!.new" echo ADB_PATH=!S_ADB!
if exist "!CFG_FILE!" findstr /v /b /i /c:"MODEL=" /c:"SERIAL=" /c:"CARRIER_COUNTRY=" /c:"CARRIER_NAME=" /c:"CARRIER_ISO=" /c:"LANG=" /c:"ADB_PATH=" "!CFG_FILE!" >> "!CFG_FILE!.new"
move /y "!CFG_FILE!.new" "!CFG_FILE!" >nul 2>&1
call :load_config
if defined CFG_OK (
  if /i "!CFG_MODEL!"=="!S_MODEL!" if /i "!CFG_SERIAL!"=="!S_SERIAL!" if /i "!CFG_COUNTRY!"=="!S_COUNTRY!" if /i "!CFG_NAME!"=="!S_NAME!" if /i "!CFG_ISO!"=="!S_ISO!" if /i "!CFG_LANG!"=="!S_LANG!" if /i "!CFG_ADB_PATH!"=="!S_ADB!" set "SAVE_OK=1"
)
if not defined SAVE_OK (
  echo.
  call :say M074 "!CFG_FILE!"
  call :say M075
  call :load_config
)
exit /b 0


:save_carrier
rem %1=国家名 %2=运营商名 %3=ISO; 保留 MODEL/SERIAL, 写回三项并回读校验, 成功 SAVE_OK=1
set "SAVE_OK="
set "S_OLD_COUNTRY=!CFG_COUNTRY!"
set "S_OLD_NAME=!CFG_NAME!"
set "S_OLD_ISO=!CFG_ISO!"
set "CFG_COUNTRY=%~1"
set "CFG_NAME=%~2"
set "CFG_ISO=%~3"
call :save_config
if not defined SAVE_OK (
  call :say M076
  set "CFG_COUNTRY=!S_OLD_COUNTRY!"
  set "CFG_NAME=!S_OLD_NAME!"
  set "CFG_ISO=!S_OLD_ISO!"
  call :build_kws
  exit /b 0
)
call :say M077 "!CFG_COUNTRY!" "!CFG_NAME!" "!CFG_ISO!"
exit /b 0

:bind_device
rem 仅允许 USB 设备(序列号不带冒号)绑定; 读取型号/序列号并让用户 Y/N 确认后写配置
set "BIND_OK="
echo ============================================================
call :say M_BIND_TITLE
echo ============================================================
"!ADB!" start-server >nul 2>&1
call :list_usb_devices
if !USB_COUNT! EQU 0 (
  call :say M079
  if defined USB_UNAUTH call :say M_UNAUTH_MSG
  call :say M080
  call :say M081
  exit /b 1
)
if !USB_COUNT! GTR 1 (
  call :say M082
  exit /b 1
)
call :say M083
call :read_props "!USB_SER!"
if not defined V_MODEL (
  call :say M084
  exit /b 1
)
if not defined V_SERIAL (
  call :say M085
  exit /b 1
)
call :say M086 "!V_MODEL!"
call :say M087 "****!V_SERIAL:~-4!"
call :say M088 "!CFG_FILE!"
set "ANS="
call :ask ANS P008
if /i not "!ANS!"=="Y" (
  call :say M089
  exit /b 1
)
rem 写入 MODEL/SERIAL + 当前运营商目标(已有或默认), 写后回读校验, 只读/无权限目录写失败不会误报
set "CFG_MODEL=!V_MODEL!"
set "CFG_SERIAL=!V_SERIAL!"
call :save_config
if not defined SAVE_OK (
  set "CFG_OK="
  set "CFG_MODEL="
  set "CFG_SERIAL="
  set "CFG_DISP="
  exit /b 1
)
set "BIND_OK=1"
call :say M090 "!CFG_MODEL!" "!CFG_DISP!"
call :say M091 "!CFG_COUNTRY!" "!CFG_NAME!" "!CFG_FILE!"
exit /b 0

:list_usb_devices
rem 统计状态为 device 且序列号不带冒号(即 USB)的设备
set "USB_COUNT=0"
set "USB_SER="
set "USB_UNAUTH="
for /f "tokens=1,2" %%A in ('""!ADB!" devices 2^>nul"') do (
  set "IS_WL="
  echo(%%A| findstr ":" >nul
  if not errorlevel 1 set "IS_WL=1"
  if not defined IS_WL (
    rem 排除模拟器(emulator-xxxx), 它们不带冒号但不是物理 USB 设备
    rem 注意: for 变量不支持 %%A:~0,9! 子串语法, 必须先赋给环境变量再延迟展开截取
    set "SER_TMP=%%A"
    if /i not "!SER_TMP:~0,9!"=="emulator-" (
      if "%%B"=="device" (
        set /a USB_COUNT+=1
        if not defined USB_SER set "USB_SER=%%A"
      )
      if "%%B"=="unauthorized" set "USB_UNAUTH=1"
    )
  )
)
exit /b 0

:start_shizuku
call :shizuku_alive
if not defined SHIZUKU_OK (
  call :say M092
  "!ADB!" -s !SERIAL! shell "sh !START_SH!" >nul 2>&1
  for /l %%I in (1,1,6) do (
    if not defined SHIZUKU_OK (
      call :shizuku_alive
      if not defined SHIZUKU_OK ping -n 2 127.0.0.1 >nul 2>&1
    )
  )
)
if defined SHIZUKU_OK (
  call :tr M_STATUS_RUN SHIZUKU_STATUS
) else (
  call :tr M_STATUS_NA SHIZUKU_STATUS
)
exit /b 0

:shizuku_alive
"!ADB!" -s !SERIAL! shell "pidof shizuku_server" >nul 2>&1
if not errorlevel 1 set "SHIZUKU_OK=1"
exit /b 0

:validate
set "BAD="
call :tr M_LABEL_LAT LBL_LAT
call :check_coord "!LAT!" "!LBL_LAT!" 90
call :tr M_LABEL_LON LBL_LON
call :check_coord "!LON!" "!LBL_LON!" 180
call :check_acc "!ACC!"
exit /b 0

:check_coord
rem %1=原始值 %2=名称 %3=绝对值上限; 允许负数
set "V=%~1"
if "!V:~0,1!"=="-" set "V=!V:~1!"
echo(!V!| findstr /r /c:"^[0-9][0-9]*\.*[0-9]*$" >nul
if errorlevel 1 (
  call :say M093 "%~2" "%~1"
  set "BAD=1"
  exit /b 0
)
set "IP=0"
set "FR="
for /f "tokens=1,2 delims=." %%A in ("!V!") do (
  set "IP=%%A"
  set "FR=%%B"
)
call :trim_zeros IP
set "IPN=0"
set /a "IPN=IP" 2>nul
if !IPN! GTR %~3 (
  call :say M094 "%~2" "%~1" "%~3"
  set "BAD=1"
  exit /b 0
)
if !IPN! EQU %~3 if defined FR (
  echo(!FR!| findstr "[1-9]" >nul
  if not errorlevel 1 (
    call :say M094 "%~2" "%~1" "%~3"
    set "BAD=1"
  )
)
exit /b 0

:check_acc
rem 精度: 数字, 0 < acc <= 1000
set "V=%~1"
echo(!V!| findstr /r /c:"^[0-9][0-9]*\.*[0-9]*$" >nul
if errorlevel 1 (
  call :say M095 "%~1"
  set "BAD=1"
  exit /b 0
)
set "IP=0"
set "FR="
for /f "tokens=1,2 delims=." %%A in ("!V!") do (
  set "IP=%%A"
  set "FR=%%B"
)
call :trim_zeros IP
set "IPN=0"
set /a "IPN=IP" 2>nul
if !IPN! GTR 1000 (
  call :say M096 "%~1"
  set "BAD=1"
  exit /b 0
)
if !IPN! EQU 0 (
  set "ACC_ZERO=1"
  if defined FR (
    echo(!FR!| findstr "[1-9]" >nul
    if not errorlevel 1 set "ACC_ZERO="
  )
  if defined ACC_ZERO (
    call :say M097 "%~1"
    set "BAD=1"
  )
)
exit /b 0

:trim_zeros
rem %1 = 变量名, 去掉前导 0
set "_Z=!%~1!"
:trim_loop
if "!_Z:~0,1!"=="0" if not "!_Z:~1,1!"=="" (
  set "_Z=!_Z:~1!"
  goto :trim_loop
)
if "!_Z!"=="" set "_Z=0"
set "%~1=!_Z!"
exit /b 0

:apply_all
"!ADB!" -s !SERIAL! shell "cmd location set-location-enabled true" >nul 2>&1
"!ADB!" -s !SERIAL! shell "appops set com.android.shell android:mock_location allow" >nul 2>&1
"!ADB!" -s !SERIAL! shell "appops set android android:mock_location allow" >nul 2>&1
set "APPLY_FAIL="
for %%P in (gps network fused) do call :apply_one %%P
exit /b 0

:apply_one
"!ADB!" -s !SERIAL! shell "cmd location providers add-test-provider %~1" >nul 2>&1
"!ADB!" -s !SERIAL! shell "cmd location providers set-test-provider-enabled %~1 true" >nul 2>&1
if errorlevel 1 (
  call :say M098 "%~1"
  exit /b 0
)
"!ADB!" -s !SERIAL! shell "cmd location providers set-test-provider-location %~1 --location !LAT!,!LON! --accuracy !ACC!" >nul 2>&1
if errorlevel 1 (
  call :say M099 "%~1"
  set "APPLY_FAIL=1"
) else (
  call :say M100 "%~1"
)
exit /b 0

:verify
set "BAD="
set "MOCK_N=0"
set "VERIFY_FILE=%TEMP%\adb_mock_%RANDOM%.txt"
"!ADB!" -s !SERIAL! shell "dumpsys location 2>/dev/null | grep -c 'last mock location=Location'" > "!VERIFY_FILE!" 2>nul
set /p MOCK_N=<"!VERIFY_FILE!"
del "!VERIFY_FILE!" >nul 2>&1
if not defined MOCK_N set "MOCK_N=0"
echo.
call :say M101
"!ADB!" -s !SERIAL! shell "dumpsys location 2>/dev/null | grep -iE 'provider \[mock\]|last mock location' | head -8"
echo.
if !MOCK_N! GEQ 2 (
  call :say M102 "!MOCK_N!"
) else (
  call :say M103 "!MOCK_N!"
  set "BAD=1"
)
exit /b 0

:watch_loop
call :bg_kill_silent
set "WATCH_CNT=0"
set /a PING_N=REFRESH+1
set "W_LINE="
set "W_PID="
set "W_TAG=!RANDOM!_!RANDOM!"
set "W_CMDFILE=%TEMP%\ybwatch_cmd_!W_TAG!.txt"
set "W_PIDFILE=%TEMP%\ybwatch_pid_!W_TAG!.txt"
set "W_PS1=%TEMP%\ybwatch_reader_!W_TAG!.ps1"
if exist "!W_CMDFILE!" del "!W_CMDFILE!" >nul 2>&1
if exist "!W_PIDFILE!" del "!W_PIDFILE!" >nul 2>&1
rem 生成一次性输入监听脚本(纯 ASCII): 每读到一整行(回车确认)就原子写入 W_CMDFILE, 并把自身 PID 写入 W_PIDFILE
> "!W_PS1!" echo $ErrorActionPreference = 'SilentlyContinue'
>> "!W_PS1!" echo $cmd = $args[0]
>> "!W_PS1!" echo $pidf = $args[1]
>> "!W_PS1!" echo $PID ^| Set-Content -LiteralPath $pidf -Encoding ASCII
>> "!W_PS1!" echo while ^($true^) {
>> "!W_PS1!" echo   $line = [Console]::In.ReadLine^(^)
>> "!W_PS1!" echo   if ^($null -eq $line^) { break }
>> "!W_PS1!" echo   [IO.File]::WriteAllText^($cmd + '.tmp', $line^)
>> "!W_PS1!" echo   Move-Item -LiteralPath ^($cmd + '.tmp'^) -Destination $cmd -Force
>> "!W_PS1!" echo }
echo.
call :say M104 "!REFRESH!"
call :say M105
call :say M106
call :say M107
rem 启动后台输入监听(同一控制台, 不新开窗口); 刷新循环不读取任何按键
start "" /b powershell.exe -NoProfile -ExecutionPolicy Bypass -File "!W_PS1!" "!W_CMDFILE!" "!W_PIDFILE!"
rem 等待监听就绪(最多约 5 秒)
for /l %%I in (1,1,10) do if not exist "!W_PIDFILE!" ping -n 1 127.0.0.1 >nul
set "W_FALLBACK="
set "W_PID="
if exist "!W_PIDFILE!" set /p W_PID=<"!W_PIDFILE!"
if defined W_PID (
  tasklist /FI "PID eq !W_PID!" /FI "IMAGENAME eq powershell.exe" 2>nul | findstr /i "powershell.exe" >nul
  if errorlevel 1 set "W_FALLBACK=1"
) else set "W_FALLBACK=1"
if defined W_FALLBACK call :say M_WATCH_FB
:watch_tick
"!ADB!" -s !SERIAL! shell "cmd location providers set-test-provider-location gps --location !LAT!,!LON! --accuracy !ACC!" >nul 2>&1
"!ADB!" -s !SERIAL! shell "cmd location providers set-test-provider-location network --location !LAT!,!LON! --accuracy !ACC!" >nul 2>&1
"!ADB!" -s !SERIAL! shell "cmd location providers set-test-provider-location fused --location !LAT!,!LON! --accuracy !ACC!" >nul 2>&1
set /a WATCH_CNT+=1
call :say M108 "!time:~0,8!" "!WATCH_CNT!"
if defined W_FALLBACK goto :watch_fb_wait
rem 等待一个周期(忽略所有按键, 不会因按键提前返回)
ping -n !PING_N! 127.0.0.1 >nul 2>&1
goto :watch_after_wait
:watch_fb_wait
call :getcs T0
"%SystemRoot%\System32\timeout.exe" /t !REFRESH! >nul 2>&1
call :getcs T1
set /a W_WAIT=T1-T0
if !W_WAIT! LSS 0 set /a W_WAIT+=8640000
set /a W_MIN=REFRESH*100-50
if !W_WAIT! LSS !W_MIN! goto :watch_fb_stop
goto :watch_tick
:watch_fb_stop
set "W_LINE=any-key"
goto :watch_stop
:getcs
rem 把当前时间转成当天百分秒, 结果写入 %1 指定变量
set "TT=!time!"
if "!TT:~0,1!"==" " set "TT=0!TT:~1!"
set /a "%~1=(((1!TT:~0,2!-100)*60+(1!TT:~3,2!-100))*60+(1!TT:~6,2!-100))*100+(1!TT:~9,2!-100)"
exit /b 0
:watch_after_wait
rem 检查是否收到完整一行指令: 只有 stop 或 q 才停止, 其余输入忽略并继续刷新
set "W_LINE="
if exist "!W_CMDFILE!" (
  set /p W_LINE=<"!W_CMDFILE!"
  del "!W_CMDFILE!" >nul 2>&1
)
if defined W_LINE call :trim W_LINE
if not defined W_LINE goto :watch_tick
if /i "!W_LINE!"=="stop" goto :watch_stop
if /i "!W_LINE!"=="q" goto :watch_stop
call :say M109 "!W_LINE!"
goto :watch_tick

:watch_stop
echo.
call :say M110 "!W_LINE!"
rem 结束后台输入监听进程并清理临时文件
set "W_PID="
if exist "!W_PIDFILE!" set /p W_PID=<"!W_PIDFILE!"
if defined W_PID taskkill /PID !W_PID! /FI "IMAGENAME eq powershell.exe" /F >nul 2>&1
del "!W_CMDFILE!" >nul 2>&1
del "!W_PIDFILE!" >nul 2>&1
del "!W_PS1!" >nul 2>&1
call :restore_now
call :say M111
goto :end_ok

:do_carrier
call :carrier_apply_body
if defined CARRIER_FAIL (
  if defined RB_COUNTRY call :rollback_carrier
  goto :fail
)
set "RB_COUNTRY="
set "RB_NAME="
set "RB_ISO="
goto :end_ok

:rollback_carrier
call :say M112 "!RB_COUNTRY!" "!RB_NAME!" "!RB_ISO!"
call :save_carrier "!RB_COUNTRY!" "!RB_NAME!" "!RB_ISO!"
set "RB_COUNTRY="
set "RB_NAME="
set "RB_ISO="
exit /b 0

:ensure_nrfr
set "NRFR_INSTALLED="
"%ADB%" -s !SERIAL! shell "pm list packages com.github.nrfr" 2>nul | findstr /i /x "package:com.github.nrfr" >nul
if not errorlevel 1 (
  set "NRFR_INSTALLED=1"
  exit /b 0
)
call :say M_NRFR_START
set "NRFR_APK=%~dp0nrfr.apk"
if not exist "!NRFR_APK!" (
  call :say M_NRFR_MISSING
  exit /b 0
)
set "NRFR_INSTALL_LOG=%TEMP%\nrfr_install_!RANDOM!_!RANDOM!.txt"
"%ADB%" -s !SERIAL! install -r "!NRFR_APK!" > "!NRFR_INSTALL_LOG!" 2>&1
if errorlevel 1 (
  call :say M_NRFR_FAIL
  if exist "!NRFR_INSTALL_LOG!" type "!NRFR_INSTALL_LOG!"
  if exist "!NRFR_INSTALL_LOG!" del "!NRFR_INSTALL_LOG!" >nul 2>&1
  exit /b 0
)
"%ADB%" -s !SERIAL! shell "pm list packages com.github.nrfr" 2>nul | findstr /i /x "package:com.github.nrfr" >nul
if errorlevel 1 (
  call :say M_NRFR_FAIL
  if exist "!NRFR_INSTALL_LOG!" type "!NRFR_INSTALL_LOG!"
  if exist "!NRFR_INSTALL_LOG!" del "!NRFR_INSTALL_LOG!" >nul 2>&1
  exit /b 0
)
set "NRFR_INSTALLED=1"
call :say M_NRFR_OK
if exist "!NRFR_INSTALL_LOG!" del "!NRFR_INSTALL_LOG!" >nul 2>&1
exit /b 0
:carrier_apply_body
set "CARRIER_FAIL="
call :load_config
call :ensure_nrfr
if not defined NRFR_INSTALLED (
  set "CARRIER_FAIL=1"
  exit /b 0
)
"%ADB%" -s !SERIAL! shell "pidof shizuku_server" >nul 2>&1
if errorlevel 1 (
  call :say M_PRE_SHZ
  set "CARRIER_FAIL=1"
  exit /b 0
)
"%ADB%" -s !SERIAL! shell "dumpsys window 2>/dev/null | grep -E 'mDreamingLockscreen=true|mShowingLockscreen=true'" 2>nul | findstr /i "true" >nul
if not errorlevel 1 (
  call :say M_PRE_LOCK
  set "CARRIER_FAIL=1"
  exit /b 0
)
call :say M113 "!CFG_COUNTRY!" "!CFG_NAME!" "!CFG_ISO!"
call :run_nrfr apply
set "R=!NRFR_RES!"
if /i "!R:~0,8!"=="ALREADY:" (
  call :say M114 "!R!"
  call :say M115 "!CFG_COUNTRY!" "!CFG_NAME!"
  exit /b 0
)
if /i "!R:~0,3!"=="OK:" (
  call :say M116 "!R!"
  "!ADB!" -s !SERIAL! shell "getprop gsm.sim.operator.alpha; getprop gsm.sim.operator.iso-country"
  call :say M117 "!CFG_COUNTRY!" "!CFG_NAME!"
  exit /b 0
)
call :say M118 "!R!"
call :say M119 "!CFG_COUNTRY!" "!CFG_NAME!"
set "CARRIER_FAIL=1"
exit /b 0

:do_carrier_restore
call :say M120
call :run_nrfr restore
set "R=!NRFR_RES!"
echo       !R!
if /i "!R:~0,3!"=="OK:" goto :cr_ok
if /i "!R:~0,8!"=="ALREADY:" goto :cr_ok
call :say M121 "!R!"
goto :fail
:cr_ok
echo       sim_alpha / sim_country:
"!ADB!" -s !SERIAL! shell "getprop gsm.sim.operator.alpha; getprop gsm.sim.operator.iso-country"
echo.
call :say M122
goto :end_ok

:run_nrfr
rem %1 = apply / restore; apply 用配置里的当前目标(国家/运营商/ISO/关键词)作参数; 最后一行输出写入 NRFR_RES
rem nrfr_auto.sh 为脚本同目录的独立文件, 每次 adb push 到 /data/local/tmp/ 后执行
set "NRFR_SH=%~dp0nrfr_auto.sh"
if not exist "!NRFR_SH!" (
  set "NRFR_RES=FAIL: nrfr_auto.sh not found next to bat"
  exit /b 0
)
"%ADB%" -s !SERIAL! push "!NRFR_SH!" /data/local/tmp/nrfr_auto.sh >nul 2>&1
if errorlevel 1 (
  set "NRFR_RES=FAIL: adb push nrfr_auto.sh failed"
  exit /b 0
)
if /i "%~1"=="restore" (
  "%ADB%" -s !SERIAL! shell "sh /data/local/tmp/nrfr_auto.sh restore" > "%TEMP%\nrfr_out.txt" 2>&1
) else (
  call :load_config
  "%ADB%" -s !SERIAL! shell "sh /data/local/tmp/nrfr_auto.sh apply '!CFG_COUNTRY!' '!CFG_NAME!' '!CFG_ISO!' '!CFG_KWS!'" > "%TEMP%\nrfr_out.txt" 2>&1
)
set "NRFR_RES="
for /f "usebackq delims=" %%L in ("%TEMP%\nrfr_out.txt") do set "NRFR_RES=%%L"
if not defined NRFR_RES set "NRFR_RES=FAIL: no output"
exit /b 0

:do_restore
call :say M123
call :restore_now
call :say M124
"!ADB!" -s !SERIAL! shell "dumpsys location 2>/dev/null | grep -iE 'provider \[mock\]|last mock location' | head -8"
echo.
call :say M125
goto :end_ok

:restore_now
call :bg_kill_silent
for %%P in (gps network fused) do "!ADB!" -s !SERIAL! shell "cmd location providers remove-test-provider %%P" >nul 2>&1
"!ADB!" -s !SERIAL! shell "appops set com.android.shell android:mock_location default" >nul 2>&1
"!ADB!" -s !SERIAL! shell "appops set android android:mock_location default" >nul 2>&1
exit /b 0

:do_bg_start
rem 由 MODE=bgstart 进入: 已完成一次注入并校验通过; 启动独立后台 PowerShell 进程继续刷新, 主菜单立即返回
call :bg_kill_silent
set "BG_TAG=!RANDOM!_!RANDOM!_!RANDOM!"
set "BG_RUN=%TEMP%\yb_bg_run_!BG_TAG!.flag"
set "BG_COORD=%TEMP%\yb_bg_coord_!BG_TAG!.txt"
set "BG_PIDF=%TEMP%\yb_bg_pid_!BG_TAG!.txt"
set "BG_PS1=%TEMP%\yb_bg_refresh_!BG_TAG!.ps1"
set "BG_LOG=%TEMP%\yb_bg_last_!BG_TAG!.txt"
> "!BG_COORD!" echo !LAT! !LON! !ACC!
rem 生成后台刷新脚本(纯 ASCII PowerShell): 每轮读坐标文件, 用当前坐标刷新 gps/network/fused
> "!BG_PS1!" echo $ErrorActionPreference = 'SilentlyContinue'
>> "!BG_PS1!" echo $adb = $env:YB_BG_ADB
>> "!BG_PS1!" echo $ser = $env:YB_BG_SER
>> "!BG_PS1!" echo $coord = $env:YB_BG_COORD
>> "!BG_PS1!" echo $run = $env:YB_BG_RUN
>> "!BG_PS1!" echo $pidf = $env:YB_BG_PID
>> "!BG_PS1!" echo $log = $env:YB_BG_LOG
>> "!BG_PS1!" echo $wait = [int]$env:YB_BG_WAIT
>> "!BG_PS1!" echo $PID ^| Set-Content -LiteralPath $pidf -Encoding ASCII
>> "!BG_PS1!" echo while ^(Test-Path -LiteralPath $run^) {
>> "!BG_PS1!" echo   $line = ''
>> "!BG_PS1!" echo   try { $line = Get-Content -LiteralPath $coord -TotalCount 1 } catch {}
>> "!BG_PS1!" echo   if ^(-not $line^) { Start-Sleep -Seconds 1; continue }
>> "!BG_PS1!" echo   $p = $line -split '\s+'
>> "!BG_PS1!" echo   if ^($p.Length -lt 2^) { Start-Sleep -Seconds 1; continue }
>> "!BG_PS1!" echo   $lat = $p[0]
>> "!BG_PS1!" echo   $lon = $p[1]
>> "!BG_PS1!" echo   $acc = '5'
>> "!BG_PS1!" echo   if ^($p.Length -ge 3^) { $acc = $p[2] }
>> "!BG_PS1!" echo   foreach ^($k in @^('gps','network','fused'^)^) {
>> "!BG_PS1!" echo     $null = ^& $adb -s $ser shell "cmd location providers set-test-provider-location $k --location $lat,$lon --accuracy $acc" 2^>$null
>> "!BG_PS1!" echo   }
>> "!BG_PS1!" echo   $ts = Get-Date -Format 'HH:mm:ss'
>> "!BG_PS1!" echo   Set-Content -LiteralPath $log -Value "$ts $lat,$lon acc=$acc" -Encoding UTF8
>> "!BG_PS1!" echo   Start-Sleep -Seconds $wait
>> "!BG_PS1!" echo }
set "YB_BG_ADB=!ADB!"
set "YB_BG_SER=!SERIAL!"
set "YB_BG_COORD=!BG_COORD!"
set "YB_BG_RUN=!BG_RUN!"
set "YB_BG_PID=!BG_PIDF!"
set "YB_BG_LOG=!BG_LOG!"
set "YB_BG_WAIT=!REFRESH!"
> "!BG_RUN!" echo running
start "" /b powershell.exe -NoProfile -ExecutionPolicy Bypass -File "!BG_PS1!" >nul 2>&1
for /l %%I in (1,1,15) do if not exist "!BG_PIDF!" ping -n 1 127.0.0.1 >nul
set "BG_PID="
if exist "!BG_PIDF!" set /p BG_PID=<"!BG_PIDF!"
if defined BG_PID (
  tasklist /FI "PID eq !BG_PID!" /FI "IMAGENAME eq powershell.exe" 2>nul | findstr /i "powershell.exe" >nul
  if errorlevel 1 set "BG_PID="
)
if not defined BG_PID (
  call :say M126
  call :bg_clean_files
  call :restore_now
  goto :fail
)
> "!BG_ACTIVE!" echo !BG_PID!^|!BG_RUN!^|!BG_COORD!^|!BG_PIDF!^|!BG_LOG!^|!BG_PS1!
set "BG_ALIVE=1"
call :say M127 "!BG_PID!" "!REFRESH!" "!LAT!" "!LON!" "!ACC!"
call :say M128
call :say M129 "!BG_LOG!"
goto :end_ok


:end_ok
echo.
if defined FROM_MENU (
  call :say M130
  if not defined NOPAUSE ping -n 4 127.0.0.1 >nul 2>&1
  echo.
  goto :menu
)
if not defined NOPAUSE pause
exit /b 0

:fail
echo.
if defined FROM_MENU (
  call :say M131
  if not defined NOPAUSE ping -n 4 127.0.0.1 >nul 2>&1
  echo.
  goto :menu
)
if not defined NOPAUSE pause
exit /b 1
