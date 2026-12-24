# G0345D camera 板级配置

来源：`refdir/G0345D_QFIL.7z` -> `system.img:/system/etc/camera/`，本目录 6 个 XML
原样复制、未改字节：

| 文件 | 作用 |
| --- | --- |
| `camera_config.xml` | G0345D Android 7 camera 枚举配置（三摄） |
| `csidtg_camera.xml` | CSID TG / 平台 camera 模块配置 |
| `csidtg_chromatix.xml` | CSIDTG tuning，引用 `libchromatix_csidtg_*` |
| `imx362_chromatix.xml` | 后主摄 IMX362 tuning，引用 `libchromatix_imx362_*` |
| `s5k4e8_chromatix.xml` | 后副摄 S5K4E8 tuning，引用 `libchromatix_s5k4e8_*` |
| `imx268_chromatix.xml` | 前摄 IMX268 tuning，引用 `libchromatix_imx268_*` |

## 硬件拓扑（与内核 `arch/arm64/boot/dts/qcom/g0345d-camera-sensor.dtsi` 一致）

| CameraId | 位置 | Sensor | CSID | CCI | 执行器 / 其他 |
| --- | --- | --- | --- | --- | --- |
| 0 | 后主摄 | IMX362 | 2 | 0 | BU63165 VCM + OIS + FUDAN FM24C64D EEPROM + PMIC flash |
| 1 | 后副摄 | S5K4E8 | 0 | 1 | DW9714 VCM + FUDAN FM24C64D EEPROM |
| 2 | 前摄 | IMX268 | 1 | 1 | DW9714 VCM + TRULY CMD016 EEPROM |

`camera_config.xml` 解析出的 `ChromatixName` / `SensorName`：`imx362`、`s5k4e8`、
`imx268`；`ActuatorName`：`bu63165`、`dw9714`；`FlashName`：`pmic`。
86 个 `libchromatix_*`（含 `csidtg`）均已在 vendor 树逐个校验存在。

## 安装位置与 blob 来源

- XML 安装到 `/vendor/etc/camera/`（`device.mk` 的 `CAMERA_XMLS`）。
- G0345D 使用完整 Android 7 platform stack 的 vendor 相机库（`vendor/gree/g0345d`）：
  所有与 common G0245D 相机栈字节不同的 DIFF 相机 lib，加上 G0345D 专属 CMOS /
  EEPROM / actuator / OIS / flash / csidtg / mct_shimlayer 库，以及 86 个 chromatix。
- `device.mk` 末尾用 `PRODUCT_PACKAGES` filter-out 剔除了 common 中 82 个相机预编译
  模块包名（`gree_vend_libmmcamera*` / `gree_vend_libmmjpeg*` / `gree_vend_libsensor1`
  等），避免 common 的旧相机栈与 G0345D vendor 目标冲突。
- stock `libmmcamera2_sensor_modules.so` 和 `libmmcamera2_stats_modules.so` 在 vendor
  树仅作 patched input；实际安装的是 `device/gree/g0345d/camera_blobs/` 的补丁版
  （详见 `camera_blobs/BLOBS.md`）。
- 相机 HAL（`camera.msm8996`）、`libcamshim`、`libshim_mutex` 由
  `device/gree/msm8996-common` 源码提供，和 g0215d/g0245d 共用。

## 已知风险

- 三摄（CameraId 0/1/2）在 4.4 camera_v2 legacy shim + source HAL3-only 组合下尚未
  实机验证；G0345D vendor 全套 Android 7 camera stack 与 common HAL interface 的
  兼容性需开机后逐摄确认。
- stock `libmmcamera2_isp_modules.so` 不含 common extract 脚本的 sigscan 原始字节
  模式（p1/p2 均未命中），因此未对 ISP 模块套用该补丁，保持 stock 字节。
## 2026-12-24 实机调试结论（G0345D）

- **对焦**：BU63165 VCM 手动对焦与连续 AF 均可用；点按预览后 `afState=FOCUSED_LOCKED`，
  `lens.focusDistance` 会随场景变化（约 0.97D～3.96D），预览清晰。
- **OIS**：`camera@0` 绑定 `qcom,ois-src = <&ois0>`，`ois0` 增加
  `qcom,ois-skip-fw-dl`，由 userspace HAL 通过 `CFG_OIS_CONTROL` 下发 BU63165 的
  VCO/内存表，内核 CCI WORD 数据按 stock 高字节先发（与 OIS userspace 配置一致）；实机所有 OIS 配置写 `rc=0`，
  相机返回 `android.lens.opticalStabilizationMode=ON`。
- **SELinux**：mm-qcamerad 读取 `/system/etc/firmware/bu63165.*` 的规则已补充到
  `device/gree/msm8996-common/sepolicy/vendor/mm-qcamerad.te`。
- **注意**：用 `dumpsys media.camera | grep -m1 ...` 提前关闭管道会让 camera provider
  在 dump 回调中收到 SIGPIPE 并重启；排障时请重定向到文件再 grep，避免误判为对焦崩溃。

## 2026-12-25 对焦/OIS 根因修正（撤销此前错误修复）

此前“BU63165 split-DAC 局部交换、HAL 0→1/43、禁用 OIS”的结论均作废并已从代码/历史移除，原因如下。

### Stock 内核反汇编基准

