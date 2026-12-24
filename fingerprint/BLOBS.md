# G0345D fingerprint blobs 来源与加工程序

G0345D 使用原厂 Goodix **G-ABI** 架构：内核 `goodix_fp_spi` 只提供
`/dev/goodix_fp` 控制 ioctl 和按键上报；SPI 模板读写/匹配由 QSEECom 加载的
`goodixfp` TA 完成，用户态为 `gx_fpd` + stock Goodix HAL 库栈。原厂 QFIL
固件（N2G47H / Android 7.1.2）中提取的文件原样保存在 `fingerprint/stock/`
和 `firmware/goodix/`，部署到 vendor 的副本由本目录脚本加工而来。

`vendor/gree/g0345d` 中保留的旧 G0215D fa79 blob 不再被安装；`device.mk`
明确安装本目录和 `treble_blobs/` 的 G0345D stock 衍生件。

## 文件与加工链

| 部署文件 (`/vendor/...`) | 来源 | 加工 |
| --- | --- | --- |
| `lib64/hw/fingerprint.qcom.so` | `stock/fingerprint.default.so` | 1) `patchelf --replace-needed libstdc++.so libstdc++_vendor.so`；2) 移除 `libandroid_runtime.so`、添加 `binder_bridge.so`；3) `fingerprint_device_t.version` 0x201→0x200；4) `patch_parcel_stack.py`；5) `patch_fp_vendor_props.py`；6) `patch_fp_enumerate.py` |
| `lib64/hw/gxfingerprint.default.so` | `stock/gxfingerprint.default.so` | 固件路径等长改为 `/vendor/etc/firmware`；`libstdc++_vendor.so`；`patch_fp_vendor_props.py` |
| `lib64/libfp_client.so` | `stock/libfp_client.so` | `libstdc++_vendor.so`；`patch_parcel_stack.py` |
| `lib64/libfpservice.so` | `stock/libfpservice.so` | `libstdc++_vendor.so`；`patch_parcel_stack.py`；`patch_fp_vendor_props.py` |
| `lib64/libfpnav.so` | `stock/libfpnav.so` | `libstdc++_vendor.so` |
| `lib64/libfp_gf_nav.so` | `stock/libfp_gf_nav.so` | 原样（当前活动链路不加载） |
| `bin/gx_fpd` | `stock/gx_fpd` | `patchelf`：移除旧 NEEDED，替换 `libstdc++_vendor.so`，增加 `libshim_binder.so` |
| `etc/firmware/goodixfp.*` | G0345D QFIL `system.img` | TA 固件原样 |

当前部署文件 md5：

```text
847afc583e4f018ff547fbd5adbd396d  fingerprint.qcom.so
969755bc9a1287db959d3bc6e65bf88f  libfp_client.so
ca34ee0f4d77f02d6e70553dd4639baa  libfpservice.so
e218ccf7fb4d1591b6184689a0860feb  gxfingerprint.default.so
a45230ab278e17eb45c1b41939d2d72d  treble_blobs/gx_fpd
```

## 关键修复说明

### 1. HAL 版本与 Parcel 栈 ABI

- stock `fingerprint.qcom.so` 的 `fingerprint_device_t.version = 0x201`，Lineage
  HIDL 2.0 wrapper 只接受 `FINGERPRINT_MODULE_API_VERSION_2_0 (0x200)`；在
  `fingerprint_open` 中将 `mov w2, #0x201`（vaddr `0x8048`）改为 `#0x200`。
- Android 15 vendor `libbinder` 的 `Parcel::Parcel()` 会写到 `x0+104`，而
  Android 7 blobs 只分配 104 字节，导致栈 canary 破坏。`patch_parcel_stack.py`
  对每个含两个栈 Parcel 的 Binder 函数整体扩展栈帧 16 字节：
  `libfp_client.so` 40 函数/200 条指令，`libfpservice.so` 40 函数/200 条指令，
  `fingerprint.qcom.so` 2 函数/10 条指令（`getFrameworkFingerID`、
  `removeSettingFingerprintId`，仅扩临时 Parcel 槽位）。
- `patch_parcel_stack.py --dry-run` 可校验；已在 stock 输入上验证打补丁后的
  `libfp_client` 与历史部署版文本一致。

### 2. enumerate：重启后指纹丢失的根因

Lineage 的 `hardware/lineage/interfaces/biometrics/fingerprint/2.0` wrapper 把
legacy HAL 的 `enumerate` 当作 v1 同步接口调用：

```c
int enumerate(dev, fingerprint_finger_id_t results[100], uint32_t *max_size);
```

而 stock G0345D `fingerprint.default.so` 中的 `fingerprint_enumerate` @ `0x836c`
是 Android 7.1 的异步回调签名 `int enumerate(dev)`：它返回 0 且不修改
`results`/`*max_size`。wrapper 于是把未修改的 `n=100` 当真实数量上报 100 个
`fid=0`，framework 的 `InternalCleanupClient` 在每次开机把真实模板当 stale 清理，
表现为“录入成功、重启后消失”（模板文件其实仍在 `/data/system/users/0/fpdata`）。

`patch_fp_enumerate.py` 将 `0x836c` 处的函数替换为同步实现（汇编源见
`fp_enumerate_sync.s`，148 字节，位于原函数体 208 字节内）：

