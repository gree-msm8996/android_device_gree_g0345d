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
  VCO/内存表，内核 OIS 写使用 MSB-first WORD 数据；实机所有 OIS 配置写 `rc=0`，
  相机返回 `android.lens.opticalStabilizationMode=ON`。
- **SELinux**：mm-qcamerad 读取 `/system/etc/firmware/bu63165.*` 的规则已补充到
  `device/gree/msm8996-common/sepolicy/vendor/mm-qcamerad.te`。
- **注意**：用 `dumpsys media.camera | grep -m1 ...` 提前关闭管道会让 camera provider
  在 dump 回调中收到 SIGPIPE 并重启；排障时请重定向到文件再 grep，避免误判为对焦崩溃。