从 G0345D QFIL `boot.img` 提取 stock kernel 并反汇编（`msm_actuator_parse_i2c_params` 0xffffffc0008d1540、`msm_cci_i2c_write` 0xffffffc0008c61f4）：

- **split-DAC 字节序**：stock 驱动把 DAC 高字节写入第一个寄存器、低字节写入第二个寄存器，即
  `0xf2 = DAC[9:8]`、`0xf3 = DAC[7:0]`。此前树里被 Xiaomi 参考改成低字节先发；现已全局恢复
  stock 高字节先发（不再只对 `0xf2/0xf3` 做局部特判）。
- **CCI WORD 数据字节序**：stock `msm_cci_data_queue()` 对 `MSM_CAMERA_I2C_WORD_DATA` 先发
  `(reg_data & 0xFF00) >> 8`，再发 `reg_data & 0xFF`（高字节先发）。此前错误地改成
  LSB-first，现已恢复 stock 行为。
- **OIS 固件下载**：stock 4.4 内核没有 Xiaomi 自定义 OIS 固件下载符号（`func_PROGRAM_DOWNLOAD`、
  `msm_ois_fw_dl` 等），OIS 由 userspace `libois_bu63165.so` 通过 `CFG_OIS_CONTROL` 下发配置。
  因此保留 DTS `qcom,ois-skip-fw-dl` 绕过本树自定义固件下载；`msm_ois_write_settings()` 的
  WORD_DATA 与 BYTE_DATA 共用通用 `i2c_write()` 即可（CCI 恢复高字节先发后与 stock 输出一致）。

### 禁用 OIS 后 AF 马达失灵的原因

stock `libactuator_bu63165.so` 的 `init_settings`（20 项）包含 16-bit WORD 初始化写，如
`0x8205=0x0c00`、`0x8205=0x0d00`、`0x8230=0xe801`、`0x8231=0xad01`。这些值是 stock CCI
高字节先发约定下的字节序（发出 `0c 00` / `0d 00`）。此前错误地把 CCI 改成 LSB-first 后，初始化
被错误发成 `00 0c` 等字节，BU63165 VCM/OIS 初始化被破坏。OIS 开启时 userspace
`libois_bu63165.so` 的 OIS 配置又会恢复部分共享寄存器，所以 AF 还能部分工作；一旦禁用
`<OisName>`，OIS 配置不再下发，VCM/AF 完全失效。**OIS 与 AF 共用 BU63165，必须保持 OIS 启用**。

### 官方 camera HAL 反编译核对

从 G0345D stock `system.img` 提取 `camera.msm8996.so`；反汇编 `translateToHalMetadata`
（0x6924c）可见 tag `0x80003`（`ANDROID_LENS_FOCUS_DISTANCE`）只检查 exists 后把 float 原样
复制到 metadata offset 0xc640，没有 `0.0 → 1/43` 特判。已撤销 common HAL3
`QCamera3HWI.cpp` 的 0D patch，并恢复 stock `camera_config.xml`（`<OisName>bu63165</OisName>`）。

### Camera blobs 来源核对

camera 主链 blobs 均已确认来自 G0345D stock 并 patch，不是 G0245D：

- `libactuator_bu63165.so` sha1 `0ba9a02f1335f20d504b8db70923f79f3bcf6cd8`
- `libois_bu63165.so` sha1 `23a3c02df26b0cdcdf2c5ed80d1d50d9720f8eb2`
- `device/gree/g0345d/camera_blobs/` patched：
  `mm-qcamera-daemon` `322c04616c9a7a842c3257e41a5f7d945d256ff7`、
  `libmmcamera2_sensor_modules.so` `665b20f86a8be4139b7d3dc3cad355b565cc53a9`、
  `libmmcamera2_stats_modules.so` `0ed5095ec83c10b0eb2f0ca9fd047d89ed27ae22`。
  对应 vendor 树内 stock 原始输入 hash 与 `camera_blobs/BLOBS.md` 一致。

### 内部参数验证（暗光环境，临时 ACTDBG 已移除）

- `msm_actuator_init_focus` 20 项 `rc=0`，含 `0x8205=0x0c00`、`0x8205=0x0d00` 等高字节先发写。
- 手动对焦滑条全行程 DAC/lens 严格单调且 `rc=0`：
  lens310 (`f2=0x01,f3=0x36`) → 439 → 480 → 516 → 639 → 711 → 796 → 851，反向回滑数值对称。
- 自动对焦：点按预览后 lens 步进单调扫描（约每步 150ms、`rc=0`），无“近-远-近-远”振荡；
  `dumpsys media.camera`（重定向到文件）显示 `afState=FOCUSED_LOCKED`、
  `opticalStabilizationMode=ON`、`focusDistance` 随场景合理变化。
- 供电内部参数：相机打开时 `regulator_summary` 中
  `a0c000.qcom,cci:qcom,camera@0` 为 `1050mV`；内核未暴露 VCM 专用电流 ADC，故以 CCI 写
  `rc=0`、DAC 数值单调、lens 位置与 AF 状态共同判定马达正常。
- 注意：`dumpsys media.camera | grep ... | head` 会因管道提前关闭触发 camera provider
  SIGPIPE 重启；必须重定向到文件再检查，避免误判为对焦崩溃。