1. 将 `*max_size` 限制为最多 5 项（stock 异步实现只用 40 字节缓冲）；
2. 调用导出的 `goodix_sensor_fp_enumerate(results, &size_bytes)`；
3. 返回 `size_bytes/8` 个 `fingerprint_finger_id_t`（`{gid, fid}`）；
4. 若没有模板，返回 1 个 `fid=0` 占位，避免 HIDL EnumerateClient 永久等待。

脚本幂等，`--dry-run` 只校验不写；已对 `fingerprint.qcom.so` 应用。

### 3. SELinux vendor 属性改写

Enforcing 下 vendor 域不能读取 `default_prop`/`system_prop`。
`patch_fp_vendor_props.py` 对 stock 库中 NUL 结尾字符串等长重命名，配合
`msm8996-common` `property_contexts` 中的 `vendor.fp.` 前缀和
`vendor.boot_done` 精确项：

```text
sys.boot_completed       -> vendor.boot_done
ro.template.count        -> vendor.fp.tcount
persist.sys.fp.goodix    -> vendor.fp.goodix
persist.sys.fp.vendor    -> vendor.fp.vendor
persist.sys.fp.onstart   -> vendor.fp.onstart
persist.sys.fp.key       -> vendor.fp.key
persist.sys.fp.auth      -> vendor.fp.auth
goodix.fp.debug          -> vendor.fp.debug
ro.register.count        -> vendor.fp.regcnt
```

- `fingerprint.qcom.so`：`vendor.boot_done`、`vendor.fp.tcount`
- `libfpservice.so`：`vendor.fp.goodix/vendor/onstart/tcount/debug/regcnt`
- `gxfingerprint.default.so`：`vendor.fp.auth/key/debug`

`init/init.target.rc` 在 `sys.boot_completed=1` 时设置
`vendor.boot_done=1`，供 HAL 的 `wait_for_boot_complete` 结束等待。
`ro.bootmode` 在 `bootloader_prop` 中，vendor 读取已允许，保持不变。

### 4. SELinux 域与设备节点

`gx_fpd` 通过 `file_contexts` 标签为 `hal_fingerprint_default_exec`，与指纹
HIDL service 同域；`fingerprint.te` 补充 G-ABI ioctl xperm
（`0x4700~0x470a`、`0x40044702`、`0x40044703`、`0x40084705`）、
`tee_device`/`ion_device`、`/data/gf_data`、`fingerprintd_data_file`、
`vendor_file` 执行、`vendor_fp_prop` 读写，以及 `tee` 创建 `/data/gf_data` 的权限。

### 5. “无论何时，轻触即可解锁”（息屏指纹常通电）

stock `gxfingerprint.default.so` 在 framebuffer blank/偶发状态变化时读取
`vendor.fp.auth`（原 stock 框架 `FingerprintManager.enableFingerColdScreen()`
设置 `persist.sys.fp.auth`，开启时值为 `need_auth_screenoff`，关闭时为
`unsupport`）。只有该属性值
严格等于 `need_auth_screenoff` 时，HAL 才会在息屏后进入 FF 模式并保持 IRQ
使能；属性为空/其他值时会走 sleep 分支关闭 IRQ，息屏即无法指纹解锁。

LineageOS 的设置项“无论何时，轻触即可解锁”实际写入
`Settings.Secure.sfps_performant_auth_enabled_v2`（1=允许息屏解锁，
0=要求亮屏），持久化在 `/data/system/users/0/settings_secure.xml`（ABX
二进制 XML）。设备树新增 `fingerprint/gx_fp_authd.c`（安装为
`/vendor/bin/gx_fp_authd`，与指纹 HAL 同域），采用事件驱动而不是周期轮询：

- 启动时读取一次设置；
- 用 `inotify` 监听 `/data/system/users/0`，当 `settings_secure.xml` 被替换
  （`IN_CLOSE_WRITE`/`IN_MOVED_TO`）时立即读取并同步，确保用户在亮屏时切换
  选项后，下一次息屏 HAL 看到的就是新属性；
- 用 `poll(POLLPRI)` 等待 `/sys/class/graphics/fb0/show_blank_event` 的
  `sysfs_notify()`，当 `panel_power_on = 0`（关屏/锁屏）时再读取一次作为兜底。

```text
设置=1（或未设置，默认 config_fingerprintWakeAndUnlock=true）
    -> vendor.fp.auth=need_auth_screenoff   # 息屏保持 FF 模式
设置=0 -> vendor.fp.auth=unsupport         # 息屏进入 sleep，关闭 IRQ
```

`init.target.rc` 中新增 `service vendor.gx_fp_authd`（`user system`，
`class late_start`）；`fingerprint.te` 放开该域读取
`system_data_file:file`（`open read getattr`）、等待 `sysfs_graphics` 的
`show_blank_event`（`getattr open read`），以及原有的 `vendor_fp_prop`
写权限。没有改动 framework/Settings 源码，也不依赖执行 system 分区二进制。

## 复现顺序

对 stock 文件依次执行：patchelf 依赖/路径修改 → `patch_fp_enumerate.py`（仅
`fingerprint.qcom.so`）→ `patch_parcel_stack.py`（`libfp_client`、`libfpservice`、
`fingerprint.qcom.so`）→ `patch_fp_vendor_props.py`（三个库）。所有脚本都在
本目录，修改后务必以 `sjll` 属主保存并重新 `make vendorimage -j4`。